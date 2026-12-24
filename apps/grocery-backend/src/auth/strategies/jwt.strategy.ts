import { Injectable, UnauthorizedException } from '@nestjs/common';
import { PassportStrategy } from '@nestjs/passport';
import { AccountStatus } from '@prisma/client';
import { ExtractJwt, Strategy } from 'passport-jwt';
import { PrismaService } from '../../prisma/prisma.service';

/**
 * Shape of decoded JWT claims embedded in access tokens.
 */
export interface JwtPayload {
  sub: string;
  username: string;
  tenantId?: string | null;
  companyId: string;
  branchId: string | null;
  roleId: string;
  roleCode?: string | null;
  isPlatformAdmin?: boolean;
  sessionId?: string | null;
  mustChangePassword?: boolean;
  permissions: string[];
}

/**
 * Passport strategy validating Bearer JWT tokens, checking live User & Session state in PostgreSQL,
 * and projecting normalized tenant/branch context onto `req.user`.
 */
@Injectable()
export class JwtStrategy extends PassportStrategy(Strategy) {
  constructor(private readonly prisma: PrismaService) {
    super({
      jwtFromRequest: ExtractJwt.fromAuthHeaderAsBearerToken(),
      ignoreExpiration: false,
      secretOrKey: process.env.JWT_SECRET || 'change_me_super_secret_jwt_key_min_32_chars',
    });
  }

  /**
   * Maps verified JWT payload into `req.user` after checking live account and session validity.
   */
  async validate(payload: JwtPayload) {
    const user = await this.prisma.user.findUnique({
      where: { id: payload.sub },
      select: {
        id: true,
        tenantId: true,
        isActive: true,
        isPlatformAdmin: true,
        status: true,
        lockedUntil: true,
        mustChangePassword: true,
      },
    });

    if (!user || !user.isActive || user.status === AccountStatus.SUSPENDED) {
      throw new UnauthorizedException({
        errorCode: 'ACCOUNT_SUSPENDED',
        message: 'Account is inactive or suspended',
      });
    }

    if (user.status === AccountStatus.LOCKED && user.lockedUntil && user.lockedUntil > new Date()) {
      throw new UnauthorizedException({
        errorCode: 'ACCOUNT_LOCKED',
        message: 'Account is temporarily locked',
      });
    }

    if (payload.sessionId) {
      const session = await this.prisma.session.findUnique({
        where: { id: payload.sessionId },
        select: { revokedAt: true, expiresAt: true },
      });
      if (!session || session.revokedAt !== null || session.expiresAt <= new Date()) {
        throw new UnauthorizedException({
          errorCode: 'SESSION_REVOKED',
          message: 'Session has been revoked or expired',
        });
      }
    }

    return {
      userId: payload.sub,
      username: payload.username,
      tenantId: payload.tenantId ?? user.tenantId ?? null,
      companyId: payload.companyId,
      branchId: payload.branchId,
      roleId: payload.roleId,
      roleCode: payload.roleCode ?? null,
      isPlatformAdmin: Boolean(user.isPlatformAdmin),
      sessionId: payload.sessionId ?? null,
      mustChangePassword: user.mustChangePassword,
      permissions: payload.permissions,
    };
  }
}
