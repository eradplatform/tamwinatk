import { BadRequestException, Injectable, NotFoundException } from '@nestjs/common';
import { CustomerTransactionType, Prisma } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import {
  AssignCustomerGroupDto,
  CreateCustomerGroupDto,
  CreateCustomerTransactionDto,
  CustomerPaymentDto,
  LoyaltyPointsDto,
  SetCustomerFreezeDto,
} from './dto/customer-operations.dto';
import { CreateCustomerDto, UpdateCustomerDto } from './dto/create-customer.dto';

/**
 * Signed customer mutation applied inside a caller-owned transaction. Every balance
 * or loyalty change funnels through applies so the immutable ledger cannot drift.
 */
export interface CustomerBalanceChange {
  // Target customer UUID
  customerId: string;
  // Signed balance delta (positive increases receivable, negative decreases it)
  amount: Prisma.Decimal;
  // Ledger classification
  type: CustomerTransactionType;
  // Optional originating document type
  referenceType?: string;
  // Optional originating document UUID
  referenceId?: string;
  // Optional audit note
  notes?: string | null;
  // Authenticated actor UUID
  createdBy: string;
  // Signed loyalty point delta (positive earns, negative redeems)
  loyaltyDelta?: Prisma.Decimal;
  // When true, positive balances may not exceed the configured credit limit
  enforceCreditLimit?: boolean;
}

/**
 * Service managing customer master records, groups, the immutable account ledger,
 * credit limits, account payments, and loyalty point earn/redeem.
 */
@Injectable()
export class CustomersService {
  /**
   * Injects PrismaService for customer queries, ledger writes, and configuration.
   */
  constructor(private readonly prisma: PrismaService) {}

  /**
   * Returns a paginated list of active customers filtered by optional name, phone, or code.
   */
  async findAll(companyId: string, search?: string, page = 1, limit = 25) {
    // Scope to active customers of the authenticated company
    const where: any = { companyId, isActive: true };
    // Apply case-insensitive OR search across name, Arabic name, phone, and code
    if (search) {
      where.OR = [
        { name: { contains: search, mode: 'insensitive' } },
        { nameAr: { contains: search, mode: 'insensitive' } },
        { phone: { contains: search, mode: 'insensitive' } },
        { code: { contains: search, mode: 'insensitive' } },
      ];
    }

    // Fetch current page and total count in parallel
    const [items, total] = await Promise.all([
      this.prisma.customer.findMany({
        where,
        include: { group: true },
        skip: (page - 1) * limit,
        take: limit,
        orderBy: { name: 'asc' },
      }),
      this.prisma.customer.count({ where }),
    ]);

    // Return paginated response envelope
    return { items, total, page, limit };
  }

  private async generateNextCustomerCode(companyId: string): Promise<string> {
    const existing = await this.prisma.customer.findMany({
      where: { companyId, code: { startsWith: 'CUST-' } },
      select: { code: true },
    });
    let maxNum = 0;
    for (const row of existing) {
      const match = /^CUST-(\d+)$/i.exec(row.code);
      if (match) {
        const n = parseInt(match[1], 10);
        if (n > maxNum) maxNum = n;
      }
    }
    return `CUST-${String(maxNum + 1).padStart(4, '0')}`;
  }

  /**
   * Creates a new customer record scoped to the tenant company.
   */
  async create(companyId: string, dto: CreateCustomerDto) {
    const code = dto.code?.trim() || (await this.generateNextCustomerCode(companyId));
    // Persist customer with Decimal creditLimit (default 0)
    return this.prisma.customer.create({
      data: {
        companyId,
        code,
        name: dto.name.trim(),
        nameAr: dto.nameAr?.trim() || undefined,
        phone: dto.phone?.trim() || undefined,
        email: dto.email?.trim() || undefined,
        address: dto.address?.trim() || dto.notes?.trim() || undefined,
        creditLimit: dto.creditLimit ? new Prisma.Decimal(dto.creditLimit) : new Prisma.Decimal(0),
        createdAt: new Date(),
      },
    });
  }

  /**
   * Updates an existing customer profile while keeping the code unique per company.
   */
  async update(companyId: string, customerId: string, dto: UpdateCustomerDto) {
    // Ensure the customer belongs to the authenticated company
    const customer = await this.prisma.customer.findFirst({
      where: { id: customerId, companyId },
      select: { id: true, code: true },
    });
    if (!customer) {
      throw new NotFoundException('Customer not found');
    }

    // Validate and normalize the optional replacement code
    let nextCode: string | undefined;
    if (dto.code !== undefined) {
      nextCode = dto.code.trim();
      if (!nextCode) {
        throw new BadRequestException('CUSTOMER_CODE_REQUIRED');
      }
      if (nextCode !== customer.code) {
        const duplicate = await this.prisma.customer.findFirst({
          where: { companyId, code: nextCode, id: { not: customerId } },
          select: { id: true },
        });
        if (duplicate) {
          throw new BadRequestException('CUSTOMER_CODE_EXISTS');
        }
      }
    }

    // Normalize the optional name and reject blank replacements
    let nextName: string | undefined;
    if (dto.name !== undefined) {
      nextName = dto.name.trim();
      if (!nextName) {
        throw new BadRequestException('CUSTOMER_NAME_REQUIRED');
      }
    }

    return this.prisma.customer.update({
      where: { id: customerId },
      data: {
        ...(nextCode !== undefined ? { code: nextCode } : {}),
        ...(nextName !== undefined ? { name: nextName } : {}),
        ...(dto.nameAr !== undefined ? { nameAr: dto.nameAr.trim() || null } : {}),
        ...(dto.phone !== undefined ? { phone: dto.phone.trim() || null } : {}),
        ...(dto.email !== undefined ? { email: dto.email.trim() || null } : {}),
        ...(dto.address !== undefined
          ? { address: dto.address.trim() || null }
          : dto.notes !== undefined
            ? { address: dto.notes.trim() || null }
            : {}),
        ...(dto.creditLimit !== undefined
          ? { creditLimit: new Prisma.Decimal(dto.creditLimit) }
          : {}),
      },
      include: { group: true },
    });
  }

  /**
   * Soft-deletes a customer by deactivating the account while preserving its ledger.
   */
  async remove(companyId: string, customerId: string) {
    // Ensure the customer belongs to the authenticated company
    const customer = await this.prisma.customer.findFirst({
      where: { id: customerId, companyId },
      select: { id: true },
    });
    if (!customer) {
      throw new NotFoundException('Customer not found');
    }

    // Deactivate instead of hard deleting so invoices and ledger rows stay intact
    return this.prisma.customer.update({
      where: { id: customerId },
      data: { isActive: false },
    });
  }

  /**
   * Freezes or unfreezes all future balance movements for a customer account.
   */
  async setBalanceFrozen(
    companyId: string,
    customerId: string,
    dto: SetCustomerFreezeDto,
  ) {
    // Ensure the customer belongs to the authenticated company
    const customer = await this.prisma.customer.findFirst({
      where: { id: customerId, companyId },
      select: { id: true },
    });
    if (!customer) {
      throw new NotFoundException('Customer not found');
    }

    return this.prisma.customer.update({
      where: { id: customerId },
      data: { isBalanceFrozen: dto.frozen },
    });
  }

  /**
   * Retrieves a customer's profile with their group, recent invoices, and ledger.
   */
  async getLedger(companyId: string, customerId: string) {    // Load customer scoped to companyId with non-held invoices and recent ledger rows
    const customer = await this.prisma.customer.findFirst({
      where: { id: customerId, companyId },
      include: {
        group: true,
        salesInvoices: {
          where: { isHeld: false },
          include: { payments: true },
          orderBy: { createdAt: 'desc' },
          take: 100,
        },
        transactions: {
          orderBy: { createdAt: 'desc' },
          take: 100,
        },
      },
    });

    // Reject if customer does not exist in this company
    if (!customer) {
      throw new NotFoundException('Customer not found');
    }

    // Return customer statement, invoice history, and immutable ledger
    return customer;
  }

  /**
   * Applies one signed balance/loyalty mutation and appends the matching immutable
   * CustomerTransaction row inside the caller's transaction.
   */
  async applyBalanceChange(tx: Prisma.TransactionClient, change: CustomerBalanceChange) {
    // Load the current account values, freeze flag, and credit limit
    const customer = await tx.customer.findUnique({
      where: { id: change.customerId },
      select: {
        balance: true,
        loyaltyPoints: true,
        creditLimit: true,
        isBalanceFrozen: true,
      },
    });
    if (!customer) {
      throw new NotFoundException('Customer not found');
    }

    // Frozen accounts reject every balance movement until explicitly unfrozen
    if (customer.isBalanceFrozen && !change.amount.isZero()) {
      throw new BadRequestException('CUSTOMER_BALANCE_FROZEN');
    }

    // Normalize the optional loyalty delta
    const loyaltyDelta = change.loyaltyDelta ?? new Prisma.Decimal(0);

    // Reject loyalty redemptions that would drive points below zero
    if (customer.loyaltyPoints.plus(loyaltyDelta).lt(0)) {
      throw new BadRequestException('INSUFFICIENT_LOYALTY_POINTS');
    }

    // Enforce the credit limit before increasing an outstanding balance
    if (change.enforceCreditLimit && change.amount.gt(0)) {
      const nextBalance = customer.balance.plus(change.amount);
      if (nextBalance.gt(customer.creditLimit)) {
        throw new BadRequestException(
          `CREDIT_LIMIT_EXCEEDED: limit ${customer.creditLimit.toString()} balance ${customer.balance.toString()} requested ${change.amount.toString()}`,
        );
      }
    }

    // Apply atomic increments and read the resulting authoritative values
    const updated = await tx.customer.update({
      where: { id: change.customerId },
      data: {
        balance: { increment: change.amount },
        ...(loyaltyDelta.isZero() ? {} : { loyaltyPoints: { increment: loyaltyDelta } }),
      },
      select: { balance: true, loyaltyPoints: true },
    });

    // Concurrent redemptions must not commit a negative loyalty balance
    if (updated.loyaltyPoints.lt(0)) {
      throw new BadRequestException('INSUFFICIENT_LOYALTY_POINTS');
    }

    // Append the immutable ledger row with the post-change balances
    const transaction = await tx.customerTransaction.create({
      data: {
        customerId: change.customerId,
        type: change.type,
        amount: change.amount,
        balanceAfter: updated.balance,
        loyaltyDelta,
        loyaltyAfter: updated.loyaltyPoints,
        referenceType: change.referenceType,
        referenceId: change.referenceId,
        notes: change.notes ?? undefined,
        createdBy: change.createdBy,
      },
    });

    // Return the post-change account and ledger row
    return { customer: updated, transaction };
  }

  /**
   * Lists the company's customer groups.
   */
  listGroups(companyId: string) {
    // Return active groups alphabetically with their assigned customer counts
    return this.prisma.customerGroup.findMany({
      where: { companyId, isActive: true },
      include: { _count: { select: { customers: true } } },
      orderBy: { name: 'asc' },
    });
  }

  /**
   * Lists customer account transactions across the company (global ledger view).
   */
  async listTransactions(
    companyId: string,
    filters: { customerId?: string; type?: string; search?: string; page: number; limit: number },
  ) {
    const where: Prisma.CustomerTransactionWhereInput = {
      customer: { companyId },
      ...(filters.customerId ? { customerId: filters.customerId } : {}),
      ...(filters.type ? { type: filters.type as any } : {}),
      ...(filters.search
        ? {
            OR: [
              { customer: { name: { contains: filters.search, mode: 'insensitive' } } },
              { customer: { code: { contains: filters.search, mode: 'insensitive' } } },
              { customer: { phone: { contains: filters.search, mode: 'insensitive' } } },
              { notes: { contains: filters.search, mode: 'insensitive' } } as any,
            ],
          }
        : {}),
    };

    const [items, total] = await Promise.all([
      this.prisma.customerTransaction.findMany({
        where,
        include: {
          customer: { select: { id: true, code: true, name: true, phone: true } },
        },
        orderBy: { createdAt: 'desc' },
        skip: (filters.page - 1) * filters.limit,
        take: filters.limit,
      }),
      this.prisma.customerTransaction.count({ where }),
    ]);

    return { items, total, page: filters.page, limit: filters.limit };
  }

  /**
   * Returns one summary row per customer with their account balance, movement
   * totals, transaction count, and last movement timestamp.
   */
  async listTransactionSummary(companyId: string, search?: string) {
    // Scope to the company's active customer directory
    const where: Prisma.CustomerWhereInput = { companyId, isActive: true };
    if (search) {
      where.OR = [
        { name: { contains: search, mode: 'insensitive' } },
        { nameAr: { contains: search, mode: 'insensitive' } },
        { phone: { contains: search, mode: 'insensitive' } },
        { code: { contains: search, mode: 'insensitive' } },
      ];
    }

    const customers = await this.prisma.customer.findMany({
      where,
      select: {
        id: true,
        code: true,
        name: true,
        nameAr: true,
        phone: true,
        balance: true,
        creditLimit: true,
        isBalanceFrozen: true,
      },
    });
    if (customers.length === 0) return { items: [] };

    const ids = customers.map((customer) => customer.id);

    // Aggregate all, positive (debt), and negative (payment) movement totals
    const [totals, debits, credits] = await Promise.all([
      this.prisma.customerTransaction.groupBy({
        by: ['customerId'],
        where: { customerId: { in: ids } },
        _sum: { amount: true },
        _count: { _all: true },
        _max: { createdAt: true },
      }),
      this.prisma.customerTransaction.groupBy({
        by: ['customerId'],
        where: { customerId: { in: ids }, amount: { gt: 0 } },
        _sum: { amount: true },
      }),
      this.prisma.customerTransaction.groupBy({
        by: ['customerId'],
        where: { customerId: { in: ids }, amount: { lt: 0 } },
        _sum: { amount: true },
      }),
    ]);

    const totalsByCustomer = new Map(totals.map((row) => [row.customerId, row]));
    const debitsByCustomer = new Map(debits.map((row) => [row.customerId, row]));
    const creditsByCustomer = new Map(credits.map((row) => [row.customerId, row]));

    const items = customers.map((customer) => {
      const total = totalsByCustomer.get(customer.id);
      const debit = debitsByCustomer.get(customer.id)?._sum?.amount;
      const credit = creditsByCustomer.get(customer.id)?._sum?.amount;
      return {
        ...customer,
        transactionCount: total?._count?._all ?? 0,
        totalDebit: debit ?? new Prisma.Decimal(0),
        totalCredit: credit ? credit.abs() : new Prisma.Decimal(0),
        lastTransactionAt: total?._max?.createdAt ?? null,
      };
    });

    // Most recently active customers first, idle accounts alphabetically after
    items.sort((a, b) => {
      const aTime = a.lastTransactionAt?.getTime() ?? 0;
      const bTime = b.lastTransactionAt?.getTime() ?? 0;
      if (aTime !== bTime) return bTime - aTime;
      return a.name.localeCompare(b.name);
    });

    return { items };
  }

  /**
   * Posts a manual ledger entry (credit sale, payment, or credit return) and
   * applies the matching signed balance change atomically.
   */
  async createTransaction(
    companyId: string,
    userId: string,
    dto: CreateCustomerTransactionDto,
  ) {
    // Validate the posted amount before touching the account
    const amount = new Prisma.Decimal(dto.amount);
    if (amount.lte(0)) {
      throw new BadRequestException('AMOUNT_MUST_BE_POSITIVE');
    }

    // Load the company-scoped account state and reject frozen balances
    const customer = await this.prisma.customer.findFirst({
      where: { id: dto.customerId, companyId },
      select: { balance: true, isBalanceFrozen: true },
    });
    if (!customer) {
      throw new NotFoundException('Customer not found');
    }
    if (customer.isBalanceFrozen) {
      throw new BadRequestException('CUSTOMER_BALANCE_FROZEN');
    }

    // Derive the signed balance delta from the ledger type
    let signed: Prisma.Decimal;
    switch (dto.type) {
      case 'SALE_CREDIT':
        // Credit sale increases the outstanding receivable
        signed = amount;
        break;
      case 'CUSTOMER_PAYMENT':
        // A payment may not exceed the outstanding receivable
        if (amount.gt(customer.balance)) {
          throw new BadRequestException(
            `PAYMENT_EXCEEDS_BALANCE: balance ${customer.balance.toString()} payment ${amount.toString()}`,
          );
        }
        signed = amount.neg();
        break;
      case 'RETURN_CREDIT':
        // Store credit reduces the outstanding receivable
        signed = amount.neg();
        break;
      default:
        throw new BadRequestException('UNSUPPORTED_MANUAL_TRANSACTION_TYPE');
    }

    // Fold the optional reference into the audit note
    const noteParts = [dto.referenceNo?.trim(), dto.notes?.trim()].filter(
      (value): value is string => !!value && value.length > 0,
    );

    // Apply the movement and append the immutable ledger row atomically
    return this.prisma.$transaction((tx) =>
      this.applyBalanceChange(tx, {
        customerId: dto.customerId,
        amount: signed,
        type: dto.type as CustomerTransactionType,
        referenceType: 'MANUAL_ENTRY',
        notes: noteParts.length > 0 ? noteParts.join(' · ') : undefined,
        createdBy: userId,
        enforceCreditLimit: dto.type === 'SALE_CREDIT',
      }),
    );
  }

  /**
   * Reverses one manual ledger entry by posting a CANCELLATION_REVERSAL row
   * with the opposite balance/loyalty delta. Automatic rows are never touched
   * and the original row stays in the immutable statement for auditing.
   */
  async reverseTransaction(
    companyId: string,
    userId: string,
    customerId: string,
    transactionId: string,
  ) {
    // Load the company-scoped ledger row that should be reversed
    const transaction = await this.prisma.customerTransaction.findFirst({
      where: {
        id: transactionId,
        customerId,
        customer: { companyId },
      },
    });
    if (!transaction) {
      throw new NotFoundException('Transaction not found');
    }

    // Only back-office manual entries are reversible; system-generated rows
    // (sale credits, payments, loyalty accrual) must be reversed by the owner
    // document instead.
    if (transaction.referenceType !== 'MANUAL_ENTRY') {
      throw new BadRequestException('ONLY_MANUAL_ENTRIES_REVERSIBLE');
    }
    if (transaction.type === CustomerTransactionType.CANCELLATION_REVERSAL) {
      throw new BadRequestException('ENTRY_ALREADY_REVERSED');
    }

    // Prevent reversing the same entry twice
    const existing = await this.prisma.customerTransaction.findFirst({
      where: {
        customerId,
        referenceType: 'CANCELLATION_REVERSAL',
        referenceId: transaction.id,
      },
      select: { id: true },
    });
    if (existing) {
      throw new BadRequestException('ENTRY_ALREADY_REVERSED');
    }

    // Post the opposite movement atomically and keep the audit trail
    return this.prisma.$transaction((tx) =>
      this.applyBalanceChange(tx, {
        customerId,
        amount: transaction.amount.neg(),
        type: CustomerTransactionType.CANCELLATION_REVERSAL,
        loyaltyDelta: transaction.loyaltyDelta.isZero()
          ? undefined
          : transaction.loyaltyDelta.neg(),
        referenceType: 'CANCELLATION_REVERSAL',
        referenceId: transaction.id,
        notes: `Reversal of ${transaction.type} ${transaction.id}`,
        createdBy: userId,
      }),
    );
  }

  /**
   * Creates a customer group unique by name within the company.
   */
  async createGroup(companyId: string, dto: CreateCustomerGroupDto) {
    // Pre-check the company/name uniqueness constraint for a clean error
    const existing = await this.prisma.customerGroup.findFirst({
      where: { companyId, name: dto.name },
    });
    if (existing) {
      throw new BadRequestException('A customer group with this name already exists');
    }

    // Persist the group
    return this.prisma.customerGroup.create({
      data: { companyId, name: dto.name, nameAr: dto.nameAr },
    });
  }

  /**
   * Assigns a customer to a company group, or clears the assignment when groupId is null.
   */
  async assignGroup(companyId: string, customerId: string, dto: AssignCustomerGroupDto) {
    // Ensure the customer belongs to the authenticated company
    const customer = await this.prisma.customer.findFirst({
      where: { id: customerId, companyId },
      select: { id: true },
    });
    if (!customer) {
      throw new NotFoundException('Customer not found');
    }

    // Validate the target group belongs to the same company when one is supplied
    if (dto.groupId) {
      const group = await this.prisma.customerGroup.findFirst({
        where: { id: dto.groupId, companyId, isActive: true },
        select: { id: true },
      });
      if (!group) {
        throw new NotFoundException('Customer group not found for company');
      }
    }

    // Apply or clear the assignment
    return this.prisma.customer.update({
      where: { id: customerId },
      data: { groupId: dto.groupId ?? null },
      include: { group: true },
    });
  }

  /**
   * Records a customer account payment, reducing the outstanding receivable and
   * appending a CUSTOMER_PAYMENT ledger row.
   */
  async recordPayment(
    companyId: string,
    userId: string,
    customerId: string,
    dto: CustomerPaymentDto,
  ) {
    // Parse and validate the payment amount
    const amount = new Prisma.Decimal(dto.amount);
    if (amount.lte(0)) {
      throw new BadRequestException('Payment amount must be positive');
    }

    // Load the company-scoped customer and reject overpayments
    const customer = await this.prisma.customer.findFirst({
      where: { id: customerId, companyId },
      select: { balance: true },
    });
    if (!customer) {
      throw new NotFoundException('Customer not found');
    }
    if (amount.gt(customer.balance)) {
      throw new BadRequestException(
        `PAYMENT_EXCEEDS_BALANCE: balance ${customer.balance.toString()} payment ${amount.toString()}`,
      );
    }

    // Apply the payment and ledger row atomically
    return this.prisma.$transaction(async (tx) =>
      this.applyBalanceChange(tx, {
        customerId,
        amount: amount.neg(),
        type: CustomerTransactionType.CUSTOMER_PAYMENT,
        referenceType: 'CUSTOMER_PAYMENT',
        notes: dto.notes ?? dto.referenceNo,
        createdBy: userId,
      }),
    );
  }

  /**
   * Settles a customer's entire outstanding balance with one ledger payment.
   */
  async settleAccount(companyId: string, userId: string, customerId: string) {
    // Load the company-scoped account and its current outstanding balance
    const customer = await this.prisma.customer.findFirst({
      where: { id: customerId, companyId },
      select: { balance: true, isBalanceFrozen: true },
    });
    if (!customer) {
      throw new NotFoundException('Customer not found');
    }
    if (customer.isBalanceFrozen) {
      throw new BadRequestException('CUSTOMER_BALANCE_FROZEN');
    }
    if (customer.balance.lte(0)) {
      throw new BadRequestException('NO_OUTSTANDING_BALANCE');
    }

    // Clear the full balance atomically and append a settlement ledger row
    return this.prisma.$transaction(async (tx) =>
      this.applyBalanceChange(tx, {
        customerId,
        amount: customer.balance.neg(),
        type: CustomerTransactionType.CUSTOMER_PAYMENT,
        referenceType: 'ACCOUNT_SETTLEMENT',
        notes: 'ACCOUNT_SETTLEMENT',
        createdBy: userId,
      }),
    );
  }

  /**
   * Earns loyalty points for a customer inside a ledger-tracked transaction.
   */
  async earnLoyaltyPoints(
    companyId: string,
    userId: string,
    customerId: string,
    dto: LoyaltyPointsDto,
  ) {
    // Parse and validate the earned points
    const points = new Prisma.Decimal(dto.points);
    if (points.lte(0)) {
      throw new BadRequestException('Loyalty points must be positive');
    }

    // Ensure the customer belongs to the authenticated company
    const customer = await this.prisma.customer.findFirst({
      where: { id: customerId, companyId },
      select: { id: true },
    });
    if (!customer) {
      throw new NotFoundException('Customer not found');
    }

    // Append LOYALTY_EARN and increment the points atomically
    return this.prisma.$transaction(async (tx) =>
      this.applyBalanceChange(tx, {
        customerId,
        amount: new Prisma.Decimal(0),
        loyaltyDelta: points,
        type: CustomerTransactionType.LOYALTY_EARN,
        referenceType: 'LOYALTY',
        notes: dto.notes,
        createdBy: userId,
      }),
    );
  }

  /**
   * Redeems loyalty points, rejecting redemptions that would go below zero.
   */
  async redeemLoyaltyPoints(
    companyId: string,
    userId: string,
    customerId: string,
    dto: LoyaltyPointsDto,
  ) {
    // Parse and validate the redeemed points
    const points = new Prisma.Decimal(dto.points);
    if (points.lte(0)) {
      throw new BadRequestException('Loyalty points must be positive');
    }

    // Ensure the customer belongs to the authenticated company
    const customer = await this.prisma.customer.findFirst({
      where: { id: customerId, companyId },
      select: { id: true },
    });
    if (!customer) {
      throw new NotFoundException('Customer not found');
    }

    // Append LOYALTY_REDEEM; applyBalanceChange rejects insufficient points
    return this.prisma.$transaction(async (tx) =>
      this.applyBalanceChange(tx, {
        customerId,
        amount: new Prisma.Decimal(0),
        loyaltyDelta: points.neg(),
        type: CustomerTransactionType.LOYALTY_REDEEM,
        referenceType: 'LOYALTY',
        notes: dto.notes,
        createdBy: userId,
      }),
    );
  }
}
