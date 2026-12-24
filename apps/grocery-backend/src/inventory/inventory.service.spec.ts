import { BadRequestException, NotFoundException } from '@nestjs/common';
import { Prisma, StockMovementType, StockTransferStatus } from '@prisma/client';
import { InventoryService } from './inventory.service';

/**
 * Unit test suite for InventoryService covering atomic ledger updates, FEFO batch
 * consumption, warehouse transfers, and stocktake variance reconciliation.
 */
describe('InventoryService', () => {
  let service: InventoryService;
  let prismaMock: any;

  // Set up transactional Prisma mock before each test
  beforeEach(() => {
    prismaMock = {
      // Immediately execute transaction callback with prismaMock as tx
      $transaction: jest.fn((cb) => cb(prismaMock)),
      stockMovement: { create: jest.fn().mockResolvedValue({ id: 'mov-1' }) },
      stockBalance: {
        findUnique: jest.fn(),
        upsert: jest.fn().mockResolvedValue({ id: 'bal-1' }),
      },
      product: { findUnique: jest.fn(), findMany: jest.fn() },
      batch: {
        findMany: jest.fn().mockResolvedValue([]),
        findUnique: jest.fn(),
        update: jest.fn().mockResolvedValue({}),
        upsert: jest.fn().mockResolvedValue({}),
      },
      warehouse: { findFirst: jest.fn().mockResolvedValue({ id: 'wh-1' }) },
      stockTransfer: {
        create: jest.fn(),
        findFirst: jest.fn(),
        findUnique: jest.fn(),
        updateMany: jest.fn(),
        update: jest.fn(),
      },
      stocktake: { create: jest.fn(), findUnique: jest.fn() },
      stocktakeItem: { create: jest.fn().mockResolvedValue({}) },
    };
    service = new InventoryService(prismaMock);
  });

  // Verify inbound adjustment creates both a StockMovement and a StockBalance upsert
  it('should record an immutable stock movement and increment balance', async () => {
    // Execute manual inward adjustment
    const result = await service.adjustStock('user-1', {
      warehouseId: 'wh-1',
      productId: 'prod-1',
      type: StockMovementType.ADJUSTMENT_IN,
      quantityDelta: '15.0000',
      unitCost: '2.5000',
      notes: 'Initial count',
    });

    // Assert returned movement and exact database calls
    expect(result).toEqual({ id: 'mov-1' });
    expect(prismaMock.stockMovement.create).toHaveBeenCalledTimes(1);
    expect(prismaMock.stockBalance.upsert).toHaveBeenCalledTimes(1);
    expect(prismaMock.stockBalance.upsert).toHaveBeenCalledWith(
      expect.objectContaining({
        update: { quantity: { increment: expect.any(Prisma.Decimal) } },
      }),
    );
  });

  // Verify zero-delta adjustments are rejected before touching the ledger
  it('should reject zero adjustment quantities', async () => {
    await expect(
      service.adjustStock('user-1', {
        warehouseId: 'wh-1',
        productId: 'prod-1',
        type: StockMovementType.ADJUSTMENT_IN,
        quantityDelta: '0',
        unitCost: '1',
      }),
    ).rejects.toThrow(BadRequestException);
  });

  // Verify outbound adjustments cannot drive stock below zero
  it('should reject outbound adjustments beyond available stock', async () => {
    prismaMock.stockBalance.findUnique.mockResolvedValue({
      quantity: new Prisma.Decimal(1),
    });

    await expect(
      service.adjustStock('user-1', {
        warehouseId: 'wh-1',
        productId: 'prod-1',
        type: StockMovementType.ADJUSTMENT_OUT,
        quantityDelta: '-5',
        unitCost: '1',
      }),
    ).rejects.toThrow(BadRequestException);
  });

  // Verify FEFO consumes earliest-expiry batches first and posts one movement per batch
  it('should consume batches FEFO and post one movement per allocation', async () => {
    prismaMock.stockBalance.findUnique.mockResolvedValue({
      quantity: new Prisma.Decimal(10),
    });
    prismaMock.product.findUnique.mockResolvedValue({
      costPrice: new Prisma.Decimal('1.0000'),
      trackBatches: true,
    });
    prismaMock.batch.findMany.mockResolvedValue([
      {
        id: 'batch-early',
        quantity: new Prisma.Decimal(3),
        costPrice: new Prisma.Decimal('2.0000'),
        expiryDate: new Date('2026-01-01'),
        createdAt: new Date('2025-01-01'),
      },
      {
        id: 'batch-late',
        quantity: new Prisma.Decimal(5),
        costPrice: new Prisma.Decimal('3.0000'),
        expiryDate: new Date('2027-01-01'),
        createdAt: new Date('2025-02-01'),
      },
    ]);

    const allocations = await service.issueStockFefo(prismaMock, {
      warehouseId: 'wh-1',
      productId: 'prod-1',
      quantity: new Prisma.Decimal(4),
      referenceType: 'SALES_INVOICE',
      referenceId: 'inv-1',
      createdBy: 'user-1',
    });

    // Early batch fully consumed, late batch partially consumed
    expect(allocations).toHaveLength(2);
    expect(allocations[0].batchId).toBe('batch-early');
    expect(allocations[0].quantity.toString()).toBe('3');
    expect(allocations[1].batchId).toBe('batch-late');
    expect(allocations[1].quantity.toString()).toBe('1');

    // Batch ordering is FEFO with oldest receipt as tie-breaker
    expect(prismaMock.batch.findMany).toHaveBeenCalledWith(
      expect.objectContaining({
        orderBy: [{ expiryDate: 'asc' }, { createdAt: 'asc' }],
      }),
    );

    // One movement per batch plus one aggregate balance decrement
    expect(prismaMock.batch.update).toHaveBeenCalledTimes(2);
    expect(prismaMock.stockMovement.create).toHaveBeenCalledTimes(2);
    expect(prismaMock.stockBalance.upsert).toHaveBeenCalledTimes(1);
    const firstMovement = prismaMock.stockMovement.create.mock.calls[0][0].data;
    expect(firstMovement.batchId).toBe('batch-early');
    expect(firstMovement.quantityDelta.toString()).toBe('-3');
  });

  // Verify aggregate balance shortfalls are rejected before batch mutation
  it('should reject sales exceeding aggregate stock', async () => {
    prismaMock.stockBalance.findUnique.mockResolvedValue({
      quantity: new Prisma.Decimal(2),
    });

    await expect(
      service.issueStockFefo(prismaMock, {
        warehouseId: 'wh-1',
        productId: 'prod-1',
        quantity: new Prisma.Decimal(5),
        referenceType: 'SALES_INVOICE',
        referenceId: 'inv-1',
        createdBy: 'user-1',
      }),
    ).rejects.toThrow(/INSUFFICIENT_STOCK/);

    expect(prismaMock.batch.findMany).not.toHaveBeenCalled();
  });

  // Verify batch-level shortfalls fail even when the aggregate balance looks sufficient
  it('should reject when batches cannot cover the requested quantity', async () => {
    prismaMock.stockBalance.findUnique.mockResolvedValue({
      quantity: new Prisma.Decimal(10),
    });
    prismaMock.product.findUnique.mockResolvedValue({
      costPrice: new Prisma.Decimal('1.0000'),
      trackBatches: true,
    });
    prismaMock.batch.findMany.mockResolvedValue([
      {
        id: 'batch-1',
        quantity: new Prisma.Decimal(2),
        costPrice: new Prisma.Decimal('1.0000'),
        expiryDate: null,
        createdAt: new Date(),
      },
    ]);

    await expect(
      service.issueStockFefo(prismaMock, {
        warehouseId: 'wh-1',
        productId: 'prod-1',
        quantity: new Prisma.Decimal(5),
        referenceType: 'SALES_INVOICE',
        referenceId: 'inv-1',
        createdBy: 'user-1',
      }),
    ).rejects.toThrow(/INSUFFICIENT_BATCH_STOCK/);
  });

  // Verify untracked products fall back to a single null-batch allocation at product cost
  it('should issue untracked stock as a single allocation', async () => {
    prismaMock.stockBalance.findUnique.mockResolvedValue({
      quantity: new Prisma.Decimal(10),
    });
    prismaMock.product.findUnique.mockResolvedValue({
      costPrice: new Prisma.Decimal('4.5000'),
      trackBatches: false,
    });
    prismaMock.batch.findMany.mockResolvedValue([]);

    const allocations = await service.issueStockFefo(prismaMock, {
      warehouseId: 'wh-1',
      productId: 'prod-1',
      quantity: new Prisma.Decimal(2),
      referenceType: 'SALES_INVOICE',
      referenceId: 'inv-1',
      createdBy: 'user-1',
    });

    expect(allocations).toHaveLength(1);
    expect(allocations[0].batchId).toBeNull();
    expect(allocations[0].unitCost.toString()).toBe('4.5');
    expect(prismaMock.stockMovement.create).toHaveBeenCalledTimes(1);
  });

  // Verify a transfer cannot target its own source warehouse
  it('should reject transfers to the same warehouse', async () => {
    await expect(
      service.createTransfer('user-1', 'company-1', {
        fromWarehouseId: 'wh-1',
        toWarehouseId: 'wh-1',
        items: [{ productId: 'prod-1', quantity: '1' }],
      }),
    ).rejects.toThrow(BadRequestException);
  });

  // Verify creating a transfer deducts source stock with a TRANSFER_OUT movement
  it('should create a transfer and deduct source stock atomically', async () => {
    prismaMock.product.findMany.mockResolvedValue([
      { id: 'prod-1', costPrice: new Prisma.Decimal('2.5000') },
    ]);
    prismaMock.stockBalance.findUnique.mockResolvedValue({
      quantity: new Prisma.Decimal(10),
    });
    prismaMock.stockTransfer.create.mockResolvedValue({
      id: 'trf-1',
      status: StockTransferStatus.IN_TRANSIT,
      items: [],
    });

    const transfer = await service.createTransfer('user-1', 'company-1', {
      fromWarehouseId: 'wh-1',
      toWarehouseId: 'wh-2',
      notes: 'Restock branch',
      items: [{ productId: 'prod-1', quantity: '5' }],
    });

    expect(transfer.id).toBe('trf-1');
    expect(prismaMock.stockTransfer.create).toHaveBeenCalledTimes(1);
    expect(prismaMock.stockMovement.create).toHaveBeenCalledTimes(1);
    const movement = prismaMock.stockMovement.create.mock.calls[0][0].data;
    expect(movement.type).toBe(StockMovementType.TRANSFER_OUT);
    expect(movement.quantityDelta.toString()).toBe('-5');
    expect(prismaMock.stockBalance.upsert).toHaveBeenCalledTimes(1);
  });

  // Verify receiving a transfer is rejected after it has already been received
  it('should reject receiving an already received transfer', async () => {
    prismaMock.stockTransfer.findFirst.mockResolvedValue({
      id: 'trf-1',
      status: StockTransferStatus.RECEIVED,
      items: [],
    });

    await expect(
      service.receiveTransfer('user-1', 'company-1', 'trf-1'),
    ).rejects.toThrow(BadRequestException);
  });

  // Verify receiving an in-transit transfer adds destination stock with TRANSFER_IN
  it('should receive an in-transit transfer into the destination warehouse', async () => {
    const transfer = {
      id: 'trf-1',
      status: StockTransferStatus.IN_TRANSIT,
      fromWarehouseId: 'wh-1',
      toWarehouseId: 'wh-2',
      items: [
        {
          productId: 'prod-1',
          batchNumber: 'B-1',
          expiryDate: new Date('2027-01-01'),
          quantity: new Prisma.Decimal(5),
          unitCost: new Prisma.Decimal('2.5000'),
        },
      ],
    };
    prismaMock.stockTransfer.findFirst.mockResolvedValue(transfer);
    prismaMock.stockTransfer.updateMany.mockResolvedValue({ count: 1 });
    prismaMock.stockTransfer.findUnique.mockResolvedValue({
      ...transfer,
      status: StockTransferStatus.RECEIVED,
    });

    const result = await service.receiveTransfer('user-1', 'company-1', 'trf-1');

    expect(result?.status).toBe(StockTransferStatus.RECEIVED);
    expect(prismaMock.stockTransfer.updateMany).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({ status: StockTransferStatus.RECEIVED }),
      }),
    );
    const movement = prismaMock.stockMovement.create.mock.calls[0][0].data;
    expect(movement.type).toBe(StockMovementType.TRANSFER_IN);
    expect(movement.warehouseId).toBe('wh-2');
    expect(movement.quantityDelta.toString()).toBe('5');
    expect(prismaMock.batch.upsert).toHaveBeenCalledTimes(1);
  });

  // Verify cancelling an in-transit transfer restores source stock
  it('should cancel an in-transit transfer and restore source stock', async () => {
    const transfer = {
      id: 'trf-1',
      status: StockTransferStatus.IN_TRANSIT,
      fromWarehouseId: 'wh-1',
      toWarehouseId: 'wh-2',
      items: [
        {
          productId: 'prod-1',
          batchNumber: null,
          expiryDate: null,
          quantity: new Prisma.Decimal(5),
          unitCost: new Prisma.Decimal('2.5000'),
        },
      ],
    };
    prismaMock.stockTransfer.findFirst.mockResolvedValue(transfer);
    prismaMock.stockTransfer.updateMany.mockResolvedValue({ count: 1 });
    prismaMock.stockTransfer.findUnique.mockResolvedValue({
      ...transfer,
      status: StockTransferStatus.CANCELLED,
    });

    const result = await service.cancelTransfer('user-1', 'company-1', 'trf-1');

    expect(result?.status).toBe(StockTransferStatus.CANCELLED);
    const movement = prismaMock.stockMovement.create.mock.calls[0][0].data;
    expect(movement.warehouseId).toBe('wh-1');
    expect(movement.quantityDelta.toString()).toBe('5');
  });

  // Verify stocktake snapshots system quantity, records variance, and reconciles the balance
  it('should post stocktake variance adjustments and set balance to counted quantity', async () => {
    prismaMock.product.findMany.mockResolvedValue([
      { id: 'prod-1', costPrice: new Prisma.Decimal('2.0000') },
    ]);
    prismaMock.stocktake.create.mockResolvedValue({ id: 'stk-1' });
    prismaMock.stockBalance.findUnique.mockResolvedValue({
      quantity: new Prisma.Decimal(10),
    });
    prismaMock.stocktake.findUnique.mockResolvedValue({
      id: 'stk-1',
      items: [{ productId: 'prod-1', variance: new Prisma.Decimal(-3) }],
    });

    const stocktake = await service.createStocktake('user-1', 'company-1', {
      warehouseId: 'wh-1',
      notes: 'Monthly count',
      items: [{ productId: 'prod-1', countedQuantity: '7' }],
    });

    expect(stocktake?.id).toBe('stk-1');
    expect(prismaMock.stocktakeItem.create).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({
          systemQuantity: expect.any(Prisma.Decimal),
          countedQuantity: expect.any(Prisma.Decimal),
          variance: expect.any(Prisma.Decimal),
        }),
      }),
    );
    const item = prismaMock.stocktakeItem.create.mock.calls[0][0].data;
    expect(item.systemQuantity.toString()).toBe('10');
    expect(item.variance.toString()).toBe('-3');

    const movement = prismaMock.stockMovement.create.mock.calls[0][0].data;
    expect(movement.type).toBe(StockMovementType.ADJUSTMENT_OUT);
    expect(movement.quantityDelta.toString()).toBe('-3');

    expect(prismaMock.stockBalance.upsert).toHaveBeenCalledWith(
      expect.objectContaining({
        update: { quantity: expect.any(Prisma.Decimal) },
      }),
    );
  });

  // Verify stocktake rejects unknown products before creating the session
  it('should reject stocktakes referencing unknown products', async () => {
    prismaMock.product.findMany.mockResolvedValue([]);
    prismaMock.stocktake.create.mockResolvedValue({ id: 'stk-1' });

    await expect(
      service.createStocktake('user-1', 'company-1', {
        warehouseId: 'wh-1',
        items: [{ productId: 'prod-missing', countedQuantity: '1' }],
      }),
    ).rejects.toThrow(NotFoundException);
  });

  // Verify movement reads are company-scoped, filtered, paginated, and summarized
  it('should scope, filter, paginate, and summarize movement reads', async () => {
    prismaMock.stockMovement.findMany = jest.fn().mockResolvedValue([{ id: 'mov-1' }]);
    prismaMock.stockMovement.count = jest.fn().mockResolvedValue(42);
    prismaMock.stockMovement.aggregate = jest
      .fn()
      .mockResolvedValueOnce({ _sum: { quantityDelta: new Prisma.Decimal('10') } })
      .mockResolvedValueOnce({ _sum: { quantityDelta: new Prisma.Decimal('-3') } });

    const result = await service.getMovements('company-1', {
      page: 2,
      limit: 20,
      type: StockMovementType.SALE_OUT,
      warehouseId: 'wh-1',
      search: 'milk',
      from: '2026-12-01',
      to: '2026-12-31',
    });

    expect(result.total).toBe(42);
    expect(result.page).toBe(2);
    expect(result.limit).toBe(20);
    expect(result.summary.inboundQuantity.toString()).toBe('10');
    expect(result.summary.outboundQuantity.toString()).toBe('-3');

    const query = prismaMock.stockMovement.findMany.mock.calls[0][0];
    expect(query.where.warehouse).toEqual({ branch: { companyId: 'company-1' } });
    expect(query.where.warehouseId).toBe('wh-1');
    expect(query.where.type).toBe(StockMovementType.SALE_OUT);
    expect(query.where.createdAt.gte).toBeInstanceOf(Date);
    expect(query.where.createdAt.lte).toBeInstanceOf(Date);
    expect(query.where.OR).toBeDefined();
    expect(query.skip).toBe(20);
    expect(query.take).toBe(20);
  });

  // Verify balances, batches, and expiring batches cannot leak across companies
  it('should scope balance and batch reads to the company', async () => {
    prismaMock.stockBalance.findMany = jest.fn().mockResolvedValue([]);
    prismaMock.batch.findMany = jest.fn().mockResolvedValue([]);

    await service.getBalances('company-1', 'wh-1');
    expect(prismaMock.stockBalance.findMany).toHaveBeenCalledWith(
      expect.objectContaining({
        where: {
          warehouse: { branch: { companyId: 'company-1' } },
          warehouseId: 'wh-1',
        },
      }),
    );

    await service.getBatches('company-1');
    expect(prismaMock.batch.findMany).toHaveBeenCalledWith(
      expect.objectContaining({
        where: { warehouse: { branch: { companyId: 'company-1' } } },
      }),
    );

    await service.getExpiringBatches('company-1', 30);
    expect(prismaMock.batch.findMany).toHaveBeenLastCalledWith(
      expect.objectContaining({
        where: expect.objectContaining({
          warehouse: { branch: { companyId: 'company-1' } },
        }),
      }),
    );
  });
});
