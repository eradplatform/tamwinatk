import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Type } from 'class-transformer';
import {
  IsArray,
  IsDateString,
  IsNumberString,
  IsOptional,
  IsString,
  IsUUID,
  ValidateNested,
} from 'class-validator';

/**
 * Line item DTO representing a purchased product with optional batch and expiration metadata.
 */
export class PurchaseItemDto {
  // Purchased product UUID
  @ApiProperty()
  @IsUUID()
  productId: string;

  // Unit of measure UUID for the received quantity
  @ApiProperty()
  @IsUUID()
  unitId: string;

  // Optional lot/batch identifier for batch-tracked products
  @ApiPropertyOptional({ example: 'BATCH-2026-01' })
  @IsOptional()
  @IsString()
  batchNumber?: string;

  // Optional ISO-8601 expiration timestamp for perishable grocery stock
  @ApiPropertyOptional({ example: '2027-06-30T00:00:00.000Z' })
  @IsOptional()
  @IsDateString()
  expiryDate?: string;

  // Received quantity as a decimal string
  @ApiProperty({ example: '50.0000' })
  @IsNumberString()
  quantity: string;

  // Purchase cost per unit as a decimal string
  @ApiProperty({ example: '4.5000' })
  @IsNumberString()
  unitCost: string;

  // Optional input VAT/tax amount for this line
  @ApiPropertyOptional({ example: '33.7500' })
  @IsOptional()
  @IsNumberString()
  taxAmount?: string;
}

/**
 * Request DTO for recording a supplier purchase invoice and receiving stock into a warehouse.
 */
export class CreatePurchaseDto {
  // Receiving branch UUID
  @ApiProperty()
  @IsUUID()
  branchId: string;

  // Destination warehouse UUID where stock is added
  @ApiProperty()
  @IsUUID()
  warehouseId: string;

  // Supplier UUID issuing the invoice
  @ApiProperty()
  @IsUUID()
  supplierId: string;

  // Optional supplier reference or custom invoice number
  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  invoiceNumber?: string;

  // Optional invoice-level discount amount
  @ApiPropertyOptional({ example: '0.0000' })
  @IsOptional()
  @IsNumberString()
  discountAmount?: string;

  // Optional upfront payment made at purchase time
  @ApiPropertyOptional({ example: '0.0000' })
  @IsOptional()
  @IsNumberString()
  paidAmount?: string;

  // Optional purchase notes
  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  notes?: string;

  // Validated list of purchased line items
  @ApiProperty({ type: [PurchaseItemDto] })
  @IsArray()
  @ValidateNested({ each: true })
  @Type(() => PurchaseItemDto)
  items: PurchaseItemDto[];
}

/**
 * Line item DTO for creating a purchase order before any goods are received.
 */
export class PurchaseOrderItemDto {
  // Ordered product UUID
  @ApiProperty()
  @IsUUID()
  productId: string;

  // Unit of measure UUID used for the ordered quantity
  @ApiProperty()
  @IsUUID()
  unitId: string;

  // Ordered quantity as a decimal string
  @ApiProperty({ example: '100.0000' })
  @IsNumberString()
  quantity: string;

  // Agreed purchase cost per unit
  @ApiProperty({ example: '4.5000' })
  @IsNumberString()
  unitCost: string;

  // Optional input VAT/tax amount for this line
  @ApiPropertyOptional({ example: '67.5000' })
  @IsOptional()
  @IsNumberString()
  taxAmount?: string;
}

/**
 * Request DTO for creating a draft purchase order.
 */
export class CreatePurchaseOrderDto {
  // Branch that owns the order
  @ApiProperty()
  @IsUUID()
  branchId: string;

  // Destination warehouse for the ordered stock
  @ApiProperty()
  @IsUUID()
  warehouseId: string;

  // Supplier fulfilling the order
  @ApiProperty()
  @IsUUID()
  supplierId: string;

  // Optional ISO-8601 date the supplier is expected to deliver
  @ApiPropertyOptional({ example: '2027-01-15T00:00:00.000Z' })
  @IsOptional()
  @IsDateString()
  expectedDate?: string;

  // Optional purchase order notes
  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  notes?: string;

  // Validated list of ordered line items
  @ApiProperty({ type: [PurchaseOrderItemDto] })
  @IsArray()
  @ValidateNested({ each: true })
  @Type(() => PurchaseOrderItemDto)
  items: PurchaseOrderItemDto[];
}

/**
 * One received line, identified by purchase order item UUID or product UUID.
 */
export class ReceivePurchaseOrderItemDto {
  // Purchase order item UUID being received
  @ApiPropertyOptional()
  @IsOptional()
  @IsUUID()
  purchaseOrderItemId?: string;

  // Product UUID fallback when the purchase order item is unambiguous
  @ApiPropertyOptional()
  @IsOptional()
  @IsUUID()
  productId?: string;

  // Quantity physically received in this posting
  @ApiProperty({ example: '40.0000' })
  @IsNumberString()
  quantity: string;

  // Optional lot/batch identifier for batch-tracked products
  @ApiPropertyOptional({ example: 'BATCH-2027-01' })
  @IsOptional()
  @IsString()
  batchNumber?: string;

  // Optional ISO-8601 expiration timestamp for perishable stock
  @ApiPropertyOptional({ example: '2027-09-30T00:00:00.000Z' })
  @IsOptional()
  @IsDateString()
  expiryDate?: string;

  // Optional actual unit cost (defaults to the agreed order cost)
  @ApiPropertyOptional({ example: '4.7500' })
  @IsOptional()
  @IsNumberString()
  unitCost?: string;

  // Optional input VAT/tax amount for the received line
  @ApiPropertyOptional({ example: '27.0000' })
  @IsOptional()
  @IsNumberString()
  taxAmount?: string;
}

/**
 * Request DTO for receiving goods against an approved purchase order.
 */
export class ReceivePurchaseOrderDto {
  // Optional supplier invoice number (generated when omitted)
  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  invoiceNumber?: string;

  // Optional invoice-level discount amount
  @ApiPropertyOptional({ example: '0.0000' })
  @IsOptional()
  @IsNumberString()
  discountAmount?: string;

  // Optional upfront payment made at receiving time
  @ApiPropertyOptional({ example: '0.0000' })
  @IsOptional()
  @IsNumberString()
  paidAmount?: string;

  // Optional receiving notes
  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  notes?: string;

  // Validated list of received lines
  @ApiProperty({ type: [ReceivePurchaseOrderItemDto] })
  @IsArray()
  @ValidateNested({ each: true })
  @Type(() => ReceivePurchaseOrderItemDto)
  items: ReceivePurchaseOrderItemDto[];
}

/**
 * One purchase return line, capped against the original invoice quantity.
 */
export class ReturnPurchaseItemDto {
  // Product UUID on the original purchase invoice
  @ApiProperty()
  @IsUUID()
  productId: string;

  // Quantity to return as a decimal string
  @ApiProperty({ example: '5.0000' })
  @IsNumberString()
  quantity: string;
}

/**
 * Request DTO for a (partial or full) purchase return against an invoice.
 */
export class ReturnPurchaseDto {
  // Optional explicit lines; omitted means return every remaining unit
  @ApiPropertyOptional({ type: [ReturnPurchaseItemDto] })
  @IsOptional()
  @IsArray()
  @ValidateNested({ each: true })
  @Type(() => ReturnPurchaseItemDto)
  items?: ReturnPurchaseItemDto[];

  // Optional return notes
  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  notes?: string;
}
