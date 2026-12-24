import {
  Body,
  Controller,
  Get,
  Param,
  ParseUUIDPipe,
  Patch,
  Post,
  Query,
  Req,
  UseGuards,
} from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { PlatformAdminGuard } from '../auth/guards/platform-admin.guard';
import {
  AssignSubscriptionDto,
  ChangeSubscriptionPlanDto,
  CreatePlanDto,
  ExtendSubscriptionDto,
  RecordSaasPaymentDto,
  RejectRegistrationDto,
  RenewSubscriptionDto,
  UpdateCustomerStatusDto,
  UpdatePlanDto,
  UpdatePlatformSettingsDto,
} from './dto/platform-admin.dto';
import { PlatformAdminService } from './platform-admin.service';

@ApiTags('Platform Admin (SaaS)')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard, PlatformAdminGuard)
@Controller('platform-admin')
export class PlatformAdminController {
  constructor(private readonly service: PlatformAdminService) {}

  @Get('dashboard')
  @ApiOperation({ summary: 'Platform overview statistics and upcoming expirations' })
  getDashboard() {
    return this.service.getDashboardStats();
  }

  @Get('registrations')
  @ApiOperation({ summary: 'List tenant registrations by approval status' })
  listRegistrations(
    @Query('status') status?: string,
    @Query('search') search?: string,
    @Query('page') page?: string,
    @Query('limit') limit?: string,
  ) {
    return this.service.listRegistrations({
      status,
      search,
      page: page ? Number(page) : 1,
      limit: limit ? Number(limit) : 20,
    });
  }

  @Post('registrations/:tenantId/approve')
  @ApiOperation({ summary: 'Approve a pending customer registration' })
  approveRegistration(
    @Param('tenantId', ParseUUIDPipe) tenantId: string,
    @Req() req: any,
  ) {
    return this.service.approveRegistration(tenantId, req.user.userId, req.ip);
  }

  @Post('registrations/:tenantId/reject')
  @ApiOperation({ summary: 'Reject a pending customer registration' })
  rejectRegistration(
    @Param('tenantId', ParseUUIDPipe) tenantId: string,
    @Body() dto: RejectRegistrationDto,
    @Req() req: any,
  ) {
    return this.service.rejectRegistration(tenantId, dto.reason, req.user.userId, req.ip);
  }

  @Get('customers')
  @ApiOperation({ summary: 'List registered SaaS customer tenants with usage and balances' })
  listCustomers(
    @Query('status') status?: string,
    @Query('search') search?: string,
    @Query('page') page?: string,
    @Query('limit') limit?: string,
  ) {
    return this.service.listCustomers({
      status,
      search,
      page: page ? Number(page) : 1,
      limit: limit ? Number(limit) : 20,
    });
  }

  @Patch('customers/:tenantId/status')
  @ApiOperation({ summary: 'Activate or suspend a customer tenant and optionally set custom pricing' })
  updateCustomerStatus(
    @Param('tenantId', ParseUUIDPipe) tenantId: string,
    @Body() dto: UpdateCustomerStatusDto,
    @Req() req: any,
  ) {
    return this.service.updateCustomerStatus(tenantId, dto, req.user.userId, req.ip);
  }

  @Get('plans')
  @ApiOperation({ summary: 'List all SaaS subscription plans' })
  listPlans() {
    return this.service.listPlans();
  }

  @Post('plans')
  @ApiOperation({ summary: 'Create a new SaaS subscription plan' })
  createPlan(@Body() dto: CreatePlanDto, @Req() req: any) {
    return this.service.createPlan(dto, req.user.userId, req.ip);
  }

  @Patch('plans/:id')
  @ApiOperation({ summary: 'Update a subscription plan without altering existing subscription price snapshots' })
  updatePlan(
    @Param('id', ParseUUIDPipe) id: string,
    @Body() dto: UpdatePlanDto,
    @Req() req: any,
  ) {
    return this.service.updatePlan(id, dto, req.user.userId, req.ip);
  }

  @Get('subscriptions')
  @ApiOperation({ summary: 'List customer subscriptions' })
  listSubscriptions(
    @Query('status') status?: string,
    @Query('search') search?: string,
    @Query('page') page?: string,
    @Query('limit') limit?: string,
  ) {
    return this.service.listSubscriptions({
      status,
      search,
      page: page ? Number(page) : 1,
      limit: limit ? Number(limit) : 20,
    });
  }

  @Get('subscriptions/:id/history')
  @ApiOperation({ summary: 'Get renewal and payment history for a subscription' })
  getSubscriptionHistory(@Param('id', ParseUUIDPipe) id: string) {
    return this.service.getSubscriptionHistory(id);
  }

  @Post('subscriptions/assign')
  @ApiOperation({ summary: 'Assign a plan to a customer tenant with price snapshot' })
  assignSubscription(@Body() dto: AssignSubscriptionDto, @Req() req: any) {
    return this.service.assignSubscription(dto, req.user.userId, req.ip);
  }

  @Post('subscriptions/:id/activate')
  @ApiOperation({ summary: 'Activate a pending subscription' })
  activateSubscription(@Param('id', ParseUUIDPipe) id: string, @Req() req: any) {
    return this.service.activateSubscription(id, req.user.userId, req.ip);
  }

  @Post('subscriptions/:id/renew')
  @ApiOperation({ summary: 'Manually renew a subscription without auto-marking it paid' })
  renewSubscription(
    @Param('id', ParseUUIDPipe) id: string,
    @Body() dto: RenewSubscriptionDto,
    @Req() req: any,
  ) {
    return this.service.renewSubscription(id, dto, req.user.userId, req.ip);
  }

  @Post('subscriptions/:id/extend')
  @ApiOperation({ summary: 'Extend subscription expiration date' })
  extendSubscription(
    @Param('id', ParseUUIDPipe) id: string,
    @Body() dto: ExtendSubscriptionDto,
    @Req() req: any,
  ) {
    return this.service.extendSubscription(id, dto, req.user.userId, req.ip);
  }

  @Post('subscriptions/:id/change-plan')
  @ApiOperation({ summary: 'Change subscription plan with new price snapshot' })
  changePlan(
    @Param('id', ParseUUIDPipe) id: string,
    @Body() dto: ChangeSubscriptionPlanDto,
    @Req() req: any,
  ) {
    return this.service.changeSubscriptionPlan(id, dto, req.user.userId, req.ip);
  }

  @Post('subscriptions/:id/suspend')
  @ApiOperation({ summary: 'Suspend a subscription' })
  suspendSubscription(@Param('id', ParseUUIDPipe) id: string, @Req() req: any) {
    return this.service.setSubscriptionSuspended(id, true, req.user.userId, req.ip);
  }

  @Post('subscriptions/:id/reactivate')
  @ApiOperation({ summary: 'Reactivate a suspended subscription' })
  reactivateSubscription(@Param('id', ParseUUIDPipe) id: string, @Req() req: any) {
    return this.service.setSubscriptionSuspended(id, false, req.user.userId, req.ip);
  }

  @Get('payments')
  @ApiOperation({ summary: 'List SaaS subscription payments ledger' })
  listPayments(
    @Query('tenantId') tenantId?: string,
    @Query('method') method?: string,
    @Query('search') search?: string,
    @Query('page') page?: string,
    @Query('limit') limit?: string,
  ) {
    return this.service.listPayments({
      tenantId,
      method,
      search,
      page: page ? Number(page) : 1,
      limit: limit ? Number(limit) : 20,
    });
  }

  @Post('payments')
  @ApiOperation({ summary: 'Record a SaaS payment with idempotency protection' })
  recordPayment(@Body() dto: RecordSaasPaymentDto, @Req() req: any) {
    return this.service.recordPayment(dto, req.user.userId, req.ip);
  }

  @Get('settings')
  @ApiOperation({ summary: 'Get platform-wide SaaS settings' })
  getSettings() {
    return this.service.getSettings();
  }

  @Patch('settings')
  @ApiOperation({ summary: 'Update platform-wide SaaS settings' })
  updateSettings(@Body() dto: UpdatePlatformSettingsDto, @Req() req: any) {
    return this.service.updateSettings(dto.settings, req.user.userId, req.ip);
  }

  @Get('audit-logs')
  @ApiOperation({ summary: 'List platform administration audit logs' })
  listAuditLogs(
    @Query('action') action?: string,
    @Query('entityType') entityType?: string,
    @Query('search') search?: string,
    @Query('page') page?: string,
    @Query('limit') limit?: string,
  ) {
    return this.service.listAuditLogs({
      action,
      entityType,
      search,
      page: page ? Number(page) : 1,
      limit: limit ? Number(limit) : 30,
    });
  }
}
