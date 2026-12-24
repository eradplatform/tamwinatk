import { Module } from '@nestjs/common';
import { InventoryController } from './inventory.controller';
import { InventoryService } from './inventory.service';

/**
 * NestJS module encapsulating inventory balances, stock movements, and batch expiry tracking.
 */
@Module({
  // Register HTTP controller
  controllers: [InventoryController],
  // Register inventory business service
  providers: [InventoryService],
  // Export InventoryService for use by sales or purchasing if needed
  exports: [InventoryService],
})
export class InventoryModule {}
