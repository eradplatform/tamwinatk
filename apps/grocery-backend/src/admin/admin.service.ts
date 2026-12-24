import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { AccountStatus, Prisma } from '@prisma/client';
import * as bcrypt from 'bcrypt';
import { PrismaService } from '../prisma/prisma.service';
import { TenantsService } from '../tenants/tenants.service';
import {
  AdminResetUserPasswordDto,
  CreateRoleDto,
  CreateUserDto,
  UpdateRoleDto,
  UpdateUserDto,
} from './dto/admin.dto';

const BCRYPT_ROUNDS = 12;

/**
 * Service handling administrative domains: promotions, employees & attendance,
 * users & custom RBAC roles, notifications, tenant-scoped audit logs, and system settings.
 */
@Injectable()
export class AdminService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly tenantsService: TenantsService,
  ) {}

  // ==========================================
  // Promotions & Discounts
  // ==========================================

  listPromotions(companyId: string) {
    return this.prisma.promotion.findMany({
      where: { companyId },
      orderBy: { startsAt: 'desc' },
    });
  }

  createPromotion(companyId: string, body: any) {
    return this.prisma.promotion.create({
      data: {
        companyId,
        name: body.name,
        nameAr: body.nameAr,
        type: body.type,
        value: new Prisma.Decimal(body.value),
        minPurchase: body.minPurchase ? new Prisma.Decimal(body.minPurchase) : null,
        startsAt: new Date(body.startsAt),
        endsAt: new Date(body.endsAt),
      },
    });
  }

  // ==========================================
  // Users, Employees & Attendance
  // ==========================================

  listEmployees(companyId: string) {
    return this.prisma.user.findMany({
      where: { companyId },
      select: {
        id: true,
        username: true,
        fullName: true,
        fullNameAr: true,
        email: true,
        phone: true,
        isActive: true,
        status: true,
        mustChangePassword: true,
        role: true,
      },
    });
  }

  listUsers(tenantId: string) {
    return this.prisma.user.findMany({
      where: { tenantId },
      select: {
        id: true,
        tenantId: true,
        companyId: true,
        branchId: true,
        username: true,
        email: true,
        fullName: true,
        fullNameAr: true,
        phone: true,
        isActive: true,
        status: true,
        failedLoginAttempts: true,
        lockedUntil: true,
        mustChangePassword: true,
        lastLoginAt: true,
        createdAt: true,
        role: { select: { id: true, code: true, name: true, isSystem: true } },
        memberships: {
          where: { isActive: true },
          include: { branch: { select: { id: true, code: true, name: true } } },
        },
      },
      orderBy: { createdAt: 'asc' },
    });
  }

  async createUser(
    tenantId: string,
    companyId: string,
    actorUserId: string,
    dto: CreateUserDto,
    ipAddress?: string,
  ) {
    await this.tenantsService.assertQuota(tenantId, 'users');

    const duplicate = await this.prisma.user.findFirst({
      where: {
        OR: [{ username: dto.username }, ...(dto.email ? [{ email: dto.email }] : [])],
      },
    });
    if (duplicate) {
      throw new ConflictException({
        errorCode: 'DUPLICATE_USER',
        message: 'Username or email is already in use',
      });
    }

    const role = await this.prisma.role.findFirst({
      where: { id: dto.roleId, tenantId },
    });
    if (!role) {
      throw new NotFoundException('Role not found for tenant');
    }

    if (dto.branchId) {
      const branch = await this.prisma.branch.findFirst({
        where: { id: dto.branchId, tenantId },
      });
      if (!branch) {
        throw new NotFoundException('Branch not found for tenant');
      }
    }

    const passwordHash = await bcrypt.hash(dto.password, BCRYPT_ROUNDS);
    const pinHash = dto.pin ? await bcrypt.hash(dto.pin, BCRYPT_ROUNDS) : null;

    return this.prisma.$transaction(async (tx) => {
      const user = await tx.user.create({
        data: {
          tenantId,
          companyId,
          branchId: dto.branchId ?? null,
          roleId: role.id,
          username: dto.username,
          email: dto.email ?? null,
          fullName: dto.fullName,
          fullNameAr: dto.fullNameAr ?? null,
          phone: dto.phone ?? null,
          passwordHash,
          pinHash,
          status: AccountStatus.ACTIVE,
          mustChangePassword: dto.mustChangePassword ?? true,
        },
        select: {
          id: true,
          tenantId: true,
          companyId: true,
          branchId: true,
          roleId: true,
          username: true,
          email: true,
          fullName: true,
          fullNameAr: true,
          phone: true,
          status: true,
          mustChangePassword: true,
          role: { select: { id: true, code: true, name: true } },
        },
      });

      await tx.tenantMembership.create({
        data: {
          tenantId,
          userId: user.id,
          companyId,
          branchId: dto.branchId ?? null,
          roleId: role.id,
          isDefault: true,
          isActive: true,
        },
      });

      await tx.auditLog.create({
        data: {
          tenantId,
          branchId: dto.branchId ?? null,
          userId: actorUserId,
          action: 'USER_CREATED',
          entityType: 'USER',
          entityId: user.id,
          newValues: { username: user.username, roleId: role.id, branchId: dto.branchId ?? null },
          ipAddress: ipAddress ?? null,
        },
      });

      return user;
    });
  }

  async updateUser(
    tenantId: string,
    actorUserId: string,
    targetUserId: string,
    dto: UpdateUserDto,
    ipAddress?: string,
  ) {
    const target = await this.prisma.user.findFirst({
      where: { id: targetUserId, tenantId },
      include: { role: true },
    });
    if (!target) {
      throw new NotFoundException('User not found in tenant');
    }

    if (actorUserId === targetUserId && dto.status === AccountStatus.SUSPENDED) {
      throw new ForbiddenException({
        errorCode: 'SELF_SUSPENSION_BLOCKED',
        message: 'Cannot suspend your own account',
      });
    }

    if (dto.roleId) {
      const role = await this.prisma.role.findFirst({ where: { id: dto.roleId, tenantId } });
      if (!role) {
        throw new NotFoundException('Target role not found in tenant');
      }
    }

    if (dto.branchId) {
      const branch = await this.prisma.branch.findFirst({ where: { id: dto.branchId, tenantId } });
      if (!branch) {
        throw new NotFoundException('Target branch not found in tenant');
      }
    }

    // Protect the last active SUPER_ADMIN from suspension or role demotion
    const isTargetSuperAdmin = target.role.code === 'SUPER_ADMIN';
    const isSuspending = dto.status === AccountStatus.SUSPENDED;
    const isDemoting = Boolean(dto.roleId && dto.roleId !== target.roleId);
    if (isTargetSuperAdmin && (isSuspending || isDemoting)) {
      const otherActiveSuperAdmins = await this.prisma.user.count({
        where: {
          tenantId,
          id: { not: target.id },
          isActive: true,
          status: AccountStatus.ACTIVE,
          role: { code: 'SUPER_ADMIN' },
        },
      });
      if (otherActiveSuperAdmins === 0) {
        throw new BadRequestException({
          errorCode: 'LAST_SUPER_ADMIN',
          message: 'Cannot suspend or demote the last active SuperAdmin in tenant',
        });
      }
    }

    return this.prisma.$transaction(async (tx) => {
      const nextStatus = dto.unlock ? AccountStatus.ACTIVE : (dto.status ?? target.status);
      const nextIsActive = nextStatus !== AccountStatus.SUSPENDED;

      const updated = await tx.user.update({
        where: { id: target.id },
        data: {
          ...(dto.fullName !== undefined ? { fullName: dto.fullName } : {}),
          ...(dto.fullNameAr !== undefined ? { fullNameAr: dto.fullNameAr } : {}),
          ...(dto.email !== undefined ? { email: dto.email } : {}),
          ...(dto.phone !== undefined ? { phone: dto.phone } : {}),
          ...(dto.roleId !== undefined ? { roleId: dto.roleId } : {}),
          ...(dto.branchId !== undefined ? { branchId: dto.branchId } : {}),
          status: nextStatus,
          isActive: nextIsActive,
          ...(dto.unlock ? { failedLoginAttempts: 0, lockedUntil: null } : {}),
        },
        select: {
          id: true,
          tenantId: true,
          companyId: true,
          branchId: true,
          roleId: true,
          username: true,
          email: true,
          fullName: true,
          fullNameAr: true,
          phone: true,
          isActive: true,
          status: true,
          failedLoginAttempts: true,
          lockedUntil: true,
          mustChangePassword: true,
          role: { select: { id: true, code: true, name: true } },
        },
      });

      if (dto.roleId !== undefined || dto.branchId !== undefined) {
        await tx.tenantMembership.updateMany({
          where: { tenantId, userId: target.id, isDefault: true },
          data: {
            ...(dto.roleId !== undefined ? { roleId: dto.roleId } : {}),
            ...(dto.branchId !== undefined ? { branchId: dto.branchId } : {}),
          },
        });
      }

      if (nextStatus === AccountStatus.SUSPENDED) {
        await tx.session.updateMany({
          where: { userId: target.id, revokedAt: null },
          data: { revokedAt: new Date() },
        });
      }

      await tx.auditLog.create({
        data: {
          tenantId,
          userId: actorUserId,
          action: 'USER_UPDATED',
          entityType: 'USER',
          entityId: target.id,
          oldValues: { status: target.status, roleId: target.roleId, branchId: target.branchId },
          newValues: { status: updated.status, roleId: updated.roleId, branchId: updated.branchId },
          ipAddress: ipAddress ?? null,
        },
      });

      return updated;
    });
  }

  async adminResetPassword(
    tenantId: string,
    actorUserId: string,
    targetUserId: string,
    dto: AdminResetUserPasswordDto,
    ipAddress?: string,
  ) {
    const target = await this.prisma.user.findFirst({
      where: { id: targetUserId, tenantId },
    });
    if (!target) {
      throw new NotFoundException('User not found in tenant');
    }

    const passwordHash = await bcrypt.hash(dto.temporaryPassword, BCRYPT_ROUNDS);
    await this.prisma.$transaction(async (tx) => {
      await tx.user.update({
        where: { id: target.id },
        data: {
          passwordHash,
          mustChangePassword: dto.mustChangePassword ?? true,
          failedLoginAttempts: 0,
          lockedUntil: null,
          status: AccountStatus.ACTIVE,
        },
      });

      await tx.session.updateMany({
        where: { userId: target.id, revokedAt: null },
        data: { revokedAt: new Date() },
      });

      await tx.auditLog.create({
        data: {
          tenantId,
          userId: actorUserId,
          action: 'USER_PASSWORD_RESET_BY_ADMIN',
          entityType: 'USER',
          entityId: target.id,
          ipAddress: ipAddress ?? null,
        },
      });
    });

    return { reset: true, mustChangePassword: dto.mustChangePassword ?? true };
  }

  async clockIn(userId: string, branchId?: string, notes?: string) {
    const existingOpen = await this.prisma.employeeAttendance.findFirst({
      where: { userId, clockOutAt: null },
      orderBy: { clockInAt: 'desc' },
    });
    if (existingOpen) {
      throw new BadRequestException({
        errorCode: 'ALREADY_CLOCKED_IN',
        message: 'Employee is already clocked in',
      });
    }

    let targetBranchId = branchId;
    if (!targetBranchId) {
      const user = await this.prisma.user.findUnique({
        where: { id: userId },
        select: { branchId: true, companyId: true },
      });
      targetBranchId = user?.branchId ?? undefined;
      if (!targetBranchId && user?.companyId) {
        const firstBranch = await this.prisma.branch.findFirst({
          where: { companyId: user.companyId, isActive: true },
          select: { id: true },
        });
        targetBranchId = firstBranch?.id;
      }
    }

    if (!targetBranchId) {
      throw new BadRequestException('A valid branchId is required to clock in');
    }

    return this.prisma.employeeAttendance.create({
      data: { userId, branchId: targetBranchId, clockInAt: new Date(), notes },
    });
  }

  async clockOut(userId: string) {
    const active = await this.prisma.employeeAttendance.findFirst({
      where: { userId, clockOutAt: null },
      orderBy: { clockInAt: 'desc' },
    });
    if (!active) return null;
    return this.prisma.employeeAttendance.update({
      where: { id: active.id },
      data: { clockOutAt: new Date() },
    });
  }

  async listAttendance(
    companyId: string,
    filters?: { branchId?: string; userId?: string; from?: string; to?: string },
  ) {
    const clockInFilter: Prisma.DateTimeFilter = {};
    if (filters?.from) clockInFilter.gte = new Date(filters.from);
    if (filters?.to) clockInFilter.lte = new Date(filters.to);

    const rows = await this.prisma.employeeAttendance.findMany({
      where: {
        user: { companyId },
        ...(filters?.branchId ? { branchId: filters.branchId } : {}),
        ...(filters?.userId ? { userId: filters.userId } : {}),
        ...(filters?.from || filters?.to ? { clockInAt: clockInFilter } : {}),
      },
      include: {
        user: {
          select: {
            id: true,
            username: true,
            fullName: true,
            fullNameAr: true,
            role: { select: { code: true, name: true } },
          },
        },
        branch: { select: { id: true, code: true, name: true, nameAr: true } },
      },
      orderBy: { clockInAt: 'desc' },
      take: 200,
    });

    return rows.map((r) => {
      const workedMinutes = r.clockOutAt
        ? Math.max(0, Math.round((r.clockOutAt.getTime() - r.clockInAt.getTime()) / 60000))
        : null;
      return {
        ...r,
        workedMinutes,
        workedHours: workedMinutes !== null ? Number((workedMinutes / 60).toFixed(2)) : null,
      };
    });
  }

  // ==========================================
  // Roles & Permissions
  // ==========================================

  listRoles(companyId: string, tenantId?: string) {
    return this.prisma.role.findMany({
      where: tenantId ? { tenantId } : { companyId },
      include: { permissions: { include: { permission: true } } },
      orderBy: [{ isSystem: 'desc' }, { name: 'asc' }],
    });
  }

  listPermissions() {
    return this.prisma.permission.findMany({ orderBy: { module: 'asc' } });
  }

  async createRole(
    tenantId: string,
    companyId: string,
    actorUserId: string,
    dto: CreateRoleDto,
    ipAddress?: string,
  ) {
    const existing = await this.prisma.role.findUnique({
      where: { companyId_name: { companyId, name: dto.name } },
    });
    if (existing) {
      throw new ConflictException({
        errorCode: 'DUPLICATE_ROLE',
        message: `Role "${dto.name}" already exists`,
      });
    }

    const perms = await this.prisma.permission.findMany({
      where: { code: { in: dto.permissionCodes } },
    });
    if (perms.length !== new Set(dto.permissionCodes).size) {
      throw new BadRequestException({
        errorCode: 'INVALID_PERMISSIONS',
        message: 'One or more permission codes are invalid',
      });
    }

    const roleCode =
      dto.code?.toUpperCase() ||
      dto.name
        .trim()
        .toUpperCase()
        .replace(/[^A-Z0-9]+/g, '_');

    return this.prisma.$transaction(async (tx) => {
      const role = await tx.role.create({
        data: {
          tenantId,
          companyId,
          code: roleCode,
          name: dto.name,
          description: dto.description ?? null,
          isSystem: false,
        },
      });

      if (perms.length > 0) {
        await tx.rolePermission.createMany({
          data: perms.map((p) => ({ roleId: role.id, permissionId: p.id })),
        });
      }

      await tx.auditLog.create({
        data: {
          tenantId,
          userId: actorUserId,
          action: 'ROLE_CREATED',
          entityType: 'ROLE',
          entityId: role.id,
          newValues: { name: role.name, code: role.code, permissionCodes: dto.permissionCodes },
          ipAddress: ipAddress ?? null,
        },
      });

      return tx.role.findUnique({
        where: { id: role.id },
        include: { permissions: { include: { permission: true } } },
      });
    });
  }

  async updateRole(
    tenantId: string,
    actorUserId: string,
    roleId: string,
    dto: UpdateRoleDto,
    ipAddress?: string,
  ) {
    const role = await this.prisma.role.findFirst({
      where: { id: roleId, tenantId },
    });
    if (!role) {
      throw new NotFoundException('Role not found in tenant');
    }

    if (role.code === 'SUPER_ADMIN' && dto.permissionCodes && !dto.permissionCodes.includes('*')) {
      throw new BadRequestException({
        errorCode: 'SUPER_ADMIN_IMMUTABLE',
        message: 'Cannot remove wildcard permission from SUPER_ADMIN role',
      });
    }

    const perms = dto.permissionCodes
      ? await this.prisma.permission.findMany({ where: { code: { in: dto.permissionCodes } } })
      : null;

    if (perms && perms.length !== new Set(dto.permissionCodes).size) {
      throw new BadRequestException({
        errorCode: 'INVALID_PERMISSIONS',
        message: 'One or more permission codes are invalid',
      });
    }

    return this.prisma.$transaction(async (tx) => {
      await tx.role.update({
        where: { id: role.id },
        data: {
          ...(dto.name !== undefined && !role.isSystem ? { name: dto.name } : {}),
          ...(dto.description !== undefined ? { description: dto.description } : {}),
        },
      });

      if (perms) {
        await tx.rolePermission.deleteMany({ where: { roleId: role.id } });
        if (perms.length > 0) {
          await tx.rolePermission.createMany({
            data: perms.map((p) => ({ roleId: role.id, permissionId: p.id })),
          });
        }
      }

      await tx.auditLog.create({
        data: {
          tenantId,
          userId: actorUserId,
          action: 'ROLE_UPDATED',
          entityType: 'ROLE',
          entityId: role.id,
          newValues: { name: dto.name, permissionCodes: dto.permissionCodes },
          ipAddress: ipAddress ?? null,
        },
      });

      return tx.role.findUnique({
        where: { id: role.id },
        include: { permissions: { include: { permission: true } } },
      });
    });
  }

  async deleteRole(tenantId: string, actorUserId: string, roleId: string, ipAddress?: string) {
    const role = await this.prisma.role.findFirst({ where: { id: roleId, tenantId } });
    if (!role) {
      throw new NotFoundException('Role not found in tenant');
    }
    if (role.isSystem) {
      throw new BadRequestException({
        errorCode: 'SYSTEM_ROLE_LOCKED',
        message: 'Baseline system roles cannot be deleted',
      });
    }

    const assignedUsers = await this.prisma.user.count({ where: { roleId: role.id } });
    if (assignedUsers > 0) {
      throw new ConflictException({
        errorCode: 'ROLE_IN_USE',
        message: `Role is still assigned to ${assignedUsers} user(s)`,
      });
    }

    await this.prisma.$transaction(async (tx) => {
      await tx.role.delete({ where: { id: role.id } });
      await tx.auditLog.create({
        data: {
          tenantId,
          userId: actorUserId,
          action: 'ROLE_DELETED',
          entityType: 'ROLE',
          entityId: role.id,
          oldValues: { name: role.name, code: role.code },
          ipAddress: ipAddress ?? null,
        },
      });
    });

    return { deleted: true };
  }

  // ==========================================
  // Notifications & Audit Logs
  // ==========================================

  listNotifications(userId: string) {
    return this.prisma.notification.findMany({
      where: { userId },
      orderBy: { createdAt: 'desc' },
      take: 50,
    });
  }

  markNotificationRead(id: string) {
    return this.prisma.notification.update({
      where: { id },
      data: { isRead: true },
    });
  }

  async markAllNotificationsRead(userId: string) {
    const res = await this.prisma.notification.updateMany({
      where: { userId, isRead: false },
      data: { isRead: true },
    });
    return { updatedCount: res.count };
  }

  /**
   * Scans real database conditions across 6 retail/ERP alert families (OUT_OF_STOCK,
   * LOW_STOCK, EXPIRED, EXPIRING, PENDING_PO, CREDIT_LIMIT) and inserts deduplicated
   * unread notifications per (userId, type, entityId).
   */
  async scanConditionNotifications(
    companyId: string,
    tenantId: string | null | undefined,
    userId: string,
  ) {
    const now = new Date();
    const [products, batches, pendingPos, customers, existingUnread] = await Promise.all([
      this.prisma.product.findMany({
        where: { companyId, isActive: true, deletedAt: null },
        select: {
          id: true,
          sku: true,
          name: true,
          minStockLevel: true,
          expiryAlertDays: true,
          stockBalances: { select: { quantity: true } },
        },
      }),
      this.prisma.batch.findMany({
        where: {
          product: { companyId, deletedAt: null },
          quantity: { gt: new Prisma.Decimal(0) },
          expiryDate: { not: null },
        },
        include: {
          product: { select: { id: true, name: true, expiryAlertDays: true } },
        },
      }),
      this.prisma.purchaseOrder.findMany({
        where: { companyId, status: { in: ['DRAFT', 'SUBMITTED', 'APPROVED'] } },
        select: { id: true, orderNumber: true, status: true },
        take: 50,
      }),
      this.prisma.customer.findMany({
        where: { companyId, isActive: true, creditLimit: { gt: new Prisma.Decimal(0) } },
        select: { id: true, code: true, name: true, balance: true, creditLimit: true },
      }),
      this.prisma.notification.findMany({
        where: { userId, isRead: false },
        select: { type: true, entityId: true },
      }),
    ]);

    const seenKeys = new Set<string>(
      existingUnread
        .filter((n) => n.entityId)
        .map((n) => `${n.type}:${n.entityId}`),
    );

    const candidates: Array<{
      type: string;
      entityType: string;
      entityId: string;
      title: string;
      body: string;
    }> = [];

    for (const p of products) {
      const totalStock = p.stockBalances.reduce(
        (acc, b) => acc.plus(new Prisma.Decimal(b.quantity)),
        new Prisma.Decimal(0),
      );
      const minStock = new Prisma.Decimal(p.minStockLevel);
      if (totalStock.lte(0)) {
        candidates.push({
          type: 'OUT_OF_STOCK',
          entityType: 'PRODUCT',
          entityId: p.id,
          title: `Out of Stock: ${p.name}`,
          body: `SKU ${p.sku} has 0 units remaining across warehouses.`,
        });
      } else if (minStock.gt(0) && totalStock.lte(minStock)) {
        candidates.push({
          type: 'LOW_STOCK',
          entityType: 'PRODUCT',
          entityId: p.id,
          title: `Low Stock: ${p.name}`,
          body: `SKU ${p.sku} balance (${totalStock.toFixed(2)}) is at or below min (${minStock.toFixed(2)}).`,
        });
      }
    }

    for (const b of batches) {
      if (!b.expiryDate) continue;
      const alertDays = b.product.expiryAlertDays ?? 30;
      const alertHorizon = new Date(now.getTime() + alertDays * 86400000);
      if (b.expiryDate < now) {
        candidates.push({
          type: 'EXPIRED',
          entityType: 'BATCH',
          entityId: b.id,
          title: `Expired Batch: ${b.product.name}`,
          body: `Batch ${b.batchNumber} expired on ${b.expiryDate.toISOString().slice(0, 10)}.`,
        });
      } else if (b.expiryDate <= alertHorizon) {
        candidates.push({
          type: 'EXPIRING',
          entityType: 'BATCH',
          entityId: b.id,
          title: `Expiring Soon: ${b.product.name}`,
          body: `Batch ${b.batchNumber} expires on ${b.expiryDate.toISOString().slice(0, 10)}.`,
        });
      }
    }

    for (const po of pendingPos) {
      candidates.push({
        type: 'PENDING_PO',
        entityType: 'PURCHASE_ORDER',
        entityId: po.id,
        title: `Pending Purchase Order: ${po.orderNumber}`,
        body: `Order ${po.orderNumber} is currently ${po.status}.`,
      });
    }

    for (const c of customers) {
      if (new Prisma.Decimal(c.balance).gte(new Prisma.Decimal(c.creditLimit))) {
        candidates.push({
          type: 'CREDIT_LIMIT',
          entityType: 'CUSTOMER',
          entityId: c.id,
          title: `Credit Limit Reached: ${c.name}`,
          body: `Customer ${c.code} balance (${new Prisma.Decimal(c.balance).toFixed(2)}) reached limit (${new Prisma.Decimal(c.creditLimit).toFixed(2)}).`,
        });
      }
    }

    const toCreate = candidates.filter((c) => !seenKeys.has(`${c.type}:${c.entityId}`));
    if (toCreate.length > 0) {
      await this.prisma.notification.createMany({
        data: toCreate.map((c) => ({
          tenantId: tenantId ?? null,
          userId,
          title: c.title,
          body: c.body,
          type: c.type,
          entityType: c.entityType,
          entityId: c.entityId,
        })),
      });
    }

    const countsByType: Record<string, number> = {
      OUT_OF_STOCK: 0,
      LOW_STOCK: 0,
      EXPIRED: 0,
      EXPIRING: 0,
      PENDING_PO: 0,
      CREDIT_LIMIT: 0,
    };
    for (const c of candidates) {
      countsByType[c.type] = (countsByType[c.type] ?? 0) + 1;
    }

    return {
      scannedAt: now.toISOString(),
      createdCount: toCreate.length,
      skippedDuplicates: candidates.length - toCreate.length,
      countsByType,
    };
  }

  /**
   * Permission-aware cross-entity global search returning top 5 matches per domain.
   */
  async globalSearch(companyId: string, permissions: string[], rawQuery: string) {
    const query = rawQuery.trim();
    if (query.length < 2) {
      return {
        query,
        products: [],
        customers: [],
        suppliers: [],
        sales: [],
        purchaseOrders: [],
      };
    }

    const can = (codes: string[]) =>
      permissions.includes('*') || codes.some((c) => permissions.includes(c));

    const [products, customers, suppliers, sales, purchaseOrders] = await Promise.all([
      can(['products.read', 'pos.checkout'])
        ? this.prisma.product.findMany({
            where: {
              companyId,
              deletedAt: null,
              OR: [
                { name: { contains: query, mode: 'insensitive' } },
                { nameAr: { contains: query, mode: 'insensitive' } },
                { sku: { contains: query, mode: 'insensitive' } },
                { barcodes: { some: { code: { contains: query, mode: 'insensitive' } } } },
              ],
            },
            select: { id: true, sku: true, name: true, nameAr: true, salePrice: true },
            take: 5,
          })
        : Promise.resolve([]),
      can(['pos.checkout', 'customers.read'])
        ? this.prisma.customer.findMany({
            where: {
              companyId,
              OR: [
                { name: { contains: query, mode: 'insensitive' } },
                { nameAr: { contains: query, mode: 'insensitive' } },
                { phone: { contains: query, mode: 'insensitive' } },
                { code: { contains: query, mode: 'insensitive' } },
              ],
            },
            select: { id: true, code: true, name: true, nameAr: true, phone: true, balance: true },
            take: 5,
          })
        : Promise.resolve([]),
      can(['purchasing.write', 'purchasing.read'])
        ? this.prisma.supplier.findMany({
            where: {
              companyId,
              OR: [
                { name: { contains: query, mode: 'insensitive' } },
                { nameAr: { contains: query, mode: 'insensitive' } },
                { code: { contains: query, mode: 'insensitive' } },
                { phone: { contains: query, mode: 'insensitive' } },
              ],
            },
            select: { id: true, code: true, name: true, nameAr: true, phone: true, balance: true },
            take: 5,
          })
        : Promise.resolve([]),
      can(['pos.checkout', 'sales.read'])
        ? this.prisma.salesInvoice.findMany({
            where: {
              branch: { companyId },
              invoiceNumber: { contains: query, mode: 'insensitive' },
            },
            select: { id: true, invoiceNumber: true, totalAmount: true, status: true, createdAt: true },
            orderBy: { createdAt: 'desc' },
            take: 5,
          })
        : Promise.resolve([]),
      can(['purchasing.write', 'purchasing.read'])
        ? this.prisma.purchaseOrder.findMany({
            where: {
              companyId,
              orderNumber: { contains: query, mode: 'insensitive' },
            },
            select: { id: true, orderNumber: true, status: true, createdAt: true },
            orderBy: { createdAt: 'desc' },
            take: 5,
          })
        : Promise.resolve([]),
    ]);

    return {
      query,
      products,
      customers,
      suppliers,
      sales,
      purchaseOrders,
    };
  }

  listAuditLogs(
    tenantId?: string | null,
    limit = 100,
    filters?: { entityType?: string; action?: string },
  ) {
    const safeLimit = Math.min(Math.max(limit || 100, 1), 200);
    return this.prisma.auditLog.findMany({
      where: {
        ...(tenantId ? { tenantId } : {}),
        ...(filters?.entityType ? { entityType: filters.entityType } : {}),
        ...(filters?.action ? { action: { contains: filters.action, mode: 'insensitive' } } : {}),
      },
      include: { user: { select: { username: true, fullName: true } } },
      orderBy: { createdAt: 'desc' },
      take: safeLimit,
    });
  }

  // ==========================================
  // System Settings
  // ==========================================

  listSettings(companyId: string) {
    return this.prisma.systemSetting.findMany({ where: { companyId } });
  }

  upsertSetting(companyId: string, key: string, value: string) {
    return this.prisma.systemSetting.upsert({
      where: { companyId_key: { companyId, key } },
      update: { value },
      create: { companyId, key, value },
    });
  }
}
