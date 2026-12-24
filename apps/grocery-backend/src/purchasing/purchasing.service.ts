import { BadRequestException, Injectable, NotFoundException } from '@nestjs/common';
import {
  InvoiceStatus,
  Prisma,
  PurchaseOrderStatus,
  StockMovementType,
} from '@prisma/client';
import { AccountingService } from '../accounting/accounting.service';
import { InventoryService } from '../inventory/inventory.service';
import { PrismaService } from '../prisma/prisma.service';
import {
  CreatePurchaseDto,
  CreatePurchaseOrderDto,
  ReceivePurchaseOrderDto,
  ReturnPurchaseDto,
} from './dto/purchasing.dto';

/**
 * Legal purchase order state transitions. Receiving is the only path that may
 * enter PARTIALLY_RECEIVED/RECEIVED and is handled separately because it also
 * mutates stock, batches, and supplier payables.
 */
const PURCHASE_ORDER_TRANSITIONS: Record<PurchaseOrderStatus, PurchaseOrderStatus[]> = {
  [PurchaseOrderStatus.DRAFT]: [PurchaseOrderStatus.SUBMITTED, PurchaseOrderStatus.CANCELLED],
  [PurchaseOrderStatus.SUBMITTED]: [PurchaseOrderStatus.APPROVED, PurchaseOrderStatus.CANCELLED],
  [PurchaseOrderStatus.APPROVED]: [PurchaseOrderStatus.CANCELLED],
  [PurchaseOrderStatus.PARTIALLY_RECEIVED]: [],
  [PurchaseOrderStatus.RECEIVED]: [],
  [PurchaseOrderStatus.CANCELLED]: [],
};

/**
 * Service handling supplier purchase orders, purchase invoices, batch/expiry
 * receipts, stock inflow ledgers, supplier payables, and purchase returns.
 */
@Injectable()
export class PurchasingService {
  /**
   * Injects PrismaService for transactional purchasing, InventoryService for the
   * shared stock ledger primitives, and AccountingService for balanced journals.
   */
  constructor(
    private readonly prisma: PrismaService,
    private readonly inventory: InventoryService,
    private readonly accounting: AccountingService,
  ) {}

  /**
   * Lists paginated purchase invoices optionally filtered by branchId.
   */
  async listPurchases(branchId?: string, page = 1, limit = 25) {
    // Filter by branch when specified
    const where: any = branchId ? { branchId } : {};
    // Query invoices with supplier and line items concurrently with total count
    const [items, total] = await Promise.all([
      this.prisma.purchaseInvoice.findMany({
        where,
        include: { supplier: true, items: { include: { product: true } } },
        skip: (page - 1) * limit,
        take: limit,
        orderBy: { createdAt: 'desc' },
      }),
      this.prisma.purchaseInvoice.count({ where }),
    ]);
    // Return paginated envelope
    return { items, total, page, limit };
  }

  /**
   * Creates a purchase invoice inside an ACID transaction, upserting product batches,
   * appending PURCHASE_IN stock movements, incrementing stock balances, and updating supplier balance.
   */
  async createPurchase(userId: string, dto: CreatePurchaseDto) {
    // Reject empty purchase invoices
    if (!dto.items || dto.items.length === 0) {
      throw new BadRequestException('Purchase invoice must contain at least one item');
    }

    // Initialize exact Decimal accumulators
    let subtotal = new Prisma.Decimal(0);
    let taxTotal = new Prisma.Decimal(0);

    // Prepare line items and accumulate subtotal and tax
    const preparedItems = dto.items.map((item) => {
      const qty = new Prisma.Decimal(item.quantity);
      const cost = new Prisma.Decimal(item.unitCost);
      const tax = new Prisma.Decimal(item.taxAmount ?? '0');
      if (qty.lte(0)) {
        throw new BadRequestException('Purchase quantity must be positive');
      }
      if (cost.lt(0) || tax.lt(0)) {
        throw new BadRequestException('Purchase cost and tax must not be negative');
      }
      const lineSub = qty.mul(cost);
      const lineTotal = lineSub.plus(tax);

      subtotal = subtotal.plus(lineSub);
      taxTotal = taxTotal.plus(tax);

      return {
        productId: item.productId,
        unitId: item.unitId,
        batchNumber: item.batchNumber,
        expiryDate: item.expiryDate ? new Date(item.expiryDate) : null,
        quantity: qty,
        unitCost: cost,
        taxAmount: tax,
        totalAmount: lineTotal,
      };
    });

    // Compute invoice discount, grand total, paid total, and remaining payable
    const discount = new Prisma.Decimal(dto.discountAmount ?? '0');
    if (discount.lt(0) || discount.gt(subtotal.plus(taxTotal))) {
      throw new BadRequestException('Discount must be between zero and the invoice total');
    }
    const totalAmount = subtotal.minus(discount).plus(taxTotal);
    const paidAmount = new Prisma.Decimal(dto.paidAmount ?? '0');
    if (paidAmount.lt(0) || paidAmount.gt(totalAmount)) {
      throw new BadRequestException('Paid amount must be between zero and the invoice total');
    }
    const unpaid = totalAmount.minus(paidAmount);

    // Derive payment status from paid vs total amount
    const status = this.resolveInvoiceStatus(paidAmount, totalAmount);

    // Use supplied invoice number or generate a unique timestamped number
    const invoiceNumber =
      dto.invoiceNumber || `PUR-${Date.now()}-${Math.floor(1000 + Math.random() * 9000)}`;

    // Execute all database writes atomically
    return this.prisma.$transaction(async (tx) => {
      // Persist purchase invoice header and line items
      const invoice = await tx.purchaseInvoice.create({
        data: {
          branchId: dto.branchId,
          warehouseId: dto.warehouseId,
          supplierId: dto.supplierId,
          invoiceNumber,
          isReturn: false,
          subtotal,
          discountAmount: discount,
          taxAmount: taxTotal,
          totalAmount,
          paidAmount,
          status,
          notes: dto.notes,
          createdBy: userId,
          items: { create: preparedItems },
        },
        include: { items: true, supplier: true },
      });

      // Process batch tracking, stock movement, and warehouse balance per line item
      for (const item of preparedItems) {
        let batchId: string | undefined;
        // Upsert batch record when a batchNumber is specified
        if (item.batchNumber) {
          const batch = await tx.batch.upsert({
            where: {
              productId_warehouseId_batchNumber: {
                productId: item.productId,
                warehouseId: dto.warehouseId,
                batchNumber: item.batchNumber,
              },
            },
            update: { quantity: { increment: item.quantity }, costPrice: item.unitCost },
            create: {
              productId: item.productId,
              warehouseId: dto.warehouseId,
              batchNumber: item.batchNumber,
              expiryDate: item.expiryDate,
              quantity: item.quantity,
              costPrice: item.unitCost,
            },
          });
          batchId = batch.id;
        }

        // Append the immutable PURCHASE_IN movement and apply the balance delta
        await this.inventory.postStockMovement(tx, {
          warehouseId: dto.warehouseId,
          productId: item.productId,
          batchId,
          type: StockMovementType.PURCHASE_IN,
          quantityDelta: item.quantity,
          unitCost: item.unitCost,
          referenceType: 'PURCHASE_INVOICE',
          referenceId: invoice.id,
          createdBy: userId,
        });
      }

      // Increment supplier payable balance by unpaid invoice amount
      if (unpaid.gt(0)) {
        await tx.supplier.update({
          where: { id: dto.supplierId },
          data: { balance: { increment: unpaid } },
        });
      }

      // Recognize inventory, tax receivable, cash paid, and supplier payable
      await this.accounting.postSystemEntry(tx, {
        branchId: dto.branchId,
        referenceType: 'PURCHASE_INVOICE',
        referenceId: invoice.id,
        description: `Purchase ${invoice.invoiceNumber}`,
        createdBy: userId,
        lines: [
          { role: 'INVENTORY', debit: subtotal.minus(discount), credit: 0 },
          { role: 'TAX_RECEIVABLE', debit: taxTotal, credit: 0 },
          { role: 'CASH', debit: 0, credit: paidAmount },
          { role: 'ACCOUNTS_PAYABLE', debit: 0, credit: unpaid },
        ],
      });

      // Return created purchase invoice
      return invoice;
    });
  }

  /**
   * Creates a draft purchase order with its ordered line snapshot.
   */
  async createPurchaseOrder(userId: string, companyId: string, dto: CreatePurchaseOrderDto) {
    // Reject empty orders up front
    if (!dto.items || dto.items.length === 0) {
      throw new BadRequestException('Purchase order must contain at least one item');
    }

    // Normalize and validate ordered lines before touching the database
    const items = dto.items.map((item) => {
      const quantity = new Prisma.Decimal(item.quantity);
      const unitCost = new Prisma.Decimal(item.unitCost);
      const taxAmount = new Prisma.Decimal(item.taxAmount ?? '0');
      if (quantity.lte(0)) {
        throw new BadRequestException('Ordered quantity must be positive');
      }
      if (unitCost.lt(0) || taxAmount.lt(0)) {
        throw new BadRequestException('Ordered cost and tax must not be negative');
      }
      return { ...item, quantity, unitCost, taxAmount };
    });

    // Use a unique, sortable human-readable order number
    const orderNumber = `PO-${Date.now()}-${Math.floor(1000 + Math.random() * 9000)}`;

    return this.prisma.$transaction(async (tx) => {
      // Validate branch, warehouse, and supplier all belong to the authenticated company
      const branch = await tx.branch.findFirst({
        where: { id: dto.branchId, companyId, isActive: true },
      });
      if (!branch) {
        throw new NotFoundException('Branch not found for company');
      }
      const warehouse = await tx.warehouse.findFirst({
        where: { id: dto.warehouseId, branchId: dto.branchId, isActive: true },
      });
      if (!warehouse) {
        throw new NotFoundException('Warehouse not found for the selected branch');
      }
      const supplier = await tx.supplier.findFirst({
        where: { id: dto.supplierId, companyId, isActive: true },
      });
      if (!supplier) {
        throw new NotFoundException('Supplier not found for company');
      }

      // Validate every ordered product belongs to the company
      const productIds = [...new Set(items.map((item) => item.productId))];
      const products = await tx.product.findMany({
        where: { id: { in: productIds }, companyId },
        select: { id: true },
      });
      if (products.length !== productIds.length) {
        throw new NotFoundException('One or more products not found for company');
      }

      // Persist the order header and ordered lines
      return tx.purchaseOrder.create({
        data: {
          companyId,
          branchId: dto.branchId,
          warehouseId: dto.warehouseId,
          supplierId: dto.supplierId,
          orderNumber,
          status: PurchaseOrderStatus.DRAFT,
          expectedDate: dto.expectedDate ? new Date(dto.expectedDate) : null,
          notes: dto.notes,
          createdBy: userId,
          items: {
            create: items.map((item) => ({
              productId: item.productId,
              unitId: item.unitId,
              orderedQuantity: item.quantity,
              unitCost: item.unitCost,
              taxAmount: item.taxAmount,
            })),
          },
        },
        include: {
          supplier: true,
          warehouse: true,
          items: { include: { product: true } },
        },
      });
    });
  }

  /**
   * Lists company-scoped purchase orders with optional status/supplier filters.
   */
  async listPurchaseOrders(
    companyId: string,
    status?: PurchaseOrderStatus,
    supplierId?: string,
    page = 1,
    limit = 25,
  ) {
    // Build the company-scoped predicate
    const where: Prisma.PurchaseOrderWhereInput = {
      companyId,
      ...(status ? { status } : {}),
      ...(supplierId ? { supplierId } : {}),
    };

    // Fetch orders and total count concurrently
    const [items, total] = await Promise.all([
      this.prisma.purchaseOrder.findMany({
        where,
        include: {
          supplier: true,
          warehouse: true,
          items: { include: { product: true } },
        },
        skip: (page - 1) * limit,
        take: limit,
        orderBy: { createdAt: 'desc' },
      }),
      this.prisma.purchaseOrder.count({ where }),
    ]);

    // Return the paginated envelope
    return { items, total, page, limit };
  }

  /**
   * Loads a single company-scoped purchase order with lines and receipt history.
   */
  async getPurchaseOrder(companyId: string, id: string) {
    // Include supplier, warehouse, lines, and prior receipts for detail screens
    const order = await this.prisma.purchaseOrder.findFirst({
      where: { id, companyId },
      include: {
        supplier: true,
        warehouse: true,
        items: { include: { product: true } },
        invoices: { orderBy: { createdAt: 'desc' } },
      },
    });
    if (!order) {
      throw new NotFoundException('Purchase order not found');
    }
    return order;
  }

  /**
   * Moves a draft purchase order to SUBMITTED, awaiting approval.
   */
  submitPurchaseOrder(companyId: string, id: string) {
    // Guard the DRAFT -> SUBMITTED transition atomically
    return this.transitionPurchaseOrder(companyId, id, PurchaseOrderStatus.SUBMITTED);
  }

  /**
   * Approves a submitted purchase order so goods can be received.
   */
  approvePurchaseOrder(userId: string, companyId: string, id: string) {
    // Guard SUBMITTED -> APPROVED and stamp the approving actor
    return this.transitionPurchaseOrder(companyId, id, PurchaseOrderStatus.APPROVED, {
      approvedBy: userId,
      approvedAt: new Date(),
    });
  }

  /**
   * Cancels a purchase order that has not yet received any stock.
   */
  cancelPurchaseOrder(companyId: string, id: string) {
    // Guard cancellation through the shared transition map
    return this.transitionPurchaseOrder(companyId, id, PurchaseOrderStatus.CANCELLED);
  }

  /**
   * Receives full or partial quantities against an approved purchase order.
   * Creates a purchase invoice, updates batches, posts PURCHASE_IN movements,
   * increments supplier payable, and advances the order status.
   */
  async receivePurchaseOrder(
    userId: string,
    companyId: string,
    id: string,
    dto: ReceivePurchaseOrderDto,
  ) {
    // A receipt must contain at least one line
    if (!dto.items || dto.items.length === 0) {
      throw new BadRequestException('Receipt must contain at least one item');
    }

    // Load the company-scoped order with lines and related master data
    const order = await this.prisma.purchaseOrder.findFirst({
      where: { id, companyId },
      include: { items: true, supplier: true, warehouse: true },
    });
    if (!order) {
      throw new NotFoundException('Purchase order not found');
    }
    if (
      order.status !== PurchaseOrderStatus.APPROVED &&
      order.status !== PurchaseOrderStatus.PARTIALLY_RECEIVED
    ) {
      throw new BadRequestException(
        'Purchase order is not open for receiving: approve it first',
      );
    }

    // Index ordered lines by id and product for receipt resolution
    const linesById = new Map(order.items.map((item) => [item.id, item]));
    const linesByProduct = new Map<string, typeof order.items>();
    for (const item of order.items) {
      const bucket = linesByProduct.get(item.productId) ?? [];
      bucket.push(item);
      linesByProduct.set(item.productId, bucket);
    }

    // Normalize receipt lines and resolve the matching ordered line
    const seenItemIds = new Set<string>();
    const receiptLines = dto.items.map((input) => {
      const quantity = new Prisma.Decimal(input.quantity);
      if (quantity.lte(0)) {
        throw new BadRequestException('Received quantity must be positive');
      }

      // Resolve by explicit order item id, falling back to an unambiguous product
      let orderedItem = input.purchaseOrderItemId
        ? linesById.get(input.purchaseOrderItemId)
        : undefined;
      if (!orderedItem && input.productId) {
        const matches = linesByProduct.get(input.productId) ?? [];
        if (matches.length > 1) {
          throw new BadRequestException(
            'AMBIGUOUS_ORDER_LINE: provide purchaseOrderItemId when a product appears on multiple lines',
          );
        }
        orderedItem = matches[0];
      }
      if (!orderedItem) {
        throw new NotFoundException('Purchase order line not found for receipt');
      }
      if (input.productId && input.productId !== orderedItem.productId) {
        throw new BadRequestException('Receipt product does not match the purchase order line');
      }
      if (seenItemIds.has(orderedItem.id)) {
        throw new BadRequestException('Duplicate purchase order line in receipt');
      }
      seenItemIds.add(orderedItem.id);

      // Use the agreed order cost unless the supplier billed a different unit cost
      const unitCost = input.unitCost
        ? new Prisma.Decimal(input.unitCost)
        : orderedItem.unitCost;
      if (unitCost.lt(0)) {
        throw new BadRequestException('Received unit cost must not be negative');
      }

      // Default VAT to a proportional share of the ordered line tax
      const proportionalTax = orderedItem.orderedQuantity.gt(0)
        ? orderedItem.taxAmount
            .mul(quantity)
            .div(orderedItem.orderedQuantity)
            .toDecimalPlaces(4)
        : new Prisma.Decimal(0);
      const taxAmount = input.taxAmount
        ? new Prisma.Decimal(input.taxAmount)
        : proportionalTax;
      if (taxAmount.lt(0)) {
        throw new BadRequestException('Received tax must not be negative');
      }

      return {
        orderedItem,
        quantity,
        unitCost,
        taxAmount,
        batchNumber: input.batchNumber,
        expiryDate: input.expiryDate ? new Date(input.expiryDate) : null,
      };
    });

    // Accumulate invoice totals from the actual received lines
    let subtotal = new Prisma.Decimal(0);
    let taxTotal = new Prisma.Decimal(0);
    for (const line of receiptLines) {
      subtotal = subtotal.plus(line.quantity.mul(line.unitCost));
      taxTotal = taxTotal.plus(line.taxAmount);
    }

    // Validate the discount and payment against the received total
    const discount = new Prisma.Decimal(dto.discountAmount ?? '0');
    if (discount.lt(0) || discount.gt(subtotal.plus(taxTotal))) {
      throw new BadRequestException('Discount must be between zero and the received total');
    }
    const totalAmount = subtotal.minus(discount).plus(taxTotal);
    const paidAmount = new Prisma.Decimal(dto.paidAmount ?? '0');
    if (paidAmount.lt(0) || paidAmount.gt(totalAmount)) {
      throw new BadRequestException('Paid amount must be between zero and the received total');
    }
    const unpaid = totalAmount.minus(paidAmount);

    // Reuse a supplier invoice number or generate a unique receipt number
    const invoiceNumber =
      dto.invoiceNumber || `PUR-${Date.now()}-${Math.floor(1000 + Math.random() * 9000)}`;

    // Execute receipt, invoice, stock, and payable updates atomically
    return this.prisma.$transaction(async (tx) => {
      // Atomically claim each ordered quantity; any over-receipt aborts the batch
      for (const line of receiptLines) {
        const remaining = line.orderedItem.orderedQuantity.minus(line.quantity);
        const claimed = await tx.purchaseOrderItem.updateMany({
          where: { id: line.orderedItem.id, receivedQuantity: { lte: remaining } },
          data: { receivedQuantity: { increment: line.quantity } },
        });
        if (claimed.count === 0) {
          throw new BadRequestException(
            `OVER_RECEIPT: line ${line.orderedItem.id} exceeds the ordered quantity`,
          );
        }
      }

      // Persist the supplier invoice linked to the originating purchase order
      const invoice = await tx.purchaseInvoice.create({
        data: {
          branchId: order.branchId,
          warehouseId: order.warehouseId,
          supplierId: order.supplierId,
          purchaseOrderId: order.id,
          invoiceNumber,
          isReturn: false,
          subtotal,
          discountAmount: discount,
          taxAmount: taxTotal,
          totalAmount,
          paidAmount,
          status: this.resolveInvoiceStatus(paidAmount, totalAmount),
          notes: dto.notes ?? order.notes,
          createdBy: userId,
          items: {
            create: receiptLines.map((line) => ({
              productId: line.orderedItem.productId,
              unitId: line.orderedItem.unitId,
              batchNumber: line.batchNumber,
              expiryDate: line.expiryDate,
              quantity: line.quantity,
              unitCost: line.unitCost,
              taxAmount: line.taxAmount,
              totalAmount: line.quantity.mul(line.unitCost).plus(line.taxAmount),
            })),
          },
        },
        include: { items: true },
      });

      // Upsert batches and append immutable PURCHASE_IN movements per line
      for (const line of receiptLines) {
        let batchId: string | undefined;
        if (line.batchNumber) {
          const batch = await tx.batch.upsert({
            where: {
              productId_warehouseId_batchNumber: {
                productId: line.orderedItem.productId,
                warehouseId: order.warehouseId,
                batchNumber: line.batchNumber,
              },
            },
            update: { quantity: { increment: line.quantity }, costPrice: line.unitCost },
            create: {
              productId: line.orderedItem.productId,
              warehouseId: order.warehouseId,
              batchNumber: line.batchNumber,
              expiryDate: line.expiryDate,
              quantity: line.quantity,
              costPrice: line.unitCost,
            },
          });
          batchId = batch.id;
        }

        await this.inventory.postStockMovement(tx, {
          warehouseId: order.warehouseId,
          productId: line.orderedItem.productId,
          batchId,
          type: StockMovementType.PURCHASE_IN,
          quantityDelta: line.quantity,
          unitCost: line.unitCost,
          referenceType: 'PURCHASE_INVOICE',
          referenceId: invoice.id,
          notes: `Received against ${order.orderNumber}`,
          createdBy: userId,
        });
      }

      // Increase the supplier payable by the unpaid received amount
      if (unpaid.gt(0)) {
        await tx.supplier.update({
          where: { id: order.supplierId },
          data: { balance: { increment: unpaid } },
        });
      }

      // Recognize the received inventory, tax receivable, cash, and payable
      await this.accounting.postSystemEntry(tx, {
        branchId: order.branchId,
        referenceType: 'PURCHASE_INVOICE',
        referenceId: invoice.id,
        description: `Purchase receipt ${invoice.invoiceNumber}`,
        createdBy: userId,
        lines: [
          { role: 'INVENTORY', debit: subtotal.minus(discount), credit: 0 },
          { role: 'TAX_RECEIVABLE', debit: taxTotal, credit: 0 },
          { role: 'CASH', debit: 0, credit: paidAmount },
          { role: 'ACCOUNTS_PAYABLE', debit: 0, credit: unpaid },
        ],
      });

      // Derive the new order status from the persisted received quantities
      const orderItems = await tx.purchaseOrderItem.findMany({
        where: { purchaseOrderId: order.id },
        select: { orderedQuantity: true, receivedQuantity: true },
      });
      const fullyReceived = orderItems.every((item) =>
        item.receivedQuantity.gte(item.orderedQuantity),
      );
      const purchaseOrder = await tx.purchaseOrder.update({
        where: { id: order.id },
        data: {
          status: fullyReceived
            ? PurchaseOrderStatus.RECEIVED
            : PurchaseOrderStatus.PARTIALLY_RECEIVED,
        },
        include: {
          supplier: true,
          warehouse: true,
          items: { include: { product: true } },
          invoices: { orderBy: { createdAt: 'desc' } },
        },
      });

      // Return the advanced order together with the generated invoice
      return { purchaseOrder, invoice };
    });
  }

  /**
   * Creates a partial or full purchase return against an existing purchase invoice.
   * Each returned line is capped by the original quantity minus prior returns and
   * stock is deducted batch-aware through the shared FEFO ledger primitive.
   */
  async returnPurchase(userId: string, originalId: string, dto: ReturnPurchaseDto = {}) {
    // Load the original purchase invoice and its lines
    const original = await this.prisma.purchaseInvoice.findUnique({
      where: { id: originalId },
      include: { items: true },
    });
    if (!original || original.isReturn) {
      throw new NotFoundException('Original purchase invoice not found');
    }
    if (original.items.length === 0) {
      throw new BadRequestException('Original purchase invoice has no lines to return');
    }

    // Sum quantities already returned against this invoice, per product
    const priorReturnItems = await this.prisma.purchaseInvoiceItem.findMany({
      where: { purchaseInvoice: { is: { originalId: original.id, isReturn: true } } },
      select: { productId: true, quantity: true },
    });
    const priorReturned = new Map<string, Prisma.Decimal>();
    for (const item of priorReturnItems) {
      priorReturned.set(
        item.productId,
        (priorReturned.get(item.productId) ?? new Prisma.Decimal(0)).plus(item.quantity),
      );
    }

    // Aggregate original quantities per product for cap validation
    const originalTotals = new Map<string, Prisma.Decimal>();
    for (const item of original.items) {
      originalTotals.set(
        item.productId,
        (originalTotals.get(item.productId) ?? new Prisma.Decimal(0)).plus(item.quantity),
      );
    }

    // Resolve requested return quantities, defaulting to every remaining unit
    const requested = new Map<string, Prisma.Decimal>();
    if (dto.items && dto.items.length > 0) {
      for (const input of dto.items) {
        if (!input.productId) {
          throw new BadRequestException('Each return line requires a productId');
        }
        if (!originalTotals.has(input.productId)) {
          throw new BadRequestException('Return product is not present on the original invoice');
        }
        const quantity = new Prisma.Decimal(input.quantity);
        if (quantity.lte(0)) {
          throw new BadRequestException('Return quantity must be positive');
        }
        requested.set(
          input.productId,
          (requested.get(input.productId) ?? new Prisma.Decimal(0)).plus(quantity),
        );
      }
    } else {
      // Full return of every remaining unit
      for (const [productId, total] of originalTotals.entries()) {
        const remaining = total.minus(priorReturned.get(productId) ?? new Prisma.Decimal(0));
        if (remaining.gt(0)) {
          requested.set(productId, remaining);
        }
      }
    }

    // Reject any line that exceeds the remaining returnable quantity
    for (const [productId, quantity] of requested.entries()) {
      const remaining = (originalTotals.get(productId) ?? new Prisma.Decimal(0)).minus(
        priorReturned.get(productId) ?? new Prisma.Decimal(0),
      );
      if (quantity.gt(remaining)) {
        throw new BadRequestException(
          `OVER_RETURN: product ${productId} requested ${quantity.toString()} exceeds remaining ${remaining.toString()}`,
        );
      }
    }

    // Allocate the requested quantities across the original invoice lines in order
    const remainingRequest = new Map(requested);
    const returnLines: {
      productId: string;
      unitId: string;
      batchNumber: string | null;
      expiryDate: Date | null;
      quantity: Prisma.Decimal;
      unitCost: Prisma.Decimal;
      taxAmount: Prisma.Decimal;
      totalAmount: Prisma.Decimal;
    }[] = [];
    let subtotal = new Prisma.Decimal(0);
    let taxTotal = new Prisma.Decimal(0);
    for (const item of original.items) {
      const needed = remainingRequest.get(item.productId) ?? new Prisma.Decimal(0);
      if (needed.lte(0)) continue;
      const take = needed.lt(item.quantity) ? needed : item.quantity;
      const taxAmount = item.quantity.gt(0)
        ? item.taxAmount.mul(take).div(item.quantity).toDecimalPlaces(4)
        : new Prisma.Decimal(0);
      const totalAmount = take.mul(item.unitCost).plus(taxAmount);
      subtotal = subtotal.plus(take.mul(item.unitCost));
      taxTotal = taxTotal.plus(taxAmount);
      remainingRequest.set(item.productId, needed.minus(take));
      returnLines.push({
        productId: item.productId,
        unitId: item.unitId,
        batchNumber: item.batchNumber,
        expiryDate: item.expiryDate,
        quantity: take,
        unitCost: item.unitCost,
        taxAmount,
        totalAmount,
      });
    }

    // A funded request can never produce zero lines
    if (returnLines.length === 0) {
      throw new BadRequestException('Nothing remains to return for this invoice');
    }

    // Total value of the actual returned lines
    const totalAmount = subtotal.plus(taxTotal);

    // Generate a unique purchase return number
    const returnNumber = `PRET-${Date.now()}-${Math.floor(1000 + Math.random() * 9000)}`;

    // Execute return creation, stock deduction, and supplier balance adjustment atomically
    return this.prisma.$transaction(async (tx) => {
      // Insert the return invoice linked to the original
      const ret = await tx.purchaseInvoice.create({
        data: {
          branchId: original.branchId,
          warehouseId: original.warehouseId,
          supplierId: original.supplierId,
          invoiceNumber: returnNumber,
          isReturn: true,
          originalId: original.id,
          subtotal,
          discountAmount: new Prisma.Decimal(0),
          taxAmount: taxTotal,
          totalAmount,
          paidAmount: new Prisma.Decimal(0),
          status: InvoiceStatus.RETURNED,
          notes: dto.notes,
          createdBy: userId,
          items: { create: returnLines },
        },
        include: { items: true },
      });

      // Deduct returned stock batch-aware, preferring the original batch when known
      for (const line of returnLines) {
        let preferredBatchId: string | null = null;
        if (line.batchNumber) {
          const batch = await tx.batch.findUnique({
            where: {
              productId_warehouseId_batchNumber: {
                productId: line.productId,
                warehouseId: original.warehouseId,
                batchNumber: line.batchNumber,
              },
            },
            select: { id: true },
          });
          preferredBatchId = batch?.id ?? null;
        }

        await this.inventory.issueStockFefo(tx, {
          warehouseId: original.warehouseId,
          productId: line.productId,
          quantity: line.quantity,
          preferredBatchId,
          type: StockMovementType.PURCHASE_RETURN_OUT,
          referenceType: 'PURCHASE_RETURN',
          referenceId: ret.id,
          notes: dto.notes,
          createdBy: userId,
        });
      }

      // Reduce the supplier payable by the actual returned value
      if (totalAmount.gt(0)) {
        await tx.supplier.update({
          where: { id: original.supplierId },
          data: { balance: { decrement: totalAmount } },
        });
      }

      // Reverse the returned inventory, tax receivable, and supplier payable
      await this.accounting.postSystemEntry(tx, {
        branchId: original.branchId,
        referenceType: 'PURCHASE_RETURN',
        referenceId: ret.id,
        description: `Purchase return ${ret.invoiceNumber}`,
        createdBy: userId,
        lines: [
          { role: 'ACCOUNTS_PAYABLE', debit: totalAmount, credit: 0 },
          { role: 'INVENTORY', debit: 0, credit: subtotal },
          { role: 'TAX_RECEIVABLE', debit: 0, credit: taxTotal },
        ],
      });

      // Return the created purchase return invoice with product details
      return tx.purchaseInvoice.findUnique({
        where: { id: ret.id },
        include: { items: { include: { product: true } }, supplier: true },
      });
    });
  }

  /**
   * Applies a guarded purchase order status transition with optimistic concurrency.
   */
  private async transitionPurchaseOrder(
    companyId: string,
    id: string,
    next: PurchaseOrderStatus,
    data: Prisma.PurchaseOrderUpdateManyMutationInput = {},
  ) {
    // Read the current status inside the company scope
    const order = await this.prisma.purchaseOrder.findFirst({
      where: { id, companyId },
      select: { status: true },
    });
    if (!order) {
      throw new NotFoundException('Purchase order not found');
    }

    // Reject transitions outside the legal state machine
    this.assertTransition(order.status, next);

    // Claim the transition only while the status is unchanged
    const updated = await this.prisma.purchaseOrder.updateMany({
      where: { id, companyId, status: order.status },
      data: { ...data, status: next },
    });
    if (updated.count === 0) {
      throw new BadRequestException('Purchase order was modified concurrently, please retry');
    }

    // Return the reloaded order with its aggregates
    return this.getPurchaseOrder(companyId, id);
  }

  /**
   * Ensures a purchase order transition is legal for the current status.
   */
  private assertTransition(current: PurchaseOrderStatus, next: PurchaseOrderStatus) {
    const allowed = PURCHASE_ORDER_TRANSITIONS[current] ?? [];
    if (!allowed.includes(next)) {
      throw new BadRequestException(
        `INVALID_PURCHASE_ORDER_TRANSITION: cannot move from ${current} to ${next}`,
      );
    }
  }

  /**
   * Derives the invoice payment status from paid and total amounts.
   */
  private resolveInvoiceStatus(paidAmount: Prisma.Decimal, totalAmount: Prisma.Decimal) {
    // Fully paid / partially paid / posted on credit
    return paidAmount.gte(totalAmount)
      ? InvoiceStatus.PAID
      : paidAmount.gt(0)
        ? InvoiceStatus.PARTIAL
        : InvoiceStatus.POSTED;
  }
}
