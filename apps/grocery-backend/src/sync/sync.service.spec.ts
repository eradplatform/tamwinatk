import { BadRequestException, ForbiddenException } from '@nestjs/common';
import { OperatingMode } from '@prisma/client';
import { SyncService } from './sync.service';

/**
 * Unit test suite for Phase 9 SyncService covering idempotent replay, customer payment replay,
 * DeletedKey tombstones, permanent-error SyncConflict quarantine, conflict DISCARD tombstoning,
 * hybrid InboxEvent exact-once deduplication, and device quota checks.
 */
describe('SyncService', () => {
  let service: SyncService;
  let prismaMock: any;
  let salesServiceMock: any;
  let customersServiceMock: any;
  let tenantsServiceMock: any;
  let inventoryServiceMock: any;

  beforeEach(() => {
    prismaMock = {
      $transaction: jest.fn(async (cb: any) => cb(prismaMock)),
      company: {
        findUnique: jest.fn().mockResolvedValue({ id: 'comp-1', tenantId: 'ten-1' }),
      },
      device: {
        create: jest.fn().mockResolvedValue({ id: 'dev-1', deviceName: 'Counter 1' }),
        findUnique: jest.fn().mockResolvedValue({ companyId: 'comp-1', tenantId: 'ten-1' }),
        update: jest.fn().mockResolvedValue({ id: 'dev-1' }),
      },
      deletedKey: {
        findUnique: jest.fn().mockResolvedValue(null),
        upsert: jest.fn().mockResolvedValue({ id: 'dk-1', key: 'idem-dead' }),
      },
      idempotencyKey: {
        findUnique: jest.fn().mockResolvedValue(null),
        create: jest.fn().mockResolvedValue({ key: 'idem-1' }),
        upsert: jest.fn().mockResolvedValue({ key: 'idem-1' }),
      },
      syncConflict: {
        create: jest.fn().mockResolvedValue({ id: 'conf-1', status: 'OPEN' }),
        findFirst: jest.fn(),
        update: jest.fn().mockResolvedValue({ id: 'conf-1', status: 'DISCARDED' }),
      },
      inboxEvent: {
        findUnique: jest.fn().mockResolvedValue(null),
        create: jest.fn().mockResolvedValue({ id: 'evt-1', resultStatus: 'APPLIED' }),
      },
      syncLog: { create: jest.fn().mockResolvedValue({ id: 'log-1' }) },
      product: {
        findFirst: jest.fn().mockResolvedValue({ id: 'prod-1' }),
        findMany: jest.fn().mockResolvedValue([]),
      },
      warehouse: { findFirst: jest.fn().mockResolvedValue({ id: 'wh-1' }) },
      category: { findMany: jest.fn().mockResolvedValue([]) },
      customer: { findMany: jest.fn().mockResolvedValue([]) },
      promotion: { findMany: jest.fn().mockResolvedValue([]) },
      stockBalance: { findMany: jest.fn().mockResolvedValue([]) },
      batch: { findMany: jest.fn().mockResolvedValue([]) },
    };

    salesServiceMock = {
      createSale: jest.fn().mockResolvedValue({ id: 'sale-1', invoiceNumber: 'INV-1' }),
    };
    customersServiceMock = {
      recordPayment: jest.fn().mockResolvedValue({ id: 'txn-1' }),
    };
    tenantsServiceMock = {
      assertQuota: jest.fn().mockResolvedValue(undefined),
    };
    inventoryServiceMock = {
      adjustStock: jest.fn().mockResolvedValue({ id: 'mov-1' }),
    };

    service = new SyncService(
      prismaMock,
      salesServiceMock,
      customersServiceMock,
      tenantsServiceMock,
      inventoryServiceMock,
    );
  });

  it('should return cached ACK for duplicate idempotencyKey without re-running createSale', async () => {
    prismaMock.idempotencyKey.findUnique.mockResolvedValue({
      key: 'idem-1',
      response: { id: 'sale-cached' },
    });

    const res = await service.push('user-1', {
      deviceId: 'dev-1',
      items: [
        {
          idempotencyKey: 'idem-1',
          entityType: 'POS_SALE',
          entityId: 'local-1',
          payload: {},
        },
      ],
    });

    expect(res.results[0]).toEqual({
      idempotencyKey: 'idem-1',
      status: 'ACKED',
      serverId: 'sale-cached',
    });
    expect(salesServiceMock.createSale).not.toHaveBeenCalled();
  });

  it('should process POS_SALE and CUSTOMER_PAYMENT outbox items idempotently', async () => {
    const res = await service.push(
      'user-1',
      {
        deviceId: 'dev-1',
        items: [
          {
            idempotencyKey: 'idem-sale',
            entityType: 'POS_SALE',
            entityId: 'local-sale',
            payload: { branchId: 'b-1' },
          },
          {
            idempotencyKey: 'idem-pay',
            entityType: 'CUSTOMER_PAYMENT',
            entityId: 'cust-1',
            payload: { customerId: 'cust-1', amount: '50.00' },
          },
        ],
      },
      'comp-1',
      'ten-1',
    );

    expect(res.results[0]).toMatchObject({ status: 'ACKED', serverId: 'sale-1' });
    expect(res.results[1]).toMatchObject({ status: 'ACKED', serverId: 'txn-1' });
    expect(salesServiceMock.createSale).toHaveBeenCalledTimes(1);
    expect(customersServiceMock.recordPayment).toHaveBeenCalledTimes(1);
    expect(prismaMock.idempotencyKey.create).toHaveBeenCalledTimes(2);
  });

  it('should apply stock adjustment outbox items once and ACK the duplicate replay', async () => {
    const dto = {
      deviceId: 'dev-1',
      items: [
        {
          idempotencyKey: 'idem-adj',
          entityType: 'STOCK_ADJUSTMENT',
          entityId: 'prod-1',
          payload: {
            warehouseId: 'wh-1',
            productId: 'prod-1',
            type: 'ADJUSTMENT_IN',
            quantityDelta: '5',
            unitCost: '2.00',
          },
        },
      ],
    };

    const first = await service.push('user-1', dto, 'comp-1', 'ten-1');
    expect(first.results[0]).toMatchObject({ status: 'ACKED', serverId: 'mov-1' });
    expect(inventoryServiceMock.adjustStock).toHaveBeenCalledTimes(1);

    // A replayed batch returns the cached ACK and never posts the adjustment twice
    prismaMock.idempotencyKey.findUnique.mockResolvedValue({
      key: 'idem-adj',
      response: { id: 'mov-1' },
    });
    const replay = await service.push('user-1', dto, 'comp-1', 'ten-1');
    expect(replay.results[0]).toMatchObject({ status: 'ACKED', serverId: 'mov-1' });
    expect(inventoryServiceMock.adjustStock).toHaveBeenCalledTimes(1);
  });

  it('should reject stock adjustments for foreign products as FAILED_PERMANENT', async () => {
    prismaMock.product.findFirst.mockResolvedValue(null);

    const res = await service.push(
      'user-1',
      {
        deviceId: 'dev-1',
        items: [
          {
            idempotencyKey: 'idem-adj-foreign',
            entityType: 'STOCK_ADJUSTMENT',
            entityId: 'prod-x',
            payload: { warehouseId: 'wh-1', type: 'ADJUSTMENT_IN', quantityDelta: '5', unitCost: '2.00' },
          },
        ],
      },
      'comp-1',
      'ten-1',
    );

    expect(res.results[0]).toMatchObject({
      status: 'FAILED_PERMANENT',
      errorCode: 'INVALID_PRODUCT',
    });
    expect(inventoryServiceMock.adjustStock).not.toHaveBeenCalled();
  });

  it('should return a monotonic pull cursor with soft-delete tombstones', async () => {
    const newer = new Date('2026-12-10T10:00:00.000Z');
    prismaMock.product.findMany.mockResolvedValue([
      { id: 'prod-live', updatedAt: new Date('2026-12-09T10:00:00.000Z'), deletedAt: null },
      { id: 'prod-gone', updatedAt: newer, deletedAt: newer },
    ]);
    prismaMock.deletedKey.findMany = jest.fn().mockResolvedValue([
      { key: 'idem-dead', deletedAt: new Date('2026-12-11T10:00:00.000Z') },
    ]);

    const res = await service.pull('comp-1', 'dev-1', '2026-12-01T00:00:00.000Z');
    expect(res.cursor).toBe('2026-12-11T10:00:00.000Z');
    expect(res.deltas.tombstones).toEqual([
      { entityType: 'PRODUCT', entityId: 'prod-gone', deletedAt: newer },
      {
        entityType: 'DELETED_KEY',
        entityId: 'idem-dead',
        deletedAt: new Date('2026-12-11T10:00:00.000Z'),
      },
    ]);

    // A pull with no newer rows keeps the previous cursor instead of moving backwards
    prismaMock.product.findMany.mockResolvedValue([]);
    prismaMock.deletedKey.findMany.mockResolvedValue([]);
    const empty = await service.pull('comp-1', 'dev-1', '2026-12-11T10:00:00.000Z');
    expect(empty.cursor).toBe('2026-12-11T10:00:00.000Z');
  });

  it('should block DeletedKey tombstoned mutations as FAILED_PERMANENT', async () => {
    prismaMock.deletedKey.findUnique.mockResolvedValue({
      id: 'dk-1',
      key: 'idem-deleted',
      reason: 'Voided offline cart',
    });

    const res = await service.push(
      'user-1',
      {
        deviceId: 'dev-1',
        items: [
          {
            idempotencyKey: 'idem-deleted',
            entityType: 'POS_SALE',
            entityId: 'local-x',
            payload: {},
          },
        ],
      },
      'comp-1',
      'ten-1',
    );

    expect(res.results[0]).toMatchObject({
      idempotencyKey: 'idem-deleted',
      status: 'FAILED_PERMANENT',
      errorCode: 'DELETED_KEY',
      conflictId: 'conf-1',
    });
    expect(salesServiceMock.createSale).not.toHaveBeenCalled();
  });

  it('should quarantine permanent domain failures into SyncConflict and support DISCARD tombstoning', async () => {
    salesServiceMock.createSale.mockRejectedValue(
      new BadRequestException('INSUFFICIENT_STOCK: only 1 left'),
    );

    const res = await service.push(
      'user-1',
      {
        deviceId: 'dev-1',
        items: [
          {
            idempotencyKey: 'idem-oos',
            entityType: 'POS_SALE',
            entityId: 'local-2',
            payload: { branchId: 'b-1' },
          },
        ],
      },
      'comp-1',
      'ten-1',
    );

    expect(res.results[0]).toMatchObject({
      idempotencyKey: 'idem-oos',
      status: 'FAILED_PERMANENT',
      errorCode: 'INSUFFICIENT_STOCK',
      conflictId: 'conf-1',
    });
    expect(prismaMock.syncConflict.create).toHaveBeenCalledTimes(1);

    prismaMock.syncConflict.findFirst.mockResolvedValue({
      id: 'conf-1',
      tenantId: 'ten-1',
      companyId: 'comp-1',
      idempotencyKey: 'idem-oos',
      entityType: 'POS_SALE',
      entityId: 'local-2',
      status: 'OPEN',
      payloadJson: {},
    });

    const resolved = await service.resolveConflict('comp-1', 'ten-1', 'admin-1', 'conf-1', {
      action: 'DISCARD',
      notes: 'Accept physical count instead',
    });
    expect(resolved.status).toBe('DISCARDED');
    expect(prismaMock.deletedKey.upsert).toHaveBeenCalledTimes(1);
  });

  it('should ingest hybrid events exactly once using InboxEvent deduplication', async () => {
    prismaMock.inboxEvent.findUnique
      .mockResolvedValueOnce(null)
      .mockResolvedValueOnce({ id: 'evt-1', resultStatus: 'APPLIED' });

    const first = await service.ingestHybridEvents('comp-1', 'ten-1', {
      sourceNodeId: 'branch-01',
      events: [
        {
          id: 'evt-1',
          aggregateType: 'SALE',
          aggregateId: 'inv-1',
          eventType: 'CREATED',
          payloadJson: { total: '100.00' },
        },
        {
          id: 'evt-1',
          aggregateType: 'SALE',
          aggregateId: 'inv-1',
          eventType: 'CREATED',
          payloadJson: { total: '100.00' },
        },
      ],
    });

    expect(first.results).toEqual([
      { eventId: 'evt-1', status: 'APPLIED' },
      { eventId: 'evt-1', status: 'DUPLICATE_IGNORED' },
    ]);
    expect(prismaMock.inboxEvent.create).toHaveBeenCalledTimes(1);
  });

  it('should enforce subscription plan device quota when registering a device', async () => {
    tenantsServiceMock.assertQuota.mockRejectedValue(new ForbiddenException('Quota reached'));

    await expect(
      service.registerDevice(
        'comp-1',
        {
          branchId: 'b-1',
          deviceName: 'Terminal 3',
          platform: 'WINDOWS',
          operatingMode: OperatingMode.HYBRID,
        },
        'ten-1',
      ),
    ).rejects.toThrow(ForbiddenException);
  });
});
