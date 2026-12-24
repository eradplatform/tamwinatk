import { Module } from '@nestjs/common';
import { DashboardController } from './dashboard.controller';
import { DashboardService } from './dashboard.service';

/**
 * NestJS module bundling executive dashboard KPIs and report export endpoints.
 */
@Module({
  // Register HTTP controller
  controllers: [DashboardController],
  // Register dashboard analytics service
  providers: [DashboardService],
})
export class DashboardModule {}
