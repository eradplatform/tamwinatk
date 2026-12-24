import {
  BadRequestException,
  ConflictException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import {
  AddBarcodeDto,
  CreateBrandDto,
  CreateCategoryDto,
  CreateProductDto,
  CreateUnitDto,
  UpdateBrandDto,
  UpdateCategoryDto,
  UpdateProductDto,
  UpdateUnitDto,
  UpsertConversionDto,
} from './dto/catalog.dto';

export interface CsvImportRowError {
  row: number;
  sku?: string;
  message: string;
}

/**
 * Service managing multilingual grocery catalog: Products, Multiple Barcodes,
 * Nested Acyclic Categories, Brands, Grocery Units & Exact-Decimal Conversions,
 * and Atomic CSV Import/Export.
 */
@Injectable()
export class ProductsService {
  constructor(private readonly prisma: PrismaService) {}

  private parseDecimal(value: string, fieldName: string): Prisma.Decimal {
    try {
      return new Prisma.Decimal(value);
    } catch {
      throw new BadRequestException({
        errorCode: 'INVALID_DECIMAL',
        message: `Invalid numeric value for ${fieldName}`,
      });
    }
  }

  private assertValidPrices(costStr: string, saleStr: string, wholesaleStr?: string | null) {
    const cost = this.parseDecimal(costStr, 'costPrice');
    const sale = this.parseDecimal(saleStr, 'salePrice');
    if (cost.lt(0) || sale.lt(0)) {
      throw new BadRequestException({
        errorCode: 'INVALID_PRICE',
        message: 'Cost and sale prices cannot be negative',
      });
    }
    if (sale.lt(cost)) {
      throw new BadRequestException({
        errorCode: 'INVALID_PRICE',
        message: 'Sale price cannot be less than cost price',
      });
    }
    if (wholesaleStr !== undefined && wholesaleStr !== null && wholesaleStr !== '') {
      const wholesale = this.parseDecimal(wholesaleStr, 'wholesalePrice');
      if (wholesale.lt(0)) {
        throw new BadRequestException({
          errorCode: 'INVALID_PRICE',
          message: 'Wholesale price cannot be negative',
        });
      }
    }
  }

  private async generateNextSku(tx: Prisma.TransactionClient, companyId: string): Promise<string> {
    const existing = await tx.product.findMany({
      where: { companyId, sku: { startsWith: 'SKU-' } },
      select: { sku: true },
    });
    let maxNum = 0;
    for (const row of existing) {
      const match = /^SKU-(\d+)$/i.exec(row.sku);
      if (match) {
        const n = parseInt(match[1], 10);
        if (n > maxNum) maxNum = n;
      }
    }
    return `SKU-${String(maxNum + 1).padStart(4, '0')}`;
  }

  private async resolveDefaultWarehouseId(
    tx: Prisma.TransactionClient,
    companyId: string,
  ): Promise<string | null> {
    const warehouse = await tx.warehouse.findFirst({
      where: { branch: { companyId }, isActive: true },
      orderBy: [{ isDefault: 'desc' }, { createdAt: 'asc' }],
      select: { id: true },
    });
    return warehouse?.id ?? null;
  }

  private async assertNoBarcodeConflict(
    tx: Prisma.TransactionClient,
    companyId: string,
    code: string,
    excludeProductId?: string,
  ) {
    const conflict = await tx.barcode.findFirst({
      where: {
        code,
        product: {
          companyId,
          deletedAt: null,
          ...(excludeProductId ? { id: { not: excludeProductId } } : {}),
        },
      },
    });
    if (conflict) {
      throw new ConflictException({
        errorCode: 'DUPLICATE_BARCODE',
        message: `Barcode "${code}" is already assigned to another product`,
      });
    }
  }

  // ==========================================
  // Products CRUD, Barcodes & Unit Conversions
  // ==========================================

  async findAll(
    companyId: string,
    search?: string,
    page = 1,
    limit = 25,
    categoryId?: string,
    brandId?: string,
    includeInactive = false,
  ) {
    const skip = (page - 1) * limit;
    const where: Prisma.ProductWhereInput = {
      companyId,
      deletedAt: null,
      ...(includeInactive ? {} : { isActive: true }),
      ...(categoryId ? { categoryId } : {}),
      ...(brandId ? { brandId } : {}),
    };

    if (search) {
      where.OR = [
        { name: { contains: search, mode: 'insensitive' } },
        { nameAr: { contains: search, mode: 'insensitive' } },
        { sku: { contains: search, mode: 'insensitive' } },
        { barcodes: { some: { code: { contains: search, mode: 'insensitive' } } } },
      ];
    }

    const [rawItems, total] = await Promise.all([
      this.prisma.product.findMany({
        where,
        include: {
          category: true,
          brand: true,
          baseUnit: true,
          barcodes: { include: { unit: true }, orderBy: [{ isPrimary: 'desc' }, { code: 'asc' }] },
          conversions: { include: { unit: true } },
          stockBalances: { select: { quantity: true } },
          batches: {
            where: { expiryDate: { not: null } },
            orderBy: { expiryDate: 'asc' },
            take: 1,
            select: { expiryDate: true },
          },
        },
        skip,
        take: limit,
        orderBy: { createdAt: 'desc' },
      }),
      this.prisma.product.count({ where }),
    ]);

    const items = rawItems.map((p) => {
      const totalStock = p.stockBalances.reduce(
        (acc, sb) => acc.plus(sb.quantity),
        new Prisma.Decimal(0),
      );
      return {
        ...p,
        stockQty: totalStock.toNumber(),
        expiryDate: p.batches[0]?.expiryDate ?? null,
      };
    });

    return { items, total, page, limit };
  }

  async findOne(companyId: string, id: string) {
    const product = await this.prisma.product.findFirst({
      where: { id, companyId, deletedAt: null },
      include: {
        category: true,
        brand: true,
        baseUnit: true,
        barcodes: { include: { unit: true }, orderBy: [{ isPrimary: 'desc' }, { code: 'asc' }] },
        conversions: { include: { unit: true } },
        stockBalances: { include: { warehouse: true } },
      },
    });
    if (!product) {
      throw new NotFoundException('Product not found');
    }
    return product;
  }

  async create(
    companyId: string,
    dto: CreateProductDto,
    tenantId?: string | null,
    actorUserId?: string | null,
    ipAddress?: string,
  ) {
    this.assertValidPrices(dto.costPrice, dto.salePrice, dto.wholesalePrice);

    return this.prisma.$transaction(async (tx) => {
      const company = await tx.company.findUnique({ where: { id: companyId } });
      const resolvedTenantId = tenantId ?? company?.tenantId ?? null;

      const baseUnit = await tx.unit.findFirst({ where: { id: dto.baseUnitId, companyId } });
      if (!baseUnit) {
        throw new NotFoundException('Base unit not found for company');
      }

      if (dto.categoryId) {
        const cat = await tx.category.findFirst({ where: { id: dto.categoryId, companyId } });
        if (!cat) throw new NotFoundException('Category not found for company');
      }

      if (dto.brandId) {
        const brand = await tx.brand.findFirst({ where: { id: dto.brandId, companyId } });
        if (!brand) throw new NotFoundException('Brand not found for company');
      }

      const sku = dto.sku?.trim() || (await this.generateNextSku(tx, companyId));
      const dupSku = await tx.product.findUnique({
        where: { companyId_sku: { companyId, sku } },
      });
      if (dupSku) {
        throw new ConflictException({
          errorCode: 'DUPLICATE_SKU',
          message: `SKU "${sku}" already exists`,
        });
      }

      const product = await tx.product.create({
        data: {
          tenantId: resolvedTenantId,
          companyId,
          baseUnitId: dto.baseUnitId,
          categoryId: dto.categoryId ?? null,
          brandId: dto.brandId ?? null,
          sku,
          name: dto.name.trim(),
          nameAr: dto.nameAr?.trim() ?? null,
          description: dto.description?.trim() ?? null,
          costPrice: this.parseDecimal(dto.costPrice, 'costPrice'),
          salePrice: this.parseDecimal(dto.salePrice, 'salePrice'),
          wholesalePrice: dto.wholesalePrice
            ? this.parseDecimal(dto.wholesalePrice, 'wholesalePrice')
            : null,
          taxRate: this.parseDecimal(dto.taxRate ?? '0', 'taxRate'),
          minStockLevel: this.parseDecimal(dto.minStockLevel ?? '0', 'minStockLevel'),
          trackBatches: Boolean(dto.expiryDate?.trim()) || (dto.trackBatches ?? false),
          trackExpiry: Boolean(dto.expiryDate?.trim()) || (dto.trackExpiry ?? false),
          expiryAlertDays: dto.expiryAlertDays ?? 30,
          isWeighable: dto.isWeighable ?? false,
          imageUrl: dto.imageUrl ?? null,
        },
      });

      const barcodeEntries: AddBarcodeDto[] = [
        ...(dto.barcode ? [{ code: dto.barcode.trim(), unitId: dto.baseUnitId, isPrimary: true }] : []),
        ...(dto.barcodes ?? []),
      ];
      for (const b of barcodeEntries) {
        const trimmedCode = b.code.trim();
        await this.assertNoBarcodeConflict(tx, companyId, trimmedCode, product.id);
        await tx.barcode.create({
          data: {
            productId: product.id,
            unitId: b.unitId ?? dto.baseUnitId,
            code: trimmedCode,
            isPrimary: Boolean(b.isPrimary),
          },
        });
      }

      if (dto.conversions && dto.conversions.length > 0) {
        for (const conv of dto.conversions) {
          const factor = this.parseDecimal(conv.conversionFactor, 'conversionFactor');
          if (factor.lte(0)) {
            throw new BadRequestException({
              errorCode: 'INVALID_CONVERSION_FACTOR',
              message: 'Conversion factor must be strictly positive',
            });
          }
          if (conv.unitId === dto.baseUnitId && !factor.eq(1)) {
            throw new BadRequestException({
              errorCode: 'INVALID_BASE_UNIT_CONVERSION',
              message: 'Base unit conversion factor must equal 1',
            });
          }
          await tx.productUnitConversion.upsert({
            where: { productId_unitId: { productId: product.id, unitId: conv.unitId } },
            update: {
              conversionFactor: factor,
              salePrice: conv.salePrice ? this.parseDecimal(conv.salePrice, 'salePrice') : null,
              costPrice: conv.costPrice ? this.parseDecimal(conv.costPrice, 'costPrice') : null,
            },
            create: {
              productId: product.id,
              unitId: conv.unitId,
              conversionFactor: factor,
              salePrice: conv.salePrice ? this.parseDecimal(conv.salePrice, 'salePrice') : null,
              costPrice: conv.costPrice ? this.parseDecimal(conv.costPrice, 'costPrice') : null,
            },
          });
          if (conv.barcode) {
            await this.assertNoBarcodeConflict(tx, companyId, conv.barcode.trim(), product.id);
            await tx.barcode.create({
              data: {
                productId: product.id,
                unitId: conv.unitId,
                code: conv.barcode.trim(),
                isPrimary: false,
              },
            });
          }
        }
      }

      const openingQty =
        dto.initialStock !== undefined && dto.initialStock !== ''
          ? this.parseDecimal(dto.initialStock, 'initialStock')
          : new Prisma.Decimal(0);
      if (openingQty.lt(0)) {
        throw new BadRequestException({
          errorCode: 'INVALID_STOCK',
          message: 'Initial stock cannot be negative',
        });
      }

      const parsedExpiry = dto.expiryDate?.trim() ? new Date(dto.expiryDate.trim()) : null;
      if (parsedExpiry && Number.isNaN(parsedExpiry.getTime())) {
        throw new BadRequestException({
          errorCode: 'INVALID_EXPIRY_DATE',
          message: 'Invalid expiry date',
        });
      }

      if (openingQty.gt(0) || parsedExpiry) {
        const warehouseId = await this.resolveDefaultWarehouseId(tx, companyId);
        if (warehouseId) {
          let createdBatchId: string | null = null;
          if (parsedExpiry) {
            const batch = await tx.batch.upsert({
              where: {
                productId_warehouseId_batchNumber: {
                  productId: product.id,
                  warehouseId,
                  batchNumber: 'BATCH-001',
                },
              },
              update: {
                expiryDate: parsedExpiry,
                quantity: openingQty,
                costPrice: product.costPrice,
              },
              create: {
                productId: product.id,
                warehouseId,
                batchNumber: 'BATCH-001',
                expiryDate: parsedExpiry,
                quantity: openingQty,
                costPrice: product.costPrice,
              },
            });
            createdBatchId = batch.id;
          }

          if (openingQty.gt(0)) {
            await tx.stockBalance.upsert({
              where: { warehouseId_productId: { warehouseId, productId: product.id } },
              update: { quantity: openingQty },
              create: { warehouseId, productId: product.id, quantity: openingQty },
            });
            await tx.stockMovement.create({
              data: {
                warehouseId,
                productId: product.id,
                batchId: createdBatchId,
                type: 'ADJUSTMENT_IN',
                quantityDelta: openingQty,
                unitCost: product.costPrice,
                referenceType: 'OPENING_STOCK',
                referenceId: product.id,
                notes: 'Opening stock set on product creation',
                createdBy: actorUserId ?? companyId,
              },
            });
          }
        }
      }

      if (actorUserId) {
        await tx.auditLog.create({
          data: {
            tenantId: resolvedTenantId,
            userId: actorUserId,
            action: 'PRODUCT_CREATED',
            entityType: 'PRODUCT',
            entityId: product.id,
            newValues: { sku: product.sku, name: product.name },
            ipAddress: ipAddress ?? null,
          },
        });
      }

      return tx.product.findUniqueOrThrow({
        where: { id: product.id },
        include: {
          category: true,
          brand: true,
          baseUnit: true,
          barcodes: { include: { unit: true } },
          conversions: { include: { unit: true } },
          stockBalances: { select: { quantity: true } },
        },
      });
    });
  }

  async update(
    companyId: string,
    id: string,
    dto: UpdateProductDto,
    actorUserId?: string | null,
    ipAddress?: string,
  ) {
    const existing = await this.prisma.product.findFirst({
      where: { id, companyId, deletedAt: null },
    });
    if (!existing) {
      throw new NotFoundException('Product not found');
    }

    const nextCost = dto.costPrice ?? existing.costPrice.toString();
    const nextSale = dto.salePrice ?? existing.salePrice.toString();
    this.assertValidPrices(
      nextCost,
      nextSale,
      dto.wholesalePrice !== undefined ? dto.wholesalePrice : existing.wholesalePrice?.toString(),
    );

    if (dto.sku && dto.sku.trim() !== existing.sku) {
      const dup = await this.prisma.product.findUnique({
        where: { companyId_sku: { companyId, sku: dto.sku.trim() } },
      });
      if (dup) {
        throw new ConflictException({
          errorCode: 'DUPLICATE_SKU',
          message: `SKU "${dto.sku.trim()}" already exists`,
        });
      }
    }

    return this.prisma.$transaction(async (tx) => {
      if (dto.barcode !== undefined && dto.barcode.trim() !== '') {
        const trimmedCode = dto.barcode.trim();
        await this.assertNoBarcodeConflict(tx, companyId, trimmedCode, existing.id);
        const primaryBarcode = await tx.barcode.findFirst({
          where: { productId: existing.id, isPrimary: true },
        });
        if (primaryBarcode) {
          if (primaryBarcode.code !== trimmedCode) {
            await tx.barcode.update({
              where: { id: primaryBarcode.id },
              data: { code: trimmedCode, unitId: dto.baseUnitId ?? existing.baseUnitId },
            });
          }
        } else {
          await tx.barcode.create({
            data: {
              productId: existing.id,
              unitId: dto.baseUnitId ?? existing.baseUnitId,
              code: trimmedCode,
              isPrimary: true,
            },
          });
        }
      }

      if (dto.stockQty !== undefined && dto.stockQty !== '') {
        const targetQty = this.parseDecimal(dto.stockQty, 'stockQty');
        if (targetQty.lt(0)) {
          throw new BadRequestException({
            errorCode: 'INVALID_STOCK',
            message: 'Stock quantity cannot be negative',
          });
        }
        const warehouseId = await this.resolveDefaultWarehouseId(tx, companyId);
        if (warehouseId) {
          const balances = await tx.stockBalance.findMany({
            where: { productId: existing.id },
            select: { quantity: true },
          });
          const currentTotal = balances.reduce(
            (acc, b) => acc.plus(b.quantity),
            new Prisma.Decimal(0),
          );
          const delta = targetQty.minus(currentTotal);
          if (!delta.eq(0)) {
            await tx.stockBalance.upsert({
              where: { warehouseId_productId: { warehouseId, productId: existing.id } },
              update: { quantity: { increment: delta } },
              create: { warehouseId, productId: existing.id, quantity: targetQty },
            });
            await tx.stockMovement.create({
              data: {
                warehouseId,
                productId: existing.id,
                type: delta.gt(0) ? 'ADJUSTMENT_IN' : 'ADJUSTMENT_OUT',
                quantityDelta: delta,
                unitCost: dto.costPrice
                  ? this.parseDecimal(dto.costPrice, 'costPrice')
                  : existing.costPrice,
                referenceType: 'PRODUCT_EDIT',
                referenceId: existing.id,
                notes: 'Stock adjusted from product form',
                createdBy: actorUserId ?? existing.companyId,
              },
            });
          }
        }
      }

      const parsedEditExpiry = dto.expiryDate?.trim() ? new Date(dto.expiryDate.trim()) : null;
      if (parsedEditExpiry && Number.isNaN(parsedEditExpiry.getTime())) {
        throw new BadRequestException({
          errorCode: 'INVALID_EXPIRY_DATE',
          message: 'Invalid expiry date',
        });
      }
      if (parsedEditExpiry) {
        const warehouseId = await this.resolveDefaultWarehouseId(tx, companyId);
        if (warehouseId) {
          const existingBatch = await tx.batch.findFirst({
            where: { productId: existing.id, warehouseId },
            orderBy: { expiryDate: 'asc' },
          });
          if (existingBatch) {
            await tx.batch.update({
              where: { id: existingBatch.id },
              data: {
                expiryDate: parsedEditExpiry,
                ...(dto.stockQty !== undefined && dto.stockQty !== ''
                  ? { quantity: this.parseDecimal(dto.stockQty, 'stockQty') }
                  : {}),
              },
            });
          } else {
            const qty =
              dto.stockQty !== undefined && dto.stockQty !== ''
                ? this.parseDecimal(dto.stockQty, 'stockQty')
                : new Prisma.Decimal(0);
            await tx.batch.create({
              data: {
                productId: existing.id,
                warehouseId,
                batchNumber: 'BATCH-001',
                expiryDate: parsedEditExpiry,
                quantity: qty,
                costPrice: dto.costPrice
                  ? this.parseDecimal(dto.costPrice, 'costPrice')
                  : existing.costPrice,
              },
            });
          }
        }
      }

      const updated = await tx.product.update({
        where: { id: existing.id },
        data: {
          ...(dto.baseUnitId !== undefined ? { baseUnitId: dto.baseUnitId } : {}),
          ...(dto.categoryId !== undefined ? { categoryId: dto.categoryId } : {}),
          ...(dto.brandId !== undefined ? { brandId: dto.brandId } : {}),
          ...(dto.sku !== undefined ? { sku: dto.sku.trim() } : {}),
          ...(dto.name !== undefined ? { name: dto.name.trim() } : {}),
          ...(dto.nameAr !== undefined ? { nameAr: dto.nameAr?.trim() ?? null } : {}),
          ...(dto.description !== undefined ? { description: dto.description?.trim() ?? null } : {}),
          ...(dto.costPrice !== undefined
            ? { costPrice: this.parseDecimal(dto.costPrice, 'costPrice') }
            : {}),
          ...(dto.salePrice !== undefined
            ? { salePrice: this.parseDecimal(dto.salePrice, 'salePrice') }
            : {}),
          ...(dto.wholesalePrice !== undefined
            ? {
                wholesalePrice: dto.wholesalePrice
                  ? this.parseDecimal(dto.wholesalePrice, 'wholesalePrice')
                  : null,
              }
            : {}),
          ...(dto.taxRate !== undefined ? { taxRate: this.parseDecimal(dto.taxRate, 'taxRate') } : {}),
          ...(dto.minStockLevel !== undefined
            ? { minStockLevel: this.parseDecimal(dto.minStockLevel, 'minStockLevel') }
            : {}),
          ...(parsedEditExpiry
            ? { trackBatches: true, trackExpiry: true }
            : {
                ...(dto.trackBatches !== undefined ? { trackBatches: dto.trackBatches } : {}),
                ...(dto.trackExpiry !== undefined ? { trackExpiry: dto.trackExpiry } : {}),
              }),
          ...(dto.expiryAlertDays !== undefined ? { expiryAlertDays: dto.expiryAlertDays } : {}),
          ...(dto.isWeighable !== undefined ? { isWeighable: dto.isWeighable } : {}),
          ...(dto.isActive !== undefined ? { isActive: dto.isActive } : {}),
          ...(dto.imageUrl !== undefined ? { imageUrl: dto.imageUrl } : {}),
          version: { increment: 1 },
        },
        include: {
          category: true,
          brand: true,
          baseUnit: true,
          barcodes: { include: { unit: true } },
          conversions: { include: { unit: true } },
        },
      });

      if (actorUserId) {
        await tx.auditLog.create({
          data: {
            tenantId: existing.tenantId,
            userId: actorUserId,
            action: 'PRODUCT_UPDATED',
            entityType: 'PRODUCT',
            entityId: existing.id,
            oldValues: { salePrice: existing.salePrice.toString(), costPrice: existing.costPrice.toString() },
            newValues: { salePrice: updated.salePrice.toString(), costPrice: updated.costPrice.toString() },
            ipAddress: ipAddress ?? null,
          },
        });
      }

      return updated;
    });
  }

  async archiveProduct(companyId: string, id: string, actorUserId?: string | null, ipAddress?: string) {
    const existing = await this.prisma.product.findFirst({
      where: { id, companyId, deletedAt: null },
    });
    if (!existing) {
      throw new NotFoundException('Product not found');
    }

    return this.prisma.$transaction(async (tx) => {
      const archived = await tx.product.update({
        where: { id: existing.id },
        data: { isActive: false, deletedAt: new Date(), version: { increment: 1 } },
      });

      if (actorUserId) {
        await tx.auditLog.create({
          data: {
            tenantId: existing.tenantId,
            userId: actorUserId,
            action: 'PRODUCT_ARCHIVED',
            entityType: 'PRODUCT',
            entityId: existing.id,
            newValues: { sku: existing.sku },
            ipAddress: ipAddress ?? null,
          },
        });
      }
      return archived;
    });
  }

  async addBarcode(companyId: string, productId: string, dto: AddBarcodeDto) {
    const product = await this.prisma.product.findFirst({
      where: { id: productId, companyId, deletedAt: null },
    });
    if (!product) {
      throw new NotFoundException('Product not found');
    }

    const code = dto.code.trim();
    const targetUnitId = dto.unitId ?? product.baseUnitId;

    return this.prisma.$transaction(async (tx) => {
      await this.assertNoBarcodeConflict(tx, companyId, code);
      if (dto.isPrimary) {
        await tx.barcode.updateMany({
          where: { productId: product.id, isPrimary: true },
          data: { isPrimary: false },
        });
      }
      return tx.barcode.create({
        data: {
          productId: product.id,
          unitId: targetUnitId,
          code,
          isPrimary: Boolean(dto.isPrimary),
        },
        include: { unit: true },
      });
    });
  }

  async deleteBarcode(companyId: string, productId: string, barcodeId: string) {
    const barcode = await this.prisma.barcode.findFirst({
      where: { id: barcodeId, productId, product: { companyId } },
    });
    if (!barcode) {
      throw new NotFoundException('Barcode not found');
    }
    await this.prisma.barcode.delete({ where: { id: barcode.id } });
    return { deleted: true };
  }

  /**
   * Creates or updates a product's unit conversion rule (e.g. Box = 24 Pieces, Carton = 288 Pieces)
   * with strict positive decimal factor validation.
   */
  async upsertConversion(
    companyId: string,
    productId: string,
    dto: UpsertConversionDto,
    actorUserId?: string | null,
  ) {
    const product = await this.prisma.product.findFirst({
      where: { id: productId, companyId, deletedAt: null },
    });
    if (!product) {
      throw new NotFoundException('Product not found');
    }

    const unit = await this.prisma.unit.findFirst({ where: { id: dto.unitId, companyId } });
    if (!unit) {
      throw new NotFoundException('Unit not found for company');
    }

    const factor = this.parseDecimal(dto.conversionFactor, 'conversionFactor');
    if (factor.lte(0)) {
      throw new BadRequestException({
        errorCode: 'INVALID_CONVERSION_FACTOR',
        message: 'Conversion factor must be strictly positive',
      });
    }
    if (unit.id === product.baseUnitId && !factor.eq(1)) {
      throw new BadRequestException({
        errorCode: 'INVALID_BASE_UNIT_CONVERSION',
        message: 'Base unit conversion factor must equal 1',
      });
    }

    return this.prisma.$transaction(async (tx) => {
      const saved = await tx.productUnitConversion.upsert({
        where: { productId_unitId: { productId: product.id, unitId: unit.id } },
        update: {
          conversionFactor: factor,
          salePrice: dto.salePrice ? this.parseDecimal(dto.salePrice, 'salePrice') : null,
          costPrice: dto.costPrice ? this.parseDecimal(dto.costPrice, 'costPrice') : null,
        },
        create: {
          productId: product.id,
          unitId: unit.id,
          conversionFactor: factor,
          salePrice: dto.salePrice ? this.parseDecimal(dto.salePrice, 'salePrice') : null,
          costPrice: dto.costPrice ? this.parseDecimal(dto.costPrice, 'costPrice') : null,
        },
        include: { unit: true },
      });

      if (dto.barcode && dto.barcode.trim().length > 0) {
        const cleanCode = dto.barcode.trim();
        const existingSame = await tx.barcode.findUnique({
          where: { code_productId: { code: cleanCode, productId: product.id } },
        });
        if (!existingSame) {
          await this.assertNoBarcodeConflict(tx, companyId, cleanCode, product.id);
          await tx.barcode.create({
            data: {
              productId: product.id,
              unitId: unit.id,
              code: cleanCode,
              isPrimary: false,
            },
          });
        }
      }

      if (actorUserId) {
        await tx.auditLog.create({
          data: {
            tenantId: product.tenantId,
            userId: actorUserId,
            action: 'UNIT_CONVERSION_UPSERTED',
            entityType: 'PRODUCT',
            entityId: product.id,
            newValues: { unitId: unit.id, conversionFactor: factor.toString() },
          },
        });
      }

      return saved;
    });
  }

  async deleteConversion(companyId: string, productId: string, conversionId: string) {
    const conv = await this.prisma.productUnitConversion.findFirst({
      where: { id: conversionId, productId, product: { companyId } },
    });
    if (!conv) {
      throw new NotFoundException('Unit conversion not found');
    }
    await this.prisma.productUnitConversion.delete({ where: { id: conv.id } });
    return { deleted: true };
  }

  /**
   * Computes exact Decimal base-unit quantity and effective unit pricing for a transaction line.
   */
  async convertToBaseQuantity(
    productId: string,
    unitId: string,
    qtyInput: string | Prisma.Decimal,
  ): Promise<{
    conversionFactor: Prisma.Decimal;
    baseQty: Prisma.Decimal;
    effectiveSalePrice: Prisma.Decimal;
    effectiveCostPrice: Prisma.Decimal;
  }> {
    const qty = qtyInput instanceof Prisma.Decimal ? qtyInput : this.parseDecimal(qtyInput, 'quantity');
    if (qty.lte(0)) {
      throw new BadRequestException({
        errorCode: 'INVALID_QUANTITY',
        message: 'Quantity must be strictly positive',
      });
    }

    const product = await this.prisma.product.findUnique({
      where: { id: productId },
      include: { conversions: true },
    });
    if (!product) {
      throw new NotFoundException('Product not found');
    }

    if (unitId === product.baseUnitId) {
      const factor = new Prisma.Decimal(1);
      return {
        conversionFactor: factor,
        baseQty: qty,
        effectiveSalePrice: product.salePrice,
        effectiveCostPrice: product.costPrice,
      };
    }

    const conv = product.conversions.find((c) => c.unitId === unitId);
    if (!conv) {
      throw new BadRequestException({
        errorCode: 'UNIT_CONVERSION_NOT_FOUND',
        message: 'No unit conversion configured for selected product and unit',
      });
    }

    return {
      conversionFactor: conv.conversionFactor,
      baseQty: qty.mul(conv.conversionFactor),
      effectiveSalePrice: conv.salePrice ?? product.salePrice.mul(conv.conversionFactor),
      effectiveCostPrice: conv.costPrice ?? product.costPrice.mul(conv.conversionFactor),
    };
  }

  /**
   * Resolves a scanned barcode string to its product, unit, conversion factor, and effective pricing.
   */
  async lookupByBarcode(companyId: string, code: string) {
    const barcode = await this.prisma.barcode.findFirst({
      where: { code, product: { companyId, isActive: true, deletedAt: null } },
      include: {
        unit: true,
        product: {
          include: {
            baseUnit: true,
            brand: true,
            category: true,
            conversions: { include: { unit: true } },
            stockBalances: true,
          },
        },
      },
    });

    if (!barcode) {
      throw new NotFoundException(`Barcode ${code} not found`);
    }

    const resolved = await this.convertToBaseQuantity(barcode.productId, barcode.unitId, '1');

    return {
      ...barcode,
      conversionFactor: resolved.conversionFactor.toString(),
      effectiveSalePrice: resolved.effectiveSalePrice.toFixed(2),
      effectiveCostPrice: resolved.effectiveCostPrice.toFixed(2),
    };
  }

  // ==========================================
  // Nested Categories (Acyclic Tree)
  // ==========================================

  private async ensureNoCategoryCycle(
    companyId: string,
    categoryId: string,
    proposedParentId?: string | null,
  ) {
    if (!proposedParentId) return;
    if (proposedParentId === categoryId) {
      throw new BadRequestException({
        errorCode: 'CATEGORY_CYCLE',
        message: 'A category cannot be its own parent',
      });
    }

    let cursorId: string | null = proposedParentId;
    const visited = new Set<string>([categoryId]);
    while (cursorId) {
      if (visited.has(cursorId)) {
        throw new BadRequestException({
          errorCode: 'CATEGORY_CYCLE',
          message: 'Circular parent-child hierarchy detected in categories',
        });
      }
      visited.add(cursorId);
      const node = await this.prisma.category.findFirst({
        where: { id: cursorId, companyId },
        select: { parentId: true },
      });
      if (!node) {
        throw new NotFoundException('Parent category not found for company');
      }
      cursorId = node.parentId;
    }
  }

  listCategories(companyId: string) {
    return this.prisma.category.findMany({
      where: { companyId, isActive: true },
      include: {
        parent: { select: { id: true, name: true, nameAr: true } },
        _count: { select: { products: true, children: true } },
      },
      orderBy: [{ sortOrder: 'asc' }, { name: 'asc' }],
    });
  }

  async createCategory(companyId: string, dto: CreateCategoryDto, tenantId?: string | null) {
    const company = await this.prisma.company.findUnique({ where: { id: companyId } });
    if (dto.parentId) {
      const parent = await this.prisma.category.findFirst({ where: { id: dto.parentId, companyId } });
      if (!parent) throw new NotFoundException('Parent category not found');
    }

    return this.prisma.category.create({
      data: {
        tenantId: tenantId ?? company?.tenantId ?? null,
        companyId,
        parentId: dto.parentId ?? null,
        name: dto.name.trim(),
        nameAr: dto.nameAr?.trim() ?? null,
        sortOrder: dto.sortOrder ?? 0,
        imageUrl: dto.imageUrl ?? null,
      },
      include: { parent: { select: { id: true, name: true, nameAr: true } } },
    });
  }

  async updateCategory(companyId: string, id: string, dto: UpdateCategoryDto) {
    const existing = await this.prisma.category.findFirst({ where: { id, companyId } });
    if (!existing) throw new NotFoundException('Category not found');

    if (dto.parentId !== undefined) {
      await this.ensureNoCategoryCycle(companyId, id, dto.parentId);
    }

    return this.prisma.category.update({
      where: { id: existing.id },
      data: {
        ...(dto.name !== undefined ? { name: dto.name.trim() } : {}),
        ...(dto.nameAr !== undefined ? { nameAr: dto.nameAr?.trim() ?? null } : {}),
        ...(dto.parentId !== undefined ? { parentId: dto.parentId } : {}),
        ...(dto.sortOrder !== undefined ? { sortOrder: dto.sortOrder } : {}),
        ...(dto.isActive !== undefined ? { isActive: dto.isActive } : {}),
        version: { increment: 1 },
      },
      include: { parent: { select: { id: true, name: true, nameAr: true } } },
    });
  }

  async deleteCategory(companyId: string, id: string) {
    const existing = await this.prisma.category.findFirst({
      where: { id, companyId },
      include: {
        _count: {
          select: {
            children: { where: { isActive: true } },
            products: { where: { deletedAt: null } },
          },
        },
      },
    });
    if (!existing) throw new NotFoundException('Category not found');
    if (existing._count.children > 0 || existing._count.products > 0) {
      throw new ConflictException({
        errorCode: 'CATEGORY_IN_USE',
        message: 'Cannot delete a category with active sub-categories or products',
      });
    }
    await this.prisma.category.delete({ where: { id: existing.id } });
    return { deleted: true };
  }

  // ==========================================
  // Brands CRUD
  // ==========================================

  listBrands(companyId: string) {
    return this.prisma.brand.findMany({
      where: { companyId, isActive: true },
      include: { _count: { select: { products: true } } },
      orderBy: { name: 'asc' },
    });
  }

  async createBrand(companyId: string, dto: CreateBrandDto, tenantId?: string | null) {
    const dup = await this.prisma.brand.findUnique({
      where: { companyId_name: { companyId, name: dto.name.trim() } },
    });
    if (dup) {
      throw new ConflictException({
        errorCode: 'DUPLICATE_BRAND',
        message: `Brand "${dto.name.trim()}" already exists`,
      });
    }
    const company = await this.prisma.company.findUnique({ where: { id: companyId } });
    return this.prisma.brand.create({
      data: {
        tenantId: tenantId ?? company?.tenantId ?? null,
        companyId,
        name: dto.name.trim(),
        nameAr: dto.nameAr?.trim() ?? null,
        logoUrl: dto.logoUrl ?? null,
      },
    });
  }

  async updateBrand(companyId: string, id: string, dto: UpdateBrandDto) {
    const existing = await this.prisma.brand.findFirst({ where: { id, companyId } });
    if (!existing) throw new NotFoundException('Brand not found');

    if (dto.name && dto.name.trim() !== existing.name) {
      const dup = await this.prisma.brand.findUnique({
        where: { companyId_name: { companyId, name: dto.name.trim() } },
      });
      if (dup) {
        throw new ConflictException({
          errorCode: 'DUPLICATE_BRAND',
          message: `Brand "${dto.name.trim()}" already exists`,
        });
      }
    }

    return this.prisma.brand.update({
      where: { id: existing.id },
      data: {
        ...(dto.name !== undefined ? { name: dto.name.trim() } : {}),
        ...(dto.nameAr !== undefined ? { nameAr: dto.nameAr?.trim() ?? null } : {}),
        ...(dto.logoUrl !== undefined ? { logoUrl: dto.logoUrl } : {}),
        ...(dto.isActive !== undefined ? { isActive: dto.isActive } : {}),
      },
    });
  }

  async deleteBrand(companyId: string, id: string) {
    const existing = await this.prisma.brand.findFirst({
      where: { id, companyId },
      include: { _count: { select: { products: { where: { deletedAt: null } } } } },
    });
    if (!existing) throw new NotFoundException('Brand not found');
    if (existing._count.products > 0) {
      throw new ConflictException({
        errorCode: 'BRAND_IN_USE',
        message: 'Cannot delete a brand assigned to existing products',
      });
    }
    await this.prisma.brand.delete({ where: { id: existing.id } });
    return { deleted: true };
  }

  // ==========================================
  // Units CRUD
  // ==========================================

  listUnits(companyId: string) {
    return this.prisma.unit.findMany({
      where: { companyId },
      orderBy: [{ name: 'asc' }],
    });
  }

  async createUnit(companyId: string, dto: CreateUnitDto, tenantId?: string | null) {
    const company = await this.prisma.company.findUnique({ where: { id: companyId } });
    return this.prisma.unit.create({
      data: {
        tenantId: tenantId ?? company?.tenantId ?? null,
        companyId,
        code: dto.code?.trim().toUpperCase() ?? null,
        name: dto.name.trim(),
        nameAr: dto.nameAr?.trim() ?? null,
        symbol: dto.symbol.trim(),
        isFractional: dto.isFractional ?? false,
      },
    });
  }

  async updateUnit(companyId: string, id: string, dto: UpdateUnitDto) {
    const existing = await this.prisma.unit.findFirst({ where: { id, companyId } });
    if (!existing) throw new NotFoundException('Unit not found');
    return this.prisma.unit.update({
      where: { id: existing.id },
      data: {
        ...(dto.code !== undefined ? { code: dto.code?.trim().toUpperCase() ?? null } : {}),
        ...(dto.name !== undefined ? { name: dto.name.trim() } : {}),
        ...(dto.nameAr !== undefined ? { nameAr: dto.nameAr?.trim() ?? null } : {}),
        ...(dto.symbol !== undefined ? { symbol: dto.symbol.trim() } : {}),
        ...(dto.isFractional !== undefined ? { isFractional: dto.isFractional } : {}),
      },
    });
  }

  async deleteUnit(companyId: string, id: string) {
    const existing = await this.prisma.unit.findFirst({
      where: { id, companyId },
      include: { _count: { select: { products: true, conversions: true, barcodes: true } } },
    });
    if (!existing) throw new NotFoundException('Unit not found');
    if (
      existing._count.products > 0 ||
      existing._count.conversions > 0 ||
      existing._count.barcodes > 0
    ) {
      throw new ConflictException({
        errorCode: 'UNIT_IN_USE',
        message: 'Cannot delete unit referenced by products, conversions, or barcodes',
      });
    }
    await this.prisma.unit.delete({ where: { id: existing.id } });
    return { deleted: true };
  }

  // ==========================================
  // Atomic CSV Import & Export
  // ==========================================

  private parseCsv(raw: string): string[][] {
    const rows: string[][] = [];
    let currentRow: string[] = [];
    let currentCell = '';
    let inQuotes = false;

    const text = raw.replace(/\r\n/g, '\n').replace(/\r/g, '\n').trim();
    for (let i = 0; i < text.length; i++) {
      const ch = text[i];
      if (inQuotes) {
        if (ch === '"' && text[i + 1] === '"') {
          currentCell += '"';
          i++;
        } else if (ch === '"') {
          inQuotes = false;
        } else {
          currentCell += ch;
        }
      } else if (ch === '"') {
        inQuotes = true;
      } else if (ch === ',') {
        currentRow.push(currentCell.trim());
        currentCell = '';
      } else if (ch === '\n') {
        currentRow.push(currentCell.trim());
        if (currentRow.some((cell) => cell.length > 0)) {
          rows.push(currentRow);
        }
        currentRow = [];
        currentCell = '';
      } else {
        currentCell += ch;
      }
    }
    currentRow.push(currentCell.trim());
    if (currentRow.some((cell) => cell.length > 0)) {
      rows.push(currentRow);
    }
    return rows;
  }

  private escapeCsvCell(value: string | null | undefined): string {
    const str = value ?? '';
    if (/[",\n\r]/.test(str)) {
      return `"${str.replace(/"/g, '""')}"`;
    }
    return str;
  }

  /**
   * Validates and imports product rows atomically from CSV. If any row fails validation,
   * zero rows are persisted and per-row error details are returned.
   */
  async importProductsCsv(
    companyId: string,
    tenantId: string | null | undefined,
    actorUserId: string | null | undefined,
    csvContent: string,
    ipAddress?: string,
  ) {
    const rows = this.parseCsv(csvContent);
    if (rows.length < 2) {
      throw new BadRequestException({
        errorCode: 'EMPTY_CSV',
        message: 'CSV must contain a header row and at least one data row',
      });
    }

    const headers = rows[0].map((h) => h.toLowerCase());
    const colIdx = (name: string) => headers.indexOf(name.toLowerCase());

    if (colIdx('name') === -1 || colIdx('costprice') === -1 || colIdx('saleprice') === -1) {
      throw new BadRequestException({
        errorCode: 'INVALID_CSV_HEADER',
        message: 'CSV header must include at least name, costPrice, salePrice',
      });
    }

    const [units, categories, brands, existingProducts, existingBarcodes] = await Promise.all([
      this.prisma.unit.findMany({ where: { companyId } }),
      this.prisma.category.findMany({ where: { companyId } }),
      this.prisma.brand.findMany({ where: { companyId } }),
      this.prisma.product.findMany({ where: { companyId }, select: { sku: true } }),
      this.prisma.barcode.findMany({
        where: { product: { companyId, deletedAt: null } },
        select: { code: true },
      }),
    ]);

    const unitByKey = new Map<string, string>();
    for (const u of units) {
      if (u.code) unitByKey.set(u.code.toLowerCase(), u.id);
      unitByKey.set(u.symbol.toLowerCase(), u.id);
      unitByKey.set(u.name.toLowerCase(), u.id);
    }
    const defaultUnitId = unitByKey.get('pcs') ?? units[0]?.id;

    const categoryByName = new Map(categories.map((c) => [c.name.toLowerCase(), c.id]));
    const brandByName = new Map(brands.map((b) => [b.name.toLowerCase(), b.id]));
    const knownSkus = new Set(existingProducts.map((p) => p.sku.toLowerCase()));
    const knownBarcodes = new Set(existingBarcodes.map((b) => b.code));

    const errors: CsvImportRowError[] = [];
    const preparedRows: Array<{
      sku?: string;
      name: string;
      nameAr?: string;
      categoryName?: string;
      brandName?: string;
      baseUnitId: string;
      costPrice: Prisma.Decimal;
      salePrice: Prisma.Decimal;
      taxRate: Prisma.Decimal;
      minStockLevel: Prisma.Decimal;
      barcode?: string;
      trackBatches: boolean;
      trackExpiry: boolean;
    }> = [];

    const readCell = (cells: string[], col: string) => {
      const idx = colIdx(col);
      return idx >= 0 && idx < cells.length ? cells[idx] : '';
    };

    for (let r = 1; r < rows.length; r++) {
      const cells = rows[r];
      const rowNum = r + 1;
      const sku = readCell(cells, 'sku');
      const name = readCell(cells, 'name');
      const costRaw = readCell(cells, 'costPrice');
      const saleRaw = readCell(cells, 'salePrice');
      const unitRaw = readCell(cells, 'baseUnit');
      const barcode = readCell(cells, 'barcode');

      if (!name) {
        errors.push({ row: rowNum, sku, message: 'Product name is required' });
        continue;
      }

      let costPrice: Prisma.Decimal;
      let salePrice: Prisma.Decimal;
      let taxRate: Prisma.Decimal;
      let minStockLevel: Prisma.Decimal;
      try {
        costPrice = new Prisma.Decimal(costRaw);
        salePrice = new Prisma.Decimal(saleRaw);
        taxRate = new Prisma.Decimal(readCell(cells, 'taxRate') || '0');
        minStockLevel = new Prisma.Decimal(readCell(cells, 'minStockLevel') || '0');
      } catch {
        errors.push({ row: rowNum, sku, message: 'Invalid decimal format in price, taxRate, or minStockLevel' });
        continue;
      }

      if (costPrice.lt(0) || salePrice.lt(0) || salePrice.lt(costPrice)) {
        errors.push({
          row: rowNum,
          sku,
          message: 'Sale price must be >= cost price and non-negative',
        });
        continue;
      }

      const resolvedUnitId = unitRaw ? unitByKey.get(unitRaw.toLowerCase()) : defaultUnitId;
      if (!resolvedUnitId) {
        errors.push({ row: rowNum, sku, message: `Unknown baseUnit "${unitRaw}"` });
        continue;
      }

      if (sku) {
        if (knownSkus.has(sku.toLowerCase())) {
          errors.push({ row: rowNum, sku, message: `Duplicate SKU "${sku}"` });
          continue;
        }
        knownSkus.add(sku.toLowerCase());
      }

      if (barcode) {
        if (knownBarcodes.has(barcode)) {
          errors.push({ row: rowNum, sku, message: `Duplicate barcode "${barcode}"` });
          continue;
        }
        knownBarcodes.add(barcode);
      }

      preparedRows.push({
        sku: sku || undefined,
        name,
        nameAr: readCell(cells, 'nameAr') || undefined,
        categoryName: readCell(cells, 'category') || undefined,
        brandName: readCell(cells, 'brand') || undefined,
        baseUnitId: resolvedUnitId,
        costPrice,
        salePrice,
        taxRate,
        minStockLevel,
        barcode: barcode || undefined,
        trackBatches: readCell(cells, 'trackBatches').toLowerCase() === 'true',
        trackExpiry: readCell(cells, 'trackExpiry').toLowerCase() === 'true',
      });
    }

    if (errors.length > 0) {
      return { imported: 0, failed: errors.length, errors };
    }

    const company = await this.prisma.company.findUnique({ where: { id: companyId } });
    const resolvedTenantId = tenantId ?? company?.tenantId ?? null;

    const createdProducts = await this.prisma.$transaction(async (tx) => {
      const results: Array<{ id: string }> = [];
      for (const item of preparedRows) {
        let categoryId: string | null = null;
        if (item.categoryName) {
          const key = item.categoryName.toLowerCase();
          categoryId = categoryByName.get(key) ?? null;
          if (!categoryId) {
            const cat = await tx.category.create({
              data: { tenantId: resolvedTenantId, companyId, name: item.categoryName },
            });
            categoryId = cat.id;
            categoryByName.set(key, cat.id);
          }
        }

        let brandId: string | null = null;
        if (item.brandName) {
          const key = item.brandName.toLowerCase();
          brandId = brandByName.get(key) ?? null;
          if (!brandId) {
            const brand = await tx.brand.create({
              data: { tenantId: resolvedTenantId, companyId, name: item.brandName },
            });
            brandId = brand.id;
            brandByName.set(key, brand.id);
          }
        }

        const sku = item.sku ?? (await this.generateNextSku(tx, companyId));
        const prod = await tx.product.create({
          data: {
            tenantId: resolvedTenantId,
            companyId,
            categoryId,
            brandId,
            baseUnitId: item.baseUnitId,
            sku,
            name: item.name,
            nameAr: item.nameAr ?? null,
            costPrice: item.costPrice,
            salePrice: item.salePrice,
            taxRate: item.taxRate,
            minStockLevel: item.minStockLevel,
            trackBatches: item.trackBatches,
            trackExpiry: item.trackExpiry,
          },
        });

        if (item.barcode) {
          await tx.barcode.create({
            data: {
              productId: prod.id,
              unitId: item.baseUnitId,
              code: item.barcode,
              isPrimary: true,
            },
          });
        }
        results.push(prod);
      }

      if (actorUserId) {
        await tx.auditLog.create({
          data: {
            tenantId: resolvedTenantId,
            userId: actorUserId,
            action: 'PRODUCTS_IMPORTED_CSV',
            entityType: 'COMPANY',
            entityId: companyId,
            newValues: { importedCount: results.length },
            ipAddress: ipAddress ?? null,
          },
        });
      }

      return results;
    });

    return { imported: createdProducts.length, failed: 0, errors: [] };
  }

  /**
   * Exports active catalog products as RFC-4180 CSV with exact decimal strings.
   */
  async exportProductsCsv(companyId: string, search?: string): Promise<string> {
    const { items } = await this.findAll(companyId, search, 1, 5000);
    const header =
      'sku,name,nameAr,category,brand,baseUnit,costPrice,salePrice,taxRate,minStockLevel,barcode,trackBatches,trackExpiry';
    const lines = [header];

    for (const p of items) {
      const primaryBarcode = p.barcodes.find((b) => b.isPrimary)?.code ?? p.barcodes[0]?.code ?? '';
      lines.push(
        [
          this.escapeCsvCell(p.sku),
          this.escapeCsvCell(p.name),
          this.escapeCsvCell(p.nameAr),
          this.escapeCsvCell(p.category?.name),
          this.escapeCsvCell(p.brand?.name),
          this.escapeCsvCell(p.baseUnit.code ?? p.baseUnit.symbol),
          this.escapeCsvCell(p.costPrice.toFixed(2)),
          this.escapeCsvCell(p.salePrice.toFixed(2)),
          this.escapeCsvCell(p.taxRate.toFixed(2)),
          this.escapeCsvCell(p.minStockLevel.toFixed(3)),
          this.escapeCsvCell(primaryBarcode),
          p.trackBatches ? 'true' : 'false',
          p.trackExpiry ? 'true' : 'false',
        ].join(','),
      );
    }

    return lines.join('\n');
  }
}
