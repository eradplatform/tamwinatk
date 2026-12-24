import { Injectable } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import { CreateSupplierDto, CreateSupplierPaymentDto } from './dto/suppliers.dto';

/**
 * Service managing supplier accounts, search queries, and supplier payment disbursements.
 */
@Injectable()
export class SuppliersService {
  /**
   * Injects PrismaService for supplier and payment persistence.
   */
  constructor(private readonly prisma: PrismaService) {}

  /**
   * Lists paginated active suppliers scoped by company and optional search text.
   */
  async findAll(companyId: string, search?: string, page = 1, limit = 25) {
    // Filter active suppliers belonging to the tenant company
    const where: any = { companyId, isActive: true };
    // Apply case-insensitive substring search across name, Arabic name, and code
    if (search) {
      where.OR = [
        { name: { contains: search, mode: 'insensitive' } },
        { nameAr: { contains: search, mode: 'insensitive' } },
        { code: { contains: search, mode: 'insensitive' } },
      ];
    }

    // Fetch current page and total count in parallel
    const [items, total] = await Promise.all([
      this.prisma.supplier.findMany({
        where,
        skip: (page - 1) * limit,
        take: limit,
        orderBy: { name: 'asc' },
      }),
      this.prisma.supplier.count({ where }),
    ]);

    // Return paginated supplier list
    return { items, total, page, limit };
  }

  /**
   * Creates a new supplier record under the tenant company.
   */
  create(companyId: string, dto: CreateSupplierDto) {
    // Persist supplier entity
    return this.prisma.supplier.create({
      data: { companyId, ...dto },
    });
  }

  /**
   * Atomically records a supplier payment and decrements the supplier's payable balance.
   */
  recordPayment(userId: string, dto: CreateSupplierPaymentDto) {
    // Parse exact Decimal payment amount
    const amount = new Prisma.Decimal(dto.amount);
    // Execute payment insert and payable balance decrement inside one ACID transaction
    return this.prisma.$transaction(async (tx) => {
      // Create immutable payment record
      const payment = await tx.supplierPayment.create({
        data: {
          supplierId: dto.supplierId,
          branchId: dto.branchId,
          amount,
          paymentMethod: dto.paymentMethod,
          referenceNo: dto.referenceNo,
          notes: dto.notes,
          createdBy: userId,
        },
      });

      // Reduce supplier's outstanding payable balance
      await tx.supplier.update({
        where: { id: dto.supplierId },
        data: { balance: { decrement: amount } },
      });

      // Return recorded payment
      return payment;
    });
  }

  /**
   * Lists the 100 most recent supplier payments, optionally filtered by supplierId.
   */
  listPayments(supplierId?: string) {
    // Query supplier payment ledger ordered newest first
    return this.prisma.supplierPayment.findMany({
      where: supplierId ? { supplierId } : undefined,
      include: { supplier: true },
      orderBy: { createdAt: 'desc' },
      take: 100,
    });
  }
}
