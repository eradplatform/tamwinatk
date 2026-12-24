import { Module } from '@nestjs/common';
import { ProductsController } from './products.controller';
import { ProductsService } from './products.service';

/**
 * NestJS module bundling product catalog, category, unit, and barcode endpoints.
 */
@Module({
  // Register HTTP endpoints
  controllers: [ProductsController],
  // Register catalog business logic service
  providers: [ProductsService],
  // Export ProductsService for other modules
  exports: [ProductsService],
})
export class ProductsModule {}
