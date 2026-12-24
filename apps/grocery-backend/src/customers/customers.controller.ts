import {
  Body,
  Controller,
  Delete,
  Get,
  Param,
  Patch,
  Post,
  Query,
  Req,
  UseGuards,
} from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { RequirePermissions } from '../auth/decorators/require-permissions.decorator';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { PermissionsGuard } from '../auth/guards/permissions.guard';
import { CustomersService } from './customers.service';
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
 * REST controller for customer directory management, groups, account ledger,
 * payments, and loyalty point operations.
 */
@ApiTags('Customers')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard, PermissionsGuard)
@Controller('customers')
export class CustomersController {
  /**
   * Injects CustomersService for customer operations.
   */
  constructor(private readonly customersService: CustomersService) {}

  /**
   * Lists paginated active customers with optional search filtering.
   */
  @Get()
  @RequirePermissions('pos.checkout')
  @ApiOperation({ summary: 'List paginated customers' })
  findAll(
    @Req() req: any,
    @Query('search') search?: string,
    @Query('page') page = '1',
    @Query('limit') limit = '25',
  ) {
    // Convert pagination params and scope to authenticated user's company
    return this.customersService.findAll(req.user.companyId, search, +page, +limit);
  }

  /**
   * Creates a new customer account.
   */
  @Post()
  @RequirePermissions('pos.checkout')
  @ApiOperation({ summary: 'Create a customer' })
  create(@Req() req: any, @Body() dto: CreateCustomerDto) {
    // Persist customer under user's company
    return this.customersService.create(req.user.companyId, dto);
  }

  /**
   * Updates an existing customer profile.
   */
  @Patch(':id')
  @RequirePermissions('pos.checkout')
  @ApiOperation({ summary: 'Update a customer' })
  update(@Req() req: any, @Param('id') id: string, @Body() dto: UpdateCustomerDto) {
    // Persist profile changes scoped to the authenticated company
    return this.customersService.update(req.user.companyId, id, dto);
  }

  /**
   * Soft-deletes (deactivates) a customer while preserving its ledger.
   */
  @Delete(':id')
  @RequirePermissions('pos.checkout')
  @ApiOperation({ summary: 'Deactivate a customer' })
  remove(@Req() req: any, @Param('id') id: string) {
    // Deactivate the company-scoped customer
    return this.customersService.remove(req.user.companyId, id);
  }

  /**
   * Freezes or unfreezes a customer's balance against further movements.
   */
  @Patch(':id/freeze')
  @RequirePermissions('pos.checkout')
  @ApiOperation({ summary: 'Freeze or unfreeze a customer balance' })
  setBalanceFrozen(
    @Req() req: any,
    @Param('id') id: string,
    @Body() dto: SetCustomerFreezeDto,
  ) {
    // Toggle the company-scoped customer's balance freeze flag
    return this.customersService.setBalanceFrozen(req.user.companyId, id, dto);
  }

  /**
   * Lists customer groups for the authenticated company.
   */
  @Get('groups')
  @RequirePermissions('pos.checkout')
  @ApiOperation({ summary: 'List customer groups' })
  listGroups(@Req() req: any) {
    // Return company-scoped groups with customer counts
    return this.customersService.listGroups(req.user.companyId);
  }

  /**
   * Creates a customer group.
   */
  @Post('groups')
  @RequirePermissions('pos.checkout')
  @ApiOperation({ summary: 'Create a customer group' })
  createGroup(@Req() req: any, @Body() dto: CreateCustomerGroupDto) {
    // Persist the group under the authenticated company
    return this.customersService.createGroup(req.user.companyId, dto);
  }

  /**
   * Lists customer account transactions across the company.
   */
  @Get('transactions')
  @RequirePermissions('pos.checkout')
  @ApiOperation({ summary: 'List customer account transactions' })
  listTransactions(
    @Req() req: any,
    @Query('customerId') customerId?: string,
    @Query('type') type?: string,
    @Query('search') search?: string,
    @Query('page') page = '1',
    @Query('limit') limit = '50',
  ) {
    return this.customersService.listTransactions(req.user.companyId, {
      customerId,
      type,
      search,
      page: +page,
      limit: +limit,
    });
  }

  /**
   * Returns one aggregated ledger summary row per customer.
   */
  @Get('transactions/summary')
  @RequirePermissions('pos.checkout')
  @ApiOperation({ summary: 'List per-customer account summaries' })
  listTransactionSummary(@Req() req: any, @Query('search') search?: string) {
    // Aggregate the company-scoped customer ledger into one row per customer
    return this.customersService.listTransactionSummary(req.user.companyId, search);
  }

  /**
   * Posts a manual customer account transaction (credit sale, payment, or credit return).
   */
  @Post('transactions')
  @RequirePermissions('pos.checkout')
  @ApiOperation({ summary: 'Post a manual customer account transaction' })
  createTransaction(@Req() req: any, @Body() dto: CreateCustomerTransactionDto) {
    // Apply the manual ledger entry under the authenticated actor
    return this.customersService.createTransaction(req.user.companyId, req.user.userId, dto);
  }

  /**
   * Retrieves a customer's account ledger, transactions, and invoice history.
   */
  @Get(':id/ledger')
  @RequirePermissions('pos.checkout')
  @ApiOperation({ summary: 'Get customer account ledger and invoice history' })
  getLedger(@Req() req: any, @Param('id') id: string) {
    // Query ledger scoped to user's company and target customer UUID
    return this.customersService.getLedger(req.user.companyId, id);
  }

  /**
   * Reverses one manual ledger entry while preserving the immutable history.
   */
  @Delete(':id/transactions/:transactionId')
  @RequirePermissions('pos.checkout')
  @ApiOperation({ summary: 'Reverse a manual customer ledger entry' })
  reverseTransaction(
    @Req() req: any,
    @Param('id') id: string,
    @Param('transactionId') transactionId: string,
  ) {
    // Post the opposite movement under the authenticated actor
    return this.customersService.reverseTransaction(
      req.user.companyId,
      req.user.userId,
      id,
      transactionId,
    );
  }

  /**
   * Assigns or clears a customer's group.
   */
  @Patch(':id/group')
  @RequirePermissions('pos.checkout')
  @ApiOperation({ summary: 'Assign or clear a customer group' })
  assignGroup(@Req() req: any, @Param('id') id: string, @Body() dto: AssignCustomerGroupDto) {
    // Update the company-scoped customer's group
    return this.customersService.assignGroup(req.user.companyId, id, dto);
  }

  /**
   * Records a payment against a customer's outstanding receivable.
   */
  @Post(':id/payments')
  @RequirePermissions('pos.checkout')
  @ApiOperation({ summary: 'Record a customer account payment' })
  recordPayment(@Req() req: any, @Param('id') id: string, @Body() dto: CustomerPaymentDto) {
    // Apply the payment and ledger row under the authenticated actor
    return this.customersService.recordPayment(req.user.companyId, req.user.userId, id, dto);
  }

  /**
   * Settles a customer's entire outstanding balance.
   */
  @Post(':id/settle')
  @RequirePermissions('pos.checkout')
  @ApiOperation({ summary: 'Settle a customer account balance' })
  settleAccount(@Req() req: any, @Param('id') id: string) {
    // Clear the full outstanding balance under the authenticated actor
    return this.customersService.settleAccount(req.user.companyId, req.user.userId, id);
  }

  /**
   * Earns loyalty points for a customer.
   */
  @Post(':id/loyalty/earn')
  @RequirePermissions('pos.checkout')
  @ApiOperation({ summary: 'Earn customer loyalty points' })
  earnLoyalty(@Req() req: any, @Param('id') id: string, @Body() dto: LoyaltyPointsDto) {
    // Append an immutable LOYALTY_EARN ledger row
    return this.customersService.earnLoyaltyPoints(
      req.user.companyId,
      req.user.userId,
      id,
      dto,
    );
  }

  /**
   * Redeems loyalty points for a customer.
   */
  @Post(':id/loyalty/redeem')
  @RequirePermissions('pos.checkout')
  @ApiOperation({ summary: 'Redeem customer loyalty points' })
  redeemLoyalty(@Req() req: any, @Param('id') id: string, @Body() dto: LoyaltyPointsDto) {
    // Append an immutable LOYALTY_REDEEM ledger row, never below zero
    return this.customersService.redeemLoyaltyPoints(
      req.user.companyId,
      req.user.userId,
      id,
      dto,
    );
  }
}
