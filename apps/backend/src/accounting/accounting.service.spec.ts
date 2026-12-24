import { BadRequestException } from '@nestjs/common';
import { AccountType, AccountingPeriodStatus, Prisma } from '@prisma/client';
import { AccountingService } from './accounting.service';

/**
 * Unit test suite for AccountingService verifying double-entry balance enforcement,
 * branch/account ownership checks, closed accounting period gate, P&L / Balance Sheet derivation,
 * and automatic expense/income GL posting.
 */
describe('AccountingService', () => {
  let service: AccountingService;
  let prismaMock: any;

  beforeEach(() => {
    prismaMock = {
      $transaction: jest.fn(async (cb: any) => cb(prismaMock)),
      branch: {
        findFirst: jest.fn().mockResolvedValue({ id: 'b-1', companyId: 'comp-1' }),
      },
      account: {
        findFirst: jest.fn().mockResolvedValue({ id: 'acc-1' }),
        findMany: jest.fn().mockResolvedValue([{ id: 'acc-exp' }, { id: 'acc-cash' }]),
        upsert: jest.fn().mockResolvedValue({ id: 'acc-cash-sys' }),
      },
      accountingPeriod: {
        findFirst: jest.fn().mockResolvedValue(null),
        create: jest.fn().mockResolvedValue({ id: 'per-1', name: '2026-Q4', status: AccountingPeriodStatus.OPEN }),
        updateMany: jest.fn().mockResolvedValue({ count: 1 }),
      },
      journalEntry: {
        create: jest.fn().mockResolvedValue({ id: 'je-1', lines: [] }),
      },
      journalEntryLine: {
        findMany: jest.fn().mockResolvedValue([]),
      },
      expenseIncome: {
        create: jest.fn().mockResolvedValue({ id: 'exp-1', type: 'EXPENSE', amount: new Prisma.Decimal('250') }),
      },
    };
    service = new AccountingService(prismaMock);
  });

  it('should reject unbalanced journal entries', async () => {
    await expect(
      service.postJournalEntry('comp-1', 'user-1', {
        branchId: 'b-1',
        description: 'Unbalanced test',
        lines: [
          { accountId: 'acc-exp', debit: '100', credit: '0' },
          { accountId: 'acc-cash', debit: '0', credit: '90' },
        ],
      }),
    ).rejects.toThrow(BadRequestException);
  });

  it('should post balanced double-entry journal entries when period is open', async () => {
    const res = await service.postJournalEntry('comp-1', 'user-1', {
      branchId: 'b-1',
      description: 'Rent payment',
      lines: [
        { accountId: 'acc-exp', debit: '500.50', credit: '0' },
        { accountId: 'acc-cash', debit: '0', credit: '500.50' },
      ],
    });

    expect(res.id).toBe('je-1');
    expect(prismaMock.journalEntry.create).toHaveBeenCalledTimes(1);
  });

  it('should reject journal entries falling inside a closed accounting period', async () => {
    prismaMock.accountingPeriod.findFirst.mockResolvedValue({
      id: 'per-closed',
      name: '2026-Q3',
    });

    await expect(
      service.postJournalEntry('comp-1', 'user-1', {
        branchId: 'b-1',
        description: 'Late posting',
        lines: [
          { accountId: 'acc-exp', debit: '100', credit: '0' },
          { accountId: 'acc-cash', debit: '0', credit: '100' },
        ],
      }),
    ).rejects.toThrow(/ACCOUNTING_PERIOD_CLOSED/);
  });

  it('should create, close, and reopen accounting periods safely', async () => {
    const created = await service.createPeriod('comp-1', {
      name: '2026-Q4',
      startDate: '2026-10-01T00:00:00.000Z',
      endDate: '2026-12-31T23:59:59.999Z',
    });
    expect(created.name).toBe('2026-Q4');

    prismaMock.accountingPeriod.findFirst.mockResolvedValue({
      id: 'per-1',
      status: AccountingPeriodStatus.CLOSED,
    });
    const closed = await service.closePeriod('comp-1', 'user-1', 'per-1');
    expect(closed?.status).toBe(AccountingPeriodStatus.CLOSED);

    prismaMock.accountingPeriod.findFirst.mockResolvedValue({
      id: 'per-1',
      status: AccountingPeriodStatus.OPEN,
    });
    const reopened = await service.reopenPeriod('comp-1', 'per-1');
    expect(reopened?.status).toBe(AccountingPeriodStatus.OPEN);
  });

  it('should compute Profit & Loss and balanced Balance Sheet from journal lines', async () => {
    prismaMock.journalEntryLine.findMany.mockResolvedValueOnce([
      {
        accountId: 'acc-rev',
        debit: new Prisma.Decimal(0),
        credit: new Prisma.Decimal('1000.00'),
        account: { code: '4000', name: 'Sales', nameAr: null, type: AccountType.REVENUE },
      },
      {
        accountId: 'acc-cogs',
        debit: new Prisma.Decimal('600.00'),
        credit: new Prisma.Decimal(0),
        account: { code: '5000', name: 'COGS', nameAr: null, type: AccountType.EXPENSE },
      },
    ]);

    const pl = await service.getProfitLoss('comp-1');
    expect(pl.revenue).toBe('1000');
    expect(pl.expense).toBe('600');
    expect(pl.netProfit).toBe('400');

    prismaMock.journalEntryLine.findMany.mockResolvedValueOnce([
      {
        accountId: 'acc-cash',
        debit: new Prisma.Decimal('1400.00'),
        credit: new Prisma.Decimal(0),
        account: { code: '1000', name: 'Cash', nameAr: null, type: AccountType.ASSET },
      },
      {
        accountId: 'acc-ap',
        debit: new Prisma.Decimal(0),
        credit: new Prisma.Decimal('1000.00'),
        account: { code: '2000', name: 'AP', nameAr: null, type: AccountType.LIABILITY },
      },
      {
        accountId: 'acc-rev',
        debit: new Prisma.Decimal(0),
        credit: new Prisma.Decimal('1000.00'),
        account: { code: '4000', name: 'Sales', nameAr: null, type: AccountType.REVENUE },
      },
      {
        accountId: 'acc-cogs',
        debit: new Prisma.Decimal('600.00'),
        credit: new Prisma.Decimal(0),
        account: { code: '5000', name: 'COGS', nameAr: null, type: AccountType.EXPENSE },
      },
    ]);

    const bs = await service.getBalanceSheet('comp-1');
    expect(bs.assets.total).toBe('1400');
    expect(bs.liabilities.total).toBe('1000');
    expect(bs.equity.retainedEarnings).toBe('400');
    expect(bs.balanced).toBe(true);
  });

  it('should record expense and automatically post balanced journal entry', async () => {
    prismaMock.account.findMany.mockResolvedValue([{ id: 'acc-exp' }, { id: 'acc-cash-sys' }]);

    const res = await service.recordExpenseIncome('comp-1', 'user-1', {
      branchId: 'b-1',
      accountId: 'acc-exp',
      type: 'EXPENSE',
      amount: '250',
      description: 'Store utilities',
    });

    expect(res.id).toBe('exp-1');
    expect(prismaMock.expenseIncome.create).toHaveBeenCalledTimes(1);
    expect(prismaMock.journalEntry.create).toHaveBeenCalledTimes(1);
  });
});
