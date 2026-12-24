import {
  BadRequestException,
  ConflictException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { AccountStatus, Prisma, TenantStatus } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import {
  AssignSubscriptionDto,
  ChangeSubscriptionPlanDto,
  CreatePlanDto,
  ExtendSubscriptionDto,
  RecordSaasPaymentDto,
  RenewSubscriptionDto,
  UpdateCustomerStatusDto,
  UpdatePlanDto,
} from './dto/platform-admin.dto';

const SYSTEM_TENANT_ID = '00000000-0000-0000-0000-000000000000';

@Injectable()
export class PlatformAdminService {
  constructor(private readonly prisma: PrismaService) {}

  private async logAudit(
    tx: Prisma.TransactionClient | PrismaService,
    params: {
      actorUserId: string;
      tenantId?: string | null;
      action: string;
      entityType: string;
      entityId: string;
      oldValues?: any;
      newValues?: any;
      ipAddress?: string;
    },
  ) {
    await tx.auditLog.create({
      data: {
        tenantId: params.tenantId ?? null,
        userId: params.actorUserId,
        action: params.action,
        entityType: params.entityType,
        entityId: params.entityId,
        oldValues: params.oldValues ?? undefined,
        newValues: params.newValues ?? undefined,
        ipAddress: params.ipAddress ?? null,
      },
    });
  }

  // ==========================================
  // PHASE 1: DASHBOARD OVERVIEW
  // ==========================================
  async getDashboardStats() {
    const now = new Date();
    const soon = new Date(now.getTime() + 14 * 24 * 60 * 60 * 1000);
    const tenantScope = { id: { not: SYSTEM_TENANT_ID } };

    const [
      totalAccounts,
      pendingRegistrations,
      approvedCustomers,
      suspendedAccounts,
      activeSubscriptions,
      expiredSubscriptions,
      paymentsAgg,
      upcomingExpirations,
      recentRegistrations,
      recentPayments,
    ] = await Promise.all([
      this.prisma.tenant.count({ where: tenantScope }),
      this.prisma.tenant.count({ where: { ...tenantScope, approvalStatus: 'PENDING_APPROVAL' } }),
      this.prisma.tenant.count({ where: { ...tenantScope, approvalStatus: 'APPROVED' } }),
      this.prisma.tenant.count({
        where: {
          ...tenantScope,
          OR: [{ approvalStatus: 'SUSPENDED' }, { status: TenantStatus.SUSPENDED }],
        },
      }),
      this.prisma.tenantSubscription.count({
        where: {
          tenantId: { not: SYSTEM_TENANT_ID },
          lifecycleStatus: 'ACTIVE',
          OR: [{ endsAt: null }, { endsAt: { gt: now } }],
        },
      }),
      this.prisma.tenantSubscription.count({
        where: {
          tenantId: { not: SYSTEM_TENANT_ID },
          OR: [
            { lifecycleStatus: 'EXPIRED' },
            { lifecycleStatus: 'ACTIVE', endsAt: { lte: now } },
          ],
        },
      }),
      this.prisma.saasPayment.aggregate({ _sum: { amount: true }, _count: { id: true } }),
      this.prisma.tenantSubscription.findMany({
        where: {
          tenantId: { not: SYSTEM_TENANT_ID },
          lifecycleStatus: 'ACTIVE',
          endsAt: { gte: now, lte: soon },
        },
        include: {
          tenant: { select: { id: true, name: true, nameAr: true, slug: true } },
          plan: { select: { id: true, code: true, name: true, nameAr: true } },
        },
        orderBy: { endsAt: 'asc' },
        take: 10,
      }),
      this.prisma.tenant.findMany({
        where: tenantScope,
        include: {
          companies: { select: { id: true, name: true, nameAr: true, currency: true }, take: 1 },
          users: {
            select: { id: true, fullName: true, email: true, username: true },
            orderBy: { createdAt: 'asc' },
            take: 1,
          },
        },
        orderBy: { createdAt: 'desc' },
        take: 5,
      }),
      this.prisma.saasPayment.findMany({
        include: {
          tenant: { select: { id: true, name: true, nameAr: true, slug: true } },
        },
        orderBy: { paidAt: 'desc' },
        take: 5,
      }),
    ]);

    return {
      totalAccounts,
      pendingRegistrations,
      approvedCustomers,
      suspendedAccounts,
      activeSubscriptions,
      expiredSubscriptions,
      totalCollectedPayments: Number(paymentsAgg._sum.amount ?? 0),
      totalPaymentCount: paymentsAgg._count.id,
      upcomingExpirations,
      recentRegistrations,
      recentPayments,
    };
  }

  // ==========================================
  // PHASE 2: REGISTRATIONS & APPROVALS
  // ==========================================
  async listRegistrations(params: { status?: string; search?: string; page?: number; limit?: number }) {
    const page = Math.max(1, params.page ?? 1);
    const limit = Math.min(100, Math.max(1, params.limit ?? 20));
    const where: Prisma.TenantWhereInput = {
      id: { not: SYSTEM_TENANT_ID },
      ...(params.status && params.status !== 'ALL' ? { approvalStatus: params.status } : {}),
      ...(params.search?.trim()
        ? {
            OR: [
              { name: { contains: params.search.trim(), mode: 'insensitive' } },
              { slug: { contains: params.search.trim(), mode: 'insensitive' } },
              { contactEmail: { contains: params.search.trim(), mode: 'insensitive' } },
              { users: { some: { email: { contains: params.search.trim(), mode: 'insensitive' } } } },
            ],
          }
        : {}),
    };

    const [items, total] = await Promise.all([
      this.prisma.tenant.findMany({
        where,
        include: {
          companies: { select: { id: true, name: true, nameAr: true, currency: true }, take: 1 },
          users: {
            select: { id: true, username: true, email: true, fullName: true, phone: true, createdAt: true },
            orderBy: { createdAt: 'asc' },
            take: 1,
          },
          subscriptions: {
            include: { plan: { select: { id: true, code: true, name: true, nameAr: true, monthlyPrice: true } } },
            orderBy: { createdAt: 'desc' },
            take: 1,
          },
        },
        orderBy: { createdAt: 'desc' },
        skip: (page - 1) * limit,
        take: limit,
      }),
      this.prisma.tenant.count({ where }),
    ]);

    return { items, total, page, limit };
  }

  async approveRegistration(tenantId: string, actorUserId: string, ipAddress?: string) {
    const tenant = await this.prisma.tenant.findUnique({ where: { id: tenantId } });
    if (!tenant || tenant.id === SYSTEM_TENANT_ID) {
      throw new NotFoundException('Tenant registration not found');
    }

    const now = new Date();
    const defaultEndsAt = new Date(now.getTime() + 30 * 24 * 60 * 60 * 1000);

    return this.prisma.$transaction(async (tx) => {
      const updated = await tx.tenant.update({
        where: { id: tenantId },
        data: {
          approvalStatus: 'APPROVED',
          status: TenantStatus.ACTIVE,
          approvedAt: now,
          approvedBy: actorUserId,
          rejectedReason: null,
          suspendedReason: null,
        },
      });

      await tx.user.updateMany({
        where: { tenantId },
        data: { isActive: true, status: AccountStatus.ACTIVE },
      });

      const pendingSub = await tx.tenantSubscription.findFirst({
        where: { tenantId, lifecycleStatus: 'PENDING' },
        orderBy: { createdAt: 'desc' },
      });
      if (pendingSub) {
        await tx.tenantSubscription.update({
          where: { id: pendingSub.id },
          data: {
            lifecycleStatus: 'ACTIVE',
            status: TenantStatus.ACTIVE,
            startsAt: now,
            endsAt: pendingSub.endsAt ?? defaultEndsAt,
          },
        });
      }

      await this.logAudit(tx, {
        actorUserId,
        tenantId,
        action: 'REGISTRATION_APPROVED',
        entityType: 'TENANT',
        entityId: tenantId,
        oldValues: { approvalStatus: tenant.approvalStatus, status: tenant.status },
        newValues: { approvalStatus: 'APPROVED', status: 'ACTIVE' },
        ipAddress,
      });

      return updated;
    });
  }

  async rejectRegistration(tenantId: string, reason: string | undefined, actorUserId: string, ipAddress?: string) {
    const tenant = await this.prisma.tenant.findUnique({ where: { id: tenantId } });
    if (!tenant || tenant.id === SYSTEM_TENANT_ID) {
      throw new NotFoundException('Tenant registration not found');
    }

    return this.prisma.$transaction(async (tx) => {
      const updated = await tx.tenant.update({
        where: { id: tenantId },
        data: {
          approvalStatus: 'REJECTED',
          status: TenantStatus.CANCELLED,
          rejectedReason: reason?.trim() || 'Rejected by platform administrator',
        },
      });

      await tx.session.updateMany({
        where: { tenantId, revokedAt: null },
        data: { revokedAt: new Date() },
      });

      await tx.tenantSubscription.updateMany({
        where: { tenantId, lifecycleStatus: { in: ['PENDING', 'ACTIVE'] } },
        data: { lifecycleStatus: 'CANCELLED', status: TenantStatus.CANCELLED },
      });

      await this.logAudit(tx, {
        actorUserId,
        tenantId,
        action: 'REGISTRATION_REJECTED',
        entityType: 'TENANT',
        entityId: tenantId,
        oldValues: { approvalStatus: tenant.approvalStatus },
        newValues: { approvalStatus: 'REJECTED', reason: updated.rejectedReason },
        ipAddress,
      });

      return updated;
    });
  }

  // ==========================================
  // CUSTOMERS DIRECTORY & ACCOUNT GOVERNANCE
  // ==========================================
  async listCustomers(params: { status?: string; search?: string; page?: number; limit?: number }) {
    const page = Math.max(1, params.page ?? 1);
    const limit = Math.min(100, Math.max(1, params.limit ?? 20));
    const where: Prisma.TenantWhereInput = {
      id: { not: SYSTEM_TENANT_ID },
      ...(params.status && params.status !== 'ALL' ? { approvalStatus: params.status } : {}),
      ...(params.search?.trim()
        ? {
            OR: [
              { name: { contains: params.search.trim(), mode: 'insensitive' } },
              { slug: { contains: params.search.trim(), mode: 'insensitive' } },
              { contactEmail: { contains: params.search.trim(), mode: 'insensitive' } },
            ],
          }
        : {}),
    };

    const [tenants, total] = await Promise.all([
      this.prisma.tenant.findMany({
        where,
        include: {
          companies: { select: { id: true, name: true, nameAr: true, currency: true }, take: 1 },
          users: {
            select: { id: true, username: true, email: true, fullName: true, phone: true },
            orderBy: { createdAt: 'asc' },
            take: 1,
          },
          subscriptions: {
            include: { plan: true },
            orderBy: { createdAt: 'desc' },
            take: 1,
          },
          _count: { select: { users: true, branches: true, products: true } },
        },
        orderBy: { createdAt: 'desc' },
        skip: (page - 1) * limit,
        take: limit,
      }),
      this.prisma.tenant.count({ where }),
    ]);

    const tenantIds = tenants.map((t) => t.id);
    const [paidSums, billedSums] = tenantIds.length
      ? await Promise.all([
          this.prisma.saasPayment.groupBy({
            by: ['tenantId'],
            where: { tenantId: { in: tenantIds } },
            _sum: { amount: true },
          }),
          this.prisma.tenantSubscription.groupBy({
            by: ['tenantId'],
            where: { tenantId: { in: tenantIds }, lifecycleStatus: { not: 'CANCELLED' } },
            _sum: { agreedPrice: true, discountAmount: true },
          }),
        ])
      : [[], []];

    const paidMap = new Map(paidSums.map((r) => [r.tenantId, Number(r._sum.amount ?? 0)]));
    const billedMap = new Map(
      billedSums.map((r) => [
        r.tenantId,
        Math.max(0, Number(r._sum.agreedPrice ?? 0) - Number(r._sum.discountAmount ?? 0)),
      ]),
    );

    const items = tenants.map((t) => {
      const totalPaid = paidMap.get(t.id) ?? 0;
      const totalBilled = billedMap.get(t.id) ?? 0;
      return {
        ...t,
        totalPaid,
        totalBilled,
        outstandingBalance: Math.max(0, totalBilled - totalPaid),
      };
    });

    return { items, total, page, limit };
  }

  async updateCustomerStatus(
    tenantId: string,
    dto: UpdateCustomerStatusDto,
    actorUserId: string,
    ipAddress?: string,
  ) {
    const tenant = await this.prisma.tenant.findUnique({ where: { id: tenantId } });
    if (!tenant || tenant.id === SYSTEM_TENANT_ID) {
      throw new NotFoundException('Customer tenant not found');
    }

    const isSuspend = dto.status === 'SUSPENDED';

    return this.prisma.$transaction(async (tx) => {
      const updated = await tx.tenant.update({
        where: { id: tenantId },
        data: {
          approvalStatus: isSuspend ? 'SUSPENDED' : 'APPROVED',
          status: isSuspend ? TenantStatus.SUSPENDED : TenantStatus.ACTIVE,
          suspendedReason: isSuspend ? (dto.reason?.trim() || 'Suspended by platform admin') : null,
          ...(dto.customMonthlyPrice !== undefined ? { customMonthlyPrice: dto.customMonthlyPrice } : {}),
        },
      });

      if (isSuspend) {
        await tx.session.updateMany({
          where: { tenantId, revokedAt: null },
          data: { revokedAt: new Date() },
        });
      }

      await this.logAudit(tx, {
        actorUserId,
        tenantId,
        action: isSuspend ? 'CUSTOMER_SUSPENDED' : 'CUSTOMER_ACTIVATED',
        entityType: 'TENANT',
        entityId: tenantId,
        oldValues: {
          approvalStatus: tenant.approvalStatus,
          status: tenant.status,
          customMonthlyPrice: tenant.customMonthlyPrice,
        },
        newValues: {
          approvalStatus: updated.approvalStatus,
          status: updated.status,
          customMonthlyPrice: updated.customMonthlyPrice,
          reason: dto.reason,
        },
        ipAddress,
      });

      return updated;
    });
  }

  // ==========================================
  // PHASE 3: PLAN & PRICE MANAGEMENT
  // ==========================================
  async listPlans() {
    return this.prisma.subscriptionPlan.findMany({
      include: { _count: { select: { subscriptions: true } } },
      orderBy: { monthlyPrice: 'asc' },
    });
  }

  async createPlan(dto: CreatePlanDto, actorUserId: string, ipAddress?: string) {
    const code = dto.code.trim().toUpperCase();
    const exists = await this.prisma.subscriptionPlan.findUnique({ where: { code } });
    if (exists) {
      throw new ConflictException(`Plan code "${code}" already exists`);
    }

    return this.prisma.$transaction(async (tx) => {
      const plan = await tx.subscriptionPlan.create({
        data: {
          code,
          name: dto.name.trim(),
          nameAr: dto.nameAr?.trim() || null,
          description: dto.description?.trim() || null,
          monthlyPrice: dto.monthlyPrice,
          annualPrice: dto.annualPrice,
          customDurationDays: dto.customDurationDays ?? null,
          discountPercent: dto.discountPercent ?? 0,
          maxCompanies: dto.maxCompanies,
          maxBranches: dto.maxBranches,
          maxWarehouses: dto.maxWarehouses,
          maxUsers: dto.maxUsers,
          maxPosDevices: dto.maxPosDevices,
          maxProducts: dto.maxProducts ?? 1000,
          maxStorageMb: dto.maxStorageMb ?? 1024,
          featuresJson: dto.featuresJson ?? {
            pos: true,
            inventory: true,
            purchasing: true,
            accounting: true,
            reports: true,
            offlineSync: true,
          },
          isActive: dto.isActive ?? true,
        },
      });

      await this.logAudit(tx, {
        actorUserId,
        action: 'PLAN_CREATED',
        entityType: 'SUBSCRIPTION_PLAN',
        entityId: plan.id,
        newValues: { code: plan.code, monthlyPrice: plan.monthlyPrice, annualPrice: plan.annualPrice },
        ipAddress,
      });

      return plan;
    });
  }

  async updatePlan(planId: string, dto: UpdatePlanDto, actorUserId: string, ipAddress?: string) {
    const existing = await this.prisma.subscriptionPlan.findUnique({ where: { id: planId } });
    if (!existing) {
      throw new NotFoundException('Subscription plan not found');
    }

    // IMPORTANT: Never mutate existing TenantSubscription.agreedPrice snapshots here.
    return this.prisma.$transaction(async (tx) => {
      const updated = await tx.subscriptionPlan.update({
        where: { id: planId },
        data: {
          ...(dto.name !== undefined ? { name: dto.name.trim() } : {}),
          ...(dto.nameAr !== undefined ? { nameAr: dto.nameAr?.trim() || null } : {}),
          ...(dto.description !== undefined ? { description: dto.description?.trim() || null } : {}),
          ...(dto.monthlyPrice !== undefined ? { monthlyPrice: dto.monthlyPrice } : {}),
          ...(dto.annualPrice !== undefined ? { annualPrice: dto.annualPrice } : {}),
          ...(dto.customDurationDays !== undefined ? { customDurationDays: dto.customDurationDays } : {}),
          ...(dto.discountPercent !== undefined ? { discountPercent: dto.discountPercent } : {}),
          ...(dto.maxCompanies !== undefined ? { maxCompanies: dto.maxCompanies } : {}),
          ...(dto.maxBranches !== undefined ? { maxBranches: dto.maxBranches } : {}),
          ...(dto.maxWarehouses !== undefined ? { maxWarehouses: dto.maxWarehouses } : {}),
          ...(dto.maxUsers !== undefined ? { maxUsers: dto.maxUsers } : {}),
          ...(dto.maxPosDevices !== undefined ? { maxPosDevices: dto.maxPosDevices } : {}),
          ...(dto.maxProducts !== undefined ? { maxProducts: dto.maxProducts } : {}),
          ...(dto.maxStorageMb !== undefined ? { maxStorageMb: dto.maxStorageMb } : {}),
          ...(dto.featuresJson !== undefined ? { featuresJson: dto.featuresJson } : {}),
          ...(dto.isActive !== undefined ? { isActive: dto.isActive } : {}),
        },
      });

      await this.logAudit(tx, {
        actorUserId,
        action: 'PLAN_UPDATED',
        entityType: 'SUBSCRIPTION_PLAN',
        entityId: planId,
        oldValues: { monthlyPrice: existing.monthlyPrice, annualPrice: existing.annualPrice, isActive: existing.isActive },
        newValues: { monthlyPrice: updated.monthlyPrice, annualPrice: updated.annualPrice, isActive: updated.isActive },
        ipAddress,
      });

      return updated;
    });
  }

  // ==========================================
  // PHASE 4: SUBSCRIPTION MANAGEMENT
  // ==========================================
  async listSubscriptions(params: { status?: string; search?: string; page?: number; limit?: number }) {
    const page = Math.max(1, params.page ?? 1);
    const limit = Math.min(100, Math.max(1, params.limit ?? 20));
    const where: Prisma.TenantSubscriptionWhereInput = {
      tenantId: { not: SYSTEM_TENANT_ID },
      ...(params.status && params.status !== 'ALL' ? { lifecycleStatus: params.status } : {}),
      ...(params.search?.trim()
        ? {
            tenant: {
              OR: [
                { name: { contains: params.search.trim(), mode: 'insensitive' } },
                { slug: { contains: params.search.trim(), mode: 'insensitive' } },
              ],
            },
          }
        : {}),
    };

    const [items, total] = await Promise.all([
      this.prisma.tenantSubscription.findMany({
        where,
        include: {
          tenant: { select: { id: true, name: true, nameAr: true, slug: true, approvalStatus: true, customMonthlyPrice: true } },
          plan: true,
          _count: { select: { renewals: true, payments: true } },
        },
        orderBy: { createdAt: 'desc' },
        skip: (page - 1) * limit,
        take: limit,
      }),
      this.prisma.tenantSubscription.count({ where }),
    ]);

    return { items, total, page, limit };
  }

  async getSubscriptionHistory(subscriptionId: string) {
    const sub = await this.prisma.tenantSubscription.findUnique({
      where: { id: subscriptionId },
      include: { tenant: true, plan: true },
    });
    if (!sub) throw new NotFoundException('Subscription not found');

    const [renewals, payments] = await Promise.all([
      this.prisma.saasSubscriptionRenewal.findMany({
        where: { subscriptionId },
        orderBy: { createdAt: 'desc' },
      }),
      this.prisma.saasPayment.findMany({
        where: { subscriptionId },
        orderBy: { paidAt: 'desc' },
      }),
    ]);

    return { subscription: sub, renewals, payments };
  }

  async assignSubscription(dto: AssignSubscriptionDto, actorUserId: string, ipAddress?: string) {
    const [tenant, plan] = await Promise.all([
      this.prisma.tenant.findUnique({ where: { id: dto.tenantId } }),
      this.prisma.subscriptionPlan.findUnique({ where: { id: dto.planId } }),
    ]);
    if (!tenant || tenant.id === SYSTEM_TENANT_ID) throw new NotFoundException('Customer tenant not found');
    if (!plan) throw new NotFoundException('Subscription plan not found');

    const cycle = dto.billingCycle ?? 'MONTHLY';
    const defaultPrice =
      dto.agreedPrice ??
      (tenant.customMonthlyPrice != null && cycle === 'MONTHLY'
        ? Number(tenant.customMonthlyPrice)
        : cycle === 'ANNUAL'
          ? Number(plan.annualPrice)
          : Number(plan.monthlyPrice));
    const discountAmount = dto.discountAmount ?? 0;
    const startsAt = dto.startsAt ? new Date(dto.startsAt) : new Date();
    const days = cycle === 'ANNUAL' ? 365 : (plan.customDurationDays ?? 30);
    const endsAt = dto.endsAt ? new Date(dto.endsAt) : new Date(startsAt.getTime() + days * 24 * 60 * 60 * 1000);
    const activateNow = dto.activateNow ?? true;

    return this.prisma.$transaction(async (tx) => {
      await tx.tenantSubscription.updateMany({
        where: { tenantId: dto.tenantId, lifecycleStatus: { in: ['ACTIVE', 'PENDING'] } },
        data: { lifecycleStatus: 'CANCELLED', status: TenantStatus.CANCELLED },
      });

      const sub = await tx.tenantSubscription.create({
        data: {
          tenantId: dto.tenantId,
          planId: dto.planId,
          status: activateNow ? TenantStatus.ACTIVE : TenantStatus.TRIAL,
          lifecycleStatus: activateNow ? 'ACTIVE' : 'PENDING',
          billingCycle: cycle,
          agreedPrice: defaultPrice,
          discountAmount,
          paidAmount: 0,
          paymentStatus: 'UNPAID',
          currency: tenant.defaultCurrency || 'YER',
          notes: dto.notes?.trim() || null,
          startsAt,
          endsAt,
        },
        include: { tenant: true, plan: true },
      });

      await tx.saasSubscriptionRenewal.create({
        data: {
          tenantId: dto.tenantId,
          subscriptionId: sub.id,
          action: 'ASSIGNED',
          newPlanId: plan.id,
          agreedPrice: defaultPrice,
          discountAmount,
          newEndsAt: endsAt,
          notes: dto.notes?.trim() || null,
          performedBy: actorUserId,
        },
      });

      await this.logAudit(tx, {
        actorUserId,
        tenantId: dto.tenantId,
        action: 'SUBSCRIPTION_ASSIGNED',
        entityType: 'TENANT_SUBSCRIPTION',
        entityId: sub.id,
        newValues: { planCode: plan.code, agreedPrice: defaultPrice, discountAmount, lifecycleStatus: sub.lifecycleStatus },
        ipAddress,
      });

      return sub;
    });
  }

  async activateSubscription(subscriptionId: string, actorUserId: string, ipAddress?: string) {
    const sub = await this.prisma.tenantSubscription.findUnique({ where: { id: subscriptionId } });
    if (!sub) throw new NotFoundException('Subscription not found');

    const now = new Date();
    const endsAt = sub.endsAt && sub.endsAt > now ? sub.endsAt : new Date(now.getTime() + 30 * 24 * 60 * 60 * 1000);

    return this.prisma.$transaction(async (tx) => {
      const updated = await tx.tenantSubscription.update({
        where: { id: subscriptionId },
        data: { lifecycleStatus: 'ACTIVE', status: TenantStatus.ACTIVE, startsAt: now, endsAt },
        include: { tenant: true, plan: true },
      });

      await tx.saasSubscriptionRenewal.create({
        data: {
          tenantId: sub.tenantId,
          subscriptionId: sub.id,
          action: 'ACTIVATED',
          newPlanId: sub.planId,
          agreedPrice: sub.agreedPrice,
          discountAmount: sub.discountAmount,
          previousEndsAt: sub.endsAt,
          newEndsAt: endsAt,
          performedBy: actorUserId,
        },
      });

      await this.logAudit(tx, {
        actorUserId,
        tenantId: sub.tenantId,
        action: 'SUBSCRIPTION_ACTIVATED',
        entityType: 'TENANT_SUBSCRIPTION',
        entityId: sub.id,
        oldValues: { lifecycleStatus: sub.lifecycleStatus },
        newValues: { lifecycleStatus: 'ACTIVE', endsAt },
        ipAddress,
      });

      return updated;
    });
  }

  async renewSubscription(subscriptionId: string, dto: RenewSubscriptionDto, actorUserId: string, ipAddress?: string) {
    const sub = await this.prisma.tenantSubscription.findUnique({
      where: { id: subscriptionId },
      include: { plan: true },
    });
    if (!sub) throw new NotFoundException('Subscription not found');

    const months = dto.months ?? 1;
    const baseDate = sub.endsAt && sub.endsAt > new Date() ? sub.endsAt : new Date();
    const newEndsAt = new Date(baseDate.getTime() + months * 30 * 24 * 60 * 60 * 1000);
    const agreedPrice = dto.agreedPrice ?? Number(sub.agreedPrice || sub.plan.monthlyPrice);
    const discountAmount = dto.discountAmount ?? Number(sub.discountAmount || 0);

    // Manual renewal: NEVER auto-marks paymentStatus as PAID!
    return this.prisma.$transaction(async (tx) => {
      const updated = await tx.tenantSubscription.update({
        where: { id: subscriptionId },
        data: {
          lifecycleStatus: 'ACTIVE',
          status: TenantStatus.ACTIVE,
          agreedPrice,
          discountAmount,
          endsAt: newEndsAt,
          ...(dto.notes ? { notes: dto.notes.trim() } : {}),
        },
        include: { tenant: true, plan: true },
      });

      await tx.saasSubscriptionRenewal.create({
        data: {
          tenantId: sub.tenantId,
          subscriptionId: sub.id,
          action: 'RENEWED',
          previousPlanId: sub.planId,
          newPlanId: sub.planId,
          agreedPrice,
          discountAmount,
          previousEndsAt: sub.endsAt,
          newEndsAt,
          notes: dto.notes?.trim() || `Manual renewal (${months} month(s))`,
          performedBy: actorUserId,
        },
      });

      await this.logAudit(tx, {
        actorUserId,
        tenantId: sub.tenantId,
        action: 'SUBSCRIPTION_RENEWED',
        entityType: 'TENANT_SUBSCRIPTION',
        entityId: sub.id,
        oldValues: { endsAt: sub.endsAt, lifecycleStatus: sub.lifecycleStatus },
        newValues: { endsAt: newEndsAt, lifecycleStatus: 'ACTIVE', months, agreedPrice },
        ipAddress,
      });

      return updated;
    });
  }

  async extendSubscription(subscriptionId: string, dto: ExtendSubscriptionDto, actorUserId: string, ipAddress?: string) {
    const sub = await this.prisma.tenantSubscription.findUnique({ where: { id: subscriptionId } });
    if (!sub) throw new NotFoundException('Subscription not found');

    const baseDate = sub.endsAt && sub.endsAt > new Date() ? sub.endsAt : new Date();
    const newEndsAt = dto.newEndsAt
      ? new Date(dto.newEndsAt)
      : new Date(baseDate.getTime() + (dto.days ?? 7) * 24 * 60 * 60 * 1000);

    return this.prisma.$transaction(async (tx) => {
      const updated = await tx.tenantSubscription.update({
        where: { id: subscriptionId },
        data: {
          endsAt: newEndsAt,
          lifecycleStatus: newEndsAt > new Date() ? 'ACTIVE' : sub.lifecycleStatus,
          status: newEndsAt > new Date() ? TenantStatus.ACTIVE : sub.status,
        },
        include: { tenant: true, plan: true },
      });

      await tx.saasSubscriptionRenewal.create({
        data: {
          tenantId: sub.tenantId,
          subscriptionId: sub.id,
          action: 'EXTENDED',
          newPlanId: sub.planId,
          agreedPrice: sub.agreedPrice,
          discountAmount: sub.discountAmount,
          previousEndsAt: sub.endsAt,
          newEndsAt,
          notes: dto.notes?.trim() || null,
          performedBy: actorUserId,
        },
      });

      await this.logAudit(tx, {
        actorUserId,
        tenantId: sub.tenantId,
        action: 'SUBSCRIPTION_EXTENDED',
        entityType: 'TENANT_SUBSCRIPTION',
        entityId: sub.id,
        oldValues: { endsAt: sub.endsAt },
        newValues: { endsAt: newEndsAt },
        ipAddress,
      });

      return updated;
    });
  }

  async changeSubscriptionPlan(
    subscriptionId: string,
    dto: ChangeSubscriptionPlanDto,
    actorUserId: string,
    ipAddress?: string,
  ) {
    const [sub, plan] = await Promise.all([
      this.prisma.tenantSubscription.findUnique({ where: { id: subscriptionId } }),
      this.prisma.subscriptionPlan.findUnique({ where: { id: dto.planId } }),
    ]);
    if (!sub) throw new NotFoundException('Subscription not found');
    if (!plan) throw new NotFoundException('Target subscription plan not found');

    const agreedPrice = dto.agreedPrice ?? Number(plan.monthlyPrice);
    const discountAmount = dto.discountAmount ?? 0;

    return this.prisma.$transaction(async (tx) => {
      const updated = await tx.tenantSubscription.update({
        where: { id: subscriptionId },
        data: {
          planId: plan.id,
          agreedPrice,
          discountAmount,
          ...(dto.notes ? { notes: dto.notes.trim() } : {}),
        },
        include: { tenant: true, plan: true },
      });

      await tx.saasSubscriptionRenewal.create({
        data: {
          tenantId: sub.tenantId,
          subscriptionId: sub.id,
          action: 'PLAN_CHANGED',
          previousPlanId: sub.planId,
          newPlanId: plan.id,
          agreedPrice,
          discountAmount,
          previousEndsAt: sub.endsAt,
          newEndsAt: sub.endsAt,
          notes: dto.notes?.trim() || null,
          performedBy: actorUserId,
        },
      });

      await this.logAudit(tx, {
        actorUserId,
        tenantId: sub.tenantId,
        action: 'SUBSCRIPTION_PLAN_CHANGED',
        entityType: 'TENANT_SUBSCRIPTION',
        entityId: sub.id,
        oldValues: { planId: sub.planId, agreedPrice: sub.agreedPrice },
        newValues: { planId: plan.id, agreedPrice, discountAmount },
        ipAddress,
      });

      return updated;
    });
  }

  async setSubscriptionSuspended(
    subscriptionId: string,
    suspend: boolean,
    actorUserId: string,
    ipAddress?: string,
  ) {
    const sub = await this.prisma.tenantSubscription.findUnique({ where: { id: subscriptionId } });
    if (!sub) throw new NotFoundException('Subscription not found');

    const nextLifecycle = suspend ? 'SUSPENDED' : 'ACTIVE';
    const nextStatus = suspend ? TenantStatus.SUSPENDED : TenantStatus.ACTIVE;

    return this.prisma.$transaction(async (tx) => {
      const updated = await tx.tenantSubscription.update({
        where: { id: subscriptionId },
        data: { lifecycleStatus: nextLifecycle, status: nextStatus },
        include: { tenant: true, plan: true },
      });

      await tx.saasSubscriptionRenewal.create({
        data: {
          tenantId: sub.tenantId,
          subscriptionId: sub.id,
          action: suspend ? 'SUSPENDED' : 'REACTIVATED',
          newPlanId: sub.planId,
          agreedPrice: sub.agreedPrice,
          discountAmount: sub.discountAmount,
          previousEndsAt: sub.endsAt,
          newEndsAt: sub.endsAt,
          performedBy: actorUserId,
        },
      });

      await this.logAudit(tx, {
        actorUserId,
        tenantId: sub.tenantId,
        action: suspend ? 'SUBSCRIPTION_SUSPENDED' : 'SUBSCRIPTION_REACTIVATED',
        entityType: 'TENANT_SUBSCRIPTION',
        entityId: sub.id,
        oldValues: { lifecycleStatus: sub.lifecycleStatus },
        newValues: { lifecycleStatus: nextLifecycle },
        ipAddress,
      });

      return updated;
    });
  }

  // ==========================================
  // PHASE 5: PAYMENT LEDGER
  // ==========================================
  async listPayments(params: { tenantId?: string; method?: string; search?: string; page?: number; limit?: number }) {
    const page = Math.max(1, params.page ?? 1);
    const limit = Math.min(100, Math.max(1, params.limit ?? 20));
    const where: Prisma.SaasPaymentWhereInput = {
      ...(params.tenantId ? { tenantId: params.tenantId } : {}),
      ...(params.method && params.method !== 'ALL' ? { paymentMethod: params.method } : {}),
      ...(params.search?.trim()
        ? {
            OR: [
              { referenceNo: { contains: params.search.trim(), mode: 'insensitive' } },
              { tenant: { name: { contains: params.search.trim(), mode: 'insensitive' } } },
            ],
          }
        : {}),
    };

    const [items, total, agg] = await Promise.all([
      this.prisma.saasPayment.findMany({
        where,
        include: {
          tenant: { select: { id: true, name: true, nameAr: true, slug: true } },
          subscription: { include: { plan: { select: { id: true, code: true, name: true, nameAr: true } } } },
        },
        orderBy: { paidAt: 'desc' },
        skip: (page - 1) * limit,
        take: limit,
      }),
      this.prisma.saasPayment.count({ where }),
      this.prisma.saasPayment.aggregate({ where, _sum: { amount: true } }),
    ]);

    return { items, total, page, limit, totalAmount: Number(agg._sum.amount ?? 0) };
  }

  async recordPayment(dto: RecordSaasPaymentDto, actorUserId: string, ipAddress?: string) {
    if (dto.idempotencyKey) {
      const existing = await this.prisma.saasPayment.findUnique({
        where: { idempotencyKey: dto.idempotencyKey },
        include: { tenant: true, subscription: true },
      });
      if (existing) return existing;
    }

    const tenant = await this.prisma.tenant.findUnique({ where: { id: dto.tenantId } });
    if (!tenant || tenant.id === SYSTEM_TENANT_ID) {
      throw new NotFoundException('Customer tenant not found');
    }

    return this.prisma.$transaction(async (tx) => {
      const payment = await tx.saasPayment.create({
        data: {
          tenantId: dto.tenantId,
          subscriptionId: dto.subscriptionId ?? null,
          amount: dto.amount,
          currency: tenant.defaultCurrency || 'YER',
          paymentMethod: dto.paymentMethod,
          referenceNo: dto.referenceNo?.trim() || null,
          notes: dto.notes?.trim() || null,
          idempotencyKey: dto.idempotencyKey?.trim() || null,
          recordedBy: actorUserId,
          paidAt: dto.paidAt ? new Date(dto.paidAt) : new Date(),
        },
        include: { tenant: true, subscription: true },
      });

      if (dto.subscriptionId) {
        const sub = await tx.tenantSubscription.findUnique({ where: { id: dto.subscriptionId } });
        if (sub) {
          const sumRes = await tx.saasPayment.aggregate({
            where: { subscriptionId: sub.id },
            _sum: { amount: true },
          });
          const paidAmount = Number(sumRes._sum.amount ?? 0);
          const netPrice = Math.max(0, Number(sub.agreedPrice) - Number(sub.discountAmount));
          const paymentStatus = paidAmount <= 0 ? 'UNPAID' : paidAmount >= netPrice ? 'PAID' : 'PARTIAL';

          await tx.tenantSubscription.update({
            where: { id: sub.id },
            data: { paidAmount, paymentStatus },
          });
        }
      }

      await this.logAudit(tx, {
        actorUserId,
        tenantId: dto.tenantId,
        action: 'SAAS_PAYMENT_RECORDED',
        entityType: 'SAAS_PAYMENT',
        entityId: payment.id,
        newValues: {
          amount: dto.amount,
          paymentMethod: dto.paymentMethod,
          referenceNo: dto.referenceNo,
          subscriptionId: dto.subscriptionId,
        },
        ipAddress,
      });

      return payment;
    });
  }

  // ==========================================
  // SETTINGS & AUDIT LOGS
  // ==========================================
  async getSettings() {
    const rows = await this.prisma.platformSetting.findMany();
    const map: Record<string, string> = {
      platformName: 'Tamwinatak SaaS',
      platformNameAr: 'منصة تمويناتك',
      defaultCurrency: 'YER',
      requireApproval: 'true',
      gracePeriodHours: '72',
      supportEmail: '',
      supportPhone: '',
    };
    for (const r of rows) {
      map[r.key] = r.value;
    }
    return map;
  }

  async updateSettings(settings: Record<string, string>, actorUserId: string, ipAddress?: string) {
    return this.prisma.$transaction(async (tx) => {
      for (const [key, value] of Object.entries(settings)) {
        await tx.platformSetting.upsert({
          where: { key },
          update: { value: String(value) },
          create: { key, value: String(value) },
        });
      }
      await this.logAudit(tx, {
        actorUserId,
        action: 'PLATFORM_SETTINGS_UPDATED',
        entityType: 'PLATFORM_SETTING',
        entityId: SYSTEM_TENANT_ID,
        newValues: settings,
        ipAddress,
      });
      return this.getSettings();
    });
  }

  async listAuditLogs(params: { action?: string; entityType?: string; search?: string; page?: number; limit?: number }) {
    const page = Math.max(1, params.page ?? 1);
    const limit = Math.min(100, Math.max(1, params.limit ?? 30));
    const where: Prisma.AuditLogWhereInput = {
      ...(params.action ? { action: { contains: params.action, mode: 'insensitive' } } : {}),
      ...(params.entityType ? { entityType: params.entityType } : {}),
      ...(params.search?.trim()
        ? {
            OR: [
              { action: { contains: params.search.trim(), mode: 'insensitive' } },
              { entityType: { contains: params.search.trim(), mode: 'insensitive' } },
              { tenant: { name: { contains: params.search.trim(), mode: 'insensitive' } } },
              { user: { username: { contains: params.search.trim(), mode: 'insensitive' } } },
            ],
          }
        : {}),
    };

    const [items, total] = await Promise.all([
      this.prisma.auditLog.findMany({
        where,
        include: {
          user: { select: { id: true, username: true, fullName: true } },
          tenant: { select: { id: true, name: true, nameAr: true, slug: true } },
        },
        orderBy: { createdAt: 'desc' },
        skip: (page - 1) * limit,
        take: limit,
      }),
      this.prisma.auditLog.count({ where }),
    ]);

    return { items, total, page, limit };
  }
}
