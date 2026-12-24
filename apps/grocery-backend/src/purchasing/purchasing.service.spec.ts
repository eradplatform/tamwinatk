import { BadRequestException, NotFoundException } from '@nestjs/common';
import { Prisma, PurchaseOrderStatus, StockMovementType } from '@prisma/client';
import { PurchasingService } from './purchasing.service';

/**
 * Unit test suite for PurchasingService covering direct purchase invoices,
 * purchase order lifecycle, guarded receiving, over-receipt rejection, and
 * capped purchase returns.
 */
describe('PurchasingService', () => {
  let service: PurchasingService;
  let prismaMock: any;
  let inventoryMock: any;
  let accountingMock: any;

  // Shorthand Decimal constructor for readable expectations
  const dec = (value: string | number) => new Prisma.Decimal(value);

  // Set up transactional Prisma and inventory ledger mocks before each test
  beforeEach(() => {
    prismaMock = {
      $transaction: jest.fn((cb) => cb(prismaMock)),
      purchaseInvoice: {
        create: jest.fn().mockResolvedValue({ id: 'pur-1' }),
        findUnique: jest.fn(),
      },
      purchaseInvoiceItem: { findMany: jest.fn().mockResolvedValue([]) },
      purchaseOrder: {
        create: jest.fn(),
        findFirst: jest.fn(),
        findMany: jest.fn(),
        count: jest.fn(),
        update: jest.fn(),
        updateMany: jest.fn(),
      },
      purchaseOrderItem: {
        findMany: jest.fn(),
        updateMany: jest.fn(),
      },
      batch: {
        upsert: jest.fn().mockResolvedValue({ id: 'batch-1' }),
        findUnique: jest.fn(),
      },
      supplier: {
        update: jest.fn(),
        findFirst: jest.fn().mockResolvedValue({ id: 'sup-1' }),
      },
      branch: { findFirst: jest.fn().mockResolvedValue({ id: 'b-1' }) },
      warehouse: { findFirst: jest.fn().mockResolvedValue({ id: 'w-1' }) },
      product: { findMany: jest.fn().mockResolvedValue([{ id: 'p-1' }]) },
    };
    inventoryMock = {
      postStockMovement: jest.fn().mockResolvedValue({ id: 'movement-1' }),
      issueStockFefo: jest.fn().mockResolvedValue([]),
    };
    accountingMock = {
      postSystemEntry: jest.fn().mockResolvedValue(null),
    };
    service = new PurchasingService(prismaMock, inventoryMock, accountingMock);
  });

  // Direct purchase invoices reuse the centralized stock ledger primitive
  it('should create a purchase, upsert the batch, post stock, and update supplier balance', async () => {
    // Execute purchase creation with batch tracking and partial payment
    const result = await service.createPurchase('user-1', {
      branchId: 'b-1',
      warehouseId: 'w-1',
      supplierId: 'sup-1',
      paidAmount: '100',
      items: [
        {
          productId: 'p-1',
          unitId: 'u-1',
          batchNumber: 'B-01',
          quantity: '50',
          unitCost: '4',
        },
      ],
    });

    // Assert invoice, batch, and single shared-ledger posting
    expect(result.id).toBe('pur-1');
    expect(prismaMock.batch.upsert).toHaveBeenCalledTimes(1);
    expect(inventoryMock.postStockMovement).toHaveBeenCalledTimes(1);
    expect(inventoryMock.postStockMovement.mock.calls[0][1]).toMatchObject({
      type: StockMovementType.PURCHASE_IN,
      referenceType: 'PURCHASE_INVOICE',
      quantityDelta: dec(50),
    });
    expect(prismaMock.supplier.update).toHaveBeenCalledTimes(1);
  });

  // Direct purchase invoices reject non-positive quantities early
  it('should reject a purchase line with a non-positive quantity', async () => {
    await expect(
      service.createPurchase('user-1', {
        branchId: 'b-1',
        warehouseId: 'w-1',
        supplierId: 'sup-1',
        items: [{ productId: 'p-1', unitId: 'u-1', quantity: '0', unitCost: '4' }],
      }),
    ).rejects.toThrow(BadRequestException);
  });

  // Draft orders snapshot ordered quantities and start in DRAFT
  it('should create a draft purchase order after validating company scope', async () => {
    prismaMock.purchaseOrder.create.mockResolvedValue({ id: 'po-1' });

    const result = await service.createPurchaseOrder('user-1', 'company-1', {
      branchId: 'b-1',
      warehouseId: 'w-1',
      supplierId: 'sup-1',
      items: [{ productId: 'p-1', unitId: 'u-1', quantity: '10', unitCost: '4' }],
    });

    expect(result.id).toBe('po-1');
    const createArgs = prismaMock.purchaseOrder.create.mock.calls[0][0];
    expect(createArgs.data.status).toBe(PurchaseOrderStatus.DRAFT);
    expect(createArgs.data.companyId).toBe('company-1');
    expect(createArgs.data.items.create[0].orderedQuantity).toEqual(dec(10));
  });

  // Orders cannot reference products owned by another company
  it('should reject a purchase order when a product is outside the company', async () => {
    prismaMock.product.findMany.mockResolvedValue([]);

    await expect(
      service.createPurchaseOrder('user-1', 'company-1', {
        branchId: 'b-1',
        warehouseId: 'w-1',
        supplierId: 'sup-1',
        items: [{ productId: 'p-1', unitId: 'u-1', quantity: '10', unitCost: '4' }],
      }),
    ).rejects.toThrow(NotFoundException);
  });

  // DRAFT -> SUBMITTED is legal and guarded by the current status
  it('should submit a draft purchase order', async () => {
    prismaMock.purchaseOrder.findFirst
      .mockResolvedValueOnce({ status: PurchaseOrderStatus.DRAFT })
      .mockResolvedValueOnce({ id: 'po-1', status: PurchaseOrderStatus.SUBMITTED });
    prismaMock.purchaseOrder.updateMany.mockResolvedValue({ count: 1 });

    const result = await service.submitPurchaseOrder('company-1', 'po-1');

    expect(result.status).toBe(PurchaseOrderStatus.SUBMITTED);
    expect(prismaMock.purchaseOrder.updateMany).toHaveBeenCalledWith({
      where: { id: 'po-1', companyId: 'company-1', status: PurchaseOrderStatus.DRAFT },
      data: { status: PurchaseOrderStatus.SUBMITTED },
    });
  });

  // RECEIVED is terminal and cannot be submitted again
  it('should reject an illegal purchase order transition', async () => {
    prismaMock.purchaseOrder.findFirst.mockResolvedValue({
      status: PurchaseOrderStatus.RECEIVED,
    });

    await expect(service.submitPurchaseOrder('company-1', 'po-1')).rejects.toThrow(
      /INVALID_PURCHASE_ORDER_TRANSITION/,
    );
  });

  // Approval stamps the approving actor
  it('should approve a submitted purchase order and stamp the approver', async () => {
    prismaMock.purchaseOrder.findFirst
      .mockResolvedValueOnce({ status: PurchaseOrderStatus.SUBMITTED })
      .mockResolvedValueOnce({ id: 'po-1', status: PurchaseOrderStatus.APPROVED });
    prismaMock.purchaseOrder.updateMany.mockResolvedValue({ count: 1 });

    await service.approvePurchaseOrder('user-1', 'company-1', 'po-1');

    const updateArgs = prismaMock.purchaseOrder.updateMany.mock.calls[0][0];
    expect(updateArgs.data.approvedBy).toBe('user-1');
    expect(updateArgs.data.approvedAt).toBeInstanceOf(Date);
    expect(updateArgs.data.status).toBe(PurchaseOrderStatus.APPROVED);
  });

  // The shared state map blocks cancelling an already partially received order
  it('should reject cancelling a partially received purchase order', async () => {
    prismaMock.purchaseOrder.findFirst.mockResolvedValue({
      status: PurchaseOrderStatus.PARTIALLY_RECEIVED,
    });

    await expect(service.cancelPurchaseOrder('company-1', 'po-1')).rejects.toThrow(
      /INVALID_PURCHASE_ORDER_TRANSITION/,
    );
  });

  // A receipt above the outstanding ordered quantity is rejected atomically
  it('should reject an over-receipt against a purchase order line', async () => {
    prismaMock.purchaseOrder.findFirst.mockResolvedValue({
      id: 'po-1',
      companyId: 'company-1',
      branchId: 'b-1',
      warehouseId: 'w-1',
      supplierId: 'sup-1',
      status: PurchaseOrderStatus.APPROVED,
      supplier: { id: 'sup-1' },
      warehouse: { id: 'w-1' },
      items: [
        {
          id: 'poi-1',
          productId: 'p-1',
          unitId: 'u-1',
          orderedQuantity: dec(10),
          receivedQuantity: dec(8),
          unitCost: dec(5),
          taxAmount: dec(0),
        },
      ],
    });
    prismaMock.purchaseOrderItem.updateMany.mockResolvedValue({ count: 0 });

    await expect(
      service.receivePurchaseOrder('user-1', 'company-1', 'po-1', {
        items: [{ purchaseOrderItemId: 'poi-1', quantity: '3' }],
      }),
    ).rejects.toThrow(/OVER_RECEIPT/);
    expect(prismaMock.purchaseInvoice.create).not.toHaveBeenCalled();
    expect(inventoryMock.postStockMovement).not.toHaveBeenCalled();
  });

  // A fully covered receipt creates the invoice, posts stock, and marks the order received
  it('should receive a purchase order, create an invoice, post stock, and complete the order', async () => {
    prismaMock.purchaseOrder.findFirst.mockResolvedValue({
      id: 'po-1',
      companyId: 'company-1',
      branchId: 'b-1',
      warehouseId: 'w-1',
      supplierId: 'sup-1',
      orderNumber: 'PO-1',
      status: PurchaseOrderStatus.APPROVED,
      supplier: { id: 'sup-1' },
      warehouse: { id: 'w-1' },
      items: [
        {
          id: 'poi-1',
          productId: 'p-1',
          unitId: 'u-1',
          orderedQuantity: dec(10),
          receivedQuantity: dec(0),
          unitCost: dec(5),
          taxAmount: dec(1),
        },
      ],
    });
    prismaMock.purchaseOrderItem.updateMany.mockResolvedValue({ count: 1 });
    prismaMock.purchaseInvoice.create.mockResolvedValue({ id: 'inv-1', items: [] });
    prismaMock.purchaseOrderItem.findMany.mockResolvedValue([
      { orderedQuantity: dec(10), receivedQuantity: dec(10) },
    ]);
    prismaMock.purchaseOrder.update.mockResolvedValue({
      id: 'po-1',
      status: PurchaseOrderStatus.RECEIVED,
      items: [],
      invoices: [],
    });

    const result = await service.receivePurchaseOrder('user-1', 'company-1', 'po-1', {
      items: [
        {
          purchaseOrderItemId: 'poi-1',
          quantity: '10',
          batchNumber: 'B-1',
          unitCost: '6',
        },
      ],
    });

    expect(result.invoice.id).toBe('inv-1');
    expect(result.purchaseOrder.status).toBe(PurchaseOrderStatus.RECEIVED);
    const invoiceArgs = prismaMock.purchaseInvoice.create.mock.calls[0][0];
    expect(invoiceArgs.data.purchaseOrderId).toBe('po-1');
    expect(invoiceArgs.data.items.create[0].quantity).toEqual(dec(10));
    expect(invoiceArgs.data.items.create[0].unitCost).toEqual(dec(6));
    expect(inventoryMock.postStockMovement).toHaveBeenCalledTimes(1);
    expect(prismaMock.supplier.update).toHaveBeenCalledTimes(1);
  });

  // A return that exceeds the original quantity minus prior returns is rejected
  it('should reject a purchase return above the remaining line quantity', async () => {
    prismaMock.purchaseInvoice.findUnique.mockResolvedValue({
      id: 'pur-1',
      isReturn: false,
      branchId: 'b-1',
      warehouseId: 'w-1',
      supplierId: 'sup-1',
      items: [
        {
          productId: 'p-1',
          unitId: 'u-1',
          batchNumber: null,
          expiryDate: null,
          quantity: dec(10),
          unitCost: dec(5),
          taxAmount: dec(0),
          totalAmount: dec(50),
        },
      ],
    });
    prismaMock.purchaseInvoiceItem.findMany.mockResolvedValue([
      { productId: 'p-1', quantity: dec(8) },
    ]);

    await expect(
      service.returnPurchase('user-1', 'pur-1', {
        items: [{ productId: 'p-1', quantity: '3' }],
      }),
    ).rejects.toThrow(/OVER_RETURN/);
    expect(prismaMock.purchaseInvoice.create).not.toHaveBeenCalled();
  });

  // A valid partial return creates the return invoice and deducts batch-aware stock
  it('should create a capped partial return and deduct stock via the shared ledger', async () => {
    const original = {
      id: 'pur-1',
      isReturn: false,
      branchId: 'b-1',
      warehouseId: 'w-1',
      supplierId: 'sup-1',
      items: [
        {
          productId: 'p-1',
          unitId: 'u-1',
          batchNumber: 'B-1',
          expiryDate: null,
          quantity: dec(10),
          unitCost: dec(5),
          taxAmount: dec(2),
          totalAmount: dec(52),
        },
      ],
    };
    prismaMock.purchaseInvoice.findUnique
      .mockResolvedValueOnce(original)
      .mockResolvedValueOnce({ id: 'ret-1', isReturn: true, items: [] });
    prismaMock.purchaseInvoiceItem.findMany.mockResolvedValue([
      { productId: 'p-1', quantity: dec(4) },
    ]);
    prismaMock.batch.findUnique.mockResolvedValue({ id: 'batch-1' });
    prismaMock.purchaseInvoice.create.mockResolvedValue({ id: 'ret-1', items: [] });

    const result = await service.returnPurchase('user-1', 'pur-1', {
      items: [{ productId: 'p-1', quantity: '3' }],
    });

    expect(result?.id).toBe('ret-1');
    const createArgs = prismaMock.purchaseInvoice.create.mock.calls[0][0];
    expect(createArgs.data.isReturn).toBe(true);
    expect(createArgs.data.originalId).toBe('pur-1');
    expect(createArgs.data.items.create[0].quantity).toEqual(dec(3));
    expect(inventoryMock.issueStockFefo).toHaveBeenCalledWith(
      prismaMock,
      expect.objectContaining({
        productId: 'p-1',
        quantity: dec(3),
        type: StockMovementType.PURCHASE_RETURN_OUT,
        preferredBatchId: 'batch-1',
      }),
    );
    expect(prismaMock.supplier.update).toHaveBeenCalledTimes(1);
  });

  // Omitting lines returns every remaining unit on the invoice
  it('should default to a full return of all remaining quantities', async () => {
    prismaMock.purchaseInvoice.findUnique
      .mockResolvedValueOnce({
        id: 'pur-1',
        isReturn: false,
        branchId: 'b-1',
        warehouseId: 'w-1',
        supplierId: 'sup-1',
        items: [
          {
            productId: 'p-1',
            unitId: 'u-1',
            batchNumber: null,
            expiryDate: null,
            quantity: dec(10),
            unitCost: dec(5),
            taxAmount: dec(0),
            totalAmount: dec(50),
          },
        ],
      })
      .mockResolvedValueOnce({ id: 'ret-1', isReturn: true, items: [] });
    prismaMock.purchaseInvoiceItem.findMany.mockResolvedValue([
      { productId: 'p-1', quantity: dec(4) },
    ]);
    prismaMock.purchaseInvoice.create.mockResolvedValue({ id: 'ret-1', items: [] });

    await service.returnPurchase('user-1', 'pur-1');

    const createArgs = prismaMock.purchaseInvoice.create.mock.calls[0][0];
    expect(createArgs.data.items.create[0].quantity).toEqual(dec(6));
  });
});
