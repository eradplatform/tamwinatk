import { Controller, Get, Header, Param, Query, Req, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { ReportsService } from './reports.service';

/**
 * REST controller for the reports workspace: eight live report families plus
 * CSV export, all scoped to the authenticated company and optional branch.
 */
@ApiTags('Reports')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('reports')
export class ReportsController {
  /**
   * Injects ReportsService for report aggregation and export.
   */
  constructor(private readonly reportsService: ReportsService) {}

  /**
   * Returns the requested report (sales, purchases, profit, inventory,
   * customers, suppliers, expenses, summary) for a date range.
   */
  @Get(':type')
  @ApiOperation({ summary: 'Generate a live operational or financial report' })
  getReport(
    @Req() req: any,
    @Param('type') type: string,
    @Query('from') from?: string,
    @Query('to') to?: string,
    @Query('branchId') branchId?: string,
    @Query('timezone') timezone?: string,
    @Query('period') period?: string,
  ) {
    return this.reportsService.getReport(req.user.companyId, type, {
      from,
      to,
      branchId,
      timezone,
      period,
    });
  }

  /**
   * Streams the requested report rows as CSV for spreadsheet download.
   */
  @Get(':type/export')
  @Header('Content-Type', 'text/csv')
  @ApiOperation({ summary: 'Export a report as CSV' })
  exportReport(
    @Req() req: any,
    @Param('type') type: string,
    @Query('from') from?: string,
    @Query('to') to?: string,
    @Query('branchId') branchId?: string,
    @Query('timezone') timezone?: string,
    @Query('period') period?: string,
  ) {
    return this.reportsService.exportCsv(req.user.companyId, type, {
      from,
      to,
      branchId,
      timezone,
      period,
    });
  }
}
