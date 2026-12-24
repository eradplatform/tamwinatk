import { ExecutionContext, ForbiddenException, UnauthorizedException } from '@nestjs/common';
import { Reflector } from '@nestjs/core';
import { JwtService } from '@nestjs/jwt';
import { PrismaService } from '../prisma/prisma.service';
import { OrganizationService } from '../organization/organization.service';
import { AdminService } from '../admin/admin.service';
import { AuthService } from '../auth/auth.service';
import { PermissionsGuard } from '../auth/guards/permissions.guard';
import { TenantBranchGuard } from '../auth/guards/tenant-branch.guard';
import { JwtStrategy } from '../auth/strategies/jwt.strategy';
import { PERMISSIONS_KEY } from '../auth/decorators/require-permissions.decorator';
import { TenantsService } from './tenants.service';

/**
 * Real PostgreSQL integration test verifying:
 * 1. Multi-tenant provisioning (`registerTenant`)
 * 2. PostgreSQL Row-Level Security (`SET LOCAL ROLE grocery_erp_app`) read & write isolation
 * 3. Live Session rotation, revocation, 5-attempt account lockout, and password reset lifecycle
 * 4. Subscription plan branch/user quotas & plan upgrades (`STARTER` -> `GROWTH`)
 * 5. Custom RBAC roles, `PermissionsGuard` (`*` vs `CASHIER`), and `TenantBranchGuard`
 */
describe('Phase 1 Multi-Tenancy, PostgreSQL RLS, Auth Security & RBAC (PostgreSQL Integration)', () => {
  let prisma: PrismaService;
  let tenantsService: TenantsService;
  let organizationService: OrganizationService;
  let adminService: AdminService;
  let authService: AuthService;
  let jwtService: JwtService;
  let jwtStrategy: JwtStrategy;
  let permissionsGuard: PermissionsGuard;
  let tenantBranchGuard: TenantBranchGuard;

  const createdTenantIds: string[] = [];
  const suffix = Date.now();

  beforeAll(async () => {
    prisma = new PrismaService();
    await prisma.$connect();

    jwtService = new JwtService({
      secret: process.env.JWT_SECRET || 'change_me_super_secret_jwt_key_min_32_chars',
      signOptions: { expiresIn: '15m' },
    });
    tenantsService = new TenantsService(prisma);
    organizationService = new OrganizationService(prisma, tenantsService);
    adminService = new AdminService(prisma, tenantsService);
    authService = new AuthService(prisma, jwtService);
    jwtStrategy = new JwtStrategy(prisma);
    permissionsGuard = new PermissionsGuard(new Reflector());
    tenantBranchGuard = new TenantBranchGuard(prisma);
  });

  afterAll(async () => {
    for (const tenantId of createdTenantIds) {
      await prisma.auditLog.deleteMany({ where: { tenantId } });
      await prisma.loginActivity.deleteMany({ where: { tenantId } });
      await prisma.passwordResetToken.deleteMany({ where: { tenantId } });
      await prisma.session.deleteMany({ where: { tenantId } });
      await prisma.tenantMembership.deleteMany({ where: { tenantId } });
      await prisma.user.deleteMany({ where: { tenantId } });
      await prisma.role.deleteMany({ where: { tenantId } });
      await prisma.unit.deleteMany({ where: { tenantId } });
      await prisma.account.deleteMany({ where: { company: { tenantId } } });
      await prisma.warehouse.deleteMany({ where: { tenantId } });
      await prisma.branch.deleteMany({ where: { tenantId } });
      await prisma.company.deleteMany({ where: { tenantId } });
      await prisma.tenantSubscription.deleteMany({ where: { tenantId } });
      await prisma.tenant.deleteMany({ where: { id: tenantId } });
    }
    await prisma.$disconnect();
  });

  it('enforces PostgreSQL RLS read & write isolation across provisioned tenants', async () => {
    const regA = await tenantsService.registerTenant({
      slug: `rls-tenant-a-${suffix}`,
      tenantName: 'Tenant A Grocery',
      companyName: 'Tenant A Co',
      planCode: 'STARTER',
      adminUsername: `admin_a_${suffix}`,
      adminEmail: `admin_a_${suffix}@test.local`,
      adminFullName: 'Owner A',
      adminPassword: 'Password@123',
    });
    createdTenantIds.push(regA.tenant.id);

    const regB = await tenantsService.registerTenant({
      slug: `rls-tenant-b-${suffix}`,
      tenantName: 'Tenant B Grocery',
      companyName: 'Tenant B Co',
      planCode: 'GROWTH',
      adminUsername: `admin_b_${suffix}`,
      adminEmail: `admin_b_${suffix}@test.local`,
      adminFullName: 'Owner B',
      adminPassword: 'Password@123',
    });
    createdTenantIds.push(regB.tenant.id);

    // Query under Tenant A RLS context (must see only Tenant A and 0 rows from Tenant B)
    const tenantACompanies = await prisma.runInTenantContext(regA.tenant.id, null, async (tx) => {
      const roleRes = await tx.$queryRaw<Array<{ current_user: string }>>`SELECT current_user`;
      expect(roleRes[0].current_user).toBe('grocery_erp_app');
      return tx.company.findMany();
    });
    expect(tenantACompanies.map((c) => c.id)).toEqual([regA.company.id]);

    const tenantBUsersSeenByA = await prisma.runInTenantContext(regA.tenant.id, null, (tx) =>
      tx.user.findMany({ where: { id: regB.adminUser.id } }),
    );
    expect(tenantBUsersSeenByA).toHaveLength(0);

    // Cross-tenant INSERT under Tenant A RLS context targeting Tenant B must fail at PostgreSQL RLS layer
    await expect(
      prisma.runInTenantContext(regA.tenant.id, null, (tx) =>
        tx.branch.create({
          data: {
            tenantId: regB.tenant.id,
            companyId: regB.company.id,
            code: 'INTRUDER',
            name: 'Intruder Branch',
          },
        }),
      ),
    ).rejects.toThrow();
  });

  it('enforces subscription plan quotas, upgrade unlocking, and TenantBranchGuard', async () => {
    const tenantId = createdTenantIds[0]; // STARTER plan (maxBranches = 1)
    const company = await prisma.company.findFirstOrThrow({ where: { tenantId } });
    const admin = await prisma.user.findFirstOrThrow({ where: { tenantId } });

    // Starter allows 1 branch (MAIN already exists), so 2nd branch must be blocked
    await expect(
      organizationService.createBranch(company.id, { code: 'BR-02', name: 'Second Branch' }, tenantId),
    ).rejects.toThrow(ForbiddenException);

    // Upgrade to GROWTH (maxBranches = 5)
    await tenantsService.updateSubscription(tenantId, admin.id, { planCode: 'GROWTH' });
    const branch2 = await organizationService.createBranch(
      company.id,
      { code: 'BR-02', name: 'Second Branch' },
      tenantId,
    );
    expect(branch2.code).toBe('BR-02');
    expect(branch2.tenantId).toBe(tenantId);

    // TenantBranchGuard rejects mismatched X-Tenant-Id
    const ctx = {
      switchToHttp: () => ({
        getRequest: () => ({
          user: { userId: admin.id, tenantId, branchId: branch2.id },
          headers: { 'x-tenant-id': createdTenantIds[1] },
        }),
      }),
    } as unknown as ExecutionContext;
    await expect(tenantBranchGuard.canActivate(ctx)).rejects.toThrow(ForbiddenException);
  });

  it('enforces session rotation, revocation, lockout, reset, and custom RBAC roles against real DB', async () => {
    const tenantId = createdTenantIds[1]; // GROWTH tenant
    const company = await prisma.company.findFirstOrThrow({ where: { tenantId } });
    const owner = await prisma.user.findFirstOrThrow({ where: { tenantId } });
    const cashierRole = await prisma.role.findFirstOrThrow({
      where: { tenantId, code: 'CASHIER' },
    });

    // Admin creates a custom role & a cashier user (mustChangePassword = true)
    const customRole = await adminService.createRole(tenantId, company.id, owner.id, {
      name: `Lead Cashier ${suffix}`,
      permissionCodes: ['pos.checkout', 'sales.return'],
    });
    expect(customRole?.permissions.map((p) => p.permission.code).sort()).toEqual([
      'pos.checkout',
      'sales.return',
    ]);

    const cashierUser = await adminService.createUser(tenantId, company.id, owner.id, {
      username: `cashier_${suffix}`,
      fullName: 'Test Cashier',
      password: 'Cashier@123',
      roleId: cashierRole.id,
      mustChangePassword: true,
    });
    expect(cashierUser.mustChangePassword).toBe(true);

    // Login & Refresh rotation
    const loginRes = await authService.login(
      { username: `cashier_${suffix}`, password: 'Cashier@123' },
      { ipAddress: '192.168.10.10' },
    );
    expect(loginRes.mustChangePassword).toBe(true);
    const refreshed = await authService.refresh({ refreshToken: loginRes.refreshToken });
    expect(refreshed.sessionId).not.toBe(loginRes.sessionId);

    // Logout revokes refreshed session -> JwtStrategy rejects token for revoked session
    await authService.logout(cashierUser.id, refreshed.sessionId);
    const decoded = jwtService.decode(refreshed.accessToken) as any;
    await expect(jwtStrategy.validate(decoded)).rejects.toThrow(UnauthorizedException);

    // PermissionsGuard allows '*' for SuperAdmin and blocks Cashier on 'inventory.adjust'
    const makeCtx = (perms: string[], required: string[]) =>
      ({
        getHandler: () => {
          const fn = () => {};
          Reflect.defineMetadata(PERMISSIONS_KEY, required, fn);
          return fn;
        },
        getClass: () => class Dummy {},
        switchToHttp: () => ({
          getRequest: () => ({ user: { permissions: perms } }),
        }),
      }) as unknown as ExecutionContext;

    expect(permissionsGuard.canActivate(makeCtx(['*'], ['inventory.adjust']))).toBe(true);
    expect(() =>
      permissionsGuard.canActivate(makeCtx(loginRes.user.permissions, ['inventory.adjust'])),
    ).toThrow(ForbiddenException);

    // 5 bad passwords lock cashier account, then forgot + reset unlocks cleanly
    for (let i = 0; i < 5; i++) {
      await expect(
        authService.login({ username: `cashier_${suffix}`, password: 'WrongPassword!' }, { ipAddress: '192.168.10.11' }),
      ).rejects.toThrow(UnauthorizedException);
    }

    // Even right password is now blocked while locked
    await expect(
      authService.login({ username: `cashier_${suffix}`, password: 'Cashier@123' }, { ipAddress: '192.168.10.12' }),
    ).rejects.toThrow(UnauthorizedException);

    const forgot = await authService.forgotPassword({ identity: `cashier_${suffix}` });
    expect(forgot.resetToken).toBeTruthy();

    await authService.resetPassword({
      token: forgot.resetToken!,
      newPassword: 'UnlockedNewPass@123',
    });

    const postResetLogin = await authService.login(
      { username: `cashier_${suffix}`, password: 'UnlockedNewPass@123' },
      { ipAddress: '192.168.10.13' },
    );
    expect(postResetLogin.mustChangePassword).toBe(false);
  });
});
