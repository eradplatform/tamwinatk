import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Type } from 'class-transformer';
import {
  ArrayMinSize,
  IsArray,
  IsDateString,
  IsNumberString,
  IsOptional,
  IsString,
  IsUUID,
  ValidateNested,
} from 'class-validator';

/**
 * Line item DTO for moving a product quantity between two warehouses.
 */
export class TransferItemDto {
  // Product UUID being transferred
  @ApiProperty()
  @IsUUID()
  productId: string;

  // Optional batch/lot identifier preserved across the transfer
  @ApiPropertyOptional({ example: 'BATCH-2026-01' })
  @IsOptional()
  @IsString()
  batchNumber?: string;

  // Optional expiration timestamp copied to the destination batch
  @ApiPropertyOptional({ example: '2027-06-30T00:00:00.000Z' })
  @IsOptional()
  @IsDateString()
  expiryDate?: string;

  // Quantity moved in base units (must be positive)
  @ApiProperty({ example: '12.0000' })
  @IsNumberString()
  quantity: string;

  // Optional unit valuation cost; falls back to the product cost price
  @ApiPropertyOptional({ example: '4.5000' })
  @IsOptional()
  @IsNumberString()
  unitCost?: string;
}

/**
 * Request DTO for creating a warehouse-to-warehouse stock transfer.
 */
export class CreateTransferDto {
  // Source warehouse UUID stock is removed from
  @ApiProperty()
  @IsUUID()
  fromWarehouseId: string;

  // Destination warehouse UUID stock is delivered to
  @ApiProperty()
  @IsUUID()
  toWarehouseId: string;

  // Optional transfer note or dispatch reference
  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  notes?: string;

  // One or more products moved atomically
  @ApiProperty({ type: [TransferItemDto] })
  @IsArray()
  @ArrayMinSize(1)
  @ValidateNested({ each: true })
  @Type(() => TransferItemDto)
  items: TransferItemDto[];
}

/**
 * Line item DTO capturing the physically counted quantity for one product.
 */
export class StocktakeItemDto {
  // Product UUID being counted
  @ApiProperty()
  @IsUUID()
  productId: string;

  // Physically counted quantity in base units (zero is valid)
  @ApiProperty({ example: '18.0000' })
  @IsNumberString()
  countedQuantity: string;
}

/**
 * Request DTO for executing a physical stocktake against one warehouse.
 */
export class CreateStocktakeDto {
  // Warehouse UUID being counted
  @ApiProperty()
  @IsUUID()
  warehouseId: string;

  // Optional stocktake note or shift reference
  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  notes?: string;

  // One or more counted products
  @ApiProperty({ type: [StocktakeItemDto] })
  @IsArray()
  @ArrayMinSize(1)
  @ValidateNested({ each: true })
  @Type(() => StocktakeItemDto)
  items: StocktakeItemDto[];
}
