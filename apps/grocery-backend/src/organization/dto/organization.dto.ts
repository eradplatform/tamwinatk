import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { IsBoolean, IsNotEmpty, IsOptional, IsString, IsUUID } from 'class-validator';

/**
 * Request DTO for creating a company branch.
 */
export class CreateBranchDto {
  // Unique short branch code within the company
  @ApiProperty({ example: 'BR-02' })
  @IsString()
  @IsNotEmpty()
  code: string;

  // English branch name
  @ApiProperty({ example: 'North District Branch' })
  @IsString()
  @IsNotEmpty()
  name: string;

  // Optional Arabic branch name
  @ApiPropertyOptional({ example: 'فرع الحي الشمالي' })
  @IsOptional()
  @IsString()
  nameAr?: string;

  // Optional street address
  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  address?: string;

  // Optional phone number
  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  phone?: string;

  // Whether this branch is the primary headquarters branch
  @ApiPropertyOptional({ default: false })
  @IsOptional()
  @IsBoolean()
  isMain?: boolean;
}

/**
 * Request DTO for updating a company branch.
 */
export class UpdateBranchDto {
  @ApiPropertyOptional({ example: 'North District Branch' })
  @IsOptional()
  @IsString()
  @IsNotEmpty()
  name?: string;

  @ApiPropertyOptional({ example: 'فرع الحي الشمالي' })
  @IsOptional()
  @IsString()
  nameAr?: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  address?: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  phone?: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsBoolean()
  isMain?: boolean;
}

/**
 * Request DTO for creating a warehouse attached to a branch.
 */
export class CreateWarehouseDto {
  // Owning branch UUID
  @ApiProperty()
  @IsUUID()
  branchId: string;

  // Unique warehouse code within the branch
  @ApiProperty({ example: 'WH-02' })
  @IsString()
  @IsNotEmpty()
  code: string;

  // English warehouse name
  @ApiProperty({ example: 'Cold Storage Warehouse' })
  @IsString()
  @IsNotEmpty()
  name: string;

  // Optional Arabic warehouse name
  @ApiPropertyOptional({ example: 'مستودع التبريد' })
  @IsOptional()
  @IsString()
  nameAr?: string;

  // Whether this is the default fulfillment warehouse for the branch
  @ApiPropertyOptional({ default: false })
  @IsOptional()
  @IsBoolean()
  isDefault?: boolean;
}

/**
 * Request DTO for renaming a warehouse or changing its default flag.
 */
export class UpdateWarehouseDto {
  // English warehouse name
  @ApiPropertyOptional({ example: 'Cold Storage Warehouse' })
  @IsOptional()
  @IsString()
  @IsNotEmpty()
  name?: string;

  // Optional Arabic warehouse name
  @ApiPropertyOptional({ example: 'مستودع التبريد' })
  @IsOptional()
  @IsString()
  nameAr?: string;

  // Whether this is the default fulfillment warehouse for the branch
  @ApiPropertyOptional({ default: false })
  @IsOptional()
  @IsBoolean()
  isDefault?: boolean;
}
