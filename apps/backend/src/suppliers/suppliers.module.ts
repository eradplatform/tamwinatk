import { Module } from '@nestjs/common';
import { SuppliersController } from './suppliers.controller';
import { SuppliersService } from './suppliers.service';

/**
 * NestJS module bundling supplier management and supplier payment endpoints.
 */
@Module({
  // Register HTTP controller
  controllers: [SuppliersController],
  // Register supplier service
  providers: [SuppliersService],
  // Export SuppliersService for other modules
  exports: [SuppliersService],
})
export class SuppliersModule {}
