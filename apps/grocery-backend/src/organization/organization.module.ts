import { Module } from '@nestjs/common';
import { TenantsModule } from '../tenants/tenants.module';
import { OrganizationController } from './organization.controller';
import { OrganizationService } from './organization.service';

/**
 * NestJS module bundling company, branch, and warehouse endpoints.
 */
@Module({
  imports: [TenantsModule],
  controllers: [OrganizationController],
  providers: [OrganizationService],
  exports: [OrganizationService],
})
export class OrganizationModule {}
