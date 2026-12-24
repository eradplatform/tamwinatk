import { Module } from '@nestjs/common';
import { CashRegisterController } from './cash-register.controller';
import { CashRegisterService } from './cash-register.service';

/**
 * NestJS module bundling cash register management and cashier shift lifecycle endpoints.
 */
@Module({
  // Register HTTP controller
  controllers: [CashRegisterController],
  // Register shift service
  providers: [CashRegisterService],
  // Export CashRegisterService for other modules
  exports: [CashRegisterService],
})
export class CashRegisterModule {}
