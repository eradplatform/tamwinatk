import { Controller, Get, Query, Req, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { DashboardService } from './dashboard.service';

/**
 * REST controller exposing KPI dashboard summaries, comprehensive BI analytics,
 * reports, and CSV exports.
 */
@ApiTags('Dashboard & Reports')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller()
export class DashboardController {
  /**
   * Injects DashboardService for analytics and report generation.
   */
  constructor(private readonly dashboardService: DashboardService) {}

  /**
   * Returns real-time dashboard KPIs for the authenticated user's company.
   */
  @Get('dashboard/summary')
  @ApiOperation({ summary: 'Get real-time ERP dashboard KPIs' })
  getSummary(@Req() req: any) {
    return this.dashboardService.getSummary(req.user.companyId);
  }

  /**
   * Returns full Business Intelligence dashboard metrics, trends, and breakdowns
   * filtered by date range and optional branchId.
   */
  @Get('dashboard/analytics')
  @ApiOperation({ summary: 'Get comprehensive BI dashboard analytics' })
  getAnalytics(
    @Req() req: any,
    @Query('range') range?: string,
    @Query('branchId') branchId?: string,
    @Query('from') from?: string,
    @Query('to') to?: string,
  ) {
    return this.dashboardService.getAnalytics(req.user.companyId, {
      range,
      branchId,
      from,
      to,
    });
  }
}
