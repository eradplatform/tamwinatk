import { AccountStatus, AccountType, OperatingMode, Prisma, PrismaClient, TenantStatus } from '@prisma/client';
import * as bcrypt from 'bcrypt';
import { BASELINE_ROLES, DEFAULT_PLANS, PERMISSION_CATALOG } from '../src/auth/rbac.constants';
import { DEFAULT_GROCERY_UNITS } from '../src/products/grocery-units.constants';

// Instantiate standalone Prisma client for database seeding
const prisma = new PrismaClient();

const DEFAULT_TENANT_ID = '00000000-0000-0000-0000-000000000000';
const DEFAULT_COMPANY_ID = '00000000-0000-0000-0000-000000000001';

/**
 * Seeds baseline multi-tenant hierarchy, subscription plans, RBAC permissions,
 * all 8 baseline roles, SuperAdmin user with TenantMembership, and Chart of Accounts idempotently.
 */
async function main() {
  console.log('Seeding Universal Grocery ERP database...');

  // 1. Upsert the default Tenant record
  const tenant = await prisma.tenant.upsert({
    where: { id: DEFAULT_TENANT_ID },
    update: {
      name: 'Tamwinatak',
      nameAr: 'تمويناتك',
    },
    create: {
      id: DEFAULT_TENANT_ID,
      slug: 'universal-grocery',
      name: 'Tamwinatak',
      nameAr: 'تمويناتك',
      status: TenantStatus.ACTIVE,
      operatingMode: OperatingMode.CLOUD,
      defaultCurrency: 'YER',
      defaultLocale: 'ar',
    },
  });

  // 2. Upsert the 3 SaaS Subscription Plans
  const plansByCode = new Map<string, string>();
  for (const plan of DEFAULT_PLANS) {
    const savedPlan = await prisma.subscriptionPlan.upsert({
      where: { code: plan.code },
      update: {
        name: plan.name,
        nameAr: plan.nameAr,
        maxCompanies: plan.maxCompanies,
        maxBranches: plan.maxBranches,
        maxWarehouses: plan.maxWarehouses,
        maxUsers: plan.maxUsers,
        maxPosDevices: plan.maxPosDevices,
        featuresJson: plan.featuresJson,
        monthlyPrice: new Prisma.Decimal(plan.monthlyPrice),
        annualPrice: new Prisma.Decimal(plan.annualPrice),
      },
      create: {
        code: plan.code,
        name: plan.name,
        nameAr: plan.nameAr,
        maxCompanies: plan.maxCompanies,
        maxBranches: plan.maxBranches,
        maxWarehouses: plan.maxWarehouses,
        maxUsers: plan.maxUsers,
        maxPosDevices: plan.maxPosDevices,
        featuresJson: plan.featuresJson,
        monthlyPrice: new Prisma.Decimal(plan.monthlyPrice),
        annualPrice: new Prisma.Decimal(plan.annualPrice),
      },
    });
    plansByCode.set(plan.code, savedPlan.id);
  }

  // Ensure the default tenant has an active ENTERPRISE subscription
  const enterprisePlanId = plansByCode.get('ENTERPRISE')!;
  const existingSub = await prisma.tenantSubscription.findFirst({
    where: { tenantId: tenant.id, status: { in: [TenantStatus.ACTIVE, TenantStatus.TRIAL] } },
  });
  if (!existingSub) {
    await prisma.tenantSubscription.create({
      data: {
        tenantId: tenant.id,
        planId: enterprisePlanId,
        status: TenantStatus.ACTIVE,
      },
    });
  }

  // 3. Upsert the default root Company scoped to the default Tenant
  const company = await prisma.company.upsert({
    where: { id: DEFAULT_COMPANY_ID },
    update: {
      tenantId: tenant.id,
      name: 'Tamwinatak',
      nameAr: 'تمويناتك',
    },
    create: {
      id: DEFAULT_COMPANY_ID,
      tenantId: tenant.id,
      name: 'Tamwinatak',
      nameAr: 'تمويناتك',
      currency: 'YER',
      timezone: 'UTC',
    },
  });

  // 4. Upsert the Main Branch scoped to default Tenant & Company
  const branch = await prisma.branch.upsert({
    where: { companyId_code: { companyId: company.id, code: 'MAIN' } },
    update: { tenantId: tenant.id },
    create: {
      tenantId: tenant.id,
      companyId: company.id,
      code: 'MAIN',
      name: 'Main Branch',
      nameAr: 'الفرع الرئيسي',
      isMain: true,
    },
  });

  // Upsert the default Main Warehouse inside the Main Branch
  await prisma.warehouse.upsert({
    where: { branchId_code: { branchId: branch.id, code: 'WH-01' } },
    update: { tenantId: tenant.id },
    create: {
      tenantId: tenant.id,
      branchId: branch.id,
      code: 'WH-01',
      name: 'Main Warehouse',
      nameAr: 'المستودع الرئيسي',
      isDefault: true,
    },
  });

  // Backfill tenantId on any pre-existing records lacking tenantId so RLS applies uniformly
  await prisma.company.updateMany({ where: { tenantId: null }, data: { tenantId: tenant.id } });
  await prisma.branch.updateMany({ where: { tenantId: null }, data: { tenantId: tenant.id } });
  await prisma.warehouse.updateMany({ where: { tenantId: null }, data: { tenantId: tenant.id } });
  await prisma.role.updateMany({ where: { tenantId: null }, data: { tenantId: tenant.id } });
  await prisma.user.updateMany({ where: { tenantId: null }, data: { tenantId: tenant.id } });
  await prisma.auditLog.updateMany({ where: { tenantId: null }, data: { tenantId: tenant.id } });
  await prisma.category.updateMany({ where: { tenantId: null }, data: { tenantId: tenant.id } });
  await prisma.brand.updateMany({ where: { tenantId: null }, data: { tenantId: tenant.id } });
  await prisma.unit.updateMany({ where: { tenantId: null }, data: { tenantId: tenant.id } });
  await prisma.product.updateMany({ where: { tenantId: null }, data: { tenantId: tenant.id } });

  // Seed standard 7 grocery units of measure idempotently
  for (const unitDef of DEFAULT_GROCERY_UNITS) {
    const existingUnit = await prisma.unit.findFirst({
      where: {
        companyId: company.id,
        OR: [{ code: unitDef.code }, { symbol: unitDef.symbol }],
      },
    });
    if (existingUnit) {
      await prisma.unit.update({
        where: { id: existingUnit.id },
        data: {
          tenantId: tenant.id,
          code: unitDef.code,
          nameAr: existingUnit.nameAr ?? unitDef.nameAr,
        },
      });
    } else {
      await prisma.unit.create({
        data: {
          tenantId: tenant.id,
          companyId: company.id,
          ...unitDef,
        },
      });
    }
  }

  // 5. Upsert all fine-grained RBAC permissions across ERP modules
  const permByCode = new Map<string, string>();
  for (const p of PERMISSION_CATALOG) {
    const savedPerm = await prisma.permission.upsert({
      where: { code: p.code },
      update: { module: p.module, description: p.description },
      create: p,
    });
    permByCode.set(p.code, savedPerm.id);
  }

  // 6. Upsert all 8 baseline system roles and link their permission sets
  let superAdminRoleId = '';
  for (const roleDef of BASELINE_ROLES) {
    const role = await prisma.role.upsert({
      where: { companyId_name: { companyId: company.id, name: roleDef.name } },
      update: {
        tenantId: tenant.id,
        code: roleDef.code,
        description: roleDef.description,
        isSystem: true,
      },
      create: {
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

    for (const permCode of roleDef.permissions) {
      const permissionId = permByCode.get(permCode);
      if (!permissionId) continue;
      await prisma.rolePermission.upsert({
        where: { roleId_permissionId: { roleId: role.id, permissionId } },
        update: {},
        create: { roleId: role.id, permissionId },
      });
    }
  }

  // 7. Upsert default administrator account (bcrypt cost 12) + TenantMembership
  const passwordHash = await bcrypt.hash('admin', 12);
  const pinHash = await bcrypt.hash('1234', 12);

  const adminUser = await prisma.user.upsert({
    where: { username: 'admin' },
    update: {
      tenantId: tenant.id,
      passwordHash,
      failedLoginAttempts: 0,
      lockedUntil: null,
      status: AccountStatus.ACTIVE,
      isActive: true,
    },
    create: {
      tenantId: tenant.id,
      companyId: company.id,
      branchId: branch.id,
      roleId: superAdminRoleId,
      username: 'admin',
      email: 'admin@groceryerp.local',
      passwordHash,
      pinHash,
      fullName: 'System Administrator',
      fullNameAr: 'مدير النظام',
      status: AccountStatus.ACTIVE,
    },
  });

  const existingMembership = await prisma.tenantMembership.findFirst({
    where: { tenantId: tenant.id, userId: adminUser.id },
  });
  if (!existingMembership) {
    await prisma.tenantMembership.create({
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
  }

  // 8. Define the standard double-entry Chart of Accounts for grocery operations
  const accounts: Array<{ code: string; name: string; nameAr: string; type: AccountType }> = [
    { code: '1000', name: 'Cash on Hand', nameAr: 'الصندوق', type: AccountType.ASSET },
    { code: '1100', name: 'Accounts Receivable', nameAr: 'ذمم العملاء', type: AccountType.ASSET },
    { code: '1200', name: 'Inventory', nameAr: 'المخزون', type: AccountType.ASSET },
    { code: '2000', name: 'Accounts Payable', nameAr: 'ذمم الموردين', type: AccountType.LIABILITY },
    { code: '2100', name: 'VAT Payable', nameAr: 'ضريبة القيمة المضافة', type: AccountType.LIABILITY },
    { code: '4000', name: 'Sales Revenue', nameAr: 'إيرادات المبيعات', type: AccountType.REVENUE },
    { code: '5000', name: 'Cost of Goods Sold', nameAr: 'تكلفة البضاعة المباعة', type: AccountType.EXPENSE },
    { code: '5100', name: 'Operating Expenses', nameAr: 'مصاريف تشغيلية', type: AccountType.EXPENSE },
  ];

  for (const acc of accounts) {
    await prisma.account.upsert({
      where: { companyId_code: { companyId: company.id, code: acc.code } },
      update: {},
      create: { companyId: company.id, ...acc, isSystem: true },
    });
  }

  console.log('Seed completed successfully.');
}

main()
  .catch((e) => {
    console.error(e);
    process.exit(1);
  })
  .finally(async () => {
    await prisma.$disconnect();
  });
