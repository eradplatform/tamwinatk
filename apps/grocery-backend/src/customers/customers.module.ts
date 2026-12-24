import { Module } from '@nestjs/common';
import { CustomersController } from './customers.controller';
import { CustomersService } from './customers.service';

/**
 * NestJS module encapsulating customer directory and account ledger endpoints.
 */
@Module({
  // Register HTTP controller
  controllers: [CustomersController],
  // Register customer service
  providers: [CustomersService],
  // Export CustomersService for cross-module access
  exports: [CustomersService],
})
export class CustomersModule {}
