import {
  ConflictException,
  HttpException,
  HttpStatus,
  Injectable,
  UnauthorizedException,
} from '@nestjs/common';
import { AccountStatus } from '@prisma/client';
import * as crypto from 'crypto';
import { OAuth2Client } from 'google-auth-library';
import { PrismaService } from '../prisma/prisma.service';
import { TenantsService } from '../tenants/tenants.service';
import { AuthService, RequestMeta } from './auth.service';
import { GoogleLoginDto, GoogleRegisterDto } from './dto/login.dto';

interface GoogleIdentity {
  email: string;
  fullName: string;
  subject: string;
}

/**
 * Service creating store sessions from a verified Google ID token.
 * Sign-in matches an existing user by email. Register provisions a new tenant
 * with the Google name and email, and a random internal password.
 */
@Injectable()
export class GoogleAuthService {
  private client?: OAuth2Client;
  private audiences?: string[];

  constructor(
    private readonly prisma: PrismaService,
    private readonly authService: AuthService,
    private readonly tenantsService: TenantsService,
  ) {}

  /** Reads the comma separated GOOGLE_CLIENT_ID list from the environment. */
  private configuredAudiences(): string[] {
    if (this.audiences) return this.audiences;
    const ids = (process.env.GOOGLE_CLIENT_ID || '')
      .split(',')
      .map((value) => value.trim())
      .filter((value) => value.length > 0);
    if (ids.length === 0) {
      throw new HttpException(
        {
          errorCode: 'GOOGLE_NOT_CONFIGURED',
          message: 'Google sign-in is not configured on this server',
        },
        HttpStatus.SERVICE_UNAVAILABLE,
      );
    }
    this.audiences = ids;
    this.client = new OAuth2Client(ids[0]);
    return ids;
  }

  /** Verifies the Google ID token signature, audience, and verified email. */
  private async verifyIdToken(idToken: string): Promise<GoogleIdentity> {
    const audiences = this.configuredAudiences();
    const client = this.client ?? new OAuth2Client(audiences[0]);

    let payload;
    try {
      const ticket = await client.verifyIdToken({ idToken, audience: audiences });
      payload = ticket.getPayload();
    } catch {
      throw new UnauthorizedException({
        errorCode: 'GOOGLE_TOKEN_INVALID',
        message: 'Google token is invalid or expired. Please try again.',
      });
    }

    if (!payload?.email || payload.email_verified !== true) {
      throw new UnauthorizedException({
        errorCode: 'GOOGLE_EMAIL_NOT_VERIFIED',
        message: 'This Google account has no verified email address',
      });
    }

    return {
      email: payload.email.toLowerCase(),
      fullName: payload.name?.trim() || payload.email.split('@')[0],
      subject: payload.sub,
    };
  }

  private findByEmail(email: string) {
    return this.prisma.user.findFirst({
      where: { email: { equals: email, mode: 'insensitive' } },
      include: {
        tenant: true,
        role: {
          include: {
            permissions: { include: { permission: true } },
          },
        },
      },
    });
  }

  /** Builds a unique lowercase slug from the email local part. */
  private async buildUniqueSlug(email: string): Promise<string> {
    const base =
      email
        .split('@')[0]
        .toLowerCase()
        .replace(/[^a-z0-9]+/g, '-')
        .replace(/^-+|-+$/g, '')
        .slice(0, 24) || 'store';
    for (let attempt = 0; attempt < 5; attempt += 1) {
      const suffix = crypto.randomBytes(3).toString('hex');
      const slug = `${base}-${suffix}`;
      const taken = await this.prisma.tenant.findUnique({ where: { slug } });
      if (!taken) return slug;
    }
    return `${base}-${Date.now().toString(36)}`;
  }

  /** Builds a unique username from the email local part. */
  private async buildUniqueUsername(email: string): Promise<string> {
    const base =
      email
        .split('@')[0]
        .toLowerCase()
        .replace(/[^a-z0-9_]+/g, '_')
        .replace(/^_+|_+$/g, '')
        .slice(0, 24) || 'owner';
    for (let attempt = 0; attempt < 5; attempt += 1) {
      const candidate =
        attempt === 0 ? base : `${base}_${crypto.randomBytes(2).toString('hex')}`;
      const taken = await this.prisma.user.findUnique({ where: { username: candidate } });
      if (!taken) return candidate;
    }
    return `${base}_${Date.now().toString(36)}`;
  }

  /** Signs in an existing store user that matches the Google email. */
  async login(dto: GoogleLoginDto, meta?: RequestMeta) {
    const identity = await this.verifyIdToken(dto.idToken);
    const user = await this.findByEmail(identity.email);

    if (!user) {
      throw new UnauthorizedException({
        errorCode: 'GOOGLE_ACCOUNT_NOT_FOUND',
        message: 'No store account uses this Google email. Please register first.',
      });
    }

    if (!user.isActive || user.status === AccountStatus.SUSPENDED) {
      throw new UnauthorizedException({
        errorCode: 'ACCOUNT_SUSPENDED',
        message: 'Account is suspended or inactive',
      });
    }

    if (user.lockedUntil && user.lockedUntil > new Date()) {
      throw new UnauthorizedException({
        errorCode: 'ACCOUNT_LOCKED',
        message: 'Account is temporarily locked due to failed login attempts',
        lockedUntil: user.lockedUntil,
      });
    }

    return this.authService.issueSessionForUser(user, {
      ipAddress: meta?.ipAddress || 'unknown',
      userAgent: meta?.userAgent,
      rememberMe: dto.rememberMe ?? false,
    });
  }

  /** Creates a new tenant, company, branch, and owner account from a Google identity. */
  async register(dto: GoogleRegisterDto, meta?: RequestMeta) {
    const identity = await this.verifyIdToken(dto.idToken);

    const existing = await this.findByEmail(identity.email);
    if (existing) {
      throw new ConflictException({
        errorCode: 'GOOGLE_ACCOUNT_EXISTS',
        message: 'A store account already uses this Google email. Please sign in.',
      });
    }

    const storeName = dto.storeName?.trim() || `${identity.fullName} Store`;
    const slug = await this.buildUniqueSlug(identity.email);
    const username = await this.buildUniqueUsername(identity.email);
    // Random password: the account signs in with Google. Reset covers a later password.
    const randomPassword = crypto.randomBytes(24).toString('base64url');

    await this.tenantsService.registerTenant(
      {
        slug,
        tenantName: storeName,
        companyName: storeName,
        adminUsername: username,
        adminEmail: identity.email,
        adminFullName: identity.fullName,
        adminPassword: randomPassword,
      },
      meta?.ipAddress,
    );

    const user = await this.findByEmail(identity.email);
    if (!user) {
      throw new HttpException(
        {
          errorCode: 'GOOGLE_REGISTER_FAILED',
          message: 'Store account was created but the user record is missing',
        },
        HttpStatus.INTERNAL_SERVER_ERROR,
      );
    }

    return this.authService.issueSessionForUser(user, {
      ipAddress: meta?.ipAddress || 'unknown',
      userAgent: meta?.userAgent,
      rememberMe: false,
    });
  }
}
