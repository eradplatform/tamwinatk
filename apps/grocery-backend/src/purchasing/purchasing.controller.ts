import {
  BadRequestException,
  Body,
  Controller,
  Get,
  Param,
  Post,
  Query,
  Req,
  UseGuards,
} from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { PurchaseOrderStatus } from '@prisma/client';
import { RequirePermissions } from '../auth/decorators/require-permissions.decorator';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { PermissionsGuard } from '../auth/guards/permissions.guard';
import {
  CreatePurchaseDto,
  CreatePurchaseOrderDto,
  ReceivePurchaseOrderDto,
  ReturnPurchaseDto,
} from './dto/purchasing.dto';
import { PurchasingService } from './purchasing.service';

/**
 * REST controller exposing purchase order workflow, invoice receiving,
 * supplier payments implied by invoices, and purchase return endpoints.
 */
@ApiTags('Purchasing')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard, PermissionsGuard)
@Controller('purchases')
export class PurchasingController {
  /**
   * Injects PurchasingService for purchase order and invoice operations.
   */
  constructor(private readonly purchasingService: PurchasingService) {}

  /**
   * Lists paginated purchase invoices optionally filtered by branchId.
   */
  @Get()
  @RequirePermissions('purchasing.write')
  @ApiOperation({ summary: 'List paginated purchase invoices' })
  listPurchases(
    @Query('branchId') branchId?: string,
    @Query('page') page = '1',
    @Query('limit') limit = '25',
  ) {
    // Parse numeric pagination params and query purchase invoices
    return this.purchasingService.listPurchases(branchId, +page, +limit);
  }

  /**
   * Records a purchase invoice and updates warehouse inventory, batches, and supplier payables.
   */
  @Post()
  @RequirePermissions('purchasing.write')
  @ApiOperation({ summary: 'Create purchase invoice (updates stock, batches & supplier balance)' })
  createPurchase(@Req() req: any, @Body() dto: CreatePurchaseDto) {
    // Attribute purchase creation to authenticated userId
    return this.purchasingService.createPurchase(req.user.userId, dto);
  }

  /**
   * Lists company-scoped purchase orders with optional status/supplier filters.
   */
  @Get('orders')
  @RequirePermissions('purchasing.write')
  @ApiOperation({ summary: 'List purchase orders' })
  listPurchaseOrders(
    @Req() req: any,
    @Query('status') status?: string,
    @Query('supplierId') supplierId?: string,
    @Query('page') page = '1',
    @Query('limit') limit = '25',
  ) {
    // Validate the optional lifecycle status against the enum
    if (status && !Object.values(PurchaseOrderStatus).includes(status as PurchaseOrderStatus)) {
      throw new BadRequestException(`Invalid purchase order status: ${status}`);
    }
    return this.purchasingService.listPurchaseOrders(
      req.user.companyId,
      status as PurchaseOrderStatus | undefined,
      supplierId,
      +page,
      +limit,
    );
  }

  /**
   * Returns a single purchase order with lines and receipt history.
   */
  @Get('orders/:id')
  @RequirePermissions('purchasing.write')
  @ApiOperation({ summary: 'Get a purchase order' })
  getPurchaseOrder(@Req() req: any, @Param('id') id: string) {
    // Load the order inside the authenticated company scope
    return this.purchasingService.getPurchaseOrder(req.user.companyId, id);
  }

  /**
   * Creates a draft purchase order.
   */
  @Post('orders')
  @RequirePermissions('purchasing.write')
  @ApiOperation({ summary: 'Create a draft purchase order' })
  createPurchaseOrder(@Req() req: any, @Body() dto: CreatePurchaseOrderDto) {
    // Attribute creation to the authenticated user and company
    return this.purchasingService.createPurchaseOrder(req.user.userId, req.user.companyId, dto);
  }

  /**
   * Submits a draft purchase order for approval.
   */
  @Post('orders/:id/submit')
  @RequirePermissions('purchasing.write')
  @ApiOperation({ summary: 'Submit a draft purchase order' })
  submitPurchaseOrder(@Req() req: any, @Param('id') id: string) {
    // Guard DRAFT -> SUBMITTED for the authenticated company
    return this.purchasingService.submitPurchaseOrder(req.user.companyId, id);
  }

  /**
   * Approves a submitted purchase order.
   */
  @Post('orders/:id/approve')
  @RequirePermissions('purchasing.write')
  @ApiOperation({ summary: 'Approve a submitted purchase order' })
  approvePurchaseOrder(@Req() req: any, @Param('id') id: string) {
    // Guard SUBMITTED -> APPROVED and stamp the approver
    return this.purchasingService.approvePurchaseOrder(req.user.userId, req.user.companyId, id);
  }

  /**
   * Receives goods against an approved purchase order and creates the invoice.
   */
  @Post('orders/:id/receive')
  @RequirePermissions('purchasing.write')
  @ApiOperation({ summary: 'Receive goods against a purchase order' })
  receivePurchaseOrder(
    @Req() req: any,
    @Param('id') id: string,
    @Body() dto: ReceivePurchaseOrderDto,
  ) {
    // Post stock, batches, invoice, and supplier payable updates atomically
    return this.purchasingService.receivePurchaseOrder(req.user.userId, req.user.companyId, id, dto);
  }

  /**
   * Cancels an un-received purchase order.
   */
  @Post('orders/:id/cancel')
  @RequirePermissions('purchasing.write')
  @ApiOperation({ summary: 'Cancel a purchase order' })
  cancelPurchaseOrder(@Req() req: any, @Param('id') id: string) {
    // Guard cancellation through the purchase order state machine
    return this.purchasingService.cancelPurchaseOrder(req.user.companyId, id);
  }

  /**
   * Creates a partial or full purchase return reversing stock and supplier balance.
   */
  @Post(':id/return')
  @RequirePermissions('purchasing.write')
  @ApiOperation({ summary: 'Create purchase return (partial or full)' })
  returnPurchase(@Req() req: any, @Param('id') id: string, @Body() dto: ReturnPurchaseDto) {
    // Execute the capped return transaction attributed to the authenticated user
    return this.purchasingService.returnPurchase(req.user.userId, id, dto ?? {});
  }
}
