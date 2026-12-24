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
import { StockMovementType, StockTransferStatus } from '@prisma/client';
import { RequirePermissions } from '../auth/decorators/require-permissions.decorator';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { PermissionsGuard } from '../auth/guards/permissions.guard';
import { AdjustStockDto } from './dto/adjust-stock.dto';
import {
  CreateStocktakeDto,
  CreateTransferDto,
} from './dto/inventory-operations.dto';
import { InventoryService } from './inventory.service';

/**
 * REST controller for inventory balances, movement history, adjustments, batches,
 * warehouse transfers, and physical stocktakes.
 */
@ApiTags('Inventory')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard, PermissionsGuard)
@Controller('inventory')
export class InventoryController {
  /**
   * Injects InventoryService for stock queries and ledger mutations.
   */
  constructor(private readonly inventoryService: InventoryService) {}

  /**
   * Returns current company-scoped stock quantities, optionally filtered by warehouseId.
   */
  @Get('balances')
  @RequirePermissions('inventory.read')
  @ApiOperation({ summary: 'Get stock balances by warehouse' })
  getBalances(@Req() req: any, @Query('warehouseId') warehouseId?: string) {
    // Fetch balances scoped to the authenticated company
    return this.inventoryService.getBalances(req.user.companyId, warehouseId);
  }

  /**
   * Returns a company-scoped page of immutable stock movement records with filters.
   */
  @Get('movements')
  @RequirePermissions('inventory.read')
  @ApiOperation({ summary: 'Get immutable stock movement ledger' })
  getMovements(
    @Req() req: any,
    @Query('warehouseId') warehouseId?: string,
    @Query('productId') productId?: string,
    @Query('type') type?: string,
    @Query('from') from?: string,
    @Query('to') to?: string,
    @Query('search') search?: string,
    @Query('page') page = '1',
    @Query('limit') limit = '50',
  ) {
    // Validate the optional movement type against the enum
    if (type && !Object.values(StockMovementType).includes(type as StockMovementType)) {
      throw new BadRequestException(`Invalid movement type: ${type}`);
    }
    // Query the scoped ledger with parsed pagination
    return this.inventoryService.getMovements(req.user.companyId, {
      warehouseId,
      productId,
      type: type as StockMovementType | undefined,
      from,
      to,
      search,
      page: +page,
      limit: +limit,
    });
  }

  /**
   * Records a manual stock adjustment delta against a warehouse and product.
   */
  @Post('adjustments')
  @RequirePermissions('inventory.adjust')
  @ApiOperation({ summary: 'Create stock adjustment (event-sourced delta)' })
  adjustStock(@Req() req: any, @Body() dto: AdjustStockDto) {
    // Attribute adjustment to authenticated userId
    return this.inventoryService.adjustStock(req.user.userId, dto);
  }

  /**
   * Lists company-scoped batches filtered by warehouse and/or product.
   */
  @Get('batches')
  @RequirePermissions('inventory.view')
  @ApiOperation({ summary: 'List stock batches by warehouse and product' })
  getBatches(
    @Req() req: any,
    @Query('warehouseId') warehouseId?: string,
    @Query('productId') productId?: string,
  ) {
    // Fetch scoped batches with optional warehouse/product filters
    return this.inventoryService.getBatches(req.user.companyId, warehouseId, productId);
  }

  /**
   * Lists company-scoped product batches expiring within the given days (default 30).
   */
  @Get('batches/expiring')
  @RequirePermissions('inventory.read')
  @ApiOperation({ summary: 'List batches expiring within N days' })
  getExpiringBatches(@Req() req: any, @Query('days') days = '30') {
    // Convert days query param to number and fetch scoped expiring batches
    return this.inventoryService.getExpiringBatches(req.user.companyId, +days);
  }

  /**
   * Lists company-scoped warehouse transfers, optionally filtered by status.
   */
  @Get('transfers')
  @RequirePermissions('inventory.view')
  @ApiOperation({ summary: 'List stock transfers' })
  listTransfers(@Req() req: any, @Query('status') status?: string) {
    // Validate optional status against the enum before querying
    if (status && !Object.values(StockTransferStatus).includes(status as StockTransferStatus)) {
      throw new BadRequestException(`Invalid transfer status: ${status}`);
    }
    return this.inventoryService.listTransfers(
      req.user.companyId,
      status as StockTransferStatus | undefined,
    );
  }

  /**
   * Creates an in-transit transfer, removing stock from the source warehouse.
   */
  @Post('transfers')
  @RequirePermissions('inventory.transfer')
  @ApiOperation({ summary: 'Create warehouse-to-warehouse stock transfer' })
  createTransfer(@Req() req: any, @Body() dto: CreateTransferDto) {
    // Attribute transfer creation to the authenticated user and company
    return this.inventoryService.createTransfer(req.user.userId, req.user.companyId, dto);
  }

  /**
   * Receives an in-transit transfer at its destination warehouse.
   */
  @Post('transfers/:id/receive')
  @RequirePermissions('inventory.transfer')
  @ApiOperation({ summary: 'Receive an in-transit stock transfer' })
  receiveTransfer(@Req() req: any, @Param('id') id: string) {
    // Mark the transfer received and add destination stock
    return this.inventoryService.receiveTransfer(req.user.userId, req.user.companyId, id);
  }

  /**
   * Cancels an in-transit transfer and restores source stock.
   */
  @Post('transfers/:id/cancel')
  @RequirePermissions('inventory.transfer')
  @ApiOperation({ summary: 'Cancel an in-transit stock transfer' })
  cancelTransfer(@Req() req: any, @Param('id') id: string) {
    // Mark the transfer cancelled and restore source stock
    return this.inventoryService.cancelTransfer(req.user.userId, req.user.companyId, id);
  }

  /**
   * Lists company-scoped stocktake sessions with counted items.
   */
  @Get('stocktakes')
  @RequirePermissions('inventory.view')
  @ApiOperation({ summary: 'List physical stocktakes' })
  listStocktakes(@Req() req: any) {
    // Fetch stocktakes for the authenticated company
    return this.inventoryService.listStocktakes(req.user.companyId);
  }

  /**
   * Executes a physical stocktake and reconciles counted quantities.
   */
  @Post('stocktakes')
  @RequirePermissions('inventory.stocktake')
  @ApiOperation({ summary: 'Execute physical stocktake' })
  createStocktake(@Req() req: any, @Body() dto: CreateStocktakeDto) {
    // Attribute stocktake execution to the authenticated user and company
    return this.inventoryService.createStocktake(req.user.userId, req.user.companyId, dto);
  }
}
