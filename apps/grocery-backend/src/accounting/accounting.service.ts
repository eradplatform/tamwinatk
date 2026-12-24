import { BadRequestException, Injectable, NotFoundException } from '@nestjs/common';
import { AccountType, AccountingPeriodStatus, Prisma } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import {
  CreateAccountDto,
  CreateAccountingPeriodDto,
  CreateExpenseIncomeDto,
  CreateJournalEntryDto,
} from './dto/accounting.dto';

/**
 * Canonical system account roles and their posted Chart of Accounts definitions.
 * Accounts are auto-provisioned per company the first time a business flow posts.
 */
export const SYSTEM_ACCOUNTS = {
  CASH: { code: '1000', name: 'Cash', nameAr: 'النقدية', type: AccountType.ASSET },
  ACCOUNTS_RECEIVABLE: {
    code: '1100',
    name: 'Accounts Receivable',
    nameAr: 'ذمم العملاء',
    type: AccountType.ASSET,
  },
  INVENTORY: { code: '1200', name: 'Inventory', nameAr: 'المخزون', type: AccountType.ASSET },
  TAX_RECEIVABLE: {
    code: '1300',
    name: 'Tax Receivable',
    nameAr: 'ضريبة مستردة',
    type: AccountType.ASSET,
  },
  ACCOUNTS_PAYABLE: {
    code: '2000',
    name: 'Accounts Payable',
    nameAr: 'ذمم الموردين',
    type: AccountType.LIABILITY,
  },
  SALES_REVENUE: {
    code: '4000',
    name: 'Sales Revenue',
    nameAr: 'إيرادات المبيعات',
    type: AccountType.REVENUE,
  },
  SALES_RETURNS: {
    code: '4100',
    name: 'Sales Returns & Discounts',
    nameAr: 'مردودات وخصومات المبيعات',
    type: AccountType.REVENUE,
  },
  COGS: { code: '5000', name: 'Cost of Goods Sold', nameAr: 'تكلفة المبيعات', type: AccountType.EXPENSE },
} as const;

/**
 * System account role key accepted by automatic business-flow postings.
 */
export type SystemAccountRole = keyof typeof SYSTEM_ACCOUNTS;

/**
 * Aggregated account row shared by the P&L and balance sheet statements.
 */
interface StatementAccount {
  // Account UUID
  accountId: string;
  // GL code
  code: string;
  // English title
  name: string;
  // Optional Arabic title
  nameAr: string | null;
  // Accounting classification
  type: AccountType;
  // Natural-side balance
  amount: Prisma.Decimal;
}

/**
 * One validated debit/credit line for the journal core.
 */
export interface JournalLineInput {
  // Target company-owned account UUID
  accountId: string;
  // Non-negative debit amount
  debit: Prisma.Decimal | string | number;
  // Non-negative credit amount
  credit: Prisma.Decimal | string | number;
  // Optional line-level memo
  notes?: string | null;
}

/**
 * Input to the core balanced journal writer.
 */
export interface PostEntryInput {
  // Company owning the journal
  companyId: string;
  // Branch where the entry originated
  branchId: string;
  // Source document type (SALES_INVOICE, PURCHASE_RETURN, MANUAL, ...)
  referenceType: string;
  // Source document UUID
  referenceId: string;
  // Human-readable narration
  description: string;
  // Accounting date; defaults to now
  entryDate?: Date;
  // Authenticated actor UUID
  createdBy: string;
  // Balanced journal lines
  lines: JournalLineInput[];
}

/**
 * One business-flow line that may reference a system role instead of an account id.
 */
export interface SystemJournalLineInput {
  // System account role resolved and auto-provisioned per company
  role?: SystemAccountRole;
  // Explicit company-owned account UUID (takes precedence over role)
  accountId?: string;
  // Non-negative debit amount
  debit?: Prisma.Decimal | string | number;
  // Non-negative credit amount
  credit?: Prisma.Decimal | string | number;
  // Optional line-level memo
  notes?: string | null;
}

/**
 * Input for an automatic journal posting originating from a business flow.
 */
export interface PostSystemEntryInput {
  // Branch that owns the generated entry; its company is resolved from the row
  branchId: string;
  // Source document type
  referenceType: string;
  // Source document UUID
  referenceId: string;
  // Human-readable narration
  description: string;
  // Accounting date; defaults to now
  entryDate?: Date;
  // Authenticated actor UUID
  createdBy: string;
  // Role-based or account-based lines; zero-value lines are ignored
  lines: SystemJournalLineInput[];
}

/**
 * Service managing the Chart of Accounts, balanced double-entry journal entries,
 * accounting periods, trial balance, financial statements, and operational
 * expenses/income. Every balance-changing business flow posts through this service
 * so the general ledger stays complete and internally consistent.
 */
@Injectable()
export class AccountingService {
  /**
   * Injects PrismaService for general ledger persistence.
   */
  constructor(private readonly prisma: PrismaService) {}

  /**
   * Lists all GL accounts for the company ordered by account code.
   */
  listAccounts(companyId: string) {
    // Query Chart of Accounts sorted ascending by code
    return this.prisma.account.findMany({
      where: { companyId },
      orderBy: { code: 'asc' },
    });
  }

  /**
   * Creates a new GL account in the company's Chart of Accounts.
   */
  createAccount(companyId: string, dto: CreateAccountDto) {
    // Persist new account record
    return this.prisma.account.create({
      data: { companyId, ...dto },
    });
  }

  /**
   * Lists paginated journal entries with their debit/credit lines and account details.
   */
  listJournalEntries(companyId: string, page = 1, limit = 25) {
    // Query chronological journal entries newest first
    return this.prisma.journalEntry.findMany({
      where: { companyId },
      include: { lines: { include: { account: true } } },
      skip: (page - 1) * limit,
      take: limit,
      orderBy: { entryDate: 'desc' },
    });
  }

  /**
   * Validates and posts an immutable manual double-entry journal entry inside a
   * transaction so the closed-period gate and account ownership check are atomic.
   */
  postJournalEntry(companyId: string, userId: string, dto: CreateJournalEntryDto) {
    // Delegate to the shared journal core with the manual document defaults
    return this.prisma.$transaction((tx) =>
      this.postEntry(tx, {
        companyId,
        branchId: dto.branchId,
        referenceType: dto.referenceType ?? 'MANUAL',
        referenceId: dto.referenceId ?? dto.branchId,
        description: dto.description,
        entryDate: dto.entryDate ? new Date(dto.entryDate) : undefined,
        createdBy: userId,
        lines: dto.lines,
      }),
    );
  }

  /**
   * Core balanced journal writer: validates non-negative amounts, exact debit/credit
   * equality, company ownership of every account and branch, and the period gate.
   */
  async postEntry(tx: Prisma.TransactionClient, input: PostEntryInput) {
    // Double-entry bookkeeping requires at least one debit and one credit line
    if (!input.lines || input.lines.length < 2) {
      throw new BadRequestException('Journal entry requires at least two lines');
    }

    // Initialize exact Decimal sums for debit and credit verification
    let totalDebit = new Prisma.Decimal(0);
    let totalCredit = new Prisma.Decimal(0);

    // Validate each line and accumulate debit/credit totals
    const preparedLines = input.lines.map((line) => {
      const debit = this.toDecimal(line.debit);
      const credit = this.toDecimal(line.credit);
      // Reject negative amounts on either side
      if (debit.lt(0) || credit.lt(0)) {
        throw new BadRequestException('Debit and credit must be non-negative');
      }
      // A line may only move value in one direction
      if (debit.gt(0) && credit.gt(0)) {
        throw new BadRequestException('A journal line cannot contain both debit and credit');
      }
      totalDebit = totalDebit.plus(debit);
      totalCredit = totalCredit.plus(credit);
      return { accountId: line.accountId, debit, credit, notes: line.notes ?? undefined };
    });

    // Enforce fundamental accounting equation: total debits must equal total credits (> 0)
    if (!totalDebit.equals(totalCredit) || totalDebit.lte(0)) {
      throw new BadRequestException(
        `Unbalanced journal entry: debit (${totalDebit}) must equal credit (${totalCredit})`,
      );
    }

    // Guard the branch against cross-company posting
    const branch = await tx.branch.findFirst({
      where: { id: input.branchId, companyId: input.companyId },
      select: { id: true },
    });
    if (!branch) {
      throw new NotFoundException('Branch not found for company');
    }

    // Guard every referenced account against cross-company posting
    const accountIds = [...new Set(preparedLines.map((line) => line.accountId))];
    const accounts = await tx.account.findMany({
      where: { id: { in: accountIds }, companyId: input.companyId },
      select: { id: true },
    });
    if (accounts.length !== accountIds.length) {
      throw new BadRequestException('Journal account does not belong to the company');
    }

    // Reject postings dated inside a closed accounting period
    const entryDate = input.entryDate ?? new Date();
    await this.assertPeriodOpen(tx, input.companyId, entryDate);

    // Generate unique journal entry voucher number
    const entryNumber = `JE-${Date.now()}-${Math.floor(1000 + Math.random() * 9000)}`;

    // Persist the balanced journal header and lines
    return tx.journalEntry.create({
      data: {
        companyId: input.companyId,
        branchId: input.branchId,
        entryNumber,
        referenceType: input.referenceType,
        referenceId: input.referenceId,
        description: input.description,
        entryDate,
        createdBy: input.createdBy,
        lines: { create: preparedLines },
      },
      include: { lines: { include: { account: true } } },
    });
  }

  /**
   * Posts a business-flow journal entry using system account roles. Missing system
   * accounts are auto-provisioned for the branch company. Zero-value lines are
   * dropped; when nothing remains (for example a fully discounted zero-cost sale)
   * no journal is written and null is returned.
   */
  async postSystemEntry(tx: Prisma.TransactionClient, input: PostSystemEntryInput) {
    // Resolve the owning company from the branch to keep postings tenant-safe
    const branch = await tx.branch.findFirst({
      where: { id: input.branchId, isActive: true },
      select: { companyId: true },
    });
    if (!branch) {
      throw new NotFoundException('Branch not found for journal entry');
    }

    // Resolve roles, filter zero lines, and normalize every amount to Decimal
    const lines: JournalLineInput[] = [];
    for (const line of input.lines) {
      const debit = this.toDecimal(line.debit);
      const credit = this.toDecimal(line.credit);
      if (debit.isZero() && credit.isZero()) continue;

      // Explicit accounts win over roles; business flows normally pass roles only
      const accountId =
        line.accountId ??
        (line.role ? await this.resolveSystemAccount(tx, branch.companyId, line.role) : undefined);
      if (!accountId) {
        throw new BadRequestException('System journal line requires a role or accountId');
      }
      lines.push({ accountId, debit, credit, notes: line.notes });
    }

    // Nothing economically meaningful happened, so keep the ledger empty
    if (lines.length === 0) {
      return null;
    }

    // Delegate balance, ownership, and period validation to the single core writer
    return this.postEntry(tx, {
      companyId: branch.companyId,
      branchId: input.branchId,
      referenceType: input.referenceType,
      referenceId: input.referenceId,
      description: input.description,
      entryDate: input.entryDate,
      createdBy: input.createdBy,
      lines,
    });
  }

  /**
   * Lists company accounting periods newest first.
   */
  listPeriods(companyId: string) {
    // Return periods ordered by most recent fiscal range
    return this.prisma.accountingPeriod.findMany({
      where: { companyId },
      orderBy: { startDate: 'desc' },
    });
  }

  /**
   * Opens a new fiscal accounting period, rejecting invalid or overlapping ranges
   * and duplicate period names inside the same company.
   */
  async createPeriod(companyId: string, dto: CreateAccountingPeriodDto) {
    const startDate = new Date(dto.startDate);
    const endDate = new Date(dto.endDate);
    if (Number.isNaN(startDate.getTime()) || Number.isNaN(endDate.getTime())) {
      throw new BadRequestException('Invalid accounting period dates');
    }
    if (endDate <= startDate) {
      throw new BadRequestException('Accounting period end date must be after the start date');
    }

    // Period names are unique per company and surfaced as a readable business error
    const sameName = await this.prisma.accountingPeriod.findFirst({
      where: { companyId, name: dto.name },
      select: { id: true },
    });
    if (sameName) {
      throw new BadRequestException('ACCOUNTING_PERIOD_EXISTS: period name already in use');
    }

    // Overlapping ranges would make the closed-period gate ambiguous
    const overlap = await this.prisma.accountingPeriod.findFirst({
      where: {
        companyId,
        startDate: { lte: endDate },
        endDate: { gte: startDate },
      },
      select: { id: true, name: true },
    });
    if (overlap) {
      throw new BadRequestException(
        `ACCOUNTING_PERIOD_OVERLAP: period overlaps ${overlap.name}`,
      );
    }

    // Persist the open period
    return this.prisma.accountingPeriod.create({
      data: { companyId, name: dto.name, startDate, endDate },
    });
  }

  /**
   * Closes an open accounting period exactly once with an atomic status claim.
   */
  async closePeriod(companyId: string, userId: string, id: string) {
    // Claim OPEN -> CLOSED so concurrent close requests cannot both succeed
    const claimed = await this.prisma.accountingPeriod.updateMany({
      where: { id, companyId, status: AccountingPeriodStatus.OPEN },
      data: {
        status: AccountingPeriodStatus.CLOSED,
        closedAt: new Date(),
        closedBy: userId,
      },
    });
    if (claimed.count === 0) {
      throw new BadRequestException('Only an open accounting period can be closed');
    }

    // Return the closed period
    return this.prisma.accountingPeriod.findFirst({ where: { id, companyId } });
  }

  /**
   * Reopens a closed accounting period exactly once with an atomic status claim.
   */
  async reopenPeriod(companyId: string, id: string) {
    // Claim CLOSED -> OPEN so a double reopen cannot clear another actor's close
    const claimed = await this.prisma.accountingPeriod.updateMany({
      where: { id, companyId, status: AccountingPeriodStatus.CLOSED },
      data: {
        status: AccountingPeriodStatus.OPEN,
        closedAt: null,
        closedBy: null,
      },
    });
    if (claimed.count === 0) {
      throw new BadRequestException('Only a closed accounting period can be reopened');
    }

    // Return the reopened period
    return this.prisma.accountingPeriod.findFirst({ where: { id, companyId } });
  }

  /**
   * Derives a Profit & Loss statement for the optional date range from posted
   * journal lines. Revenue is credit-net and expense is debit-net.
   */
  async getProfitLoss(companyId: string, from?: string, to?: string) {
    // Restrict to revenue/expense accounts and the requested entry-date window
    const entryDate = this.buildDateFilter(from, to);
    const lines = await this.prisma.journalEntryLine.findMany({
      where: {
        account: { type: { in: [AccountType.REVENUE, AccountType.EXPENSE] } },
        journalEntry: {
          is: { companyId, ...(entryDate ? { entryDate } : {}) },
        },
      },
      include: { account: true },
    });

    // Accumulate each account on its natural side
    const accounts = new Map<string, StatementAccount>();
    let revenue = new Prisma.Decimal(0);
    let expense = new Prisma.Decimal(0);

    for (const line of lines) {
      const debit = this.toDecimal(line.debit);
      const credit = this.toDecimal(line.credit);
      const isRevenue = line.account.type === AccountType.REVENUE;
      const amount = isRevenue ? credit.minus(debit) : debit.minus(credit);
      if (isRevenue) {
        revenue = revenue.plus(amount);
      } else {
        expense = expense.plus(amount);
      }

      const summary = accounts.get(line.accountId) ?? {
        accountId: line.accountId,
        code: line.account.code,
        name: line.account.name,
        nameAr: line.account.nameAr,
        type: line.account.type,
        amount: new Prisma.Decimal(0),
      };
      summary.amount = summary.amount.plus(amount);
      accounts.set(line.accountId, summary);
    }

    // Return stable JSON-friendly totals plus the account breakdown
    return {
      from: from ?? null,
      to: to ?? null,
      revenue: revenue.toString(),
      expense: expense.toString(),
      netProfit: revenue.minus(expense).toString(),
      accounts: [...accounts.values()]
        .map((account) => ({ ...account, amount: account.amount.toString() }))
        .sort((a, b) => a.code.localeCompare(b.code)),
    };
  }

  /**
   * Derives a Balance Sheet as of the optional end date from posted journal
   * lines, including retained earnings from revenue and expense accounts.
   */
  async getBalanceSheet(companyId: string, to?: string) {
    // All journal lines up to the as-of date feed both assets/equity and retained earnings
    const endDate = to ? this.parseDate(to, true) : undefined;
    const lines = await this.prisma.journalEntryLine.findMany({
      where: {
        journalEntry: {
          is: { companyId, ...(endDate ? { entryDate: { lte: endDate } } : {}) },
        },
      },
      include: { account: true },
    });

    // Accumulate every account on its natural debit/credit side
    const accounts = new Map<string, StatementAccount>();
    for (const line of lines) {
      const summary = accounts.get(line.accountId) ?? {
        accountId: line.accountId,
        code: line.account.code,
        name: line.account.name,
        nameAr: line.account.nameAr,
        type: line.account.type,
        amount: new Prisma.Decimal(0),
      };
      summary.amount = summary.amount.plus(
        this.naturalBalance(summary.type, this.toDecimal(line.debit), this.toDecimal(line.credit)),
      );
      accounts.set(line.accountId, summary);
    }

    // Split the account summaries into statement sections
    const assetAccounts: StatementAccount[] = [];
    const liabilityAccounts: StatementAccount[] = [];
    const equityAccounts: StatementAccount[] = [];
    let revenue = new Prisma.Decimal(0);
    let expense = new Prisma.Decimal(0);

    for (const account of accounts.values()) {
      if (account.type === AccountType.ASSET) assetAccounts.push(account);
      else if (account.type === AccountType.LIABILITY) liabilityAccounts.push(account);
      else if (account.type === AccountType.EQUITY) equityAccounts.push(account);
      else if (account.type === AccountType.REVENUE) revenue = revenue.plus(account.amount);
      else if (account.type === AccountType.EXPENSE) expense = expense.plus(account.amount);
    }

    // Sum statement sections with exact Decimal arithmetic
    const sum = (list: typeof assetAccounts) =>
      list.reduce((total, account) => total.plus(account.amount), new Prisma.Decimal(0));
    const assetsTotal = sum(assetAccounts);
    const liabilitiesTotal = sum(liabilityAccounts);
    const equityTotal = sum(equityAccounts);
    const retainedEarnings = revenue.minus(expense);
    const equityWithEarnings = equityTotal.plus(retainedEarnings);

    // Serialize account rows for the API
    const toRows = (list: typeof assetAccounts) =>
      list
        .map((account) => ({ ...account, amount: account.amount.toString() }))
        .sort((a, b) => a.code.localeCompare(b.code));

    return {
      to: to ?? null,
      assets: { total: assetsTotal.toString(), accounts: toRows(assetAccounts) },
      liabilities: { total: liabilitiesTotal.toString(), accounts: toRows(liabilityAccounts) },
      equity: {
        total: equityWithEarnings.toString(),
        retainedEarnings: retainedEarnings.toString(),
        accounts: toRows(equityAccounts),
      },
      balanced: assetsTotal.equals(liabilitiesTotal.plus(equityWithEarnings)),
    };
  }

  /**
   * Aggregates all journal entry lines per account to produce a live Trial Balance.
   */
  async getTrialBalance(companyId: string) {
    // Fetch every company account joined with its posted journal lines
    const accounts = await this.prisma.account.findMany({
      where: { companyId },
      include: { lines: true },
      orderBy: { code: 'asc' },
    });

    // Sum debits, credits, and net balance (debit - credit) using Decimal arithmetic
    return accounts.map((acc) => {
      const debit = acc.lines.reduce(
        (sum, l) => sum.plus(new Prisma.Decimal(l.debit)),
        new Prisma.Decimal(0),
      );
      const credit = acc.lines.reduce(
        (sum, l) => sum.plus(new Prisma.Decimal(l.credit)),
        new Prisma.Decimal(0),
      );
      return {
        accountId: acc.id,
        code: acc.code,
        name: acc.name,
        nameAr: acc.nameAr,
        type: acc.type,
        debit: debit.toString(),
        credit: credit.toString(),
        balance: debit.minus(credit).toString(),
      };
    });
  }

  /**
   * Records a branch operational expense or miscellaneous income transaction and
   * posts the matching balanced journal entry against cash/payment and the chosen
   * GL account inside one transaction.
   */
  async recordExpenseIncome(companyId: string, userId: string, dto: CreateExpenseIncomeDto) {
    // Validate the branch belongs to the authenticated company
    const branch = await this.prisma.branch.findFirst({
      where: { id: dto.branchId, companyId, isActive: true },
      select: { id: true },
    });
    if (!branch) {
      throw new NotFoundException('Branch not found for company');
    }

    // Validate the selected GL account is owned by the company
    const account = await this.prisma.account.findFirst({
      where: { id: dto.accountId, companyId },
      select: { id: true },
    });
    if (!account) {
      throw new NotFoundException('Account not found for company');
    }

    // Expenses and income must move a positive amount
    const amount = this.toDecimal(dto.amount);
    if (amount.lte(0)) {
      throw new BadRequestException('Expense/income amount must be positive');
    }
    const isExpense = dto.type === 'EXPENSE';

    // Persist the operational record and its journal entry atomically
    return this.prisma.$transaction(async (tx) => {
      const record = await tx.expenseIncome.create({
        data: {
          branchId: dto.branchId,
          accountId: dto.accountId,
          type: dto.type,
          amount,
          description: dto.description,
          createdBy: userId,
        },
      });

      // Cash is the default settlement account; callers may supply a bank account
      const paymentLine: SystemJournalLineInput = dto.paymentAccountId
        ? { accountId: dto.paymentAccountId }
        : { role: 'CASH' };

      await this.postSystemEntry(tx, {
        branchId: dto.branchId,
        referenceType: 'EXPENSE_INCOME',
        referenceId: record.id,
        description: dto.description,
        createdBy: userId,
        lines: isExpense
          ? [
              { accountId: dto.accountId, debit: amount, credit: 0 },
              { ...paymentLine, debit: 0, credit: amount },
            ]
          : [
              { ...paymentLine, debit: amount, credit: 0 },
              { accountId: dto.accountId, debit: 0, credit: amount },
            ],
      });

      // Return the created operational record
      return record;
    });
  }

  /**
   * Lists the 100 most recent company expense and income records, optionally
   * filtered by branchId.
   */
  listExpensesIncome(companyId: string, branchId?: string) {
    // Query company-scoped records ordered newest first
    return this.prisma.expenseIncome.findMany({
      where: {
        branch: { is: { companyId } },
        ...(branchId ? { branchId } : {}),
      },
      include: { branch: true },
      orderBy: { occurredAt: 'desc' },
      take: 100,
    });
  }

  /**
   * Resolves (and lazily provisions) the company account for a system role.
   */
  private async resolveSystemAccount(
    tx: Prisma.TransactionClient,
    companyId: string,
    role: SystemAccountRole,
  ): Promise<string> {
    const definition = SYSTEM_ACCOUNTS[role];
    if (!definition) {
      throw new BadRequestException(`Unknown system account role: ${role}`);
    }

    // Upsert keeps concurrent first postings safe on the (companyId, code) unique key
    const account = await tx.account.upsert({
      where: { companyId_code: { companyId, code: definition.code } },
      update: { isSystem: true },
      create: {
        companyId,
        code: definition.code,
        name: definition.name,
        nameAr: definition.nameAr,
        type: definition.type,
        isSystem: true,
      },
      select: { id: true },
    });
    return account.id;
  }

  /**
   * Rejects journal postings whose date falls inside a CLOSED accounting period.
   * Companies without configured periods are unrestricted.
   */
  private async assertPeriodOpen(
    tx: Prisma.TransactionClient,
    companyId: string,
    date: Date,
  ): Promise<void> {
    const closed = await tx.accountingPeriod.findFirst({
      where: {
        companyId,
        startDate: { lte: date },
        endDate: { gte: date },
        status: AccountingPeriodStatus.CLOSED,
      },
      select: { id: true, name: true },
    });
    if (closed) {
      throw new BadRequestException(`ACCOUNTING_PERIOD_CLOSED: ${closed.name} is closed`);
    }
  }

  /**
   * Builds an optional journal entry-date filter from raw query strings.
   */
  private buildDateFilter(from?: string, to?: string): Prisma.DateTimeFilter | undefined {
    if (!from && !to) return undefined;
    const filter: Prisma.DateTimeFilter = {};
    if (from) filter.gte = this.parseDate(from, false);
    if (to) filter.lte = this.parseDate(to, true);
    return filter;
  }

  /**
   * Parses an ISO date, expanding date-only values to the start/end of that day.
   */
  private parseDate(value: string, endOfDay: boolean): Date {
    const parsed = new Date(value);
    if (Number.isNaN(parsed.getTime())) {
      throw new BadRequestException(`Invalid date: ${value}`);
    }
    if (endOfDay && /^\d{4}-\d{2}-\d{2}$/.test(value)) {
      parsed.setUTCHours(23, 59, 59, 999);
    }
    return parsed;
  }

  /**
   * Applies the normal balance direction for an account type.
   */
  private naturalBalance(
    type: AccountType,
    debit: Prisma.Decimal,
    credit: Prisma.Decimal,
  ): Prisma.Decimal {
    // Assets and expenses are debit-normal; liabilities, equity, revenue, credit-normal
    return type === AccountType.ASSET || type === AccountType.EXPENSE
      ? debit.minus(credit)
      : credit.minus(debit);
  }

  /**
   * Normalizes numeric or Decimal input into an exact Decimal.
   */
  private toDecimal(value: Prisma.Decimal | string | number | undefined): Prisma.Decimal {
    if (value === undefined || value === null) return new Prisma.Decimal(0);
    return value instanceof Prisma.Decimal ? value : new Prisma.Decimal(value);
  }
}
