import {
  ConflictException,
  ForbiddenException,
  Injectable,
  UnauthorizedException,
} from '@nestjs/common';
import { AccountStatus, TenantStatus } from '@prisma/client';
import * as crypto from 'crypto';
import { PrismaService } from '../prisma/prisma.service';
import { TenantsService } from '../tenants/tenants.service';
import { AuthService, RequestMeta } from './auth.service';
import { EradExchangeDto } from './dto/login.dto';

export const ERAD_GATEWAY_ISSUER = 'erad-platform';
export const ERAD_GATEWAY_AUDIENCE = 'grocery-backend';
export const ERAD_SYSTEM_SLUG = 'grocery';
export const ERAD_GATEWAY_PURPOSE = 'erad_system_exchange';
export const ERAD_SYNC_PURPOSE = 'erad_entitlement_sync';
export const MAX_ASSERTION_TTL_SECONDS = 300;

export interface EradGatewayClaims {
  iss: string;
  aud: string;
  sub: string;
  customerId: string;
  appSlug: string;
  userId: string;
  role: string;
  subscriptionStatus?: string;
  readOnly?: boolean;
  expiresAt?: string | null;
  gracePeriodHours?: number;
  entitlements: Record<string, boolean>;
  purpose: string;
  snapshotAtMs?: number;
  iat: number;
  nbf: number;
  exp: number;
  jti: string;
}

function normalisePem(raw: string): string {
  const unescaped = raw.includes('\\n') ? raw.replace(/\\n/g, '\n') : raw;
  return unescaped.endsWith('\n') ? unescaped : `${unescaped}\n`;
}

/**
 * Exchanges a short-lived Ed25519 (EdDSA) ERAD Gateway Assertion for a standard
 * Grocery NestJS JWT + Session, enforcing single-use `jti` replay protection
 * and strict immutable `eradCustomerId` / `eradUserId` mapping.
 */
@Injectable()
export class EradExchangeService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly authService: AuthService,
    private readonly tenantsService: TenantsService,
  ) {}

  private getPublicKeyByKid(
    kid: string,
    overrideKeys?: Record<string, string>,
  ): string | null {
    const cleanKid = kid.trim();
    if (!cleanKid) return null;
    if (overrideKeys) {
      const k = overrideKeys[cleanKid];
      return k ? normalisePem(k) : null;
    }
    const raw = process.env.ERAD_GATEWAY_PUBLIC_KEYS?.trim();
    if (!raw) return null;
    try {
      const parsed = JSON.parse(raw) as Record<string, string>;
      const val = parsed[cleanKid];
      return typeof val === 'string' && val.trim() ? normalisePem(val) : null;
    } catch {
      return null;
    }
  }

  verifyAssertion(
    token: string,
    opts?: { publicKeysByKid?: Record<string, string>; nowMs?: number; allowedPurposes?: string[] },
  ): EradGatewayClaims {
    const parts = token.split('.');
    if (parts.length !== 3) {
      throw new UnauthorizedException({
        errorCode: 'ERAD_ASSERTION_MALFORMED',
        message: 'Malformed ERAD gateway assertion',
      });
    }
    const [headerB64, payloadB64, sigB64] = parts;

    let header: { alg?: string; kid?: string };
    let claims: EradGatewayClaims;
    try {
      header = JSON.parse(Buffer.from(headerB64, 'base64url').toString('utf8'));
      claims = JSON.parse(Buffer.from(payloadB64, 'base64url').toString('utf8'));
    } catch {
      throw new UnauthorizedException({
        errorCode: 'ERAD_ASSERTION_INVALID',
        message: 'Invalid ERAD assertion encoding',
      });
    }

    if (header.alg !== 'EdDSA' || !header.kid?.trim()) {
      throw new UnauthorizedException({
        errorCode: 'ERAD_ASSERTION_UNSUPPORTED_ALG',
        message: 'Unsupported algorithm or missing kid',
      });
    }

    const pubPem = this.getPublicKeyByKid(header.kid, opts?.publicKeysByKid);
    if (!pubPem) {
      throw new UnauthorizedException({
        errorCode: 'ERAD_ASSERTION_UNKNOWN_KID',
        message: 'Unknown gateway signing key ID',
      });
    }

    const pubKey = crypto.createPublicKey(pubPem);
    const sigBytes = Buffer.from(sigB64, 'base64url');
    if (pubKey.asymmetricKeyType !== 'ed25519' || sigBytes.length !== 64) {
      throw new UnauthorizedException({
        errorCode: 'ERAD_ASSERTION_INVALID_SIGNATURE',
        message: 'Invalid gateway assertion signature',
      });
    }
    const validSig = crypto.verify(
      null,
      Buffer.from(`${headerB64}.${payloadB64}`, 'utf8'),
      pubKey,
      sigBytes,
    );
    if (!validSig) {
      throw new UnauthorizedException({
        errorCode: 'ERAD_ASSERTION_INVALID_SIGNATURE',
        message: 'Gateway assertion signature verification failed',
      });
    }

    const allowedPurposes = opts?.allowedPurposes ?? [ERAD_GATEWAY_PURPOSE];
    if (
      claims.iss !== ERAD_GATEWAY_ISSUER ||
      claims.aud !== ERAD_GATEWAY_AUDIENCE ||
      claims.appSlug !== ERAD_SYSTEM_SLUG ||
      !allowedPurposes.includes(claims.purpose) ||
      !claims.jti ||
      !claims.customerId ||
      !claims.userId
    ) {
      throw new UnauthorizedException({
        errorCode: 'ERAD_ASSERTION_CLAIMS_INVALID',
        message: 'Gateway assertion claims mismatch',
      });
    }

    const nowSec = Math.floor((opts?.nowMs ?? Date.now()) / 1000);
    if (typeof claims.nbf !== 'number' || nowSec < claims.nbf) {
      throw new UnauthorizedException({
        errorCode: 'ERAD_ASSERTION_NOT_YET_VALID',
        message: 'Gateway assertion is not yet valid',
      });
    }
    if (typeof claims.exp !== 'number' || nowSec >= claims.exp) {
      throw new UnauthorizedException({
        errorCode: 'ERAD_ASSERTION_EXPIRED',
        message: 'Gateway assertion has expired',
      });
    }
    if (typeof claims.iat !== 'number' || claims.exp - claims.iat > MAX_ASSERTION_TTL_SECONDS + 5) {
      throw new UnauthorizedException({
        errorCode: 'ERAD_ASSERTION_TTL_TOO_LONG',
        message: 'Gateway assertion lifetime exceeds maximum allowed TTL',
      });
    }

    return claims;
  }

  private async consumeJti(claims: EradGatewayClaims): Promise<void> {
    try {
      await this.prisma.eradConsumedAssertion.create({
        data: {
          jti: claims.jti,
          purpose: claims.purpose,
          expiresAt: new Date(claims.exp * 1000),
        },
      });
    } catch (err: any) {
      if (err?.code === 'P2002') {
        throw new UnauthorizedException({
          errorCode: 'ERAD_ASSERTION_REPLAYED',
          message: 'Gateway assertion has already been consumed',
        });
      }
      throw err;
    }
  }

  private userWithAuthIncludes(userId: string) {
    return this.prisma.user.findUnique({
      where: { id: userId },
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

  private roleCodeForEradRole(eradRole: string): string {
    if (eradRole === 'owner') return 'SUPER_ADMIN';
    if (eradRole === 'admin') return 'ADMIN';
    return 'CASHIER';
  }

  async exchange(
    dto: EradExchangeDto,
    meta?: RequestMeta,
    opts?: { publicKeysByKid?: Record<string, string>; nowMs?: number },
  ) {
    const claims = this.verifyAssertion(dto.assertion, opts);
    await this.consumeJti(claims);

    let tenant = await this.prisma.tenant.findUnique({
      where: { eradCustomerId: claims.customerId },
    });

    if (!tenant) {
      const slug = `erad-${claims.customerId.toLowerCase().replace(/[^a-z0-9]+/g, '-').slice(0, 20)}-${crypto.randomBytes(3).toString('hex')}`;
      const username = `erad_${claims.userId.toLowerCase().replace(/[^a-z0-9]+/g, '_').slice(0, 20)}_${crypto.randomBytes(2).toString('hex')}`;
      const randomPassword = crypto.randomBytes(24).toString('base64url');
      const storeName = dto.storeName?.trim() || `ERAD Store ${claims.customerId.slice(0, 8)}`;

      try {
        const reg = await this.tenantsService.registerTenant(
          {
            slug,
            tenantName: storeName,
            companyName: storeName,
            adminUsername: username,
            adminEmail: `${username}@erad-mapped.local`,
            adminFullName: storeName,
            adminPassword: randomPassword,
          },
          meta?.ipAddress,
        );
        await this.prisma.$transaction([
          this.prisma.tenant.update({
            where: { id: reg.tenant.id },
            data: { eradCustomerId: claims.customerId },
          }),
          this.prisma.user.update({
            where: { id: reg.adminUser.id },
            data: { eradUserId: claims.userId },
          }),
        ]);
        tenant = await this.prisma.tenant.findUniqueOrThrow({
          where: { id: reg.tenant.id },
        });
      } catch (err: any) {
        if (err?.code === 'P2002') {
          tenant = await this.prisma.tenant.findUnique({
            where: { eradCustomerId: claims.customerId },
          });
        }
        if (!tenant) throw err;
      }
    }

    if (tenant.status === TenantStatus.SUSPENDED) {
      throw new ForbiddenException({
        errorCode: 'TENANT_SUSPENDED',
        message: 'Tenant account is suspended',
      });
    }

    let user = await this.prisma.user.findUnique({
      where: { eradUserId: claims.userId },
      include: {
        tenant: true,
        role: { include: { permissions: { include: { permission: true } } } },
      },
    });

    if (user && user.tenantId !== tenant.id) {
      throw new ForbiddenException({
        errorCode: 'ERAD_USER_TENANT_MISMATCH',
        message: 'ERAD user is already mapped to a different Grocery tenant',
      });
    }

    if (!user) {
      const [company, branch, targetRole] = await Promise.all([
        this.prisma.company.findFirst({ where: { tenantId: tenant.id } }),
        this.prisma.branch.findFirst({ where: { tenantId: tenant.id, isMain: true } }),
        this.prisma.role.findFirst({
          where: { tenantId: tenant.id, code: this.roleCodeForEradRole(claims.role) },
        }),
      ]);
      const fallbackRole =
        targetRole ?? (await this.prisma.role.findFirst({ where: { tenantId: tenant.id } }));

      if (!company || !fallbackRole) {
        throw new ForbiddenException('Tenant is missing company or role configuration');
      }

      const username = `erad_${claims.userId.toLowerCase().replace(/[^a-z0-9_]+/g, '_').slice(0, 20)}_${crypto.randomBytes(2).toString('hex')}`;
      const created = await this.prisma.user.create({
        data: {
          tenantId: tenant.id,
          eradUserId: claims.userId,
          companyId: company.id,
          branchId: branch?.id ?? null,
          roleId: fallbackRole.id,
          username,
          fullName: `ERAD User ${claims.userId.slice(0, 8)}`,
          passwordHash: crypto.randomBytes(32).toString('hex'),
          status: AccountStatus.ACTIVE,
        },
      });
      const existingMembership = await this.prisma.tenantMembership.findFirst({
        where: { tenantId: tenant.id, userId: created.id },
        select: { id: true },
      });
      if (!existingMembership) {
        await this.prisma.tenantMembership.create({
          data: { tenantId: tenant.id, userId: created.id, roleId: fallbackRole.id },
        });
      }
      user = await this.userWithAuthIncludes(created.id);
    }

    if (!user || !user.isActive || user.status === AccountStatus.SUSPENDED) {
      throw new UnauthorizedException({
        errorCode: 'ACCOUNT_SUSPENDED',
        message: 'Account is suspended or inactive',
      });
    }

    const snapshotMs = typeof claims.snapshotAtMs === 'number' ? claims.snapshotAtMs : claims.iat * 1000;
    const snapshotDate = new Date(snapshotMs);
    if (!tenant.eradSyncedAt || snapshotMs > tenant.eradSyncedAt.getTime()) {
      await this.prisma.tenant.update({
        where: { id: tenant.id },
        data: {
          eradStatus: claims.subscriptionStatus ?? 'active',
          eradReadOnly: claims.readOnly ?? false,
          eradExpiresAt: claims.expiresAt ? new Date(claims.expiresAt) : null,
          eradGracePeriodHours: claims.gracePeriodHours ?? 72,
          eradEntitlements: claims.entitlements as any,
          eradSyncedAt: snapshotDate,
        },
      });
    }

    const session = await this.authService.issueSessionForUser(user, {
      ipAddress: meta?.ipAddress || 'unknown',
      userAgent: meta?.userAgent,
      rememberMe: dto.rememberMe ?? false,
    });

    return {
      ...session,
      eradSubscription: {
        customerId: claims.customerId,
        status: claims.subscriptionStatus ?? 'active',
        readOnly: claims.readOnly ?? false,
        expiresAt: claims.expiresAt ?? null,
        gracePeriodHours: claims.gracePeriodHours ?? 72,
        entitlements: claims.entitlements,
      },
    };
  }

  async syncEntitlements(
    dto: EradExchangeDto,
    opts?: { publicKeysByKid?: Record<string, string>; nowMs?: number },
  ) {
    const claims = this.verifyAssertion(dto.assertion, {
      ...opts,
      allowedPurposes: [ERAD_GATEWAY_PURPOSE, ERAD_SYNC_PURPOSE],
    });
    await this.consumeJti(claims);

    const tenant = await this.prisma.tenant.findUnique({
      where: { eradCustomerId: claims.customerId },
    });
    if (!tenant) {
      throw new ForbiddenException({
        errorCode: 'ERAD_TENANT_NOT_FOUND',
        message: 'No Grocery tenant is mapped to this ERAD customer',
      });
    }

    const snapshotMs = typeof claims.snapshotAtMs === 'number' ? claims.snapshotAtMs : claims.iat * 1000;
    if (tenant.eradSyncedAt && snapshotMs <= tenant.eradSyncedAt.getTime()) {
      throw new ConflictException({
        errorCode: 'ERAD_STALE_SNAPSHOT',
        message: 'Older or duplicate ERAD entitlement snapshot rejected',
      });
    }

    await this.prisma.tenant.update({
      where: { id: tenant.id },
      data: {
        eradStatus: claims.subscriptionStatus ?? 'active',
        eradReadOnly: claims.readOnly ?? false,
        eradExpiresAt: claims.expiresAt ? new Date(claims.expiresAt) : null,
        eradGracePeriodHours: claims.gracePeriodHours ?? 72,
        eradEntitlements: claims.entitlements as any,
        eradSyncedAt: new Date(snapshotMs),
      },
    });

    return {
      customerId: claims.customerId,
      status: claims.subscriptionStatus ?? 'active',
      readOnly: claims.readOnly ?? false,
      expiresAt: claims.expiresAt ?? null,
      gracePeriodHours: claims.gracePeriodHours ?? 72,
      entitlements: claims.entitlements,
    };
  }
}
