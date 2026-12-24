import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { AccountStatus, AccountType, OperatingMode, TenantStatus } from '@prisma/client';
import * as bcrypt from 'bcrypt';
import { BASELINE_ROLES, PERMISSION_CATALOG } from '../auth/rbac.constants';
import { DEFAULT_GROCERY_UNITS } from '../products/grocery-units.constants';
import { PrismaService } from '../prisma/prisma.service';
import { RegisterTenantDto, UpdateSubscriptionDto } from './dto/tenants.dto';

export type QuotaResource = 'companies' | 'branches' | 'warehouses' | 'users' | 'devices';

const BCRYPT_ROUNDS = 12;

/**
 * Service managing SaaS tenant provisioning, subscription plans, usage counters,
 * and strict plan quota enforcement.
 */
@Injectable()
export class TenantsService {
  constructor(private readonly prisma: PrismaService) {}

  /**
   * Lists all active SaaS subscription plans sorted by monthly price ascending.
   */
  listPlans() {
    return this.prisma.subscriptionPlan.findMany({
      where: { isActive: true },
      orderBy: { monthlyPrice: 'asc' },
    });
  }

  /**
   * Atomically provisions a new isolated Tenant, Subscription, Company, Main Branch,
   * Main Warehouse, 8 baseline RBAC roles, default Chart of Accounts, and initial SuperAdmin user.
   */
  async registerTenant(dto: RegisterTenantDto, ipAddress?: string) {
    const planCode = (dto.planCode || 'STARTER').toUpperCase();
    const plan = await this.prisma.subscriptionPlan.findUnique({ where: { code: planCode } });
    if (!plan || !plan.isActive) {
      throw new BadRequestException({
        errorCode: 'INVALID_PLAN',
        message: `Subscription plan "${planCode}" is invalid or inactive`,
      });
    }

    const existingSlug = await this.prisma.tenant.findUnique({ where: { slug: dto.slug } });
    if (existingSlug) {
      throw new ConflictException({
        errorCode: 'DUPLICATE_TENANT_SLUG',
        message: `Tenant slug "${dto.slug}" is already registered`,
      });
    }

    const existingUser = await this.prisma.user.findFirst({
      where: {
        OR: [{ username: dto.adminUsername }, { email: dto.adminEmail }],
      },
    });
    if (existingUser) {
      throw new ConflictException({
        errorCode: 'DUPLICATE_USER',
        message: 'Admin username or email already exists',
      });
    }

    // Ensure global permission catalog is populated prior to creating roles
    for (const perm of PERMISSION_CATALOG) {
      await this.prisma.permission.upsert({
        where: { code: perm.code },
        update: {},
        create: perm,
      });
    }
    const allPerms = await this.prisma.permission.findMany();
    const permIdByCode = new Map(allPerms.map((p) => [p.code, p.id]));

    const passwordHash = await bcrypt.hash(dto.adminPassword, BCRYPT_ROUNDS);
    const approvalSetting = await this.prisma.platformSetting.findUnique({
      where: { key: 'requireApproval' },
    });
    const requireApproval = approvalSetting ? approvalSetting.value !== 'false' : true;

    return this.prisma.$transaction(async (tx) => {
      const tenant = await tx.tenant.create({
        data: {
          slug: dto.slug,
          name: dto.tenantName,
          nameAr: dto.tenantNameAr,
          status: TenantStatus.ACTIVE,
          approvalStatus: requireApproval ? 'PENDING_APPROVAL' : 'APPROVED',
          contactName: dto.adminFullName,
          contactEmail: dto.adminEmail,
          operatingMode: dto.operatingMode ?? OperatingMode.CLOUD,
          defaultCurrency: dto.currency ?? 'YER',
        },
      });

      await tx.$executeRaw`SELECT set_config('app.current_tenant_id', ${tenant.id}, true)`;

      const subscription = await tx.tenantSubscription.create({
        data: {
          tenantId: tenant.id,
          planId: plan.id,
          status: requireApproval ? TenantStatus.TRIAL : TenantStatus.ACTIVE,
          lifecycleStatus: requireApproval ? 'PENDING' : 'ACTIVE',
          agreedPrice: plan.monthlyPrice,
          paymentStatus: 'UNPAID',
          currency: dto.currency ?? 'YER',
        },
        include: { plan: true },
      });

      const company = await tx.company.create({
        data: {
          tenantId: tenant.id,
          name: dto.companyName,
          nameAr: dto.companyNameAr,
          currency: dto.currency ?? 'YER',
          timezone: dto.timezone ?? 'UTC',
        },
      });

      const branch = await tx.branch.create({
        data: {
          tenantId: tenant.id,
          companyId: company.id,
          code: 'MAIN',
          name: 'Main Branch',
          nameAr: 'الفرع الرئيسي',
          isMain: true,
        },
      });

      const warehouse = await tx.warehouse.create({
        data: {
          tenantId: tenant.id,
          branchId: branch.id,
          code: 'WH-01',
          name: 'Main Warehouse',
          nameAr: 'المستودع الرئيسي',
          isDefault: true,
        },
      });

      let superAdminRoleId = '';
      for (const roleDef of BASELINE_ROLES) {
        const role = await tx.role.create({
          data: {
            tenantId: tenant.id,
            companyId: company.id,
            code: roleDef.code,
            name: roleDef.name,
            description: roleDef.description,
            isSystem: true,
          },
        });
        if (roleDef.code === 'SUPER_ADMIN') {
          superAdminRoleId = role.id;
        }
        const rolePerms = roleDef.permissions
          .map((code) => permIdByCode.get(code))
          .filter((id): id is string => Boolean(id))
          .map((permissionId) => ({ roleId: role.id, permissionId }));
        if (rolePerms.length > 0) {
          await tx.rolePermission.createMany({ data: rolePerms, skipDuplicates: true });
        }
      }

      const defaultAccounts: Array<{ code: string; name: string; nameAr: string; type: AccountType }> = [
        { code: '1000', name: 'Cash on Hand', nameAr: 'الصندوق', type: AccountType.ASSET },
        { code: '1100', name: 'Accounts Receivable', nameAr: 'ذمم العملاء', type: AccountType.ASSET },
        { code: '1200', name: 'Inventory', nameAr: 'المخزون', type: AccountType.ASSET },
        { code: '2000', name: 'Accounts Payable', nameAr: 'ذمم الموردين', type: AccountType.LIABILITY },
        { code: '2100', name: 'VAT Payable', nameAr: 'ضريبة القيمة المضافة', type: AccountType.LIABILITY },
        { code: '4000', name: 'Sales Revenue', nameAr: 'إيرادات المبيعات', type: AccountType.REVENUE },
        { code: '5000', name: 'Cost of Goods Sold', nameAr: 'تكلفة البضاعة المباعة', type: AccountType.EXPENSE },
        { code: '5100', name: 'Operating Expenses', nameAr: 'مصاريف تشغيلية', type: AccountType.EXPENSE },
      ];
      await tx.account.createMany({
        data: defaultAccounts.map((acc) => ({ ...acc, companyId: company.id, isSystem: true })),
      });

      await tx.unit.createMany({
        data: DEFAULT_GROCERY_UNITS.map((u) => ({
          tenantId: tenant.id,
          companyId: company.id,
          ...u,
        })),
      });

      const adminUser = await tx.user.create({
        data: {
          tenantId: tenant.id,
          companyId: company.id,
          branchId: branch.id,
          roleId: superAdminRoleId,
          username: dto.adminUsername,
          email: dto.adminEmail,
          fullName: dto.adminFullName,
          passwordHash,
          status: AccountStatus.ACTIVE,
        },
      });

      await tx.tenantMembership.create({
        data: {
          tenantId: tenant.id,
          userId: adminUser.id,
          companyId: company.id,
          branchId: branch.id,
          roleId: superAdminRoleId,
          isDefault: true,
          isActive: true,
        },
      });

      await tx.auditLog.create({
        data: {
          tenantId: tenant.id,
          branchId: branch.id,
          userId: adminUser.id,
          action: 'TENANT_REGISTERED',
          entityType: 'TENANT',
          entityId: tenant.id,
          newValues: { slug: tenant.slug, planCode: plan.code },
          ipAddress: ipAddress ?? null,
        },
      });

      return {
        pendingApproval: requireApproval,
        tenant,
        subscription,
        company,
        branch,
        warehouse,
        adminUser: {
          id: adminUser.id,
          username: adminUser.username,
          email: adminUser.email,
          fullName: adminUser.fullName,
        },
      };
    });
  }

  /**
   * Returns current tenant details, active plan, entitlements, and live resource usage counters.
   */
  async getCurrentTenant(tenantId: string) {
    const tenant = await this.prisma.tenant.findUnique({ where: { id: tenantId } });
    if (!tenant) {
      throw new NotFoundException('Tenant not found');
    }

    const subscription = await this.prisma.tenantSubscription.findFirst({
      where: {
        tenantId,
        status: { in: [TenantStatus.ACTIVE, TenantStatus.TRIAL] },
      },
      include: { plan: true },
      orderBy: { createdAt: 'desc' },
    });

    const [companies, branches, warehouses, users, devices] = await Promise.all([
      this.prisma.company.count({ where: { tenantId, isActive: true } }),
      this.prisma.branch.count({ where: { tenantId, isActive: true } }),
      this.prisma.warehouse.count({ where: { tenantId, isActive: true } }),
      this.prisma.user.count({ where: { tenantId, isActive: true } }),
      this.prisma.device.count({ where: { company: { tenantId }, isActive: true } }),
    ]);

    return {
      tenant,
      subscription,
      usage: { companies, branches, warehouses, users, devices },
    };
  }

  /**
   * Transitions the tenant to a different SubscriptionPlan and logs an audit entry.
   */
  async updateSubscription(tenantId: string, actorUserId: string, dto: UpdateSubscriptionDto, ipAddress?: string) {
    const planCode = dto.planCode.toUpperCase();
    const plan = await this.prisma.subscriptionPlan.findUnique({ where: { code: planCode } });
    if (!plan || !plan.isActive) {
      throw new BadRequestException({
        errorCode: 'INVALID_PLAN',
        message: `Subscription plan "${planCode}" is invalid or inactive`,
      });
    }

    return this.prisma.$transaction(async (tx) => {
      await tx.tenantSubscription.updateMany({
        where: { tenantId, status: { in: [TenantStatus.ACTIVE, TenantStatus.TRIAL] } },
        data: { status: TenantStatus.CANCELLED, endsAt: new Date() },
      });

      const subscription = await tx.tenantSubscription.create({
        data: {
          tenantId,
          planId: plan.id,
          status: TenantStatus.ACTIVE,
        },
        include: { plan: true },
      });

      await tx.auditLog.create({
        data: {
          tenantId,
          userId: actorUserId,
          action: 'SUBSCRIPTION_UPDATED',
          entityType: 'TENANT_SUBSCRIPTION',
          entityId: subscription.id,
          newValues: { planCode: plan.code },
          ipAddress: ipAddress ?? null,
        },
      });

      return subscription;
    });
  }

  /**
   * Verifies that adding one more resource does not exceed the tenant's active plan quota.
   */
  async assertQuota(tenantId: string | null | undefined, resource: QuotaResource) {
    if (!tenantId) return;

    const subscription = await this.prisma.tenantSubscription.findFirst({
      where: {
        tenantId,
        status: { in: [TenantStatus.ACTIVE, TenantStatus.TRIAL] },
      },
      include: { plan: true },
      orderBy: { createdAt: 'desc' },
    });

    if (!subscription) {
      throw new ForbiddenException({
        errorCode: 'PLAN_ENTITLEMENT_REQUIRED',
        message: 'No active subscription found for tenant',
      });
    }

    let current = 0;
    let limit = 0;
    switch (resource) {
      case 'companies':
        current = await this.prisma.company.count({ where: { tenantId, isActive: true } });
        limit = subscription.plan.maxCompanies;
        break;
      case 'branches':
        current = await this.prisma.branch.count({ where: { tenantId, isActive: true } });
        limit = subscription.plan.maxBranches;
        break;
      case 'warehouses':
        current = await this.prisma.warehouse.count({ where: { tenantId, isActive: true } });
        limit = subscription.plan.maxWarehouses;
        break;
      case 'users':
        current = await this.prisma.user.count({ where: { tenantId, isActive: true } });
        limit = subscription.plan.maxUsers;
        break;
      case 'devices':
        current = await this.prisma.device.count({ where: { company: { tenantId }, isActive: true } });
        limit = subscription.plan.maxPosDevices;
        break;
    }

    if (current >= limit) {
      throw new ForbiddenException({
        errorCode: 'PLAN_ENTITLEMENT_REQUIRED',
        message: `Subscription plan "${subscription.plan.code}" limit reached for ${resource} (${current}/${limit})`,
        resource,
        current,
        limit,
        planCode: subscription.plan.code,
      });
    }
  }
}
