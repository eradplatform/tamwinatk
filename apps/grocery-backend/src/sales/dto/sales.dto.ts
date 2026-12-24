import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Type } from 'class-transformer';
import {
  IsArray,
  IsBoolean,
  IsIn,
  IsNotEmpty,
  IsNumberString,
  IsOptional,
  IsString,
  IsUUID,
  ValidateNested,
} from 'class-validator';

/**
 * Line item DTO representing a single product sold in a POS or sales invoice.
 */
export class SaleItemDto {
  // Sold product UUID
  @ApiProperty()
  @IsUUID()
  productId: string;

  // Unit of measure UUID used for this line item
  @ApiProperty()
  @IsUUID()
  unitId: string;

  // Optional batch/lot UUID when deducting batch-tracked inventory
  @ApiPropertyOptional()
  @IsOptional()
  @IsUUID()
  batchId?: string;

  // Quantity sold in the chosen unit (decimal string)
  @ApiProperty({ example: '2.0000' })
  @IsNumberString()
  quantity: string;

  // Selling price per unit (decimal string)
  @ApiProperty({ example: '10.0000' })
  @IsNumberString()
  unitPrice: string;

  // Optional line-level discount amount
  @ApiPropertyOptional({ example: '0.0000' })
  @IsOptional()
  @IsNumberString()
  discountAmount?: string;

  // Optional line-level tax amount
  @ApiPropertyOptional({ example: '1.5000' })
  @IsOptional()
  @IsNumberString()
  taxAmount?: string;
}

/**
 * Payment tender DTO supporting split payments across cash, card, wallet, and customer credit.
 */
export class SalePaymentDto {
  // Tender method type
  @ApiProperty({ enum: ['CASH', 'CARD', 'WALLET', 'CREDIT'] })
  @IsIn(['CASH', 'CARD', 'WALLET', 'CREDIT'])
  method: string;

  // Amount tendered via this payment method
  @ApiProperty({ example: '21.5000' })
  @IsNumberString()
  amount: string;

  // Optional card authorization code or external wallet reference
  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  referenceNo?: string;
}

/**
 * Request DTO for creating a POS sale, held transaction, or offline-synced invoice.
 */
export class CreateSaleDto {
  // Branch UUID where the sale occurred
  @ApiProperty()
  @IsUUID()
  branchId: string;

  // Source warehouse UUID from which stock is deducted
  @ApiProperty()
  @IsUUID()
  warehouseId: string;

  // Optional active cashier shift UUID
  @ApiPropertyOptional()
  @IsOptional()
  @IsUUID()
  cashShiftId?: string;

  // Optional customer UUID (required when balance remains unpaid or CREDIT method is used)
  @ApiPropertyOptional()
  @IsOptional()
  @IsUUID()
  customerId?: string;

  // Optional pre-generated offline invoice number
  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  invoiceNumber?: string;

  // Optional invoice-wide discount applied on top of line discounts
  @ApiPropertyOptional({ example: '0.0000' })
  @IsOptional()
  @IsNumberString()
  cartDiscountAmount?: string;

  // When true, saves the cart as a held draft without deducting stock
  @ApiPropertyOptional({ default: false })
  @IsOptional()
  @IsBoolean()
  isHeld?: boolean;

  // Client-generated UUID preventing duplicate invoice creation during offline sync retries
  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  idempotencyKey?: string;

  // Registered POS device UUID that originated the transaction
  @ApiPropertyOptional()
  @IsOptional()
  @IsUUID()
  deviceId?: string;

  // Validated array of sold line items
  @ApiProperty({ type: [SaleItemDto] })
  @IsArray()
  @ValidateNested({ each: true })
  @Type(() => SaleItemDto)
  items: SaleItemDto[];

  // Optional array of split payment entries
  @ApiPropertyOptional({ type: [SalePaymentDto] })
  @IsOptional()
  @IsArray()
  @ValidateNested({ each: true })
  @Type(() => SalePaymentDto)
  payments?: SalePaymentDto[];
}

/**
 * Request DTO for resuming a held POS cart and posting it as a real sale.
 * Payments are optional: when omitted the held cart's existing payments are reused.
 */
export class ResumeHeldSaleDto {
  // Optional cashier shift UUID to attach when posting the resumed sale
  @ApiPropertyOptional()
  @IsOptional()
  @IsUUID()
  cashShiftId?: string;

  // Optional customer UUID override captured at resume time
  @ApiPropertyOptional()
  @IsOptional()
  @IsUUID()
  customerId?: string;

  // Optional replacement split payments; omit to reuse the held cart's payments
  @ApiPropertyOptional({ type: [SalePaymentDto] })
  @IsOptional()
  @IsArray()
  @ValidateNested({ each: true })
  @Type(() => SalePaymentDto)
  payments?: SalePaymentDto[];
}

/**
 * Line item DTO specifying a returned product quantity and unit refund price.
 */
export class ReturnSaleItemDto {
  // Returned product UUID
  @ApiProperty()
  @IsUUID()
  productId: string;

  // Unit of measure UUID for the returned quantity
  @ApiProperty()
  @IsUUID()
  unitId: string;

  // Quantity returned back into stock
  @ApiProperty({ example: '1.0000' })
  @IsNumberString()
  quantity: string;

  // Refund price per unit
  @ApiProperty({ example: '10.0000' })
  @IsNumberString()
  unitPrice: string;
}

/**
 * Request DTO for processing a full or partial sales return against a posted invoice.
 */
export class ReturnSaleDto {
  // Optional cashier shift UUID handling the cash refund
  @ApiPropertyOptional()
  @IsOptional()
  @IsUUID()
  cashShiftId?: string;

  // Refund tender method
  @ApiProperty({ enum: ['CASH', 'CARD', 'WALLET', 'CREDIT'] })
  @IsIn(['CASH', 'CARD', 'WALLET', 'CREDIT'])
  refundMethod: string;

  // Validated array of returned items
  @ApiProperty({ type: [ReturnSaleItemDto] })
  @IsArray()
  @ValidateNested({ each: true })
  @Type(() => ReturnSaleItemDto)
  items: ReturnSaleItemDto[];

  // Optional audit reason for the return
  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  @IsNotEmpty()
  reason?: string;
}
