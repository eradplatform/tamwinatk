import { Body, Controller, Get, Param, Post, Query, Req, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { RequirePermissions } from '../auth/decorators/require-permissions.decorator';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { PermissionsGuard } from '../auth/guards/permissions.guard';
import { CashRegisterService } from './cash-register.service';
import {
  CloseCashShiftDto,
  CreateCashRegisterDto,
  OpenCashShiftDto,
} from './dto/cash-register.dto';

/**
 * REST controller managing POS cash registers and cashier shift open/close workflows.
 */
@ApiTags('Cash Register & Shifts')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard, PermissionsGuard)
@Controller()
export class CashRegisterController {
  /**
   * Injects CashRegisterService for register and shift operations.
   */
  constructor(private readonly cashRegisterService: CashRegisterService) {}

  /**
   * Lists active cash registers, optionally filtered by branchId.
   */
  @Get('cash-registers')
  @RequirePermissions('pos.checkout')
  @ApiOperation({ summary: 'List active cash registers' })
  listRegisters(@Query('branchId') branchId?: string) {
    // Delegate register listing to CashRegisterService
    return this.cashRegisterService.listRegisters(branchId);
  }

  /**
   * Registers a new POS cash register terminal.
   */
  @Post('cash-registers')
  @RequirePermissions('pos.checkout')
  @ApiOperation({ summary: 'Create a cash register' })
  createRegister(@Body() dto: CreateCashRegisterDto) {
    // Persist new register
    return this.cashRegisterService.createRegister(dto);
  }

  /**
   * Retrieves the current user's active open cashier shift.
   */
  @Get('cash-shifts/current')
  @RequirePermissions('pos.checkout')
  @ApiOperation({ summary: 'Get active shift for current cashier' })
  getCurrentShift(@Req() req: any) {
    // Look up active shift by authenticated userId
    return this.cashRegisterService.getCurrentShift(req.user.userId);
  }

  /**
   * Opens a new cashier shift with an initial cash drawer balance.
   */
  @Post('cash-shifts/open')
  @RequirePermissions('pos.checkout')
  @ApiOperation({ summary: 'Open a new cashier shift' })
  openShift(@Req() req: any, @Body() dto: OpenCashShiftDto) {
    // Open shift under authenticated cashier userId
    return this.cashRegisterService.openShift(req.user.userId, dto);
  }

  /**
   * Closes an open shift and computes expected cash balance and variance.
   */
  @Post('cash-shifts/:id/close')
  @RequirePermissions('pos.checkout')
  @ApiOperation({ summary: 'Close cashier shift and compute variance' })
  closeShift(@Param('id') id: string, @Body() dto: CloseCashShiftDto) {
    // Reconcile and close shift by shift UUID
    return this.cashRegisterService.closeShift(id, dto);
  }
}
