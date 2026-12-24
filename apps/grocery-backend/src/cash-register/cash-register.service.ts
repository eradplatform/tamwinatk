import { BadRequestException, Injectable, NotFoundException } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import {
  CloseCashShiftDto,
  CreateCashRegisterDto,
  OpenCashShiftDto,
} from './dto/cash-register.dto';

/**
 * Service managing POS cash registers and cashier shift open/close cash reconciliation.
 */
@Injectable()
export class CashRegisterService {
  /**
   * Injects PrismaService for register and shift persistence.
   */
  constructor(private readonly prisma: PrismaService) {}

  /**
   * Lists active cash registers, optionally filtered by branchId.
   */
  listRegisters(branchId?: string) {
    // Query active registers sorted alphabetically
    return this.prisma.cashRegister.findMany({
      where: branchId ? { branchId, isActive: true } : { isActive: true },
      orderBy: { name: 'asc' },
    });
  }

  /**
   * Creates a new cash register terminal under a branch.
   */
  createRegister(dto: CreateCashRegisterDto) {
    // Persist register record
    return this.prisma.cashRegister.create({
      data: {
        branchId: dto.branchId,
        name: dto.name,
      },
    });
  }

  /**
   * Returns the currently open shift for the given cashier, or null if none is open.
   */
  async getCurrentShift(userId: string) {
    // Find latest OPEN shift belonging to the cashier
    return this.prisma.cashShift.findFirst({
      where: { userId, status: 'OPEN' },
      include: { cashRegister: true },
      orderBy: { openedAt: 'desc' },
    });
  }

  /**
   * Opens a new cashier shift after verifying neither the cashier nor register already has an open shift.
   */
  async openShift(userId: string, dto: OpenCashShiftDto) {
    // Check for any conflicting OPEN shift on the cashier or target register
    const existing = await this.prisma.cashShift.findFirst({
      where: {
        OR: [{ userId, status: 'OPEN' }, { cashRegisterId: dto.cashRegisterId, status: 'OPEN' }],
      },
    });

    // Reject concurrent open shifts to keep drawer accountability clean
    if (existing) {
      throw new BadRequestException('An open shift already exists for this cashier or register');
    }

    // Create the OPEN shift with Decimal opening balance
    return this.prisma.cashShift.create({
      data: {
        cashRegisterId: dto.cashRegisterId,
        userId,
        openingBalance: new Prisma.Decimal(dto.openingBalance),
        status: 'OPEN',
        notes: dto.notes,
      },
      include: { cashRegister: true },
    });
  }

  /**
   * Closes an open shift, computing expected cash from CASH payments minus CASH returns,
   * and recording any over/short variance.
   */
  async closeShift(shiftId: string, dto: CloseCashShiftDto) {
    // Load shift along with posted (non-held, non-cancelled) sales invoices and their payments
    const shift = await this.prisma.cashShift.findUnique({
      where: { id: shiftId },
      include: {
        salesInvoices: {
          where: { isHeld: false, status: { not: 'CANCELLED' } },
          include: { payments: true },
        },
      },
    });

    // Throw HTTP 404 if shift UUID does not exist
    if (!shift) {
      throw new NotFoundException('Cash shift not found');
    }
    // Reject closing an already-closed shift
    if (shift.status !== 'OPEN') {
      throw new BadRequestException('Cash shift is already closed');
    }

    // Accumulate net CASH drawer inflows across all shift invoices
    let cashSalesTotal = new Prisma.Decimal(0);
    for (const inv of shift.salesInvoices) {
      for (const pay of inv.payments) {
        // Only physical CASH payments affect drawer expected cash balance
        if (pay.method === 'CASH') {
          const amt = new Prisma.Decimal(pay.amount);
          // Subtract cash refunds for return invoices; add cash received for sales
          cashSalesTotal = inv.isReturn ? cashSalesTotal.minus(amt) : cashSalesTotal.plus(amt);
        }
      }
    }

    // Expected drawer total = opening float + net cash sales
    const expectedBalance = new Prisma.Decimal(shift.openingBalance).plus(cashSalesTotal);
    // Parse counted closing cash amount
    const closingBalance = new Prisma.Decimal(dto.closingBalance);
    // Variance = counted - expected (negative means short, positive means over)
    const variance = closingBalance.minus(expectedBalance);

    // Persist closing figures and mark shift CLOSED
    return this.prisma.cashShift.update({
      where: { id: shiftId },
      data: {
        closingBalance,
        expectedBalance,
        variance,
        closedAt: new Date(),
        status: 'CLOSED',
        notes: dto.notes ?? shift.notes,
      },
    });
  }
}
