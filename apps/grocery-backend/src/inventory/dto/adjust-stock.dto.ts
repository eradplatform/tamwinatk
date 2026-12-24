import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { StockMovementType } from '@prisma/client';
import { IsEnum, IsNumberString, IsOptional, IsString, IsUUID } from 'class-validator';

/**
 * Request DTO for recording an event-sourced manual stock adjustment or expiry write-off.
 */
export class AdjustStockDto {
  // Target warehouse UUID where stock is adjusted
  @ApiProperty()
  @IsUUID()
  warehouseId: string;

  // Target product UUID being adjusted
  @ApiProperty()
  @IsUUID()
  productId: string;

  // Optional batch/lot UUID when adjusting batch-tracked stock
  @ApiPropertyOptional()
  @IsOptional()
  @IsUUID()
  batchId?: string;

  // Movement classification (inward adjustment, outward adjustment, or expired write-off)
  @ApiProperty({ enum: ['ADJUSTMENT_IN', 'ADJUSTMENT_OUT', 'EXPIRED_WRITE_OFF'] })
  @IsEnum(StockMovementType)
  type: StockMovementType;

  // Signed quantity change (positive for inflow, negative for outflow)
  @ApiProperty({ example: '10.0000' })
  @IsNumberString()
  quantityDelta: string;

  // Unit valuation cost at the time of adjustment
  @ApiProperty({ example: '1.5000' })
  @IsNumberString()
  unitCost: string;

  // Optional audit reason or note for the stock adjustment
  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  notes?: string;
}
