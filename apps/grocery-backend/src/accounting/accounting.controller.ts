import { Body, Controller, Get, Param, Post, Query, Req, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { RequirePermissions } from '../auth/decorators/require-permissions.decorator';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { PermissionsGuard } from '../auth/guards/permissions.guard';
import { AccountingService } from './accounting.service';
import {
  CreateAccountDto,
  CreateAccountingPeriodDto,
  CreateExpenseIncomeDto,
  CreateJournalEntryDto,
} from './dto/accounting.dto';

/**
 * REST controller for Chart of Accounts, Journal Entries, Accounting Periods,
 * Trial Balance, Financial Statements (P&L, Balance Sheet), and Expenses/Income.
 */
@ApiTags('Accounting, Expenses & Income')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard, PermissionsGuard)
@Controller()
export class AccountingController {
  constructor(private readonly accountingService: AccountingService) {}

  @Get('accounts')
  @RequirePermissions('accounting.read')
  @ApiOperation({ summary: 'List chart of accounts' })
  listAccounts(@Req() req: any) {
    return this.accountingService.listAccounts(req.user.companyId);
  }

  @Post('accounts')
  @RequirePermissions('accounting.write')
  @ApiOperation({ summary: 'Create account in chart of accounts' })
  createAccount(@Req() req: any, @Body() dto: CreateAccountDto) {
    return this.accountingService.createAccount(req.user.companyId, dto);
  }

  @Get('journal-entries')
  @RequirePermissions('accounting.read')
  @ApiOperation({ summary: 'List journal entries' })
  listJournalEntries(
    @Req() req: any,
    @Query('page') page = '1',
    @Query('limit') limit = '25',
  ) {
    return this.accountingService.listJournalEntries(req.user.companyId, +page, +limit);
  }

  @Post('journal-entries')
  @RequirePermissions('accounting.write')
  @ApiOperation({ summary: 'Post balanced double-entry journal entry' })
  postJournalEntry(@Req() req: any, @Body() dto: CreateJournalEntryDto) {
    return this.accountingService.postJournalEntry(req.user.companyId, req.user.userId, dto);
  }

  @Get('accounting/periods')
  @RequirePermissions('accounting.read')
  @ApiOperation({ summary: 'List fiscal accounting periods' })
  listPeriods(@Req() req: any) {
    return this.accountingService.listPeriods(req.user.companyId);
  }

  @Post('accounting/periods')
  @RequirePermissions('accounting.write')
  @ApiOperation({ summary: 'Create a fiscal accounting period' })
  createPeriod(@Req() req: any, @Body() dto: CreateAccountingPeriodDto) {
    return this.accountingService.createPeriod(req.user.companyId, dto);
  }

  @Post('accounting/periods/:id/close')
  @RequirePermissions('accounting.write')
  @ApiOperation({ summary: 'Close an open accounting period' })
  closePeriod(@Req() req: any, @Param('id') id: string) {
    return this.accountingService.closePeriod(req.user.companyId, req.user.userId, id);
  }

  @Post('accounting/periods/:id/reopen')
  @RequirePermissions('accounting.write')
  @ApiOperation({ summary: 'Reopen a closed accounting period' })
  reopenPeriod(@Req() req: any, @Param('id') id: string) {
    return this.accountingService.reopenPeriod(req.user.companyId, id);
  }

  @Get('accounting/trial-balance')
  @RequirePermissions('accounting.read')
  @ApiOperation({ summary: 'Generate trial balance' })
  getTrialBalance(@Req() req: any) {
    return this.accountingService.getTrialBalance(req.user.companyId);
  }

  @Get('accounting/profit-loss')
  @RequirePermissions('accounting.read')
  @ApiOperation({ summary: 'Generate Profit & Loss (Income Statement)' })
  getProfitLoss(
    @Req() req: any,
    @Query('from') from?: string,
    @Query('to') to?: string,
  ) {
    return this.accountingService.getProfitLoss(req.user.companyId, from, to);
  }

  @Get('accounting/balance-sheet')
  @RequirePermissions('accounting.read')
  @ApiOperation({ summary: 'Generate Balance Sheet as of date' })
  getBalanceSheet(@Req() req: any, @Query('to') to?: string) {
    return this.accountingService.getBalanceSheet(req.user.companyId, to);
  }

  @Get('expenses-income')
  @RequirePermissions('accounting.read')
  @ApiOperation({ summary: 'List expenses and other income' })
  listExpensesIncome(@Req() req: any, @Query('branchId') branchId?: string) {
    return this.accountingService.listExpensesIncome(req.user.companyId, branchId);
  }

  @Post('expenses-income')
  @RequirePermissions('accounting.write')
  @ApiOperation({ summary: 'Record expense or other income with automatic GL entry' })
  recordExpenseIncome(@Req() req: any, @Body() dto: CreateExpenseIncomeDto) {
    return this.accountingService.recordExpenseIncome(req.user.companyId, req.user.userId, dto);
  }
}
