import { Module } from '@nestjs/common';
import { CustomersModule } from '../customers/customers.module';
import { InventoryModule } from '../inventory/inventory.module';
import { SalesModule } from '../sales/sales.module';
import { TenantsModule } from '../tenants/tenants.module';
import { SyncController } from './sync.controller';
import { SyncService } from './sync.service';

/**
 * NestJS module bundling device registration, offline outbox/delta sync,
 * DeletedKey tombstones, conflict resolution, and hybrid InboxEvent replication.
 */
@Module({
  imports: [SalesModule, CustomersModule, TenantsModule, InventoryModule],
  controllers: [SyncController],
  providers: [SyncService],
  exports: [SyncService],
})
export class SyncModule {}
