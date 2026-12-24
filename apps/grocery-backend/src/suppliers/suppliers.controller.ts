import { Body, Controller, Get, Post, Query, Req, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { RequirePermissions } from '../auth/decorators/require-permissions.decorator';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { PermissionsGuard } from '../auth/guards/permissions.guard';
import { CreateSupplierDto, CreateSupplierPaymentDto } from './dto/suppliers.dto';
import { SuppliersService } from './suppliers.service';

/**
 * REST controller exposing supplier directory and supplier payment endpoints.
 */
@ApiTags('Suppliers & Payments')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard, PermissionsGuard)
@Controller()
export class SuppliersController {
  /**
   * Injects SuppliersService for vendor operations.
   */
  constructor(private readonly suppliersService: SuppliersService) {}

  /**
   * Lists paginated active suppliers for the company.
   */
  @Get('suppliers')
  @RequirePermissions('purchasing.write')
  @ApiOperation({ summary: 'List paginated suppliers' })
  findAll(
    @Req() req: any,
    @Query('search') search?: string,
    @Query('page') page = '1',
    @Query('limit') limit = '25',
  ) {
    // Scope query to authenticated user's companyId and convert pagination params
    return this.suppliersService.findAll(req.user.companyId, search, +page, +limit);
  }

  /**
   * Creates a new supplier record.
   */
  @Post('suppliers')
  @RequirePermissions('purchasing.write')
  @ApiOperation({ summary: 'Create supplier' })
  create(@Req() req: any, @Body() dto: CreateSupplierDto) {
    // Persist supplier scoped to user's company
    return this.suppliersService.create(req.user.companyId, dto);
  }

  /**
   * Lists recorded supplier payments, optionally filtered by supplierId.
   */
  @Get('supplier-payments')
  @RequirePermissions('purchasing.write')
  @ApiOperation({ summary: 'List supplier payments' })
  listPayments(@Query('supplierId') supplierId?: string) {
    // Query payment history
    return this.suppliersService.listPayments(supplierId);
  }

  /**
   * Records a supplier payment and updates the supplier payable balance.
   */
  @Post('supplier-payments')
  @RequirePermissions('purchasing.write')
  @ApiOperation({ summary: 'Record supplier payment and update balance' })
  recordPayment(@Req() req: any, @Body() dto: CreateSupplierPaymentDto) {
    // Attribute payment entry to authenticated userId
    return this.suppliersService.recordPayment(req.user.userId, dto);
  }
}
