import { BadRequestException, NotFoundException } from '@nestjs/common';
import { CustomerTransactionType, Prisma } from '@prisma/client';
import { CustomersService } from './customers.service';

/**
 * Unit test suite for CustomersService verifying the immutable ledger, credit-limit
 * enforcement, group assignment, account payments, and non-negative loyalty points.
 */
describe('CustomersService', () => {
  let service: CustomersService;
  let prismaMock: any;

  // Set up transactional Prisma mocks before each test
  beforeEach(() => {
    prismaMock = {
      $transaction: jest.fn((cb) => cb(prismaMock)),
      customer: {
        findUnique: jest.fn(),
        findFirst: jest.fn(),
        findMany: jest.fn(),
        update: jest.fn(),
      },
      customerTransaction: {
        create: jest.fn().mockResolvedValue({ id: 'tx-1' }),
        findFirst: jest.fn(),
        groupBy: jest.fn().mockResolvedValue([]),
      },
      customerGroup: {
        findFirst: jest.fn(),
        findMany: jest.fn(),
        create: jest.fn(),
      },
    };
    service = new CustomersService(prismaMock);
  });

  // Verify a credit sale appends an immutable ledger row with the post-change balance
  it('should append a ledger row when a customer balance changes', async () => {
    prismaMock.customer.findUnique.mockResolvedValue({
      balance: new Prisma.Decimal(20),
      loyaltyPoints: new Prisma.Decimal(0),
      creditLimit: new Prisma.Decimal(100),
    });
    prismaMock.customer.update.mockResolvedValue({
      balance: new Prisma.Decimal(80),
      loyaltyPoints: new Prisma.Decimal(0),
    });

    const result = await service.applyBalanceChange(prismaMock, {
      customerId: 'c-1',
      amount: new Prisma.Decimal(60),
      type: CustomerTransactionType.SALE_CREDIT,
      referenceType: 'SALES_INVOICE',
      referenceId: 'inv-1',
      createdBy: 'user-1',
      enforceCreditLimit: true,
    });

    const ledgerArg = prismaMock.customerTransaction.create.mock.calls[0][0].data;
    expect(ledgerArg.customerId).toBe('c-1');
    expect(ledgerArg.type).toBe('SALE_CREDIT');
    expect(ledgerArg.amount.toString()).toBe('60');
    expect(ledgerArg.balanceAfter.toString()).toBe('80');
    expect(ledgerArg.referenceId).toBe('inv-1');
    expect(result.customer.balance.toString()).toBe('80');
  });

  // Verify credit sales cannot push the balance beyond the configured limit
  it('should reject credit that exceeds the customer credit limit', async () => {
    prismaMock.customer.findUnique.mockResolvedValue({
      balance: new Prisma.Decimal(80),
      loyaltyPoints: new Prisma.Decimal(0),
      creditLimit: new Prisma.Decimal(100),
    });

    await expect(
      service.applyBalanceChange(prismaMock, {
        customerId: 'c-1',
        amount: new Prisma.Decimal(30),
        type: CustomerTransactionType.SALE_CREDIT,
        createdBy: 'user-1',
        enforceCreditLimit: true,
      }),
    ).rejects.toThrow(/CREDIT_LIMIT_EXCEEDED/);

    expect(prismaMock.customer.update).not.toHaveBeenCalled();
    expect(prismaMock.customerTransaction.create).not.toHaveBeenCalled();
  });

  // Verify loyalty redemption never drives points below zero
  it('should reject redeeming more loyalty points than the customer owns', async () => {
    prismaMock.customer.findUnique.mockResolvedValue({
      balance: new Prisma.Decimal(0),
      loyaltyPoints: new Prisma.Decimal(5),
      creditLimit: new Prisma.Decimal(0),
    });

    await expect(
      service.applyBalanceChange(prismaMock, {
        customerId: 'c-1',
        amount: new Prisma.Decimal(0),
        loyaltyDelta: new Prisma.Decimal(-6),
        type: CustomerTransactionType.LOYALTY_REDEEM,
        createdBy: 'user-1',
      }),
    ).rejects.toThrow(/INSUFFICIENT_LOYALTY_POINTS/);

    expect(prismaMock.customer.update).not.toHaveBeenCalled();
  });

  // Verify loyalty earning and redemption both write ledger rows
  it('should append loyalty ledger rows with the resulting points balance', async () => {
    prismaMock.customer.findUnique.mockResolvedValue({
      balance: new Prisma.Decimal(0),
      loyaltyPoints: new Prisma.Decimal(10),
      creditLimit: new Prisma.Decimal(0),
    });
    prismaMock.customer.update.mockResolvedValue({
      balance: new Prisma.Decimal(0),
      loyaltyPoints: new Prisma.Decimal(4),
    });

    await service.applyBalanceChange(prismaMock, {
      customerId: 'c-1',
      amount: new Prisma.Decimal(0),
      loyaltyDelta: new Prisma.Decimal(-6),
      type: CustomerTransactionType.LOYALTY_REDEEM,
      createdBy: 'user-1',
    });

    const ledgerArg = prismaMock.customerTransaction.create.mock.calls[0][0].data;
    expect(ledgerArg.loyaltyDelta.toString()).toBe('-6');
    expect(ledgerArg.loyaltyAfter.toString()).toBe('4');
    expect(ledgerArg.amount.toString()).toBe('0');
  });

  // Verify a payment above the outstanding balance is rejected before any ledger write
  it('should reject an account payment larger than the outstanding balance', async () => {
    prismaMock.customer.findFirst.mockResolvedValue({ balance: new Prisma.Decimal(10) });

    await expect(
      service.recordPayment('company-1', 'user-1', 'c-1', { amount: '15' }),
    ).rejects.toThrow(/PAYMENT_EXCEEDS_BALANCE/);

    expect(prismaMock.$transaction).not.toHaveBeenCalled();
  });

  // Verify a valid payment reduces the balance and appends a CUSTOMER_PAYMENT ledger row
  it('should record an account payment through the customer ledger', async () => {
    prismaMock.customer.findFirst.mockResolvedValue({ balance: new Prisma.Decimal(100) });
    prismaMock.customer.findUnique.mockResolvedValue({
      balance: new Prisma.Decimal(100),
      loyaltyPoints: new Prisma.Decimal(0),
      creditLimit: new Prisma.Decimal(0),
    });
    prismaMock.customer.update.mockResolvedValue({
      balance: new Prisma.Decimal(60),
      loyaltyPoints: new Prisma.Decimal(0),
    });

    await service.recordPayment('company-1', 'user-1', 'c-1', {
      amount: '40',
      referenceNo: 'RCPT-1',
    });

    const ledgerArg = prismaMock.customerTransaction.create.mock.calls[0][0].data;
    expect(ledgerArg.type).toBe('CUSTOMER_PAYMENT');
    expect(ledgerArg.amount.toString()).toBe('-40');
    expect(ledgerArg.balanceAfter.toString()).toBe('60');
  });

  // Verify a manual credit sale posts a positive ledger row from the back office
  it('should post a manual credit sale and append the ledger row', async () => {
    prismaMock.customer.findFirst.mockResolvedValue({
      balance: new Prisma.Decimal(0),
      isBalanceFrozen: false,
    });
    prismaMock.customer.findUnique.mockResolvedValue({
      balance: new Prisma.Decimal(0),
      loyaltyPoints: new Prisma.Decimal(0),
      creditLimit: new Prisma.Decimal(1000),
      isBalanceFrozen: false,
    });
    prismaMock.customer.update.mockResolvedValue({
      balance: new Prisma.Decimal(50),
      loyaltyPoints: new Prisma.Decimal(0),
    });

    await service.createTransaction('company-1', 'user-1', {
      customerId: 'c-1',
      type: 'SALE_CREDIT',
      amount: '50',
      referenceNo: 'INV-9',
      notes: 'opening balance',
    });

    const ledgerArg = prismaMock.customerTransaction.create.mock.calls[0][0].data;
    expect(ledgerArg.type).toBe('SALE_CREDIT');
    expect(ledgerArg.amount.toString()).toBe('50');
    expect(ledgerArg.balanceAfter.toString()).toBe('50');
    expect(ledgerArg.referenceType).toBe('MANUAL_ENTRY');
    expect(ledgerArg.notes).toBe('INV-9 · opening balance');
  });

  // Verify a manual payment cannot exceed the outstanding receivable
  it('should reject a manual payment larger than the outstanding balance', async () => {
    prismaMock.customer.findFirst.mockResolvedValue({
      balance: new Prisma.Decimal(10),
      isBalanceFrozen: false,
    });

    await expect(
      service.createTransaction('company-1', 'user-1', {
        customerId: 'c-1',
        type: 'CUSTOMER_PAYMENT',
        amount: '15',
      }),
    ).rejects.toThrow(/PAYMENT_EXCEEDS_BALANCE/);

    expect(prismaMock.$transaction).not.toHaveBeenCalled();
  });

  // Verify frozen accounts reject manual ledger entries
  it('should reject a manual transaction on a frozen customer balance', async () => {
    prismaMock.customer.findFirst.mockResolvedValue({
      balance: new Prisma.Decimal(0),
      isBalanceFrozen: true,
    });

    await expect(
      service.createTransaction('company-1', 'user-1', {
        customerId: 'c-1',
        type: 'SALE_CREDIT',
        amount: '15',
      }),
    ).rejects.toThrow(/CUSTOMER_BALANCE_FROZEN/);

    expect(prismaMock.$transaction).not.toHaveBeenCalled();
  });

  // Verify a manual entry is reversed with the opposite signed movement
  it('should reverse a manual ledger entry with an opposite CANCELLATION_REVERSAL row', async () => {
    prismaMock.customerTransaction.findFirst
      // The original manual entry being reversed
      .mockResolvedValueOnce({
        id: 'tx-manual',
        customerId: 'c-1',
        type: CustomerTransactionType.SALE_CREDIT,
        amount: new Prisma.Decimal(50),
        loyaltyDelta: new Prisma.Decimal(0),
        referenceType: 'MANUAL_ENTRY',
      })
      // No prior reversal exists yet
      .mockResolvedValueOnce(null);
    prismaMock.customer.findUnique.mockResolvedValue({
      balance: new Prisma.Decimal(50),
      loyaltyPoints: new Prisma.Decimal(0),
      creditLimit: new Prisma.Decimal(1000),
      isBalanceFrozen: false,
    });
    prismaMock.customer.update.mockResolvedValue({
      balance: new Prisma.Decimal(0),
      loyaltyPoints: new Prisma.Decimal(0),
    });

    await service.reverseTransaction('company-1', 'user-1', 'c-1', 'tx-manual');

    const ledgerArg = prismaMock.customerTransaction.create.mock.calls[0][0].data;
    expect(ledgerArg.type).toBe('CANCELLATION_REVERSAL');
    expect(ledgerArg.amount.toString()).toBe('-50');
    expect(ledgerArg.balanceAfter.toString()).toBe('0');
    expect(ledgerArg.referenceType).toBe('CANCELLATION_REVERSAL');
    expect(ledgerArg.referenceId).toBe('tx-manual');
  });

  // Verify system-generated rows cannot be reversed from the manual endpoint
  it('should reject reversing a non-manual ledger entry', async () => {
    prismaMock.customerTransaction.findFirst.mockResolvedValue({
      id: 'tx-auto',
      customerId: 'c-1',
      type: CustomerTransactionType.SALE_CREDIT,
      amount: new Prisma.Decimal(50),
      loyaltyDelta: new Prisma.Decimal(0),
      referenceType: 'SALES_INVOICE',
    });

    await expect(
      service.reverseTransaction('company-1', 'user-1', 'c-1', 'tx-auto'),
    ).rejects.toThrow(/ONLY_MANUAL_ENTRIES_REVERSIBLE/);

    expect(prismaMock.$transaction).not.toHaveBeenCalled();
  });

  // Verify a manual entry can only be reversed once
  it('should reject reversing the same ledger entry twice', async () => {
    prismaMock.customerTransaction.findFirst
      .mockResolvedValueOnce({
        id: 'tx-manual',
        customerId: 'c-1',
        type: CustomerTransactionType.SALE_CREDIT,
        amount: new Prisma.Decimal(50),
        loyaltyDelta: new Prisma.Decimal(0),
        referenceType: 'MANUAL_ENTRY',
      })
      .mockResolvedValueOnce({ id: 'tx-reversal' });

    await expect(
      service.reverseTransaction('company-1', 'user-1', 'c-1', 'tx-manual'),
    ).rejects.toThrow(/ENTRY_ALREADY_REVERSED/);

    expect(prismaMock.$transaction).not.toHaveBeenCalled();
  });

  // Verify the per-customer summary aggregates ledger totals into one row each
  it('should return one summary row per customer with movement totals', async () => {
    prismaMock.customer.findMany.mockResolvedValue([
      {
        id: 'c-1',
        code: 'CUST-0001',
        name: 'أحمد',
        nameAr: 'أحمد',
        phone: '777000111',
        balance: new Prisma.Decimal(150),
        creditLimit: new Prisma.Decimal(500),
        isBalanceFrozen: false,
      },
      {
        id: 'c-2',
        code: 'CUST-0002',
        name: 'سالم',
        nameAr: null,
        phone: null,
        balance: new Prisma.Decimal(0),
        creditLimit: new Prisma.Decimal(0),
        isBalanceFrozen: false,
      },
    ]);
    prismaMock.customerTransaction.groupBy
      .mockResolvedValueOnce([
        {
          customerId: 'c-1',
          _sum: { amount: new Prisma.Decimal(150) },
          _count: { _all: 3 },
          _max: { createdAt: new Date('2026-01-02T10:00:00.000Z') },
        },
      ])
      .mockResolvedValueOnce([
        { customerId: 'c-1', _sum: { amount: new Prisma.Decimal(200) } },
      ])
      .mockResolvedValueOnce([
        { customerId: 'c-1', _sum: { amount: new Prisma.Decimal(-50) } },
      ]);

    const result = await service.listTransactionSummary('company-1');

    expect(result.items).toHaveLength(2);
    const first = result.items.find((row) => row.id === 'c-1')!;
    expect(first.transactionCount).toBe(3);
    expect(first.totalDebit.toString()).toBe('200');
    expect(first.totalCredit.toString()).toBe('50');
    expect(first.lastTransactionAt).toEqual(new Date('2026-01-02T10:00:00.000Z'));
    const idle = result.items.find((row) => row.id === 'c-2')!;
    expect(idle.transactionCount).toBe(0);
    expect(idle.totalDebit.toString()).toBe('0');
    expect(idle.totalCredit.toString()).toBe('0');
  });

  // Verify loyalty redemption via the service rejects insufficient points
  it('should reject service-level loyalty redemption beyond the owned points', async () => {
    prismaMock.customer.findFirst.mockResolvedValue({ id: 'c-1' });
    prismaMock.customer.findUnique.mockResolvedValue({
      balance: new Prisma.Decimal(0),
      loyaltyPoints: new Prisma.Decimal(5),
      creditLimit: new Prisma.Decimal(0),
    });

    await expect(
      service.redeemLoyaltyPoints('company-1', 'user-1', 'c-1', { points: '10' }),
    ).rejects.toThrow(/INSUFFICIENT_LOYALTY_POINTS/);
  });

  // Verify groups can be created and assigned only when they belong to the company
  it('should assign a company customer group to a customer', async () => {
    prismaMock.customer.findFirst.mockResolvedValue({ id: 'c-1' });
    prismaMock.customerGroup.findFirst.mockResolvedValue({ id: 'g-1' });
    prismaMock.customer.update.mockResolvedValue({ id: 'c-1', groupId: 'g-1' });

    const result = await service.assignGroup('company-1', 'c-1', { groupId: 'g-1' });

    expect(prismaMock.customer.update).toHaveBeenCalledWith({
      where: { id: 'c-1' },
      data: { groupId: 'g-1' },
      include: { group: true },
    });
    expect(result.groupId).toBe('g-1');
  });

  // Verify a foreign/unknown group is rejected
  it('should reject assigning a group that is not in the company', async () => {
    prismaMock.customer.findFirst.mockResolvedValue({ id: 'c-1' });
    prismaMock.customerGroup.findFirst.mockResolvedValue(null);

    await expect(
      service.assignGroup('company-1', 'c-1', { groupId: 'g-foreign' }),
    ).rejects.toThrow(NotFoundException);

    expect(prismaMock.customer.update).not.toHaveBeenCalled();
  });

  // Verify duplicate group names are rejected cleanly
  it('should reject duplicate customer group names', async () => {
    prismaMock.customerGroup.findFirst.mockResolvedValue({ id: 'g-1' });

    await expect(
      service.createGroup('company-1', { name: 'Wholesale' }),
    ).rejects.toThrow(BadRequestException);

    expect(prismaMock.customerGroup.create).not.toHaveBeenCalled();
  });
});
