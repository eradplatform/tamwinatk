import { Module } from '@nestjs/common';
import { TenantsModule } from '../tenants/tenants.module';
import { AdminController } from './admin.controller';
import { AdminService } from './admin.service';
import { BackupService } from './backup.service';
import { HealthController } from './health.controller';

/**
 * NestJS module bundling administrative operations, users/roles CRUD, backups, and container health checks.
 */
@Module({
  imports: [TenantsModule],
  controllers: [AdminController, HealthController],
  providers: [AdminService, BackupService],
})
export class AdminModule {}
