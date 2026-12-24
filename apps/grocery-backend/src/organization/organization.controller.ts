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
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { PermissionsGuard } from '../auth/guards/permissions.guard';
import { TenantBranchGuard } from '../auth/guards/tenant-branch.guard';
import { RequirePermissions } from '../auth/decorators/require-permissions.decorator';
import {
  CreateBranchDto,
  CreateWarehouseDto,
  UpdateBranchDto,
  UpdateWarehouseDto,
} from './dto/organization.dto';
import { OrganizationService } from './organization.service';

/**
 * REST controller exposing company, branch, and warehouse management endpoints.
 */
@ApiTags('Organization')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard, PermissionsGuard, TenantBranchGuard)
@Controller()
export class OrganizationController {
  constructor(private readonly organizationService: OrganizationService) {}

  @Get('companies/current')
  @ApiOperation({ summary: 'Get active company with branches and warehouses' })
  getCurrentCompany(@Req() req: any) {
    return this.organizationService.getCurrentCompany(req.user.companyId);
  }

  @Get('branches')
  @ApiOperation({ summary: 'List company branches' })
  listBranches(@Req() req: any) {
    return this.organizationService.listBranches(req.user.companyId);
  }

  @Post('branches')
  @RequirePermissions('org.manage')
  @ApiOperation({ summary: 'Create company branch (enforces plan branch quota)' })
  createBranch(@Req() req: any, @Body() dto: CreateBranchDto) {
    return this.organizationService.createBranch(req.user.companyId, dto, req.user.tenantId);
  }

  @Patch('branches/:id')
  @RequirePermissions('org.manage')
  @ApiOperation({ summary: 'Update company branch details' })
  updateBranch(@Req() req: any, @Param('id') id: string, @Body() dto: UpdateBranchDto) {
    return this.organizationService.updateBranch(req.user.companyId, id, dto);
  }

  @Delete('branches/:id')
  @RequirePermissions('org.manage')
  @ApiOperation({ summary: 'Delete non-main branch (soft delete)' })
  deleteBranch(@Req() req: any, @Param('id') id: string) {
    return this.organizationService.deleteBranch(req.user.companyId, id);
  }

  @Get('warehouses')
  @ApiOperation({ summary: 'List warehouses' })
  listWarehouses(@Req() req: any, @Query('branchId') branchId?: string) {
    return this.organizationService.listWarehouses(req.user.companyId, branchId);
  }

  @Post('warehouses')
  @RequirePermissions('org.manage')
  @ApiOperation({ summary: 'Create warehouse (enforces plan warehouse quota)' })
  createWarehouse(@Req() req: any, @Body() dto: CreateWarehouseDto) {
    return this.organizationService.createWarehouse(req.user.companyId, dto, req.user.tenantId);
  }

  @Patch('warehouses/:id')
  @RequirePermissions('org.manage')
  @ApiOperation({ summary: 'Update warehouse name or default flag' })
  updateWarehouse(@Req() req: any, @Param('id') id: string, @Body() dto: UpdateWarehouseDto) {
    return this.organizationService.updateWarehouse(req.user.companyId, id, dto);
  }

  @Delete('warehouses/:id')
  @RequirePermissions('org.manage')
  @ApiOperation({ summary: 'Delete warehouse (soft delete, keeps history)' })
  deleteWarehouse(@Req() req: any, @Param('id') id: string) {
    return this.organizationService.deleteWarehouse(req.user.companyId, id);
  }
}
