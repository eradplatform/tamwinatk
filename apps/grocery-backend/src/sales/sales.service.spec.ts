import { BadRequestException } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { SalesService } from './sales.service';

/**
 * Unit test suite for SalesService verifying idempotency, credit customer checks,
 * split-payment totals, FEFO stock issuance, cancellation reversal, held-cart
 * resume exactly-once semantics, and capped batch-aware sales returns.
 */
describe('SalesService', () => {
  let service: SalesService;
  let prismaMock: any;
  let inventoryMock: any;
  let customersMock: any;
  let accountingMock: any;

  // Set up transactional Prisma and inventory mocks before each test
  beforeEach(() => {
    prismaMock = {
      $transaction: jest.fn((cb) => cb(prismaMock)),
      salesInvoice: {
        findUnique: jest.fn(),
        findMany: jest.fn().mockResolvedValue([]),
        count: jest.fn().mockResolvedValue(0),
        create: jest.fn().mockResolvedValue({ id: 'inv-1', status: 'PAID' }),
        update: jest.fn(),
        updateMany: jest.fn(),
      },
      stockMovement: { create: jest.fn(), findMany: jest.fn().mockResolvedValue([]) },
      stockBalance: { upsert: jest.fn() },
      batch: { update: jest.fn(), updateMany: jest.fn() },
      customer: { update: jest.fn() },
    };
    inventoryMock = {
      issueStockFefo: jest.fn().mockResolvedValue([]),
      restoreStock: jest.fn().mockResolvedValue({}),
    };
    customersMock = {
      applyBalanceChange: jest.fn().mockResolvedValue({}),
    };
    accountingMock = {
      postSystemEntry: jest.fn().mockResolvedValue(null),
    };
    service = new SalesService(prismaMock, inventoryMock, customersMock, accountingMock);
  });

  // Verify duplicate idempotencyKey returns cached invoice without creating a duplicate
  it('should return existing invoice when idempotencyKey matches', async () => {
    const existing = { id: 'inv-existing', idempotencyKey: 'key-123' };
    prismaMock.salesInvoice.findUnique.mockResolvedValue(existing);

    const result = await service.createSale('user-1', {
      branchId: 'b-1',
      warehouseId: 'w-1',
      idempotencyKey: 'key-123',
      items: [{ productId: 'p-1', unitId: 'u-1', quantity: '1', unitPrice: '10' }],
      payments: [{ method: 'CASH', amount: '10' }],
    });

    expect(result).toBe(existing);
    expect(prismaMock.salesInvoice.create).not.toHaveBeenCalled();
  });

  // Verify invoice listing is scoped to the company and can be narrowed to a branch
  it('should scope the invoice archive to the company and optional branch', async () => {
    await service.listSales('company-1', 'branch-1', false, 2, 25);

    const args = prismaMock.salesInvoice.findMany.mock.calls[0][0];
    expect(args.where).toEqual({
      isHeld: false,
      branch: { companyId: 'company-1', id: 'branch-1' },
    });
    expect(args.skip).toBe(25);
    expect(args.take).toBe(25);
    expect(prismaMock.salesInvoice.count).toHaveBeenCalledWith({
      where: {
        isHeld: false,
        branch: { companyId: 'company-1', id: 'branch-1' },
      },
    });

    // Without a branch the whole company archive is returned
    await service.listSales('company-1', undefined, false, 1, 50);
    expect(prismaMock.salesInvoice.findMany.mock.calls[1][0].where).toEqual({
      isHeld: false,
      branch: { companyId: 'company-1' },
    });
  });

  // Verify underpaid/credit sales without a customerId are rejected
  it('should require a customer for credit or underpaid sales', async () => {
    prismaMock.salesInvoice.findUnique.mockResolvedValue(null);

    await expect(
      service.createSale('user-1', {
        branchId: 'b-1',
        warehouseId: 'w-1',
        items: [{ productId: 'p-1', unitId: 'u-1', quantity: '2', unitPrice: '10' }],
        payments: [{ method: 'CASH', amount: '10' }],
      }),
    ).rejects.toThrow(BadRequestException);
  });

  // Verify split CASH + CARD sale delegates FEFO stock issuance once per posted line
  it('should create sale and delegate FEFO deduction for split payments', async () => {
    prismaMock.salesInvoice.findUnique.mockResolvedValue(null);

    const result = await service.createSale('user-1', {
      branchId: 'b-1',
      warehouseId: 'w-1',
      items: [{ productId: 'p-1', unitId: 'u-1', quantity: '2', unitPrice: '10', taxAmount: '3' }],
      payments: [
        { method: 'CASH', amount: '10' },
        { method: 'CARD', amount: '13' },
      ],
    });

    expect(result.id).toBe('inv-1');
    expect(inventoryMock.issueStockFefo).toHaveBeenCalledTimes(1);
    expect(inventoryMock.issueStockFefo).toHaveBeenCalledWith(
      prismaMock,
      expect.objectContaining({
        warehouseId: 'w-1',
        productId: 'p-1',
        referenceType: 'SALES_INVOICE',
        referenceId: 'inv-1',
        createdBy: 'user-1',
      }),
    );
  });

  // Verify held drafts never touch inventory
  it('should not deduct stock for held carts', async () => {
    prismaMock.salesInvoice.findUnique.mockResolvedValue(null);

    await service.createSale('user-1', {
      branchId: 'b-1',
      warehouseId: 'w-1',
      isHeld: true,
      items: [{ productId: 'p-1', unitId: 'u-1', quantity: '2', unitPrice: '10' }],
    });

    expect(inventoryMock.issueStockFefo).not.toHaveBeenCalled();
  });

  // Verify underpaid sales post a credit-limit-enforced customer ledger entry
  it('should route underpaid sales through the customer ledger with the credit limit enforced', async () => {
    prismaMock.salesInvoice.findUnique.mockResolvedValue(null);

    await service.createSale('user-1', {
      branchId: 'b-1',
      warehouseId: 'w-1',
      customerId: 'c-1',
      items: [{ productId: 'p-1', unitId: 'u-1', quantity: '2', unitPrice: '50' }],
      payments: [{ method: 'CASH', amount: '40' }],
    });

    expect(customersMock.applyBalanceChange).toHaveBeenCalledTimes(1);
    const changeArg = customersMock.applyBalanceChange.mock.calls[0][1];
    expect(changeArg).toMatchObject({
      customerId: 'c-1',
      type: 'SALE_CREDIT',
      referenceType: 'SALES_INVOICE',
      referenceId: 'inv-1',
      enforceCreditLimit: true,
    });
    expect(changeArg.amount.toString()).toBe('60');
  });

  // Verify a posted cancellation restores every sold unit and reverses the unpaid balance once
  it('should cancel a posted sale, restore stock once, and reverse the receivable', async () => {
    const original: any = {
      id: 'inv-1',
      branchId: 'b-1',
      warehouseId: 'w-1',
      cashShiftId: null,
      customerId: 'c-1',
      isReturn: false,
      isHeld: false,
      status: 'PARTIAL',
      totalAmount: new Prisma.Decimal(100),
      paidAmount: new Prisma.Decimal(20),
      items: [
        {
          id: 'li-1',
          productId: 'p-1',
          unitId: 'u-1',
          batchId: null,
          quantity: new Prisma.Decimal(5),
          unitPrice: new Prisma.Decimal(20),
          discountAmount: new Prisma.Decimal(0),
          taxAmount: new Prisma.Decimal(0),
          totalAmount: new Prisma.Decimal(100),
        },
      ],
    };
    prismaMock.salesInvoice.findUnique
      .mockResolvedValueOnce(original)
      .mockResolvedValueOnce({ ...original, status: 'CANCELLED' });
    prismaMock.salesInvoice.updateMany.mockResolvedValue({ count: 1 });
    prismaMock.stockMovement.findMany.mockResolvedValue([
      {
        productId: 'p-1',
        batchId: 'batch-1',
        quantityDelta: new Prisma.Decimal(-5),
        unitCost: new Prisma.Decimal(12),
        createdAt: new Date(),
      },
    ]);

    const result = await service.cancelSale('user-1', 'inv-1');

    // Claim flips the status exactly once
    expect(prismaMock.salesInvoice.updateMany).toHaveBeenCalledWith({
      where: { id: 'inv-1', status: { not: 'CANCELLED' } },
      data: { status: 'CANCELLED', isHeld: false },
    });
    // Stock is restored into the batch the sale originally consumed
    expect(inventoryMock.restoreStock).toHaveBeenCalledTimes(1);
    const restoreArg = inventoryMock.restoreStock.mock.calls[0][1];
    expect(restoreArg).toMatchObject({
      warehouseId: 'w-1',
      productId: 'p-1',
      batchId: 'batch-1',
      referenceType: 'SALES_CANCEL',
      referenceId: 'inv-1',
    });
    expect(restoreArg.quantity.toString()).toBe('5');
    // Only the unpaid 80 is removed from the customer receivable via the immutable ledger
    expect(customersMock.applyBalanceChange).toHaveBeenCalledTimes(1);
    const changeArg = customersMock.applyBalanceChange.mock.calls[0][1];
    expect(changeArg).toMatchObject({
      customerId: 'c-1',
      type: 'CANCELLATION_REVERSAL',
      referenceType: 'SALES_INVOICE',
      referenceId: 'inv-1',
    });
    expect(changeArg.amount.toString()).toBe('-80');
    expect(result!.status).toBe('CANCELLED');
  });

  // Verify cancellation restores only unreturned units and nets prior return value from the receivable
  it('should not double-restore units that were already returned before cancellation', async () => {
    const original: any = {
      id: 'inv-2',
      warehouseId: 'w-1',
      customerId: 'c-1',
      isReturn: false,
      isHeld: false,
      status: 'PARTIAL',
      totalAmount: new Prisma.Decimal(40),
      paidAmount: new Prisma.Decimal(0),
      items: [
        {
          id: 'li-1',
          productId: 'p-1',
          unitId: 'u-1',
          batchId: null,
          quantity: new Prisma.Decimal(4),
          unitPrice: new Prisma.Decimal(10),
          discountAmount: new Prisma.Decimal(0),
          taxAmount: new Prisma.Decimal(0),
          totalAmount: new Prisma.Decimal(40),
        },
      ],
    };
    prismaMock.salesInvoice.findUnique
      .mockResolvedValueOnce(original)
      .mockResolvedValueOnce({ ...original, status: 'CANCELLED' });
    prismaMock.salesInvoice.updateMany.mockResolvedValue({ count: 1 });
    prismaMock.salesInvoice.findMany.mockResolvedValue([
      {
        totalAmount: new Prisma.Decimal(10),
        items: [{ productId: 'p-1', quantity: new Prisma.Decimal(1) }],
      },
    ]);
    prismaMock.stockMovement.findMany.mockResolvedValue([
      {
        productId: 'p-1',
        batchId: 'batch-1',
        quantityDelta: new Prisma.Decimal(-4),
        unitCost: new Prisma.Decimal(6),
        createdAt: new Date(),
      },
    ]);

    await service.cancelSale('user-1', 'inv-2');

    // 4 sold - 1 already returned = 3 restored
    expect(inventoryMock.restoreStock.mock.calls[0][1].quantity.toString()).toBe('3');
    // 40 total - 0 paid - 10 previously returned = 30 still outstanding
    expect(customersMock.applyBalanceChange.mock.calls[0][1].amount.toString()).toBe('-30');
  });

  // Verify repeated cancellation is idempotent and touches no stock
  it('should not reverse an already cancelled sale a second time', async () => {
    const cancelled = {
      id: 'inv-1',
      isReturn: false,
      isHeld: false,
      status: 'CANCELLED',
      items: [],
    };
    prismaMock.salesInvoice.findUnique.mockResolvedValue(cancelled);

    const result = await service.cancelSale('user-1', 'inv-1');

    expect(result).toBe(cancelled);
    expect(prismaMock.salesInvoice.updateMany).not.toHaveBeenCalled();
    expect(inventoryMock.restoreStock).not.toHaveBeenCalled();
  });

  // Verify cancelling a held cart never reverses stock or receivable
  it('should cancel a held cart without touching stock or receivable', async () => {
    const held: any = {
      id: 'hold-1',
      warehouseId: 'w-1',
      customerId: 'c-1',
      isReturn: false,
      isHeld: true,
      status: 'DRAFT',
      totalAmount: new Prisma.Decimal(50),
      paidAmount: new Prisma.Decimal(0),
      items: [
        {
          id: 'li-1',
          productId: 'p-1',
          unitId: 'u-1',
          batchId: null,
          quantity: new Prisma.Decimal(1),
          unitPrice: new Prisma.Decimal(50),
          discountAmount: new Prisma.Decimal(0),
          taxAmount: new Prisma.Decimal(0),
          totalAmount: new Prisma.Decimal(50),
        },
      ],
    };
    prismaMock.salesInvoice.findUnique
      .mockResolvedValueOnce(held)
      .mockResolvedValueOnce({ ...held, status: 'CANCELLED', isHeld: false });
    prismaMock.salesInvoice.updateMany.mockResolvedValue({ count: 1 });

    await service.cancelSale('user-1', 'hold-1');

    expect(inventoryMock.restoreStock).not.toHaveBeenCalled();
    expect(customersMock.applyBalanceChange).not.toHaveBeenCalled();
  });

  // Verify returns cannot exceed sold quantity minus prior returns
  it('should reject a return exceeding the remaining sold quantity', async () => {
    const original: any = {
      id: 'inv-1',
      warehouseId: 'w-1',
      isReturn: false,
      isHeld: false,
      status: 'PAID',
      customerId: null,
      items: [
        {
          id: 'li-1',
          productId: 'p-1',
          unitId: 'u-1',
          batchId: null,
          quantity: new Prisma.Decimal(2),
          unitPrice: new Prisma.Decimal(10),
          discountAmount: new Prisma.Decimal(0),
          taxAmount: new Prisma.Decimal(0),
          totalAmount: new Prisma.Decimal(20),
        },
      ],
    };
    prismaMock.salesInvoice.findUnique.mockResolvedValue(original);
    prismaMock.salesInvoice.findMany.mockResolvedValue([
      {
        totalAmount: new Prisma.Decimal(10),
        items: [{ productId: 'p-1', quantity: new Prisma.Decimal(1) }],
      },
    ]);

    await expect(
      service.returnSale('user-1', 'inv-1', {
        refundMethod: 'CASH',
        items: [{ productId: 'p-1', unitId: 'u-1', quantity: '2', unitPrice: '10' }],
      }),
    ).rejects.toThrow(/OVER_RETURN/);

    expect(prismaMock.salesInvoice.create).not.toHaveBeenCalled();
    expect(inventoryMock.restoreStock).not.toHaveBeenCalled();
  });

  // Verify refunds use original line pricing and restore the originating batch
  it('should refund at original pricing and restore batch stock on return', async () => {
    const original: any = {
      id: 'inv-1',
      branchId: 'b-1',
      warehouseId: 'w-1',
      cashShiftId: 'shift-1',
      customerId: 'c-1',
      isReturn: false,
      isHeld: false,
      status: 'PAID',
      items: [
        {
          id: 'li-1',
          productId: 'p-1',
          unitId: 'u-1',
          batchId: 'line-batch',
          quantity: new Prisma.Decimal(2),
          unitPrice: new Prisma.Decimal(10),
          discountAmount: new Prisma.Decimal(2),
          taxAmount: new Prisma.Decimal(1),
          totalAmount: new Prisma.Decimal(19),
        },
      ],
    };
    prismaMock.salesInvoice.findUnique.mockResolvedValue(original);
    prismaMock.salesInvoice.findMany.mockResolvedValue([]);
    prismaMock.stockMovement.findMany.mockResolvedValue([
      {
        productId: 'p-1',
        batchId: 'batch-1',
        quantityDelta: new Prisma.Decimal(-2),
        unitCost: new Prisma.Decimal(6),
        createdAt: new Date(),
      },
    ]);
    prismaMock.salesInvoice.create.mockImplementation(({ data }) =>
      Promise.resolve({ id: 'ret-1', ...data }),
    );

    const result = await service.returnSale('user-1', 'inv-1', {
      refundMethod: 'CREDIT',
      items: [{ productId: 'p-1', unitId: 'u-1', quantity: '1', unitPrice: '999' }],
    });

    // The request's unitPrice is ignored; the original 10 price and proportional 1 discount / 0.5 tax apply
    const createData = prismaMock.salesInvoice.create.mock.calls[0][0].data;
    expect(createData.items.create[0].unitPrice.toString()).toBe('10');
    expect(createData.items.create[0].quantity.toString()).toBe('1');
    expect(createData.totalAmount.toString()).toBe('9.5');
    // Stock returns into the batch recorded on the original SALE_OUT movement
    expect(inventoryMock.restoreStock).toHaveBeenCalledWith(
      prismaMock,
      expect.objectContaining({
        warehouseId: 'w-1',
        productId: 'p-1',
        batchId: 'batch-1',
        referenceType: 'SALES_RETURN',
        referenceId: 'ret-1',
      }),
    );
    expect(inventoryMock.restoreStock.mock.calls[0][1].quantity.toString()).toBe('1');
    // Credit refunds append an immutable RETURN_CREDIT ledger row
    const changeArg = customersMock.applyBalanceChange.mock.calls[0][1];
    expect(changeArg).toMatchObject({
      customerId: 'c-1',
      type: 'RETURN_CREDIT',
      referenceType: 'SALES_RETURN',
      referenceId: 'ret-1',
    });
    expect(changeArg.amount.toString()).toBe('-9.5');
    expect(result.id).toBe('ret-1');
  });

  // Verify resuming a held cart issues stock once and records the posted payments
  it('should resume a held cart, issue stock once, and post payments', async () => {
    const held: any = {
      id: 'hold-1',
      warehouseId: 'w-1',
      cashShiftId: null,
      customerId: 'c-1',
      isHeld: true,
      status: 'DRAFT',
      totalAmount: new Prisma.Decimal(20),
      paidAmount: new Prisma.Decimal(0),
      items: [
        {
          id: 'li-1',
          productId: 'p-1',
          unitId: 'u-1',
          batchId: null,
          quantity: new Prisma.Decimal(2),
        },
      ],
      payments: [],
    };
    prismaMock.salesInvoice.findUnique
      .mockResolvedValueOnce(held)
      .mockResolvedValueOnce({ ...held, isHeld: false, status: 'PAID' });
    prismaMock.salesInvoice.updateMany.mockResolvedValue({ count: 1 });
    prismaMock.salesInvoice.update.mockResolvedValue({ ...held, isHeld: false, status: 'PAID' });

    const result = await service.resumeHeldSale('user-1', 'hold-1', {
      payments: [{ method: 'CASH', amount: '20' }],
    });

    // Atomic held -> posted claim prevents duplicate posting
    expect(prismaMock.salesInvoice.updateMany).toHaveBeenCalledWith({
      where: { id: 'hold-1', isHeld: true },
      data: { isHeld: false },
    });
    expect(inventoryMock.issueStockFefo).toHaveBeenCalledTimes(1);
    expect(inventoryMock.issueStockFefo).toHaveBeenCalledWith(
      prismaMock,
      expect.objectContaining({
        warehouseId: 'w-1',
        productId: 'p-1',
        referenceType: 'SALES_INVOICE',
        referenceId: 'hold-1',
        createdBy: 'user-1',
      }),
    );
    // Fully paid, so no receivable is created
    expect(customersMock.applyBalanceChange).not.toHaveBeenCalled();
    expect(result!.status).toBe('PAID');
  });

  // Verify a second resume attempt returns the posted invoice without issuing stock again
  it('should not issue stock again when resuming an already posted sale', async () => {
    const posted = { id: 'hold-1', isHeld: false, status: 'PAID', items: [], payments: [] };
    prismaMock.salesInvoice.findUnique.mockResolvedValue(posted);

    const result = await service.resumeHeldSale('user-1', 'hold-1', {});

    expect(result).toBe(posted);
    expect(prismaMock.salesInvoice.updateMany).not.toHaveBeenCalled();
    expect(inventoryMock.issueStockFefo).not.toHaveBeenCalled();
  });

  // Verify resuming an unpaid cart requires a customer before any stock is issued
  it('should require a customer when resuming an unpaid cart', async () => {
    const held: any = {
      id: 'hold-1',
      warehouseId: 'w-1',
      cashShiftId: null,
      customerId: null,
      isHeld: true,
      status: 'DRAFT',
      totalAmount: new Prisma.Decimal(20),
      paidAmount: new Prisma.Decimal(0),
      items: [],
      payments: [],
    };
    prismaMock.salesInvoice.findUnique.mockResolvedValue(held);

    await expect(service.resumeHeldSale('user-1', 'hold-1', {})).rejects.toThrow(
      BadRequestException,
    );
    expect(inventoryMock.issueStockFefo).not.toHaveBeenCalled();
  });
});
