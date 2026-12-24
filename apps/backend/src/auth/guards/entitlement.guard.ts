import { CanActivate, ExecutionContext, ForbiddenException, Injectable } from '@nestjs/common';
import { Reflector } from '@nestjs/core';
import { TenantStatus } from '@prisma/client';
import { PrismaService } from '../../prisma/prisma.service';
import { ENTITLEMENTS_KEY } from '../decorators/require-entitlement.decorator';

/**
 * Guard verifying the tenant's active SubscriptionPlan enables every feature flag
 * declared via `@RequireEntitlement()`.
 */
@Injectable()
export class EntitlementGuard implements CanActivate {
  constructor(
    private readonly reflector: Reflector,
    private readonly prisma: PrismaService,
  ) {}

  async canActivate(context: ExecutionContext): Promise<boolean> {
    const required = this.reflector.getAllAndOverride<string[]>(ENTITLEMENTS_KEY, [
      context.getHandler(),
      context.getClass(),
    ]);
    if (!required || required.length === 0) {
      return true;
    }

    const { user } = context.switchToHttp().getRequest();
    if (!user?.tenantId) {
      throw new ForbiddenException({
        errorCode: 'PLAN_ENTITLEMENT_REQUIRED',
        message: 'Tenant context is required to verify plan entitlements',
      });
    }

    const subscription = await this.prisma.tenantSubscription.findFirst({
      where: {
        tenantId: user.tenantId,
        status: { in: [TenantStatus.ACTIVE, TenantStatus.TRIAL] },
      },
      include: { plan: true },
      orderBy: { createdAt: 'desc' },
    });

    const features = (subscription?.plan?.featuresJson ?? {}) as Record<string, boolean>;
    const missing = required.filter((flag) => features[flag] !== true);
    if (missing.length > 0) {
      throw new ForbiddenException({
        errorCode: 'PLAN_ENTITLEMENT_REQUIRED',
        message: `Current subscription plan lacks required feature(s): ${missing.join(', ')}`,
        missingEntitlements: missing,
      });
    }

    return true;
  }
}
