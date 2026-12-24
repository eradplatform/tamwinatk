import {
  CanActivate,
  ExecutionContext,
  ForbiddenException,
  HttpException,
  HttpStatus,
  Injectable,
} from '@nestjs/common';
import { Reflector } from '@nestjs/core';
import { JwtService } from '@nestjs/jwt';
import { PrismaService } from '../../prisma/prisma.service';
import { ENTITLEMENTS_KEY } from '../decorators/require-entitlement.decorator';

const READ_METHODS = new Set(['GET', 'HEAD', 'OPTIONS']);

/**
 * Explicit mapping from Grocery NestJS routes to ERAD feature keys.
 */
export function resolveGroceryFeatureKey(method: string, path: string): {
  featureKey: string | null;
  mode: 'read' | 'write';
} {
  const cleanPath = path.split('?')[0].toLowerCase();
  const isRead = READ_METHODS.has(method.toUpperCase());
  const isExport = cleanPath.includes('/export');
  const mode: 'read' | 'write' = isRead || isExport ? 'read' : 'write';

  if (cleanPath.includes('/reports')) {
    return { featureKey: 'reports_advanced', mode };
  }
  if (
    cleanPath.includes('/sales') ||
    cleanPath.includes('/cash-register') ||
    cleanPath.includes('/cash-shift') ||
    cleanPath.includes('/customers')
  ) {
    return { featureKey: 'sales', mode };
  }
  if (
    cleanPath.includes('/purchas') ||
    cleanPath.includes('/suppliers') ||
    cleanPath.includes('/supplier-payments') ||
    cleanPath.includes('/accounts') ||
    cleanPath.includes('/journal-entries') ||
    cleanPath.includes('/accounting') ||
    cleanPath.includes('/expenses-income')
  ) {
    return { featureKey: 'purchases', mode };
  }
  if (cleanPath.includes('/products') || cleanPath.includes('/inventory')) {
    return { featureKey: 'inventory', mode };
  }
  if (
    cleanPath.includes('/employees') ||
    cleanPath.includes('/users') ||
    cleanPath.includes('/attendance') ||
    cleanPath.includes('/roles')
  ) {
    return { featureKey: 'employees', mode };
  }
  if (cleanPath.includes('/branches') || cleanPath.includes('/warehouses')) {
    return { featureKey: 'multi_branch', mode };
  }

  return { featureKey: null, mode };
}

/**
 * Global server-side ERAD subscription & feature entitlement guard.
 * Enforces read-only/export on expiry, suspended lockouts, and default-deny
 * per-feature checks across Android, Windows, and Web clients.
 */
@Injectable()
export class EradEntitlementGuard implements CanActivate {
  constructor(
    private readonly reflector: Reflector,
    private readonly prisma: PrismaService,
    private readonly jwtService: JwtService,
  ) {}

  async canActivate(context: ExecutionContext): Promise<boolean> {
    const req = context.switchToHttp().getRequest();
    const path = String(req.originalUrl ?? req.url ?? '').split('?')[0].toLowerCase();

    // Public auth, health, and plan discovery routes remain accessible.
    if (
      path.includes('/auth/') ||
      path.includes('/admin/health') ||
      path.endsWith('/plans') ||
      path.endsWith('/tenants/register')
    ) {
      return true;
    }

    let tenantId: string | undefined = req.user?.tenantId;
    if (!tenantId) {
      const authHeader = req.headers?.authorization as string | undefined;
      if (authHeader?.startsWith('Bearer ')) {
        try {
          const payload = this.jwtService.verify(authHeader.slice(7), {
            secret: process.env.JWT_SECRET || 'change_me_super_secret_jwt_key_min_32_chars',
          }) as { tenantId?: string };
          tenantId = payload?.tenantId;
        } catch {
          // Let JwtAuthGuard handle invalid/missing JWTs.
          return true;
        }
      }
    }

    if (!tenantId) return true;

    // Never trust X-Tenant-Id if it disagrees with the authenticated JWT tenantId.
    const headerTenantId = req.headers?.['x-tenant-id'];
    if (headerTenantId && headerTenantId !== tenantId) {
      throw new ForbiddenException({
        errorCode: 'TENANT_ISOLATION_VIOLATION',
        message: 'Cross-tenant access denied',
      });
    }

    const tenant = await this.prisma.tenant.findUnique({
      where: { id: tenantId },
      select: {
        eradCustomerId: true,
        eradStatus: true,
        eradReadOnly: true,
        eradExpiresAt: true,
        eradEntitlements: true,
        eradSyncedAt: true,
      },
    });

    if (!tenant?.eradCustomerId) return true; // Legacy non-ERAD tenant

    if (tenant.eradStatus === 'suspended' || tenant.eradStatus === 'cancelled') {
      throw new HttpException(
        {
          errorCode: 'SUBSCRIPTION_SUSPENDED',
          message: 'ERAD subscription is suspended or cancelled.',
        },
        HttpStatus.PAYMENT_REQUIRED,
      );
    }

    // Only the dedicated /sync/push path with an attached offlineLease defers
    // grace-period & per-operation entitlement verification to SyncService.push.
    if (
      String(req.method ?? '').toUpperCase() === 'POST' &&
      path.endsWith('/sync/push') &&
      req.body?.offlineLease
    ) {
      return true;
    }

    const now = new Date();
    const routePolicy = resolveGroceryFeatureKey(String(req.method ?? 'GET'), path);

    const requiredFromDecorator =
      this.reflector.getAllAndOverride<string[]>(ENTITLEMENTS_KEY, [
        context.getHandler(),
        context.getClass(),
      ]) ?? [];

    const requiredKeys = new Set<string>(requiredFromDecorator);
    if (routePolicy.featureKey) requiredKeys.add(routePolicy.featureKey);

    // Feature entitlements apply to both read and write requests (default-deny).
    if (requiredKeys.size > 0) {
      const ent = (tenant.eradEntitlements ?? {}) as Record<string, unknown>;
      for (const key of requiredKeys) {
        if (ent[key] !== true) {
          throw new ForbiddenException({
            errorCode: 'FEATURE_NOT_ENTITLED',
            message: `ERAD subscription does not enable feature "${key}"`,
          });
        }
      }
    }

    const isExpired =
      tenant.eradReadOnly ||
      tenant.eradStatus === 'expired' ||
      (tenant.eradExpiresAt !== null && tenant.eradExpiresAt.getTime() <= now.getTime());

    if (isExpired && routePolicy.mode === 'write') {
      throw new HttpException(
        {
          errorCode: 'SUBSCRIPTION_EXPIRED_READONLY',
          message: 'Subscription expired: read-only & export mode active until ERAD manual renewal.',
        },
        HttpStatus.PAYMENT_REQUIRED,
      );
    }

    const maxAgeHours = Number(process.env.ERAD_ENTITLEMENT_MAX_AGE_HOURS ?? 24);
    if (
      Number.isFinite(maxAgeHours) &&
      maxAgeHours > 0 &&
      tenant.eradSyncedAt &&
      routePolicy.mode === 'write' &&
      now.getTime() - tenant.eradSyncedAt.getTime() > maxAgeHours * 3600_000
    ) {
      throw new HttpException(
        {
          errorCode: 'ERAD_SNAPSHOT_STALE',
          message: 'ERAD entitlement snapshot is stale; refresh authorization before write operations.',
        },
        HttpStatus.PAYMENT_REQUIRED,
      );
    }

    return true;
  }
}
