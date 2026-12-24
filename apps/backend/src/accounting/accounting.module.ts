import { Module } from '@nestjs/common';
import { AccountingController } from './accounting.controller';
import { AccountingService } from './accounting.service';

/**
 * NestJS module bundling general ledger, trial balance, and expense/income endpoints.
 */
@Module({
  // Register HTTP controller
  controllers: [AccountingController],
  // Register accounting service
  providers: [AccountingService],
  // Export AccountingService for cross-module financial postings
  exports: [AccountingService],
})
export class AccountingModule {}
