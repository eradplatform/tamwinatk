import { Module } from '@nestjs/common';
import { AccountingModule } from '../accounting/accounting.module';
import { CustomersModule } from '../customers/customers.module';
import { InventoryModule } from '../inventory/inventory.module';
import { SalesController } from './sales.controller';
import { SalesService } from './sales.service';

/**
 * NestJS module bundling POS checkout, sales listing, cancellations, held-cart
 * resume, and sales return endpoints.
 */
@Module({
  // Import inventory, customer credit/loyalty, and accounting journal services
  imports: [InventoryModule, CustomersModule, AccountingModule],
  // Register HTTP controller
  controllers: [SalesController],
  // Register sales service
  providers: [SalesService],
  // Export SalesService so SyncModule can replay offline POS_SALE outbox items
  exports: [SalesService],
})
export class SalesModule {}
