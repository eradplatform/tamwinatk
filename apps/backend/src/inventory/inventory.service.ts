import { BadRequestException, Injectable, NotFoundException } from '@nestjs/common';
import { Prisma, StockMovementType, StockTransferStatus, StocktakeStatus } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import { AdjustStockDto } from './dto/adjust-stock.dto';
import {
  CreateStocktakeDto,
  CreateTransferDto,
} from './dto/inventory-operations.dto';

/**
 * Immutable stock movement payload shared by sales, purchasing, transfers,
 * stocktakes, and manual adjustments.
 */
export interface PostStockMovementInput {
  // Warehouse receiving the delta
  warehouseId: string;
  // Product whose balance changes
  productId: string;
  // Optional batch/lot UUID when the movement is batch-specific
  batchId?: string | null;
  // Movement classification (sale, purchase, transfer, adjustment, ...)
  type: StockMovementType;
  // Signed quantity delta (positive inflow, negative outflow)
  quantityDelta: Prisma.Decimal;
  // Unit valuation cost at the time of movement
  unitCost: Prisma.Decimal;
  // Originating document type (e.g. SALES_INVOICE, STOCK_TRANSFER)
  referenceType: string;
  // Originating document UUID
  referenceId: string;
  // Optional audit note
  notes?: string | null;
  // Authenticated actor UUID
  createdBy: string;
}

/**
 * Optional filters for the immutable stock movement ledger query.
 */
export interface MovementFilter {
  // Restrict to a single warehouse UUID
  warehouseId?: string;
  // Restrict to a single product UUID
  productId?: string;
  // Restrict to one movement classification
  type?: StockMovementType;
  // Inclusive lower bound (ISO date or date-time)
  from?: string;
  // Inclusive upper bound (ISO date or date-time; date-only spans the whole day)
  to?: string;
  // Free-text match against product name/SKU, notes, or reference type
  search?: string;
  // 1-based page number
  page?: number;
  // Page size
  limit?: number;
}

/**
 * One batch (or untracked) slice consumed by a FEFO stock issue.
 */
export interface StockAllocation {
  // Batch UUID, or null when the product is not batch-tracked
  batchId: string | null;
  // Quantity consumed from this batch
  quantity: Prisma.Decimal;
  // Batch/fallback unit cost applied to the movement
  unitCost: Prisma.Decimal;
}

/**
 * Input for a FEFO stock issue that posts movements and decrements balances.
 */
export interface IssueStockInput {
  // Source warehouse UUID
  warehouseId: string;
  // Product being issued
  productId: string;
  // Quantity required (must be positive)
  quantity: Prisma.Decimal;
  // Optional explicit batch to consume first
  preferredBatchId?: string | null;
  // Movement classification, defaults to SALE_OUT
  type?: StockMovementType;
  // Originating document type
  referenceType: string;
  // Originating document UUID
  referenceId: string;
  // Optional audit note
  notes?: string | null;
  // Authenticated actor UUID
  createdBy: string;
}

/**
 * Input for restoring previously issued stock back into a warehouse, used by
 * sales returns and sale cancellations.
 */
export interface RestoreStockInput {
  // Warehouse receiving the returned quantity
  warehouseId: string;
  // Product being returned to stock
  productId: string;
  // Originating batch, or null when the original issue was untracked
  batchId?: string | null;
  // Positive quantity to restore
  quantity: Prisma.Decimal;
  // Unit valuation cost applied to the inbound movement
  unitCost: Prisma.Decimal;
  // Movement classification, defaults to SALE_RETURN_IN
  type?: StockMovementType;
  // Originating document type
  referenceType: string;
  // Originating document UUID
  referenceId: string;
  // Optional audit note
  notes?: string | null;
  // Authenticated actor UUID
  createdBy: string;
}

/**
 * Service owning the inventory ledger primitives: immutable StockMovement rows,
 * atomic StockBalance deltas, FEFO batch consumption, warehouse transfers,
 * physical stocktakes, and batch expiration queries.
 */
@Injectable()
export class InventoryService {
  /**
   * Injects PrismaService for inventory ledger persistence.
   */
  constructor(private readonly prisma: PrismaService) {}

  /**
   * Appends an immutable StockMovement and (by default) applies its signed delta
   * to the warehouse/product StockBalance inside the caller's transaction.
   */
  async postStockMovement(
    tx: Prisma.TransactionClient,
    input: PostStockMovementInput,
    options: { updateBalance?: boolean } = {},
  ) {
    // Persist the append-only ledger entry
    const movement = await tx.stockMovement.create({
      data: {
        warehouseId: input.warehouseId,
        productId: input.productId,
        batchId: input.batchId ?? undefined,
        type: input.type,
        quantityDelta: input.quantityDelta,
        unitCost: input.unitCost,
        referenceType: input.referenceType,
        referenceId: input.referenceId,
        notes: input.notes ?? undefined,
        createdBy: input.createdBy,
      },
    });

    // Apply the delta to the balance unless the caller sets it explicitly
    if (options.updateBalance !== false) {
      await this.adjustBalance(tx, input.warehouseId, input.productId, input.quantityDelta);
    }

    // Return the created immutable movement
    return movement;
  }

  /**
   * Atomically initializes or increments a warehouse/product stock balance.
   */
  async adjustBalance(
    tx: Prisma.TransactionClient,
    warehouseId: string,
    productId: string,
    delta: Prisma.Decimal,
  ) {
    // Upsert keeps concurrent increments safe (no read-modify-write overwrite)
    return tx.stockBalance.upsert({
      where: { warehouseId_productId: { warehouseId, productId } },
      update: { quantity: { increment: delta } },
      create: { warehouseId, productId, quantity: delta },
    });
  }

  /**
   * Consumes stock using FEFO (earliest expiry, then oldest receipt), posting one
   * movement per consumed batch and decrementing the aggregate balance once.
   */
  async issueStockFefo(
    tx: Prisma.TransactionClient,
    input: IssueStockInput,
  ): Promise<StockAllocation[]> {
    // Reject non-positive issue quantities early
    if (input.quantity.lte(0)) {
      throw new BadRequestException('Issue quantity must be positive');
    }

    // Validate the aggregate balance before touching any batch
    const balance = await tx.stockBalance.findUnique({
      where: {
        warehouseId_productId: {
          warehouseId: input.warehouseId,
          productId: input.productId,
        },
      },
    });
    const available = balance?.quantity ?? new Prisma.Decimal(0);
    if (available.lt(input.quantity)) {
      throw new BadRequestException(
        `INSUFFICIENT_STOCK: available ${available.toString()} is less than requested ${input.quantity.toString()}`,
      );
    }

    // Load product cost/flag for untracked fallback valuation
    const product = await tx.product.findUnique({
      where: { id: input.productId },
      select: { costPrice: true, trackBatches: true },
    });
    if (!product) {
      throw new NotFoundException('Product not found');
    }

    // Load positive batches; PostgreSQL ASC ordering places NULL expiries last
    const batches = await tx.batch.findMany({
      where: {
        warehouseId: input.warehouseId,
        productId: input.productId,
        quantity: { gt: 0 },
      },
      orderBy: [{ expiryDate: 'asc' }, { createdAt: 'asc' }],
    });

    // Honour an explicit batch selection by consuming it before FEFO order
    if (input.preferredBatchId) {
      const index = batches.findIndex((batch) => batch.id === input.preferredBatchId);
      if (index > 0) {
        const [preferred] = batches.splice(index, 1);
        batches.unshift(preferred);
      }
    }

    // Track remaining quantity and batch allocations
    const allocations: StockAllocation[] = [];
    let remaining = input.quantity;

    if (batches.length > 0) {
      // Consume batches in FEFO order until the requested quantity is covered
      for (const batch of batches) {
        if (remaining.lte(0)) break;
        const take = batch.quantity.lt(remaining) ? batch.quantity : remaining;
        if (take.lte(0)) continue;

        // Decrement the batch row atomically
        await tx.batch.update({
          where: { id: batch.id },
          data: { quantity: { decrement: take } },
        });

        allocations.push({ batchId: batch.id, quantity: take, unitCost: batch.costPrice });
        remaining = remaining.minus(take);
      }

      // Batch-tracked stock that cannot cover the request is a hard failure
      if (remaining.gt(0)) {
        throw new BadRequestException(
          'INSUFFICIENT_BATCH_STOCK: batch quantities do not cover the requested quantity',
        );
      }
    } else {
      // No batch rows: treat as untracked stock valued at the product cost
      allocations.push({
        batchId: null,
        quantity: input.quantity,
        unitCost: product.costPrice,
      });
    }

    // Post one immutable outward movement per allocation, then reconcile balance once
    for (const allocation of allocations) {
      await this.postStockMovement(
        tx,
        {
          warehouseId: input.warehouseId,
          productId: input.productId,
          batchId: allocation.batchId,
          type: input.type ?? StockMovementType.SALE_OUT,
          quantityDelta: allocation.quantity.neg(),
          unitCost: allocation.unitCost,
          referenceType: input.referenceType,
          referenceId: input.referenceId,
          notes: input.notes,
          createdBy: input.createdBy,
        },
        { updateBalance: false },
      );
    }
    await this.adjustBalance(tx, input.warehouseId, input.productId, input.quantity.neg());

    // Return the batch consumption breakdown
    return allocations;
  }

  /**
   * Restores previously issued stock: appends an inbound movement, increments the
   * aggregate balance, and re-increments the originating batch when it still exists.
   * Used by sales returns and sale cancellations so both paths share one ledger rule.
   */
  async restoreStock(tx: Prisma.TransactionClient, input: RestoreStockInput) {
    // Reject non-positive restores; a zero return is a caller bug
    if (input.quantity.lte(0)) {
      throw new BadRequestException('Restore quantity must be positive');
    }

    // Append the inbound movement and apply the balance delta in one step
    const movement = await this.postStockMovement(tx, {
      warehouseId: input.warehouseId,
      productId: input.productId,
      batchId: input.batchId ?? undefined,
      type: input.type ?? StockMovementType.SALE_RETURN_IN,
      quantityDelta: input.quantity,
      unitCost: input.unitCost,
      referenceType: input.referenceType,
      referenceId: input.referenceId,
      notes: input.notes,
      createdBy: input.createdBy,
    });

    // Re-increment the originating batch when it still exists (deleted batches are skipped)
    if (input.batchId) {
      await tx.batch.updateMany({
        where: { id: input.batchId },
        data: { quantity: { increment: input.quantity } },
      });
    }

    // Return the appended immutable movement
    return movement;
  }

  /**
   * Retrieves company-scoped stock balances, optionally filtered to one warehouse.
   */
  async getBalances(companyId: string, warehouseId?: string) {
    // Scope through the warehouse's branch to the authenticated company
    return this.prisma.stockBalance.findMany({
      where: {
        warehouse: { branch: { companyId } },
        ...(warehouseId ? { warehouseId } : {}),
      },
      include: { product: true, warehouse: true },
      orderBy: { updatedAt: 'desc' },
    });
  }

  /**
   * Retrieves a company-scoped page of immutable stock movements with optional
   * warehouse, product, type, date-range, and free-text filters.
   */
  async getMovements(companyId: string, filter: MovementFilter = {}) {
    // Normalize pagination into safe bounds
    const page = Math.max(1, Math.floor(filter.page ?? 1));
    const limit = Math.min(200, Math.max(1, Math.floor(filter.limit ?? 50)));

    // Always scope the ledger to warehouses owned by the authenticated company
    const where: Prisma.StockMovementWhereInput = {
      warehouse: { branch: { companyId } },
    };
    if (filter.warehouseId) where.warehouseId = filter.warehouseId;
    if (filter.productId) where.productId = filter.productId;
    if (filter.type) where.type = filter.type;

    // Apply inclusive created-at bounds, expanding date-only upper bounds to EOD
    if (filter.from || filter.to) {
      const createdAt: Prisma.DateTimeFilter = {};
      if (filter.from) {
        const from = new Date(filter.from);
        if (!Number.isNaN(from.getTime())) createdAt.gte = from;
      }
      if (filter.to) {
        const to = new Date(filter.to);
        if (!Number.isNaN(to.getTime())) {
          if (/^\d{4}-\d{2}-\d{2}$/.test(filter.to.trim())) {
            to.setUTCHours(23, 59, 59, 999);
          }
          createdAt.lte = to;
        }
      }
      if (Object.keys(createdAt).length > 0) where.createdAt = createdAt;
    }

    // Free-text search across product identity, reference type, and notes
    const search = filter.search?.trim();
    if (search) {
      where.OR = [
        { product: { name: { contains: search, mode: 'insensitive' } } },
        { product: { nameAr: { contains: search, mode: 'insensitive' } } },
        { product: { sku: { contains: search, mode: 'insensitive' } } },
        { referenceType: { contains: search, mode: 'insensitive' } },
        { notes: { contains: search, mode: 'insensitive' } },
      ];
    }

    // Fetch the page, total count, and directional quantity totals concurrently
    const [items, total, inboundSum, outboundSum] = await Promise.all([
      this.prisma.stockMovement.findMany({
        where,
        include: {
          product: { include: { baseUnit: true } },
          warehouse: true,
        },
        skip: (page - 1) * limit,
        take: limit,
        orderBy: { createdAt: 'desc' },
      }),
      this.prisma.stockMovement.count({ where }),
      this.prisma.stockMovement.aggregate({
        where: { ...where, quantityDelta: { gt: 0 } },
        _sum: { quantityDelta: true },
      }),
      this.prisma.stockMovement.aggregate({
        where: { ...where, quantityDelta: { lt: 0 } },
        _sum: { quantityDelta: true },
      }),
    ]);

    // Directional totals power the screen's KPI strip without extra round-trips
    return {
      items,
      total,
      page,
      limit,
      summary: {
        inboundQuantity: inboundSum._sum.quantityDelta ?? new Prisma.Decimal(0),
        outboundQuantity: outboundSum._sum.quantityDelta ?? new Prisma.Decimal(0),
      },
    };
  }

  /**
   * Appends an immutable StockMovement delta and atomically increments StockBalance
   * so stock quantities are never silently overwritten.
   */
  async adjustStock(userId: string, dto: AdjustStockDto) {
    // Parse exact Decimal delta from string input
    const delta = new Prisma.Decimal(dto.quantityDelta);

    // Reject zero-delta adjustments that would produce meaningless ledger rows
    if (delta.isZero()) {
      throw new BadRequestException('Adjustment quantity must not be zero');
    }

    // Enforce the sign contract implied by the movement classification
    if (dto.type === StockMovementType.ADJUSTMENT_IN && delta.lt(0)) {
      throw new BadRequestException('ADJUSTMENT_IN requires a positive quantity delta');
    }
    if (
      (dto.type === StockMovementType.ADJUSTMENT_OUT ||
        dto.type === StockMovementType.EXPIRED_WRITE_OFF) &&
      delta.gt(0)
    ) {
      throw new BadRequestException(`${dto.type} requires a negative quantity delta`);
    }

    // Execute ledger insert and balance delta increment in one transaction
    return this.prisma.$transaction(async (tx) => {
      // Prevent outbound adjustments from driving stock negative
      if (delta.lt(0)) {
        const balance = await tx.stockBalance.findUnique({
          where: {
            warehouseId_productId: {
              warehouseId: dto.warehouseId,
              productId: dto.productId,
            },
          },
        });
        const available = balance?.quantity ?? new Prisma.Decimal(0);
        if (available.plus(delta).lt(0)) {
          throw new BadRequestException(
            `INSUFFICIENT_STOCK: available ${available.toString()} is less than adjustment ${delta.toString()}`,
          );
        }
      }

      // Append immutable movement and apply the balance delta
      return this.postStockMovement(tx, {
        warehouseId: dto.warehouseId,
        productId: dto.productId,
        batchId: dto.batchId,
        type: dto.type,
        quantityDelta: delta,
        unitCost: new Prisma.Decimal(dto.unitCost),
        referenceType: 'MANUAL_ADJUSTMENT',
        referenceId: dto.productId,
        notes: dto.notes,
        createdBy: userId,
      });
    });
  }

  /**
   * Creates a warehouse-to-warehouse transfer, removing stock from the source
   * and posting TRANSFER_OUT movements while the goods are in transit.
   */
  async createTransfer(userId: string, companyId: string, dto: CreateTransferDto) {
    // A transfer cannot target its own source warehouse
    if (dto.fromWarehouseId === dto.toWarehouseId) {
      throw new BadRequestException('Source and destination warehouses must differ');
    }
    if (!dto.items || dto.items.length === 0) {
      throw new BadRequestException('Transfer must contain at least one item');
    }

    // Normalize Decimal quantities and reject non-positive lines
    const items = dto.items.map((item) => {
      const quantity = new Prisma.Decimal(item.quantity);
      if (quantity.lte(0)) {
        throw new BadRequestException('Transfer quantity must be positive');
      }
      return {
        ...item,
        quantity,
        unitCost: item.unitCost ? new Prisma.Decimal(item.unitCost) : null,
      };
    });

    // Generate a unique human-readable transfer number
    const transferNumber = `TRF-${Date.now()}-${Math.floor(1000 + Math.random() * 9000)}`;

    return this.prisma.$transaction(async (tx) => {
      // Validate both warehouses belong to the authenticated company
      await this.assertWarehouseInCompany(tx, dto.fromWarehouseId, companyId);
      await this.assertWarehouseInCompany(tx, dto.toWarehouseId, companyId);

      // Validate every product belongs to the company and resolve fallback cost
      const productIds = [...new Set(items.map((item) => item.productId))];
      const products = await tx.product.findMany({
        where: { id: { in: productIds }, companyId },
        select: { id: true, costPrice: true },
      });
      const productMap = new Map(products.map((product) => [product.id, product]));
      for (const item of items) {
        if (!productMap.has(item.productId)) {
          throw new NotFoundException(`Product ${item.productId} not found for company`);
        }
      }

      // Persist the transfer header and item snapshot
      const transfer = await tx.stockTransfer.create({
        data: {
          companyId,
          fromWarehouseId: dto.fromWarehouseId,
          toWarehouseId: dto.toWarehouseId,
          transferNumber,
          status: StockTransferStatus.IN_TRANSIT,
          notes: dto.notes,
          createdBy: userId,
          items: {
            create: items.map((item) => ({
              productId: item.productId,
              batchNumber: item.batchNumber,
              expiryDate: item.expiryDate ? new Date(item.expiryDate) : null,
              quantity: item.quantity,
              unitCost: item.unitCost ?? productMap.get(item.productId)!.costPrice,
            })),
          },
        },
        include: { items: true },
      });

      // Deduct source stock and append one TRANSFER_OUT movement per line
      for (const item of items) {
        const unitCost = item.unitCost ?? productMap.get(item.productId)!.costPrice;

        // Verify available aggregate stock at the source before deducting
        const balance = await tx.stockBalance.findUnique({
          where: {
            warehouseId_productId: {
              warehouseId: dto.fromWarehouseId,
              productId: item.productId,
            },
          },
        });
        const available = balance?.quantity ?? new Prisma.Decimal(0);
        if (available.lt(item.quantity)) {
          throw new BadRequestException(
            `INSUFFICIENT_STOCK: product ${item.productId} available ${available.toString()} is less than ${item.quantity.toString()}`,
          );
        }

        // Decrement the named source batch when one is supplied
        if (item.batchNumber) {
          const batch = await tx.batch.findUnique({
            where: {
              productId_warehouseId_batchNumber: {
                productId: item.productId,
                warehouseId: dto.fromWarehouseId,
                batchNumber: item.batchNumber,
              },
            },
          });
          if (!batch || batch.quantity.lt(item.quantity)) {
            throw new BadRequestException(
              `INSUFFICIENT_BATCH_STOCK: batch ${item.batchNumber} cannot cover ${item.quantity.toString()}`,
            );
          }
          await tx.batch.update({
            where: { id: batch.id },
            data: { quantity: { decrement: item.quantity } },
          });
        }

        // Post the outward movement and apply the source balance delta
        await this.postStockMovement(tx, {
          warehouseId: dto.fromWarehouseId,
          productId: item.productId,
          type: StockMovementType.TRANSFER_OUT,
          quantityDelta: item.quantity.neg(),
          unitCost,
          referenceType: 'STOCK_TRANSFER',
          referenceId: transfer.id,
          notes: dto.notes,
          createdBy: userId,
        });
      }

      // Return the in-transit transfer aggregate
      return transfer;
    });
  }

  /**
   * Receives an in-transit transfer at the destination warehouse exactly once.
   */
  async receiveTransfer(userId: string, companyId: string, id: string) {
    // Load the company-scoped transfer with its item snapshot
    const transfer = await this.prisma.stockTransfer.findFirst({
      where: { id, companyId },
      include: { items: true },
    });
    if (!transfer) {
      throw new NotFoundException('Stock transfer not found');
    }
    if (transfer.status !== StockTransferStatus.IN_TRANSIT) {
      throw new BadRequestException('Only in-transit transfers can be received');
    }

    return this.prisma.$transaction(async (tx) => {
      // Atomically claim the in-transit transfer to prevent concurrent double receiving
      const claimed = await tx.stockTransfer.updateMany({
        where: { id, companyId, status: StockTransferStatus.IN_TRANSIT },
        data: {
          status: StockTransferStatus.RECEIVED,
          receivedBy: userId,
          receivedAt: new Date(),
        },
      });
      if (claimed.count === 0) {
        throw new BadRequestException('Only in-transit transfers can be received');
      }

      // Add stock to the destination and append TRANSFER_IN movements
      for (const item of transfer.items) {
        await this.postStockMovement(tx, {
          warehouseId: transfer.toWarehouseId,
          productId: item.productId,
          type: StockMovementType.TRANSFER_IN,
          quantityDelta: item.quantity,
          unitCost: item.unitCost,
          referenceType: 'STOCK_TRANSFER',
          referenceId: transfer.id,
          notes: 'Transfer received',
          createdBy: userId,
        });

        // Recreate/increment the destination batch when the line is batched
        if (item.batchNumber) {
          await tx.batch.upsert({
            where: {
              productId_warehouseId_batchNumber: {
                productId: item.productId,
                warehouseId: transfer.toWarehouseId,
                batchNumber: item.batchNumber,
              },
            },
            update: {
              quantity: { increment: item.quantity },
              costPrice: item.unitCost,
              expiryDate: item.expiryDate ?? undefined,
            },
            create: {
              productId: item.productId,
              warehouseId: transfer.toWarehouseId,
              batchNumber: item.batchNumber,
              expiryDate: item.expiryDate,
              quantity: item.quantity,
              costPrice: item.unitCost,
            },
          });
        }
      }

      // Return the received transfer aggregate
      return tx.stockTransfer.findUnique({
        where: { id },
        include: { items: true },
      });
    });
  }

  /**
   * Cancels an in-transit transfer and restores the deducted source stock.
   */
  async cancelTransfer(userId: string, companyId: string, id: string) {
    // Load the company-scoped transfer with its item snapshot
    const transfer = await this.prisma.stockTransfer.findFirst({
      where: { id, companyId },
      include: { items: true },
    });
    if (!transfer) {
      throw new NotFoundException('Stock transfer not found');
    }
    if (transfer.status !== StockTransferStatus.IN_TRANSIT) {
      throw new BadRequestException('Only in-transit transfers can be cancelled');
    }

    return this.prisma.$transaction(async (tx) => {
      // Atomically claim the in-transit transfer to prevent concurrent double cancellation
      const claimed = await tx.stockTransfer.updateMany({
        where: { id, companyId, status: StockTransferStatus.IN_TRANSIT },
        data: { status: StockTransferStatus.CANCELLED },
      });
      if (claimed.count === 0) {
        throw new BadRequestException('Only in-transit transfers can be cancelled');
      }

      // Restore the source stock and reverse the ledger with TRANSFER_IN rows
      for (const item of transfer.items) {
        await this.postStockMovement(tx, {
          warehouseId: transfer.fromWarehouseId,
          productId: item.productId,
          type: StockMovementType.TRANSFER_IN,
          quantityDelta: item.quantity,
          unitCost: item.unitCost,
          referenceType: 'STOCK_TRANSFER_CANCEL',
          referenceId: transfer.id,
          notes: 'Transfer cancelled',
          createdBy: userId,
        });

        // Restore the named source batch when the line is batched
        if (item.batchNumber) {
          await tx.batch.upsert({
            where: {
              productId_warehouseId_batchNumber: {
                productId: item.productId,
                warehouseId: transfer.fromWarehouseId,
                batchNumber: item.batchNumber,
              },
            },
            update: {
              quantity: { increment: item.quantity },
              costPrice: item.unitCost,
              expiryDate: item.expiryDate ?? undefined,
            },
            create: {
              productId: item.productId,
              warehouseId: transfer.fromWarehouseId,
              batchNumber: item.batchNumber,
              expiryDate: item.expiryDate,
              quantity: item.quantity,
              costPrice: item.unitCost,
            },
          });
        }
      }

      // Return the cancelled transfer aggregate
      return tx.stockTransfer.findUnique({
        where: { id },
        include: { items: true },
      });
    });
  }

  /**
   * Executes a physical stocktake: snapshots system quantities, records counted
   * quantities and variances, posts adjustment movements, and reconciles balances.
   */
  async createStocktake(userId: string, companyId: string, dto: CreateStocktakeDto) {
    if (!dto.items || dto.items.length === 0) {
      throw new BadRequestException('Stocktake must contain at least one item');
    }

    // Normalize counted quantities and reject negative physical counts
    const items = dto.items.map((item) => {
      const countedQuantity = new Prisma.Decimal(item.countedQuantity);
      if (countedQuantity.lt(0)) {
        throw new BadRequestException('Counted quantity cannot be negative');
      }
      return { productId: item.productId, countedQuantity };
    });

    // Generate a unique human-readable stocktake number
    const stocktakeNumber = `STK-${Date.now()}-${Math.floor(1000 + Math.random() * 9000)}`;

    return this.prisma.$transaction(async (tx) => {
      // Validate the warehouse belongs to the authenticated company
      await this.assertWarehouseInCompany(tx, dto.warehouseId, companyId);

      // Validate every counted product belongs to the company and resolve costs
      const productIds = [...new Set(items.map((item) => item.productId))];
      const products = await tx.product.findMany({
        where: { id: { in: productIds }, companyId },
        select: { id: true, costPrice: true },
      });
      if (products.length !== productIds.length) {
        throw new NotFoundException('One or more products not found for company');
      }
      const productMap = new Map(products.map((product) => [product.id, product]));

      // Persist the stocktake header
      const stocktake = await tx.stocktake.create({
        data: {
          companyId,
          warehouseId: dto.warehouseId,
          stocktakeNumber,
          status: StocktakeStatus.COMPLETED,
          notes: dto.notes,
          createdBy: userId,
        },
      });

      // Snapshot, record variance, post adjustment, and reconcile each product
      for (const item of items) {
        const product = productMap.get(item.productId)!;

        // Snapshot the system quantity at the moment of counting
        const balance = await tx.stockBalance.findUnique({
          where: {
            warehouseId_productId: {
              warehouseId: dto.warehouseId,
              productId: item.productId,
            },
          },
        });
        const systemQuantity = balance?.quantity ?? new Prisma.Decimal(0);
        const variance = item.countedQuantity.minus(systemQuantity);

        // Store the immutable count snapshot and variance
        await tx.stocktakeItem.create({
          data: {
            stocktakeId: stocktake.id,
            productId: item.productId,
            systemQuantity,
            countedQuantity: item.countedQuantity,
            variance,
            unitCost: product.costPrice,
          },
        });

        // Post a signed adjustment movement only when a variance exists
        if (!variance.isZero()) {
          await this.postStockMovement(
            tx,
            {
              warehouseId: dto.warehouseId,
              productId: item.productId,
              type: variance.gt(0)
                ? StockMovementType.ADJUSTMENT_IN
                : StockMovementType.ADJUSTMENT_OUT,
              quantityDelta: variance,
              unitCost: product.costPrice,
              referenceType: 'STOCKTAKE',
              referenceId: stocktake.id,
              notes: dto.notes,
              createdBy: userId,
            },
            { updateBalance: false },
          );
        }

        // Set the balance exactly to the physically counted quantity
        await tx.stockBalance.upsert({
          where: {
            warehouseId_productId: {
              warehouseId: dto.warehouseId,
              productId: item.productId,
            },
          },
          update: { quantity: item.countedQuantity },
          create: {
            warehouseId: dto.warehouseId,
            productId: item.productId,
            quantity: item.countedQuantity,
          },
        });
      }

      // Return the completed stocktake with product details
      return tx.stocktake.findUnique({
        where: { id: stocktake.id },
        include: { items: { include: { product: true } }, warehouse: true },
      });
    });
  }

  /**
   * Lists company-scoped transfers, optionally filtered by status.
   */
  listTransfers(companyId: string, status?: StockTransferStatus) {
    // Filter by company and optional lifecycle status
    return this.prisma.stockTransfer.findMany({
      where: { companyId, ...(status ? { status } : {}) },
      include: { items: { include: { product: true } }, fromWarehouse: true, toWarehouse: true },
      orderBy: { createdAt: 'desc' },
    });
  }

  /**
   * Lists company-scoped stocktake sessions with their counted items.
   */
  listStocktakes(companyId: string) {
    // Return newest stocktakes first with aggregate items and warehouse
    return this.prisma.stocktake.findMany({
      where: { companyId },
      include: { items: { include: { product: true } }, warehouse: true },
      orderBy: { createdAt: 'desc' },
    });
  }

  /**
   * Lists company-scoped batches optionally filtered by warehouse and/or product.
   */
  getBatches(companyId: string, warehouseId?: string, productId?: string) {
    // Build dynamic batch filter scoped through the warehouse's company
    const where: Prisma.BatchWhereInput = {
      warehouse: { branch: { companyId } },
    };
    if (warehouseId) where.warehouseId = warehouseId;
    if (productId) where.productId = productId;

    // Return batches ordered by expiry (nulls last via PostgreSQL ASC)
    return this.prisma.batch.findMany({
      where,
      include: { product: true, warehouse: true },
      orderBy: [{ expiryDate: 'asc' }, { createdAt: 'asc' }],
    });
  }

  /**
   * Lists company-scoped non-empty batches expiring within the lookahead window.
   */
  async getExpiringBatches(companyId: string, days = 30) {
    // Compute cutoff Date N days in the future
    const cutoff = new Date();
    cutoff.setDate(cutoff.getDate() + days);

    // Query active company batches with remaining quantity expiring on/before cutoff
    return this.prisma.batch.findMany({
      where: {
        warehouse: { branch: { companyId } },
        expiryDate: { lte: cutoff },
        quantity: { gt: 0 },
      },
      include: { product: true, warehouse: true },
      orderBy: { expiryDate: 'asc' },
    });
  }

  /**
   * Ensures a warehouse exists, is active, and belongs to the authenticated company.
   */
  private async assertWarehouseInCompany(
    tx: Prisma.TransactionClient,
    warehouseId: string,
    companyId: string,
  ) {
    // Company scope is enforced through the branch relation
    const warehouse = await tx.warehouse.findFirst({
      where: { id: warehouseId, isActive: true, branch: { companyId } },
    });
    if (!warehouse) {
      throw new NotFoundException('Warehouse not found for company');
    }
    return warehouse;
  }
}
