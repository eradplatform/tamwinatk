import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { IsNotEmpty, IsNumberString, IsOptional, IsString, IsUUID } from 'class-validator';

/**
 * Request DTO for creating a physical POS cash register terminal in a branch.
 */
export class CreateCashRegisterDto {
  // Owning branch UUID
  @ApiProperty()
  @IsUUID()
  branchId: string;

  // Human-readable terminal name (e.g., POS Register 1)
  @ApiProperty({ example: 'POS Register 1' })
  @IsString()
  @IsNotEmpty()
  name: string;
}

/**
 * Request DTO for opening a new cashier shift with an initial cash float.
 */
export class OpenCashShiftDto {
  // Cash register UUID being opened
  @ApiProperty()
  @IsUUID()
  cashRegisterId: string;

  // Initial drawer cash float encoded as a decimal string
  @ApiProperty({ example: '200.0000' })
  @IsNumberString()
  openingBalance: string;

  // Optional shift opening notes
  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  notes?: string;
}

/**
 * Request DTO for closing an active cashier shift with the physically counted cash drawer total.
 */
export class CloseCashShiftDto {
  // Actual counted cash in drawer at shift end
  @ApiProperty({ example: '1450.5000' })
  @IsNumberString()
  closingBalance: string;

  // Optional shift closing or variance explanation notes
  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  notes?: string;
}
