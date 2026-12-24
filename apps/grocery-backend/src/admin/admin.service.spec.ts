import { BadRequestException, ForbiddenException } from '@nestjs/common';
import { AccountStatus, Prisma } from '@prisma/client';
import { AdminService } from './admin.service';

describe('AdminService (Phase 10 Attendance, Notifications, Global Search & User Guards)', () => {
  const companyId = 'comp-1';
  const tenantId = 'tenant-1';
  const userId = 'user-1';

  const makeMockPrisma = () => ({
    employeeAttendance: {
      findFirst: jest.fn(),
      findMany: jest.fn(),
      create: jest.fn(),
      update: jest.fn(),
    },
    user: {
      findUnique: jest.fn(),
      findFirst: jest.fn(),
      count: jest.fn(),
    },
    branch: {
      findFirst: jest.fn(),
    },
    product: {
      findMany: jest.fn(),
    },
    batch: {
      findMany: jest.fn(),
    },
    purchaseOrder: {
      findMany: jest.fn(),
    },
    customer: {
      findMany: jest.fn(),
    },
    supplier: {
      findMany: jest.fn(),
    },
    salesInvoice: {
      findMany: jest.fn(),
    },
    notification: {
      findMany: jest.fn(),
      createMany: jest.fn(),
      updateMany: jest.fn(),
    },
  });

  const mockTenantsService = {
    assertQuota: jest.fn(),
  } as any;

  it('computes workedMinutes and workedHours in listAttendance and blocks double clock-in', async () => {
    const prisma = makeMockPrisma();
    const service = new AdminService(prisma as any, mockTenantsService);

    const start = new Date('2026-12-01T08:00:00Z');
    const end = new Date('2026-12-01T16:30:00Z');
    prisma.employeeAttendance.findMany.mockResolvedValue([
      {
        id: 'att-1',
        userId,
        branchId: 'br-1',
        clockInAt: start,
        clockOutAt: end,
        notes: 'Morning shift',
      },
      {
        id: 'att-2',
        userId: 'user-2',
        branchId: 'br-1',
        clockInAt: start,
        clockOutAt: null,
        notes: null,
      },
    ]);

    const rows = await service.listAttendance(companyId);
    expect(rows).toHaveLength(2);
    expect(rows[0].workedMinutes).toBe(510);
    expect(rows[0].workedHours).toBe(8.5);
    expect(rows[1].workedMinutes).toBeNull();
    expect(rows[1].workedHours).toBeNull();

    prisma.employeeAttendance.findFirst.mockResolvedValue({ id: 'att-2', clockOutAt: null });
    await expect(service.clockIn(userId, 'br-1')).rejects.toThrow(BadRequestException);
  });

  it('scans all 6 condition families and deduplicates already-unread alerts on repeat scan', async () => {
    const prisma = makeMockPrisma();
    const service = new AdminService(prisma as any, mockTenantsService);
    const now = Date.now();

    prisma.product.findMany.mockResolvedValue([
      {
        id: 'prod-out',
        sku: 'SKU-OUT',
        name: 'Whole Milk',
        minStockLevel: new Prisma.Decimal(10),
        expiryAlertDays: 30,
        stockBalances: [{ quantity: new Prisma.Decimal(0) }],
      },
      {
        id: 'prod-low',
        sku: 'SKU-LOW',
        name: 'Greek Yogurt',
        minStockLevel: new Prisma.Decimal(10),
        expiryAlertDays: 30,
        stockBalances: [{ quantity: new Prisma.Decimal(4) }],
      },
    ]);
    prisma.batch.findMany.mockResolvedValue([
      {
        id: 'batch-exp',
        batchNumber: 'B-OLD',
        expiryDate: new Date(now - 2 * 86400000),
        quantity: new Prisma.Decimal(5),
        product: { id: 'prod-low', name: 'Greek Yogurt', expiryAlertDays: 30 },
      },
      {
        id: 'batch-soon',
        batchNumber: 'B-SOON',
        expiryDate: new Date(now + 5 * 86400000),
        quantity: new Prisma.Decimal(6),
        product: { id: 'prod-low', name: 'Greek Yogurt', expiryAlertDays: 30 },
      },
    ]);
    prisma.purchaseOrder.findMany.mockResolvedValue([
      { id: 'po-1', orderNumber: 'PO-001', status: 'APPROVED' },
    ]);
    prisma.customer.findMany.mockResolvedValue([
      {
        id: 'cust-1',
        code: 'CUST-1',
        name: 'VIP Market',
        balance: new Prisma.Decimal(500),
        creditLimit: new Prisma.Decimal(400),
      },
    ]);

    // First scan: no existing unread alerts
    prisma.notification.findMany.mockResolvedValueOnce([]);
    prisma.notification.createMany.mockResolvedValue({ count: 6 });

    const first = await service.scanConditionNotifications(companyId, tenantId, userId);
    expect(first.createdCount).toBe(6);
    expect(first.skippedDuplicates).toBe(0);
    expect(first.countsByType).toEqual({
      OUT_OF_STOCK: 1,
      LOW_STOCK: 1,
      EXPIRED: 1,
      EXPIRING: 1,
      PENDING_PO: 1,
      CREDIT_LIMIT: 1,
    });
    expect(prisma.notification.createMany).toHaveBeenCalledTimes(1);

    // Second scan: all 6 are already unread -> 0 created, 6 skipped
    prisma.notification.findMany.mockResolvedValueOnce([
      { type: 'OUT_OF_STOCK', entityId: 'prod-out' },
      { type: 'LOW_STOCK', entityId: 'prod-low' },
      { type: 'EXPIRED', entityId: 'batch-exp' },
      { type: 'EXPIRING', entityId: 'batch-soon' },
      { type: 'PENDING_PO', entityId: 'po-1' },
      { type: 'CREDIT_LIMIT', entityId: 'cust-1' },
    ]);

    const second = await service.scanConditionNotifications(companyId, tenantId, userId);
    expect(second.createdCount).toBe(0);
    expect(second.skippedDuplicates).toBe(6);
    expect(prisma.notification.createMany).toHaveBeenCalledTimes(1);
  });

  it('scopes globalSearch results by RBAC permissions and skips queries shorter than 2 chars', async () => {
    const prisma = makeMockPrisma();
    const service = new AdminService(prisma as any, mockTenantsService);

    const tooShort = await service.globalSearch(companyId, ['*'], 'a');
    expect(tooShort.products).toEqual([]);
    expect(prisma.product.findMany).not.toHaveBeenCalled();

    prisma.product.findMany.mockResolvedValue([{ id: 'p1', sku: 'MILK-1', name: 'Milk' }]);
    prisma.customer.findMany.mockResolvedValue([{ id: 'c1', code: 'C-1', name: 'Ahmed' }]);
    prisma.salesInvoice.findMany.mockResolvedValue([{ id: 's1', invoiceNumber: 'INV-100' }]);
    prisma.supplier.findMany.mockResolvedValue([]);
    prisma.purchaseOrder.findMany.mockResolvedValue([]);

    // Cashier lacks purchasing permissions -> suppliers and purchaseOrders must not be queried
    const cashierResult = await service.globalSearch(companyId, ['pos.checkout'], 'mi');
    expect(cashierResult.products).toHaveLength(1);
    expect(cashierResult.customers).toHaveLength(1);
    expect(cashierResult.sales).toHaveLength(1);
    expect(cashierResult.suppliers).toEqual([]);
    expect(cashierResult.purchaseOrders).toEqual([]);
    expect(prisma.supplier.findMany).not.toHaveBeenCalled();
    expect(prisma.purchaseOrder.findMany).not.toHaveBeenCalled();

    // SuperAdmin with '*' queries all 5 domains
    await service.globalSearch(companyId, ['*'], 'mi');
    expect(prisma.supplier.findMany).toHaveBeenCalledTimes(1);
    expect(prisma.purchaseOrder.findMany).toHaveBeenCalledTimes(1);
  });

  it('prevents self-suspension and protects the last active SUPER_ADMIN in updateUser', async () => {
    const prisma = makeMockPrisma();
    const service = new AdminService(prisma as any, mockTenantsService);

    prisma.user.findFirst.mockResolvedValue({
      id: userId,
      roleId: 'role-admin',
      status: AccountStatus.ACTIVE,
      role: { id: 'role-admin', code: 'SUPER_ADMIN' },
    });

    await expect(
      service.updateUser(tenantId, userId, userId, { status: AccountStatus.SUSPENDED }),
    ).rejects.toThrow(ForbiddenException);

    prisma.user.findFirst.mockResolvedValue({
      id: 'target-super',
      roleId: 'role-admin',
      status: AccountStatus.ACTIVE,
      role: { id: 'role-admin', code: 'SUPER_ADMIN' },
    });
    prisma.user.count.mockResolvedValue(0);

    await expect(
      service.updateUser(tenantId, 'other-actor', 'target-super', {
        status: AccountStatus.SUSPENDED,
      }),
    ).rejects.toThrow(BadRequestException);
  });
});
