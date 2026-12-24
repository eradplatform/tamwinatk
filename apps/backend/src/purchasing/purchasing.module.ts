import { Module } from '@nestjs/common';
import { AccountingModule } from '../accounting/accounting.module';
import { InventoryModule } from '../inventory/inventory.module';
import { PurchasingController } from './purchasing.controller';
import { PurchasingService } from './purchasing.service';

/**
 * NestJS module bundling supplier purchase orders, invoices, receiving, and returns.
 */
@Module({
  // Inventory ledger primitives and accounting journals are reused by purchasing
  imports: [InventoryModule, AccountingModule],
  // Register HTTP controller
  controllers: [PurchasingController],
  // Register purchasing service
  providers: [PurchasingService],
  // Export PurchasingService for cross-module access
  exports: [PurchasingService],
})
export class PurchasingModule {}
