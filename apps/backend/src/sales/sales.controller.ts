import {
  Body,
  Controller,
  Get,
  Headers,
  Param,
  Post,
  Query,
  Req,
  UseGuards,
} from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { RequirePermissions } from '../auth/decorators/require-permissions.decorator';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { PermissionsGuard } from '../auth/guards/permissions.guard';
import { CreateSaleDto, ResumeHeldSaleDto, ReturnSaleDto } from './dto/sales.dto';
import { SalesService } from './sales.service';

/**
 * REST controller exposing POS checkout, held carts, sales listing, cancellations,
 * held-cart resume, and sales returns.
 */
@ApiTags('POS & Sales')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard, PermissionsGuard)
@Controller('sales')
export class SalesController {
  /**
   * Injects SalesService for sales and return processing.
   */
  constructor(private readonly salesService: SalesService) {}

  /**
   * Lists paginated posted sales invoices for a branch.
   */
  @Get()
  @RequirePermissions('pos.checkout')
  @ApiOperation({ summary: 'List posted sales invoices' })
  listSales(
    @Req() req: any,
    @Query('branchId') branchId?: string,
    @Query('page') page = '1',
    @Query('limit') limit = '25',
  ) {
    // Query non-held invoices scoped to the company with numeric pagination params
    return this.salesService.listSales(req.user.companyId, branchId, false, +page, +limit);
  }

  /**
   * Lists held (parked) POS carts waiting to be resumed at checkout.
   */
  @Get('held')
  @RequirePermissions('pos.checkout')
  @ApiOperation({ summary: 'List held POS transactions' })
  listHeld(@Req() req: any, @Query('branchId') branchId?: string) {
    // Query held draft invoices scoped to the company (up to 50)
    return this.salesService.listSales(req.user.companyId, branchId, true, 1, 50);
  }

  /**
   * Creates a new POS sale or held cart, honoring the Idempotency-Key HTTP header.
   */
  @Post()
  @RequirePermissions('pos.checkout')
  @ApiOperation({ summary: 'Create POS sale (idempotent, supports split payments & held carts)' })
  createSale(
    @Req() req: any,
    @Body() dto: CreateSaleDto,
    @Headers('idempotency-key') idempotencyKey?: string,
  ) {
    // Fallback to HTTP Idempotency-Key header if body omits idempotencyKey
    if (idempotencyKey && !dto.idempotencyKey) {
      dto.idempotencyKey = idempotencyKey;
    }
    // Create sale attributed to authenticated cashier userId
    return this.salesService.createSale(req.user.userId, dto);
  }

  /**
   * Cancels a posted or held sales invoice exactly once.
   */
  @Post(':id/cancel')
  @RequirePermissions('pos.return')
  @ApiOperation({ summary: 'Cancel a sale (restores stock and receivable once)' })
  cancelSale(@Req() req: any, @Param('id') id: string) {
    // Cancel the invoice attributed to the authenticated user
    return this.salesService.cancelSale(req.user.userId, id);
  }

  /**
   * Resumes a held cart and posts it as a real sale without duplicating stock.
   */
  @Post(':id/resume')
  @RequirePermissions('pos.checkout')
  @ApiOperation({ summary: 'Resume and post a held POS cart' })
  resumeHeldSale(
    @Req() req: any,
    @Param('id') id: string,
    @Body() dto: ResumeHeldSaleDto,
  ) {
    // Post the held cart attributed to the authenticated cashier
    return this.salesService.resumeHeldSale(req.user.userId, id, dto);
  }

  /**
   * Processes a full or partial sales return referencing an original invoice UUID.
   */
  @Post(':id/return')
  @RequirePermissions('pos.return')
  @ApiOperation({ summary: 'Process full or partial sales return' })
  returnSale(@Req() req: any, @Param('id') id: string, @Body() dto: ReturnSaleDto) {
    // Execute return transaction attributed to authenticated userId
    return this.salesService.returnSale(req.user.userId, id, dto);
  }
}
