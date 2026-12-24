import { CanActivate, ExecutionContext, ForbiddenException, Injectable } from '@nestjs/common';
import { PrismaService } from '../../prisma/prisma.service';

/**
 * Validates optional `X-Tenant-Id` and `X-Branch-Id` request headers against the authenticated
 * user's JWT tenant scope and active `TenantMembership` rows.
 */
@Injectable()
export class TenantBranchGuard implements CanActivate {
  constructor(private readonly prisma: PrismaService) {}

  async canActivate(context: ExecutionContext): Promise<boolean> {
    const req = context.switchToHttp().getRequest();
    const user = req.user;
    if (!user?.tenantId) {
      throw new ForbiddenException({
        errorCode: 'TENANT_CONTEXT_MISSING',
        message: 'Authenticated session lacks tenant context',
      });
    }

    if (user.isPlatformAdmin !== true) {
      const tenant = await this.prisma.tenant.findUnique({
        where: { id: user.tenantId },
        select: { approvalStatus: true, status: true },
      });
      if (!tenant || tenant.approvalStatus === 'PENDING_APPROVAL') {
        throw new ForbiddenException({
          errorCode: 'TENANT_PENDING_APPROVAL',
          message: 'Account registration is pending platform administrator approval',
        });
      }
      if (tenant.approvalStatus === 'REJECTED') {
        throw new ForbiddenException({
          errorCode: 'TENANT_REJECTED',
          message: 'Account registration was rejected',
        });
      }
      if (
        tenant.approvalStatus === 'SUSPENDED' ||
        tenant.status === 'SUSPENDED' ||
        tenant.status === 'CANCELLED'
      ) {
        throw new ForbiddenException({
          errorCode: 'TENANT_SUSPENDED',
          message: 'Account is suspended or cancelled',
        });
      }
    }

    const headerTenantId = req.headers?.['x-tenant-id'];
    if (headerTenantId && headerTenantId !== user.tenantId) {
      throw new ForbiddenException({
        errorCode: 'TENANT_ISOLATION_VIOLATION',
        message: 'Cross-tenant access denied',
      });
    }

    const headerBranchId = req.headers?.['x-branch-id'];
    if (headerBranchId && headerBranchId !== user.branchId) {
      const membership = await this.prisma.tenantMembership.findFirst({
        where: {
          tenantId: user.tenantId,
          userId: user.userId,
          isActive: true,
          OR: [{ branchId: headerBranchId }, { branchId: null }],
        },
      });
      if (!membership) {
        throw new ForbiddenException({
          errorCode: 'FORBIDDEN_BRANCH_SCOPE',
          message: 'Access to requested branch is denied',
        });
      }
      user.branchId = headerBranchId;
    }

    return true;
  }
}
