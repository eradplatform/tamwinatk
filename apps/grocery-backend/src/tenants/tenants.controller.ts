import { Body, Controller, ForbiddenException, Get, Post, Req, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { RequirePermissions } from '../auth/decorators/require-permissions.decorator';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { PermissionsGuard } from '../auth/guards/permissions.guard';
import { TenantBranchGuard } from '../auth/guards/tenant-branch.guard';
import { RegisterTenantDto, UpdateSubscriptionDto } from './dto/tenants.dto';
import { TenantsService } from './tenants.service';

/**
 * REST controller managing public subscription plans, tenant self-provisioning,
 * active tenant usage metrics, and subscription plan upgrades.
 */
@ApiTags('Tenants & Subscriptions')
@Controller()
export class TenantsController {
  constructor(private readonly tenantsService: TenantsService) {}

  @Get('plans')
  @ApiOperation({ summary: 'List active SaaS subscription plans' })
  listPlans() {
    return this.tenantsService.listPlans();
  }

  @Post('tenants/register')
  @ApiOperation({ summary: 'Provision a new isolated Tenant, Company, Branch, Warehouse, Roles & SuperAdmin' })
  registerTenant(@Body() dto: RegisterTenantDto, @Req() req: any) {
    return this.tenantsService.registerTenant(dto, req.ip);
  }

  @Get('tenants/current')
  @UseGuards(JwtAuthGuard, TenantBranchGuard)
  @ApiBearerAuth()
  @ApiOperation({ summary: 'Get active tenant profile, plan limits, and resource usage counters' })
  getCurrentTenant(@Req() req: any) {
    return this.tenantsService.getCurrentTenant(req.user.tenantId);
  }

  @Post('tenants/subscription')
  @UseGuards(JwtAuthGuard, PermissionsGuard, TenantBranchGuard)
  @RequirePermissions('settings.manage')
  @ApiBearerAuth()
  @ApiOperation({ summary: 'Disabled: ERAD Platform Admin is the sole subscription authority' })
  updateSubscription() {
    throw new ForbiddenException({
      errorCode: 'ERAD_BILLING_AUTHORITY',
      message: 'Subscriptions are managed exclusively via ERAD Platform Admin manual monthly renewal.',
    });
  }
}
