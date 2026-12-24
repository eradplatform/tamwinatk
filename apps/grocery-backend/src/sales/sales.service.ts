import { BadRequestException, Injectable, NotFoundException } from '@nestjs/common';
import { CustomerTransactionType, InvoiceStatus, Prisma, StockMovementType } from '@prisma/client';
import { AccountingService } from '../accounting/accounting.service';
import { CustomersService } from '../customers/customers.service';
import { InventoryService } from '../inventory/inventory.service';
import { PrismaService } from '../prisma/prisma.service';
import { CreateSaleDto, ResumeHeldSaleDto, ReturnSaleDto } from './dto/sales.dto';

/**
 * Ordered batch allocation reconstructed from the immutable SALE_OUT ledger of an
 * invoice. Returns and cancellations restore stock into exactly these batches.
 */
interface SaleAllocation {
  // Batch UUID, or null when the original issue was untracked
  batchId: string | null;
  // Positive quantity originally issued from this batch
  quantity: Prisma.Decimal;
  // Unit cost recorded on the original outward movement
  unitCost: Prisma.Decimal;
}

/**
 * Service handling POS checkout, held carts, idempotent offline invoice ingestion,
 * split payments, customer credit balances, cancellations, and sales returns.
 */
@Injectable()
export class SalesService {
  /**
   * Injects PrismaService for transactional invoice operations, InventoryService
   * for centralized FEFO ledger writes, CustomersService for credit/loyalty ledger,
   * and AccountingService for balanced business-flow journal postings.
   */
  constructor(
    private readonly prisma: PrismaService,
    private readonly inventoryService: InventoryService,
    private readonly customersService: CustomersService,
    private readonly accountingService: AccountingService,
  ) {}

  /**
   * Lists paginated sales invoices (posted or held) scoped to the company and,
   * optionally, a single branch.
   */
  async listSales(
    companyId: string,
    branchId?: string,
    isHeld = false,
    page = 1,
    limit = 25,
  ) {
    // Always scope to the company's branches; optionally narrow to one branch
    const where: any = {
      isHeld,
      branch: { companyId, ...(branchId ? { id: branchId } : {}) },
    };

    // Fetch invoice page with line items, payments, and customer info concurrently with total count
    const [items, total] = await Promise.all([
      this.prisma.salesInvoice.findMany({
        where,
        include: { items: { include: { product: true } }, payments: true, customer: true },
        skip: (page - 1) * limit,
        take: limit,
        orderBy: { createdAt: 'desc' },
      }),
      this.prisma.salesInvoice.count({ where }),
    ]);

    // Return paginated invoice list
    return { items, total, page, limit };
  }

  /**
   * Creates a posted or held POS sale inside a single ACID transaction:
   * enforces idempotency, calculates Decimal totals, records StockMovement deltas,
   * updates StockBalance, and increments customer receivable balance when underpaid.
   */
  async createSale(userId: string, dto: CreateSaleDto) {
    // Reject empty carts before starting any database work
    if (!dto.items || dto.items.length === 0) {
      throw new BadRequestException('Sale must contain at least one item');
    }

    // 1. Idempotency check: return cached invoice if this idempotencyKey was already processed
    if (dto.idempotencyKey) {
      const existing = await this.prisma.salesInvoice.findUnique({
        where: { idempotencyKey: dto.idempotencyKey },
        include: { items: true, payments: true },
      });
      if (existing) {
        return existing;
      }
    }

    // 2. Initialize exact Decimal accumulators for financial calculations
    let subtotal = new Prisma.Decimal(0);
    let itemDiscounts = new Prisma.Decimal(0);
    let taxAmount = new Prisma.Decimal(0);

    // Compute per-line amounts and aggregate invoice totals
    const preparedItems = dto.items.map((item) => {
      const qty = new Prisma.Decimal(item.quantity);
      const price = new Prisma.Decimal(item.unitPrice);
      const disc = new Prisma.Decimal(item.discountAmount ?? '0');
      const tax = new Prisma.Decimal(item.taxAmount ?? '0');

      // Line subtotal = qty * unitPrice
      const lineSubtotal = qty.mul(price);
      // Line net total = subtotal - discount + tax
      const lineTotal = lineSubtotal.minus(disc).plus(tax);

      subtotal = subtotal.plus(lineSubtotal);
      itemDiscounts = itemDiscounts.plus(disc);
      taxAmount = taxAmount.plus(tax);

      return {
        productId: item.productId,
        unitId: item.unitId,
        batchId: item.batchId,
        quantity: qty,
        unitPrice: price,
        discountAmount: disc,
        taxAmount: tax,
        totalAmount: lineTotal,
      };
    });

    // Combine item-level discounts with cart-level discount
    const cartDiscount = new Prisma.Decimal(dto.cartDiscountAmount ?? '0');
    const totalDiscount = itemDiscounts.plus(cartDiscount);
    // Final invoice grand total
    const totalAmount = subtotal.minus(totalDiscount).plus(taxAmount);

    // Tally split payments into cash/card/wallet paid total vs. credit allocation
    const payments = dto.payments ?? [];
    let paidAmount = new Prisma.Decimal(0);
    let creditAmount = new Prisma.Decimal(0);

    for (const p of payments) {
      const amt = new Prisma.Decimal(p.amount);
      if (p.method === 'CREDIT') {
        creditAmount = creditAmount.plus(amt);
      } else {
        paidAmount = paidAmount.plus(amt);
      }
    }

    // Determine held draft flag and remaining customer balance due
    const isHeld = dto.isHeld ?? false;
    const balanceDue = totalAmount.minus(paidAmount);

    // Require an attached customer whenever a posted sale leaves an unpaid or credit balance
    if (!isHeld && (balanceDue.gt(0) || creditAmount.gt(0)) && !dto.customerId) {
      throw new BadRequestException('Customer is required for credit or partially paid sales');
    }

    // Derive invoice lifecycle status from held flag and payment coverage
    const status: InvoiceStatus = isHeld
      ? InvoiceStatus.DRAFT
      : paidAmount.gte(totalAmount)
        ? InvoiceStatus.PAID
        : paidAmount.gt(0)
          ? InvoiceStatus.PARTIAL
          : InvoiceStatus.POSTED;

    // Preserve offline invoice number or generate a unique timestamped number
    const invoiceNumber =
      dto.invoiceNumber || `INV-${Date.now()}-${Math.floor(1000 + Math.random() * 9000)}`;

    // 3. Atomic transaction: persist Invoice, Items, Payments, StockMovements, StockBalances, and Customer Balance
    return this.prisma.$transaction(async (tx) => {
      // Insert invoice header with nested line items and split payment rows
      const invoice = await tx.salesInvoice.create({
        data: {
          branchId: dto.branchId,
          warehouseId: dto.warehouseId,
          cashShiftId: dto.cashShiftId,
          customerId: dto.customerId,
          invoiceNumber,
          isReturn: false,
          subtotal,
          discountAmount: totalDiscount,
          taxAmount,
          totalAmount,
          paidAmount,
          status,
          isHeld,
          idempotencyKey: dto.idempotencyKey,
          deviceId: dto.deviceId,
          createdBy: userId,
          items: { create: preparedItems },
          payments: {
            create: payments.map((p) => ({
              method: p.method,
              amount: new Prisma.Decimal(p.amount),
              referenceNo: p.referenceNo,
            })),
          },
        },
        include: { items: true, payments: true },
      });

      // Only deduct inventory, update receivables, and post the GL for posted sales
      if (!isHeld) {
        // Accumulate the exact batch-valued cost of every issued unit
        let costOfGoodsSold = new Prisma.Decimal(0);
        for (const item of preparedItems) {
          // Deduct stock via FEFO; posts one SALE_OUT movement per batch allocation
          const allocations = await this.inventoryService.issueStockFefo(tx, {
            warehouseId: dto.warehouseId,
            productId: item.productId,
            quantity: item.quantity,
            preferredBatchId: item.batchId,
            type: StockMovementType.SALE_OUT,
            referenceType: 'SALES_INVOICE',
            referenceId: invoice.id,
            createdBy: userId,
          });
          for (const allocation of allocations) {
            costOfGoodsSold = costOfGoodsSold.plus(
              allocation.quantity.mul(allocation.unitCost),
            );
          }
        }

        // Increase customer's receivable (with credit-limit check) and write the ledger row
        if (dto.customerId && balanceDue.gt(0)) {
          await this.customersService.applyBalanceChange(tx, {
            customerId: dto.customerId,
            amount: balanceDue,
            type: CustomerTransactionType.SALE_CREDIT,
            referenceType: 'SALES_INVOICE',
            referenceId: invoice.id,
            createdBy: userId,
            enforceCreditLimit: true,
          });
        }

        // Recognize revenue, cash/receivable, and COGS/inventory in the general ledger
        const cashReceived = paidAmount.gt(totalAmount) ? totalAmount : paidAmount;
        const receivable = totalAmount.minus(cashReceived);
        await this.accountingService.postSystemEntry(tx, {
          branchId: dto.branchId,
          referenceType: 'SALES_INVOICE',
          referenceId: invoice.id,
          description: `Sale ${invoice.invoiceNumber}`,
          createdBy: userId,
          lines: [
            { role: 'CASH', debit: cashReceived, credit: 0 },
            { role: 'ACCOUNTS_RECEIVABLE', debit: receivable, credit: 0 },
            { role: 'SALES_REVENUE', debit: 0, credit: totalAmount },
            { role: 'COGS', debit: costOfGoodsSold, credit: 0 },
            { role: 'INVENTORY', debit: 0, credit: costOfGoodsSold },
          ],
        });
      }

      // Return created invoice aggregate
      return invoice;
    });
  }

  /**
   * Resumes a held POS cart and posts it as a real sale inside one transaction.
   * The held -> posted claim is atomic, so concurrent resumes issue stock exactly
   * once; later attempts simply return the already-posted invoice.
   */
  async resumeHeldSale(userId: string, invoiceId: string, dto: ResumeHeldSaleDto = {}) {
    // Load the held cart with its planned lines, payments, and customer
    const held = await this.prisma.salesInvoice.findUnique({
      where: { id: invoiceId },
      include: { items: true, payments: true },
    });
    if (!held) {
      throw new NotFoundException('Held sale not found');
    }
    // A cancelled cart can never be resumed
    if (held.status === InvoiceStatus.CANCELLED) {
      throw new BadRequestException('Cannot resume a cancelled sale');
    }
    // Already posted carts are returned unchanged to keep resume idempotent
    if (!held.isHeld) {
      return held;
    }

    // Reuse the held payments unless the caller supplies a replacement set
    const effectivePayments =
      dto.payments !== undefined
        ? dto.payments.map((p) => ({
            method: p.method,
            amount: new Prisma.Decimal(p.amount),
            referenceNo: p.referenceNo,
          }))
        : held.payments.map((p) => ({
            method: p.method,
            amount: new Prisma.Decimal(p.amount),
            referenceNo: p.referenceNo ?? undefined,
          }));

    // Tally non-credit tender and credit allocation exactly like checkout
    let paidAmount = new Prisma.Decimal(0);
    let creditAmount = new Prisma.Decimal(0);
    for (const payment of effectivePayments) {
      if (payment.method === 'CREDIT') {
        creditAmount = creditAmount.plus(payment.amount);
      } else {
        paidAmount = paidAmount.plus(payment.amount);
      }
    }

    // Resolve the customer from the override or the held cart
    const customerId = dto.customerId ?? held.customerId ?? undefined;
    // Outstanding balance includes any credit allocation
    const balanceDue = held.totalAmount.minus(paidAmount);
    if ((balanceDue.gt(0) || creditAmount.gt(0)) && !customerId) {
      throw new BadRequestException('Customer is required for credit or partially paid sales');
    }

    // Derive the posted lifecycle status from payment coverage
    const status: InvoiceStatus = paidAmount.gte(held.totalAmount)
      ? InvoiceStatus.PAID
      : paidAmount.gt(0)
        ? InvoiceStatus.PARTIAL
        : InvoiceStatus.POSTED;

    // Execute the claim, payment replacement, stock issue, and receivable update atomically
    return this.prisma.$transaction(async (tx) => {
      // Atomically flip isHeld so only one concurrent resume can post the cart
      const claimed = await tx.salesInvoice.updateMany({
        where: { id: invoiceId, isHeld: true },
        data: { isHeld: false },
      });
      if (claimed.count === 0) {
        // Another request already resumed this cart; return the posted invoice
        return tx.salesInvoice.findUnique({
          where: { id: invoiceId },
          include: { items: true, payments: true, customer: true },
        });
      }

      // Persist replacement payments (when supplied) and the posted financial state
      await tx.salesInvoice.update({
        where: { id: invoiceId },
        data: {
          status,
          paidAmount,
          customerId,
          cashShiftId: dto.cashShiftId ?? held.cashShiftId,
          ...(dto.payments !== undefined
            ? {
                payments: {
                  deleteMany: {},
                  create: effectivePayments.map((p) => ({
                    method: p.method,
                    amount: p.amount,
                    referenceNo: p.referenceNo,
                  })),
                },
              }
            : {}),
        },
      });

      // Issue stock once for every planned line using the shared FEFO primitive
      let costOfGoodsSold = new Prisma.Decimal(0);
      for (const item of held.items) {
        const allocations = await this.inventoryService.issueStockFefo(tx, {
          warehouseId: held.warehouseId,
          productId: item.productId,
          quantity: item.quantity,
          preferredBatchId: item.batchId,
          type: StockMovementType.SALE_OUT,
          referenceType: 'SALES_INVOICE',
          referenceId: held.id,
          notes: 'Held sale resumed',
          createdBy: userId,
        });
        for (const allocation of allocations) {
          costOfGoodsSold = costOfGoodsSold.plus(
            allocation.quantity.mul(allocation.unitCost),
          );
        }
      }

      // Increase the customer's receivable (with credit-limit check) and write the ledger row
      if (customerId && balanceDue.gt(0)) {
        await this.customersService.applyBalanceChange(tx, {
          customerId,
          amount: balanceDue,
          type: CustomerTransactionType.SALE_CREDIT,
          referenceType: 'SALES_INVOICE',
          referenceId: held.id,
          notes: 'Held sale resumed',
          createdBy: userId,
          enforceCreditLimit: true,
        });
      }

      // Post the resumed sale to the general ledger exactly once
      const cashReceived = paidAmount.gt(held.totalAmount) ? held.totalAmount : paidAmount;
      const receivable = held.totalAmount.minus(cashReceived);
      await this.accountingService.postSystemEntry(tx, {
        branchId: held.branchId,
        referenceType: 'SALES_INVOICE',
        referenceId: held.id,
        description: `Sale ${held.invoiceNumber ?? held.id}`,
        createdBy: userId,
        lines: [
          { role: 'CASH', debit: cashReceived, credit: 0 },
          { role: 'ACCOUNTS_RECEIVABLE', debit: receivable, credit: 0 },
          { role: 'SALES_REVENUE', debit: 0, credit: held.totalAmount },
          { role: 'COGS', debit: costOfGoodsSold, credit: 0 },
          { role: 'INVENTORY', debit: 0, credit: costOfGoodsSold },
        ],
      });

      // Return the fully posted invoice aggregate
      return tx.salesInvoice.findUnique({
        where: { id: invoiceId },
        include: { items: true, payments: true, customer: true },
      });
    });
  }

  /**
   * Cancels a posted or held sales invoice exactly once: restores only the still
   * unreturned stock, reverses the remaining receivable, and marks it CANCELLED.
   */
  async cancelSale(userId: string, invoiceId: string) {
    // Load the invoice with its sold lines, payments, and customer
    const invoice = await this.prisma.salesInvoice.findUnique({
      where: { id: invoiceId },
      include: { items: true, payments: true, customer: true },
    });
    if (!invoice) {
      throw new NotFoundException('Sales invoice not found');
    }
    // Return invoices are financial reversals already; they cannot be cancelled as sales
    if (invoice.isReturn) {
      throw new BadRequestException('Return invoices cannot be cancelled');
    }
    // Repeated cancellation is idempotent and must not reverse stock twice
    if (invoice.status === InvoiceStatus.CANCELLED) {
      return invoice;
    }

    // Serializable isolation protects the one-shot claim and return caps under races
    return this.prisma.$transaction(
      async (tx) => {
        // Atomically claim the invoice; a concurrent cancel makes this a no-op
        const claimed = await tx.salesInvoice.updateMany({
          where: { id: invoiceId, status: { not: InvoiceStatus.CANCELLED } },
          data: { status: InvoiceStatus.CANCELLED, isHeld: false },
        });
        if (claimed.count === 0) {
          return tx.salesInvoice.findUnique({
            where: { id: invoiceId },
            include: { items: true, payments: true, customer: true },
          });
        }

        // Held carts never issued stock or created a receivable, so there is nothing to reverse
        if (!invoice.isHeld) {
          // Re-read prior returns to avoid double-restoring already returned units
          const priorReturns = await tx.salesInvoice.findMany({
            where: {
              originalId: invoice.id,
              isReturn: true,
              status: { not: InvoiceStatus.CANCELLED },
            },
            include: { items: true },
          });
          const priorReturned = this.sumReturnedQuantities(priorReturns);
          const priorReturnedValue = priorReturns.reduce(
            (sum, returned) => sum.plus(returned.totalAmount),
            new Prisma.Decimal(0),
          );

          // Reconstruct the original batch allocation from the immutable sale ledger
          const allocations = await this.loadSaleAllocations(tx, invoice.id);
          // Accumulate the exact batch-valued cost being returned to inventory
          let restoredCost = new Prisma.Decimal(0);

          // Restore only the units that were sold and not already returned
          for (const productId of new Set(invoice.items.map((item) => item.productId))) {
            const soldTotal = this.sumItemQuantities(invoice.items, productId);
            const restored = priorReturned.get(productId) ?? new Prisma.Decimal(0);
            const remaining = soldTotal.minus(restored);
            if (remaining.lte(0)) continue;

            // Fall back to the first original line's batch/price when the ledger is incomplete
            const line = invoice.items.find((item) => item.productId === productId)!;
            const slices = this.restoreSlices(
              allocations.get(productId) ?? [],
              restored,
              remaining,
              line.batchId,
              line.unitPrice,
            );
            for (const slice of slices) {
              await this.inventoryService.restoreStock(tx, {
                warehouseId: invoice.warehouseId,
                productId,
                batchId: slice.batchId,
                quantity: slice.quantity,
                unitCost: slice.unitCost,
                type: StockMovementType.SALE_RETURN_IN,
                referenceType: 'SALES_CANCEL',
                referenceId: invoice.id,
                notes: 'Sale cancelled',
                createdBy: userId,
              });
              restoredCost = restoredCost.plus(slice.quantity.mul(slice.unitCost));
            }
          }

          // Reverse only the receivable that is still outstanding on this invoice
          const outstanding = invoice.totalAmount
            .minus(invoice.paidAmount)
            .minus(priorReturnedValue);
          if (invoice.customerId && outstanding.gt(0)) {
            await this.customersService.applyBalanceChange(tx, {
              customerId: invoice.customerId,
              amount: outstanding.neg(),
              type: CustomerTransactionType.CANCELLATION_REVERSAL,
              referenceType: 'SALES_INVOICE',
              referenceId: invoice.id,
              notes: 'Sale cancelled',
              createdBy: userId,
            });
          }

          // Reverse the remaining revenue and the inventory/COGS still on the books
          const remainingRevenue = invoice.totalAmount.minus(priorReturnedValue);
          if (remainingRevenue.gt(0)) {
            // Positive outstanding reduces AR; negative outstanding restores customer credit
            const receivableCredit = outstanding.gt(0) ? outstanding : new Prisma.Decimal(0);
            const receivableDebit = outstanding.lt(0) ? outstanding.neg() : new Prisma.Decimal(0);
            const cashRefund = remainingRevenue.minus(receivableCredit).plus(receivableDebit);
            await this.accountingService.postSystemEntry(tx, {
              branchId: invoice.branchId,
              referenceType: 'SALES_CANCEL',
              referenceId: invoice.id,
              description: `Sale cancelled ${invoice.invoiceNumber ?? invoice.id}`,
              createdBy: userId,
              lines: [
                { role: 'SALES_REVENUE', debit: remainingRevenue, credit: 0 },
                { role: 'ACCOUNTS_RECEIVABLE', debit: receivableDebit, credit: receivableCredit },
                { role: 'CASH', debit: 0, credit: cashRefund },
                { role: 'INVENTORY', debit: restoredCost, credit: 0 },
                { role: 'COGS', debit: 0, credit: restoredCost },
              ],
            });
          }
        }

        // Return the cancelled invoice aggregate
        return tx.salesInvoice.findUnique({
          where: { id: invoiceId },
          include: { items: true, payments: true, customer: true },
        });
      },
      { isolationLevel: Prisma.TransactionIsolationLevel.Serializable },
    );
  }

  /**
   * Processes a full or partial sales return against a posted invoice. Quantities
   * are capped per product against the original sold quantity minus prior returns,
   * refunds reuse original line pricing, and stock is restored batch-aware.
   */
  async returnSale(userId: string, originalInvoiceId: string, dto: ReturnSaleDto) {
    // Reject empty return requests before any database work
    if (!dto.items || dto.items.length === 0) {
      throw new BadRequestException('Return must contain at least one item');
    }

    // Load the original invoice and its sold lines
    const original = await this.prisma.salesInvoice.findUnique({
      where: { id: originalInvoiceId },
      include: { items: true },
    });
    if (!original || original.isHeld || original.isReturn) {
      throw new NotFoundException('Original posted sales invoice not found');
    }
    if (original.status === InvoiceStatus.CANCELLED) {
      throw new BadRequestException('Cannot return items against a cancelled sale');
    }
    if (original.items.length === 0) {
      throw new BadRequestException('Original sales invoice has no lines to return');
    }
    if (dto.refundMethod === 'CREDIT' && !original.customerId) {
      throw new BadRequestException('Credit refunds require an invoice customer');
    }

    // Serializable isolation keeps concurrent returns from exceeding the quantity cap
    return this.prisma.$transaction(
      async (tx) => {
        // Sum quantities already returned against this invoice, per product
        const priorReturns = await tx.salesInvoice.findMany({
          where: {
            originalId: original.id,
            isReturn: true,
            status: { not: InvoiceStatus.CANCELLED },
          },
          include: { items: true },
        });
        const priorReturned = this.sumReturnedQuantities(priorReturns);

        // Aggregate original quantities per product for cap validation
        const originalTotals = new Map<string, Prisma.Decimal>();
        for (const item of original.items) {
          originalTotals.set(
            item.productId,
            (originalTotals.get(item.productId) ?? new Prisma.Decimal(0)).plus(item.quantity),
          );
        }

        // Aggregate and validate the requested quantities per product
        const requested = new Map<string, Prisma.Decimal>();
        for (const input of dto.items) {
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

        // Reject any product whose cumulative returns would exceed the sold quantity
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

        // Allocate returned quantities across original lines using original pricing
        const returnLines: {
          productId: string;
          unitId: string;
          batchId: string | null;
          quantity: Prisma.Decimal;
          unitPrice: Prisma.Decimal;
          discountAmount: Prisma.Decimal;
          taxAmount: Prisma.Decimal;
          totalAmount: Prisma.Decimal;
        }[] = [];
        let subtotal = new Prisma.Decimal(0);
        let discountTotal = new Prisma.Decimal(0);
        let taxTotal = new Prisma.Decimal(0);

        for (const [productId, quantity] of requested.entries()) {
          // Prior returns consumed the earliest original lines first
          const offset = priorReturned.get(productId) ?? new Prisma.Decimal(0);
          const productLines = original.items
            .filter((line) => line.productId === productId)
            .sort((a, b) => a.id.localeCompare(b.id));
          let cursor = new Prisma.Decimal(0);
          const end = offset.plus(quantity);

          for (const line of productLines) {
            if (cursor.gte(end)) break;
            const lineEnd = cursor.plus(line.quantity);
            const start = offset.gt(cursor) ? offset : cursor;
            const stop = end.lt(lineEnd) ? end : lineEnd;
            const take = stop.minus(start);
            if (take.gt(0)) {
              // Proportional split keeps line discount/tax aligned with the original line
              const ratio = line.quantity.gt(0)
                ? take.div(line.quantity)
                : new Prisma.Decimal(0);
              const lineSubtotal = line.unitPrice.mul(take);
              const lineDiscount = line.discountAmount.mul(ratio).toDecimalPlaces(4);
              const lineTax = line.taxAmount.mul(ratio).toDecimalPlaces(4);
              const lineTotal = lineSubtotal.minus(lineDiscount).plus(lineTax);
              subtotal = subtotal.plus(lineSubtotal);
              discountTotal = discountTotal.plus(lineDiscount);
              taxTotal = taxTotal.plus(lineTax);
              returnLines.push({
                productId,
                unitId: line.unitId,
                batchId: line.batchId,
                quantity: take,
                unitPrice: line.unitPrice,
                discountAmount: lineDiscount,
                taxAmount: lineTax,
                totalAmount: lineTotal,
              });
            }
            cursor = lineEnd;
          }
        }

        if (returnLines.length === 0) {
          throw new BadRequestException('Nothing remains to return for this invoice');
        }

        // Total refund value derived from the original line pricing
        const totalRefund = subtotal.minus(discountTotal).plus(taxTotal);

        // Generate a unique return invoice number
        const returnNumber = `RET-${Date.now()}-${Math.floor(1000 + Math.random() * 9000)}`;

        // Persist the immutable return invoice linked to the original sale
        const returnInvoice = await tx.salesInvoice.create({
          data: {
            branchId: original.branchId,
            warehouseId: original.warehouseId,
            cashShiftId: dto.cashShiftId ?? original.cashShiftId,
            customerId: original.customerId,
            invoiceNumber: returnNumber,
            isReturn: true,
            originalId: original.id,
            subtotal,
            discountAmount: discountTotal,
            taxAmount: taxTotal,
            totalAmount: totalRefund,
            paidAmount: totalRefund,
            status: InvoiceStatus.RETURNED,
            isHeld: false,
            createdBy: userId,
            items: { create: returnLines },
            payments: {
              create: [{ method: dto.refundMethod, amount: totalRefund }],
            },
          },
          include: { items: true, payments: true },
        });

        // Reconstruct original batch allocations from the immutable SALE_OUT ledger
        const allocations = await this.loadSaleAllocations(tx, original.id);
        // Accumulate the exact batch-valued cost being returned to inventory
        let returnedCost = new Prisma.Decimal(0);

        // Restore returned stock batch-aware, offsetting quantities already returned
        for (const [productId, quantity] of requested.entries()) {
          const offset = priorReturned.get(productId) ?? new Prisma.Decimal(0);
          const line = original.items.find((item) => item.productId === productId)!;
          const slices = this.restoreSlices(
            allocations.get(productId) ?? [],
            offset,
            quantity,
            line.batchId,
            line.unitPrice,
          );
          for (const slice of slices) {
            await this.inventoryService.restoreStock(tx, {
              warehouseId: original.warehouseId,
              productId,
              batchId: slice.batchId,
              quantity: slice.quantity,
              unitCost: slice.unitCost,
              type: StockMovementType.SALE_RETURN_IN,
              referenceType: 'SALES_RETURN',
              referenceId: returnInvoice.id,
              notes: dto.reason,
              createdBy: userId,
            });
            returnedCost = returnedCost.plus(slice.quantity.mul(slice.unitCost));
          }
        }

        // Reduce the customer's receivable only for store-credit refunds, with a ledger row
        if (original.customerId && dto.refundMethod === 'CREDIT' && totalRefund.gt(0)) {
          await this.customersService.applyBalanceChange(tx, {
            customerId: original.customerId,
            amount: totalRefund.neg(),
            type: CustomerTransactionType.RETURN_CREDIT,
            referenceType: 'SALES_RETURN',
            referenceId: returnInvoice.id,
            notes: dto.reason,
            createdBy: userId,
          });
        }

        // Reverse revenue/refund and restore inventory/COGS in the general ledger
        await this.accountingService.postSystemEntry(tx, {
          branchId: original.branchId,
          referenceType: 'SALES_RETURN',
          referenceId: returnInvoice.id,
          description: `Sales return ${returnInvoice.invoiceNumber}`,
          createdBy: userId,
          lines: [
            { role: 'SALES_RETURNS', debit: totalRefund, credit: 0 },
            {
              role: dto.refundMethod === 'CREDIT' ? 'ACCOUNTS_RECEIVABLE' : 'CASH',
              debit: 0,
              credit: totalRefund,
            },
            { role: 'INVENTORY', debit: returnedCost, credit: 0 },
            { role: 'COGS', debit: 0, credit: returnedCost },
          ],
        });

        // Return the created return invoice
        return returnInvoice;
      },
      { isolationLevel: Prisma.TransactionIsolationLevel.Serializable },
    );
  }

  /**
   * Loads the immutable SALE_OUT movements for an invoice and groups the positive
   * issued quantities into ordered batch allocations per product.
   */
  private async loadSaleAllocations(
    tx: Prisma.TransactionClient,
    invoiceId: string,
  ): Promise<Map<string, SaleAllocation[]>> {
    // Outward movements are the authoritative record of which batches were consumed
    const movements = await tx.stockMovement.findMany({
      where: {
        referenceType: 'SALES_INVOICE',
        referenceId: invoiceId,
        type: StockMovementType.SALE_OUT,
      },
      orderBy: { createdAt: 'asc' },
    });

    // Group positive issued quantities by product, preserving ledger order
    const allocations = new Map<string, SaleAllocation[]>();
    for (const movement of movements) {
      const list = allocations.get(movement.productId) ?? [];
      list.push({
        batchId: movement.batchId ?? null,
        quantity: movement.quantityDelta.neg(),
        unitCost: movement.unitCost,
      });
      allocations.set(movement.productId, list);
    }
    return allocations;
  }

  /**
   * Slices the quantity range [offset, offset+quantity) out of the ordered batch
   * allocations, falling back to an untracked slice when the ledger cannot cover it.
   */
  private restoreSlices(
    allocations: SaleAllocation[],
    offset: Prisma.Decimal,
    quantity: Prisma.Decimal,
    fallbackBatchId: string | null,
    fallbackCost: Prisma.Decimal,
  ): SaleAllocation[] {
    const end = offset.plus(quantity);
    const slices: SaleAllocation[] = [];
    let cursor = new Prisma.Decimal(0);
    let covered = new Prisma.Decimal(0);

    // Walk allocations in issue order and take the overlap with the requested range
    for (const allocation of allocations) {
      if (cursor.gte(end)) break;
      const allocationEnd = cursor.plus(allocation.quantity);
      const start = offset.gt(cursor) ? offset : cursor;
      const stop = end.lt(allocationEnd) ? end : allocationEnd;
      const take = stop.minus(start);
      if (take.gt(0)) {
        slices.push({
          batchId: allocation.batchId,
          quantity: take,
          unitCost: allocation.unitCost,
        });
        covered = covered.plus(take);
      }
      cursor = allocationEnd;
    }

    // Ledger gaps (legacy invoices) fall back to the line batch/price so stock still returns
    const missing = quantity.minus(covered);
    if (missing.gt(0)) {
      slices.push({ batchId: fallbackBatchId, quantity: missing, unitCost: fallbackCost });
    }
    return slices;
  }

  /**
   * Sums prior return quantities per product.
   */
  private sumReturnedQuantities(
    returns: { items: { productId: string; quantity: Prisma.Decimal }[] }[],
  ): Map<string, Prisma.Decimal> {
    const totals = new Map<string, Prisma.Decimal>();
    for (const returned of returns) {
      for (const item of returned.items) {
        totals.set(
          item.productId,
          (totals.get(item.productId) ?? new Prisma.Decimal(0)).plus(item.quantity),
        );
      }
    }
    return totals;
  }

  /**
   * Sums the sold quantity of one product across the invoice lines.
   */
  private sumItemQuantities(
    items: { productId: string; quantity: Prisma.Decimal }[],
    productId: string,
  ): Prisma.Decimal {
    return items.reduce(
      (total, item) => (item.productId === productId ? total.plus(item.quantity) : total),
      new Prisma.Decimal(0),
    );
  }
}
