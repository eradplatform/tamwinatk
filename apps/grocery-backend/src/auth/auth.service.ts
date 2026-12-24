import {
  BadRequestException,
  ForbiddenException,
  HttpException,
  HttpStatus,
  Injectable,
  UnauthorizedException,
} from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import { AccountStatus, TenantStatus } from '@prisma/client';
import * as bcrypt from 'bcrypt';
import * as crypto from 'crypto';
import { PrismaService } from '../prisma/prisma.service';
import {
  ChangePasswordDto,
  ForgotPasswordDto,
  LoginDto,
  PinLoginDto,
  RefreshTokenDto,
  ResetPasswordDto,
  SwitchContextDto,
} from './dto/login.dto';

export interface RequestMeta {
  ipAddress?: string;
  userAgent?: string;
}

const BCRYPT_ROUNDS = 12;
const IP_WINDOW_MINUTES = 10;
const IP_MAX_FAILURES = 20;
const MAX_LOGIN_ATTEMPTS = 5;
const LOCKOUT_MINUTES = 15;
const REFRESH_TTL_DAYS = 7;
const REMEMBER_ME_TTL_DAYS = 30;
const RESET_TOKEN_TTL_MINUTES = 60;

/**
 * Service handling credential/PIN authentication, IP rate limiting, account lockout,
 * rotating Session refresh tokens, branch context switching, and password lifecycle.
 */
@Injectable()
export class AuthService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly jwtService: JwtService,
  ) {}

  private hashToken(raw: string): string {
    return crypto.createHash('sha256').update(raw).digest('hex');
  }

  private async assertIpNotRateLimited(ipAddress: string, usernameAttempted: string, userAgent?: string) {
    const windowStart = new Date(Date.now() - IP_WINDOW_MINUTES * 60 * 1000);
    const recentFailures = await this.prisma.loginActivity.count({
      where: {
        ipAddress,
        succeeded: false,
        createdAt: { gte: windowStart },
      },
    });

    if (recentFailures >= IP_MAX_FAILURES) {
      await this.prisma.loginActivity.create({
        data: {
          usernameAttempted,
          ipAddress,
          userAgent: userAgent ?? null,
          succeeded: false,
          failureReason: 'IP_RATE_LIMITED',
        },
      });
      throw new HttpException(
        {
          errorCode: 'IP_RATE_LIMITED',
          message: 'Too many failed login attempts from this IP. Please try again later.',
        },
        HttpStatus.TOO_MANY_REQUESTS,
      );
    }
  }

  private async recordLoginFailure(
    user: any,
    ipAddress: string,
    userAgent: string | undefined,
    usernameAttempted: string,
    reason: string,
    countAttempt = false,
  ) {
    let lockedUntil: Date | null = null;
    let shouldLock = false;

    if (user && countAttempt) {
      const nextFails = (user.failedLoginAttempts ?? 0) + 1;
      shouldLock = nextFails >= MAX_LOGIN_ATTEMPTS;
      lockedUntil = shouldLock ? new Date(Date.now() + LOCKOUT_MINUTES * 60 * 1000) : null;
      await this.prisma.user.update({
        where: { id: user.id },
        data: {
          failedLoginAttempts: nextFails,
          ...(shouldLock ? { status: AccountStatus.LOCKED, lockedUntil } : {}),
        },
      });
    }

    await this.prisma.loginActivity.create({
      data: {
        tenantId: user?.tenantId ?? null,
        userId: user?.id ?? null,
        usernameAttempted,
        ipAddress,
        userAgent: userAgent ?? null,
        succeeded: false,
        failureReason: shouldLock ? 'ACCOUNT_LOCKED' : reason,
      },
    });

    if (shouldLock) {
      throw new UnauthorizedException({
        errorCode: 'ACCOUNT_LOCKED',
        message: `Account locked for ${LOCKOUT_MINUTES} minutes after repeated failed attempts`,
        lockedUntil,
      });
    }
  }

  private async validateAccountState(
    user: any,
    ipAddress: string,
    userAgent: string | undefined,
    usernameAttempted: string,
  ) {
    if (!user) {
      await this.recordLoginFailure(null, ipAddress, userAgent, usernameAttempted, 'USER_NOT_FOUND');
      throw new UnauthorizedException({
        errorCode: 'INVALID_CREDENTIALS',
        message: 'Invalid credentials',
      });
    }

    if (!user.isActive || user.status === AccountStatus.SUSPENDED) {
      await this.recordLoginFailure(user, ipAddress, userAgent, usernameAttempted, 'ACCOUNT_SUSPENDED');
      throw new UnauthorizedException({
        errorCode: 'ACCOUNT_SUSPENDED',
        message: 'Account is suspended or inactive',
      });
    }

    if (user.tenant && user.isPlatformAdmin !== true) {
      if (user.tenant.approvalStatus === 'PENDING_APPROVAL') {
        await this.recordLoginFailure(user, ipAddress, userAgent, usernameAttempted, 'TENANT_PENDING_APPROVAL');
        throw new UnauthorizedException({
          errorCode: 'TENANT_PENDING_APPROVAL',
          message: 'Your registration is pending platform administrator approval',
        });
      }
      if (user.tenant.approvalStatus === 'REJECTED') {
        await this.recordLoginFailure(user, ipAddress, userAgent, usernameAttempted, 'TENANT_REJECTED');
        throw new UnauthorizedException({
          errorCode: 'TENANT_REJECTED',
          message: 'Your registration was rejected by the platform administrator',
        });
      }
      if (
        user.tenant.approvalStatus === 'SUSPENDED' ||
        user.tenant.status === TenantStatus.SUSPENDED ||
        user.tenant.status === TenantStatus.CANCELLED
      ) {
        await this.recordLoginFailure(user, ipAddress, userAgent, usernameAttempted, 'TENANT_SUSPENDED');
        throw new UnauthorizedException({
          errorCode: 'TENANT_SUSPENDED',
          message: 'Tenant subscription is suspended or cancelled',
        });
      }
    }

    if (user.lockedUntil && user.lockedUntil > new Date()) {
      await this.recordLoginFailure(user, ipAddress, userAgent, usernameAttempted, 'ACCOUNT_LOCKED');
      throw new UnauthorizedException({
        errorCode: 'ACCOUNT_LOCKED',
        message: 'Account is temporarily locked due to failed login attempts',
        lockedUntil: user.lockedUntil,
      });
    }
  }

  /**
   * Authenticates a user using username and password, recording LoginActivity, enforcing IP throttling
   * and account lockouts, creating a Session refresh token, and issuing JWT claims.
   */
  async login(dto: LoginDto, meta?: RequestMeta) {
    const ipAddress = meta?.ipAddress || 'unknown';
    const userAgent = meta?.userAgent;

    await this.assertIpNotRateLimited(ipAddress, dto.username, userAgent);

    const includeUser = {
      tenant: true,
      role: {
        include: {
          permissions: { include: { permission: true } },
        },
      },
    };

    let user = await this.prisma.user.findUnique({
      where: { username: dto.username },
      include: includeUser,
    });

    if (!user && dto.username.includes('@')) {
      user = await this.prisma.user.findFirst({
        where: { email: { equals: dto.username, mode: 'insensitive' } },
        include: includeUser,
      });
    }

    await this.validateAccountState(user, ipAddress, userAgent, dto.username);

    const isValid = await bcrypt.compare(dto.password, user!.passwordHash);
    if (!isValid) {
      await this.recordLoginFailure(user, ipAddress, userAgent, dto.username, 'INVALID_PASSWORD', true);
      throw new UnauthorizedException({
        errorCode: 'INVALID_CREDENTIALS',
        message: 'Invalid credentials',
      });
    }

    return this.createSessionAndIssueTokens(user!, {
      ipAddress,
      userAgent,
      rememberMe: dto.rememberMe ?? false,
    });
  }

  /**
   * Authenticates a POS cashier using username and numeric PIN for rapid shift switching.
   */
  async pinLogin(dto: PinLoginDto, meta?: RequestMeta) {
    const ipAddress = meta?.ipAddress || 'unknown';
    const userAgent = meta?.userAgent;

    await this.assertIpNotRateLimited(ipAddress, dto.username, userAgent);

    const includeUser = {
      tenant: true,
      role: {
        include: {
          permissions: { include: { permission: true } },
        },
      },
    };

    let user = await this.prisma.user.findUnique({
      where: { username: dto.username },
      include: includeUser,
    });

    if (!user && dto.username.includes('@')) {
      user = await this.prisma.user.findFirst({
        where: { email: { equals: dto.username, mode: 'insensitive' } },
        include: includeUser,
      });
    }

    await this.validateAccountState(user, ipAddress, userAgent, dto.username);

    if (!user!.pinHash) {
      await this.recordLoginFailure(user, ipAddress, userAgent, dto.username, 'PIN_NOT_CONFIGURED');
      throw new UnauthorizedException({
        errorCode: 'INVALID_CREDENTIALS',
        message: 'Invalid PIN',
      });
    }

    const isValid = await bcrypt.compare(dto.pin, user!.pinHash);
    if (!isValid) {
      await this.recordLoginFailure(user, ipAddress, userAgent, dto.username, 'INVALID_PIN', true);
      throw new UnauthorizedException({
        errorCode: 'INVALID_CREDENTIALS',
        message: 'Invalid PIN',
      });
    }

    return this.createSessionAndIssueTokens(user!, {
      ipAddress,
      userAgent,
      rememberMe: false,
    });
  }

  private async getTenantEntitlements(tenantId: string | null): Promise<Record<string, boolean>> {
    if (!tenantId) return {};
    const sub = await this.prisma.tenantSubscription.findFirst({
      where: {
        tenantId,
        status: { in: [TenantStatus.ACTIVE, TenantStatus.TRIAL] },
      },
      include: { plan: true },
      orderBy: { createdAt: 'desc' },
    });
    return (sub?.plan?.featuresJson ?? {}) as Record<string, boolean>;
  }

  private async createSessionAndIssueTokens(
    user: any,
    opts: {
      ipAddress: string;
      userAgent?: string;
      rememberMe: boolean;
      overrideBranchId?: string | null;
      overrideCompanyId?: string;
      existingSessionId?: string | null;
    },
  ) {
    const permissions: string[] = user.role.permissions.map((rp: any) => rp.permission.code);
    const tenantId: string = user.tenantId;
    const companyId: string = opts.overrideCompanyId ?? user.companyId;
    const branchId: string | null =
      opts.overrideBranchId !== undefined ? opts.overrideBranchId : user.branchId;

    const rawRefreshToken = crypto.randomBytes(48).toString('base64url');
    const ttlDays = opts.rememberMe ? REMEMBER_ME_TTL_DAYS : REFRESH_TTL_DAYS;
    const expiresAt = new Date(Date.now() + ttlDays * 24 * 60 * 60 * 1000);

    let sessionId = opts.existingSessionId ?? null;
    if (!sessionId && tenantId) {
      const session = await this.prisma.session.create({
        data: {
          tenantId,
          userId: user.id,
          refreshTokenHash: this.hashToken(rawRefreshToken),
          ipAddress: opts.ipAddress,
          userAgent: opts.userAgent ?? null,
          rememberMe: opts.rememberMe,
          expiresAt,
        },
      });
      sessionId = session.id;
    }

    const payload = {
      sub: user.id,
      username: user.username,
      tenantId,
      companyId,
      branchId,
      roleId: user.roleId,
      roleCode: user.role.code ?? user.role.name,
      isPlatformAdmin: Boolean(user.isPlatformAdmin),
      sessionId,
      mustChangePassword: Boolean(user.mustChangePassword),
      permissions,
    };

    const accessToken = await this.jwtService.signAsync(payload);

    await this.prisma.user.update({
      where: { id: user.id },
      data: {
        failedLoginAttempts: 0,
        lockedUntil: null,
        status: AccountStatus.ACTIVE,
        lastLoginAt: new Date(),
      },
    });

    await this.prisma.loginActivity.create({
      data: {
        tenantId: tenantId ?? null,
        userId: user.id,
        usernameAttempted: user.username,
        ipAddress: opts.ipAddress,
        userAgent: opts.userAgent ?? null,
        succeeded: true,
      },
    });

    const entitlements = await this.getTenantEntitlements(tenantId ?? null);

    return {
      accessToken,
      refreshToken: rawRefreshToken,
      sessionId,
      mustChangePassword: Boolean(user.mustChangePassword),
      user: {
        id: user.id,
        username: user.username,
        fullName: user.fullName,
        fullNameAr: user.fullNameAr,
        tenantId,
        companyId,
        branchId,
        role: user.role.name,
        roleCode: user.role.code ?? user.role.name,
        isPlatformAdmin: Boolean(user.isPlatformAdmin),
        permissions,
        entitlements,
      },
    };
  }

  /**
   * Issues a full access + refresh session for an already validated user.
   * Used by external identity sign-in after the email has been verified.
   */
  issueSessionForUser(
    user: any,
    opts: { ipAddress: string; userAgent?: string; rememberMe: boolean },
  ) {
    return this.createSessionAndIssueTokens(user, opts);
  }

  /**
   * Validates an active Session refresh token, revokes it, and mints a rotated token pair.
   */
  async refresh(dto: RefreshTokenDto, meta?: RequestMeta) {
    const tokenHash = this.hashToken(dto.refreshToken);
    const existingSession = await this.prisma.session.findUnique({
      where: { refreshTokenHash: tokenHash },
      include: {
        user: {
          include: {
            tenant: true,
            role: {
              include: {
                permissions: { include: { permission: true } },
              },
            },
          },
        },
      },
    });

    if (
      !existingSession ||
      existingSession.revokedAt !== null ||
      existingSession.expiresAt <= new Date()
    ) {
      throw new UnauthorizedException({
        errorCode: 'INVALID_REFRESH_TOKEN',
        message: 'Refresh token is invalid, revoked, or expired',
      });
    }

    const user = existingSession.user;
    if (!user.isActive || user.status === AccountStatus.SUSPENDED) {
      throw new UnauthorizedException({
        errorCode: 'ACCOUNT_SUSPENDED',
        message: 'Account is inactive or suspended',
      });
    }

    await this.prisma.session.update({
      where: { id: existingSession.id },
      data: { revokedAt: new Date() },
    });

    return this.createSessionAndIssueTokens(user, {
      ipAddress: meta?.ipAddress || existingSession.ipAddress || 'unknown',
      userAgent: meta?.userAgent || existingSession.userAgent || undefined,
      rememberMe: existingSession.rememberMe,
    });
  }

  /**
   * Revokes the caller's active session.
   */
  async logout(userId: string, sessionId?: string | null) {
    if (sessionId) {
      await this.prisma.session.updateMany({
        where: { id: sessionId, userId, revokedAt: null },
        data: { revokedAt: new Date() },
      });
    }
    return { loggedOut: true };
  }

  /**
   * Returns live authenticated profile, branch memberships, permissions, and plan entitlements.
   */
  async getMe(jwtUser: any) {
    const user = await this.prisma.user.findUnique({
      where: { id: jwtUser.userId },
      include: {
        tenant: true,
        company: true,
        role: { include: { permissions: { include: { permission: true } } } },
        memberships: {
          where: { isActive: true },
          include: { branch: true, company: true, role: true },
        },
      },
    });
    if (!user) {
      throw new UnauthorizedException('User not found');
    }

    const entitlements = await this.getTenantEntitlements(user.tenantId);

    return {
      userId: user.id,
      username: user.username,
      email: user.email,
      fullName: user.fullName,
      fullNameAr: user.fullNameAr,
      tenantId: user.tenantId,
      companyId: jwtUser.companyId,
      branchId: jwtUser.branchId,
      roleId: user.roleId,
      role: user.role.name,
      roleCode: user.role.code ?? user.role.name,
      mustChangePassword: user.mustChangePassword,
      permissions: user.role.permissions.map((rp) => rp.permission.code),
      entitlements,
      tenant: user.tenant,
      memberships: user.memberships,
    };
  }

  /**
   * Switches active company/branch context after verifying TenantMembership access.
   */
  async switchContext(userId: string, sessionId: string | null, dto: SwitchContextDto, meta?: RequestMeta) {
    const user = await this.prisma.user.findUnique({
      where: { id: userId },
      include: {
        tenant: true,
        role: { include: { permissions: { include: { permission: true } } } },
      },
    });
    if (!user || !user.tenantId) {
      throw new UnauthorizedException('User tenant context not found');
    }

    const branch = await this.prisma.branch.findFirst({
      where: {
        id: dto.branchId,
        tenantId: user.tenantId,
        isActive: true,
        ...(dto.companyId ? { companyId: dto.companyId } : {}),
      },
    });
    if (!branch) {
      throw new ForbiddenException({
        errorCode: 'FORBIDDEN_BRANCH_SCOPE',
        message: 'Target branch does not exist within tenant',
      });
    }

    const membership = await this.prisma.tenantMembership.findFirst({
      where: {
        tenantId: user.tenantId,
        userId,
        isActive: true,
        OR: [{ branchId: branch.id }, { branchId: null }],
      },
    });
    if (!membership) {
      throw new ForbiddenException({
        errorCode: 'FORBIDDEN_BRANCH_SCOPE',
        message: 'User lacks membership access to requested branch',
      });
    }

    const payload = {
      sub: user.id,
      username: user.username,
      tenantId: user.tenantId,
      companyId: branch.companyId,
      branchId: branch.id,
      roleId: user.roleId,
      roleCode: user.role.code ?? user.role.name,
      isPlatformAdmin: Boolean(user.isPlatformAdmin),
      sessionId,
      mustChangePassword: Boolean(user.mustChangePassword),
      permissions: user.role.permissions.map((rp) => rp.permission.code),
    };

    const accessToken = await this.jwtService.signAsync(payload);

    await this.prisma.auditLog.create({
      data: {
        tenantId: user.tenantId,
        branchId: branch.id,
        userId: user.id,
        action: 'AUTH_SWITCH_CONTEXT',
        entityType: 'BRANCH',
        entityId: branch.id,
        newValues: { companyId: branch.companyId, branchId: branch.id },
        ipAddress: meta?.ipAddress ?? null,
      },
    });

    return {
      accessToken,
      companyId: branch.companyId,
      branchId: branch.id,
    };
  }

  /**
   * Verifies current password, hashes new password with cost 12, clears mustChangePassword,
   * and revokes other active sessions.
   */
  async changePassword(userId: string, sessionId: string | null, dto: ChangePasswordDto, meta?: RequestMeta) {
    const user = await this.prisma.user.findUnique({ where: { id: userId } });
    if (!user) {
      throw new UnauthorizedException('User not found');
    }

    const valid = await bcrypt.compare(dto.currentPassword, user.passwordHash);
    if (!valid) {
      throw new UnauthorizedException({
        errorCode: 'INVALID_CREDENTIALS',
        message: 'Current password is incorrect',
      });
    }
    if (dto.currentPassword === dto.newPassword) {
      throw new BadRequestException({
        errorCode: 'SAME_PASSWORD',
        message: 'New password must differ from current password',
      });
    }

    const newHash = await bcrypt.hash(dto.newPassword, BCRYPT_ROUNDS);
    await this.prisma.$transaction(async (tx) => {
      await tx.user.update({
        where: { id: user.id },
        data: { passwordHash: newHash, mustChangePassword: false },
      });

      await tx.session.updateMany({
        where: {
          userId: user.id,
          revokedAt: null,
          ...(sessionId ? { id: { not: sessionId } } : {}),
        },
        data: { revokedAt: new Date() },
      });

      await tx.auditLog.create({
        data: {
          tenantId: user.tenantId,
          userId: user.id,
          action: 'PASSWORD_CHANGED',
          entityType: 'USER',
          entityId: user.id,
          ipAddress: meta?.ipAddress ?? null,
        },
      });
    });

    return { changed: true, mustChangePassword: false };
  }

  /**
   * Issues a SHA-256 hashed 1-hour password reset token for a matching username or email.
   */
  async forgotPassword(dto: ForgotPasswordDto) {
    const user = await this.prisma.user.findFirst({
      where: {
        OR: [{ username: dto.identity }, { email: dto.identity }],
        isActive: true,
      },
    });

    if (!user || !user.tenantId) {
      return {
        message: 'If a matching account exists, password reset instructions have been generated.',
      };
    }

    const rawToken = crypto.randomBytes(32).toString('hex');
    const expiresAt = new Date(Date.now() + RESET_TOKEN_TTL_MINUTES * 60 * 1000);

    await this.prisma.passwordResetToken.create({
      data: {
        tenantId: user.tenantId,
        userId: user.id,
        tokenHash: this.hashToken(rawToken),
        expiresAt,
      },
    });

    return {
      message: 'If a matching account exists, password reset instructions have been generated.',
      ...(process.env.NODE_ENV !== 'production' ? { resetToken: rawToken, expiresAt } : {}),
    };
  }

  /**
   * Consumes a single-use password reset token, updates password hash, clears lockouts,
   * and revokes all active sessions.
   */
  async resetPassword(dto: ResetPasswordDto, meta?: RequestMeta) {
    const tokenHash = this.hashToken(dto.token);
    const resetRecord = await this.prisma.passwordResetToken.findUnique({
      where: { tokenHash },
      include: { user: true },
    });

    if (!resetRecord || resetRecord.usedAt !== null || resetRecord.expiresAt <= new Date()) {
      throw new BadRequestException({
        errorCode: 'INVALID_OR_EXPIRED_TOKEN',
        message: 'Password reset token is invalid or expired',
      });
    }

    const newHash = await bcrypt.hash(dto.newPassword, BCRYPT_ROUNDS);
    await this.prisma.$transaction(async (tx) => {
      await tx.passwordResetToken.update({
        where: { id: resetRecord.id },
        data: { usedAt: new Date() },
      });

      await tx.user.update({
        where: { id: resetRecord.userId },
        data: {
          passwordHash: newHash,
          mustChangePassword: false,
          failedLoginAttempts: 0,
          lockedUntil: null,
          status: AccountStatus.ACTIVE,
        },
      });

      await tx.session.updateMany({
        where: { userId: resetRecord.userId, revokedAt: null },
        data: { revokedAt: new Date() },
      });

      await tx.auditLog.create({
        data: {
          tenantId: resetRecord.tenantId,
          userId: resetRecord.userId,
          action: 'PASSWORD_RESET',
          entityType: 'USER',
          entityId: resetRecord.userId,
          ipAddress: meta?.ipAddress ?? null,
        },
      });
    });

    return { reset: true };
  }

  /**
   * Lists recent login attempts scoped to the caller's tenant.
   */
  listLoginActivity(tenantId: string, limit = 100) {
    return this.prisma.loginActivity.findMany({
      where: { tenantId },
      include: { user: { select: { username: true, fullName: true } } },
      orderBy: { createdAt: 'desc' },
      take: limit,
    });
  }
}
