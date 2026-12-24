import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Type } from 'class-transformer';
import {
  IsArray,
  IsBoolean,
  IsDateString,
  IsInt,
  IsNotEmpty,
  IsNumberString,
  IsOptional,
  IsString,
  IsUUID,
  Min,
  ValidateNested,
} from 'class-validator';

export class AddBarcodeDto {
  @ApiProperty({ example: '6281000000012' })
  @IsString()
  @IsNotEmpty()
  code: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsUUID()
  unitId?: string;

  @ApiPropertyOptional({ default: false })
  @IsOptional()
  @IsBoolean()
  isPrimary?: boolean;
}

export class UpsertConversionDto {
  @ApiProperty()
  @IsUUID()
  unitId: string;

  @ApiProperty({ example: '24' })
  @IsNumberString()
  conversionFactor: string;

  @ApiPropertyOptional({ example: '50.00' })
  @IsOptional()
  @IsNumberString()
  salePrice?: string;

  @ApiPropertyOptional({ example: '36.00' })
  @IsOptional()
  @IsNumberString()
  costPrice?: string;

  @ApiPropertyOptional({ example: '6281000000024' })
  @IsOptional()
  @IsString()
  barcode?: string;
}

export class CreateProductDto {
  @ApiProperty()
  @IsUUID()
  baseUnitId: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsUUID()
  categoryId?: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsUUID()
  brandId?: string;

  @ApiPropertyOptional({ example: 'SKU-1001' })
  @IsOptional()
  @IsString()
  sku?: string;

  @ApiProperty({ example: 'Fresh Milk 1L' })
  @IsString()
  @IsNotEmpty()
  name: string;

  @ApiPropertyOptional({ example: 'حليب طازج 1 لتر' })
  @IsOptional()
  @IsString()
  nameAr?: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  description?: string;

  @ApiProperty({ example: '1.50' })
  @IsNumberString()
  costPrice: string;

  @ApiProperty({ example: '2.25' })
  @IsNumberString()
  salePrice: string;

  @ApiPropertyOptional({ example: '2.00' })
  @IsOptional()
  @IsNumberString()
  wholesalePrice?: string;

  @ApiPropertyOptional({ example: '15.00' })
  @IsOptional()
  @IsNumberString()
  taxRate?: string;

  @ApiPropertyOptional({ example: '10' })
  @IsOptional()
  @IsNumberString()
  minStockLevel?: string;

  @ApiPropertyOptional({ example: '6281000000012' })
  @IsOptional()
  @IsString()
  barcode?: string;

  @ApiPropertyOptional({ example: '25' })
  @IsOptional()
  @IsNumberString()
  initialStock?: string;

  @ApiPropertyOptional({ example: '2027-12-31' })
  @IsOptional()
  @IsDateString()
  expiryDate?: string;

  @ApiPropertyOptional({ type: [AddBarcodeDto] })
  @IsOptional()
  @IsArray()
  @ValidateNested({ each: true })
  @Type(() => AddBarcodeDto)
  barcodes?: AddBarcodeDto[];

  @ApiPropertyOptional({ type: [UpsertConversionDto] })
  @IsOptional()
  @IsArray()
  @ValidateNested({ each: true })
  @Type(() => UpsertConversionDto)
  conversions?: UpsertConversionDto[];

  @ApiPropertyOptional({ default: false })
  @IsOptional()
  @IsBoolean()
  trackBatches?: boolean;

  @ApiPropertyOptional({ default: false })
  @IsOptional()
  @IsBoolean()
  trackExpiry?: boolean;

  @ApiPropertyOptional({ default: 30 })
  @IsOptional()
  @IsInt()
  @Min(1)
  expiryAlertDays?: number;

  @ApiPropertyOptional({ default: false })
  @IsOptional()
  @IsBoolean()
  isWeighable?: boolean;

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  imageUrl?: string;
}

export class UpdateProductDto {
  @ApiPropertyOptional()
  @IsOptional()
  @IsUUID()
  baseUnitId?: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsUUID()
  categoryId?: string | null;

  @ApiPropertyOptional()
  @IsOptional()
  @IsUUID()
  brandId?: string | null;

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  sku?: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  name?: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  nameAr?: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  description?: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsNumberString()
  costPrice?: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsNumberString()
  salePrice?: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsNumberString()
  wholesalePrice?: string;

  @ApiPropertyOptional({ example: '6281000000012' })
  @IsOptional()
  @IsString()
  barcode?: string;

  @ApiPropertyOptional({ example: '25' })
  @IsOptional()
  @IsNumberString()
  stockQty?: string;

  @ApiPropertyOptional({ example: '2027-12-31' })
  @IsOptional()
  @IsDateString()
  expiryDate?: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsNumberString()
  taxRate?: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsNumberString()
  minStockLevel?: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsBoolean()
  trackBatches?: boolean;

  @ApiPropertyOptional()
  @IsOptional()
  @IsBoolean()
  trackExpiry?: boolean;

  @ApiPropertyOptional()
  @IsOptional()
  @IsInt()
  @Min(1)
  expiryAlertDays?: number;

  @ApiPropertyOptional()
  @IsOptional()
  @IsBoolean()
  isWeighable?: boolean;

  @ApiPropertyOptional()
  @IsOptional()
  @IsBoolean()
  isActive?: boolean;

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  imageUrl?: string;
}

export class CreateCategoryDto {
  @ApiProperty({ example: 'Dairy & Refrigerated' })
  @IsString()
  @IsNotEmpty()
  name: string;

  @ApiPropertyOptional({ example: 'الألبان والمبردات' })
  @IsOptional()
  @IsString()
  nameAr?: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsUUID()
  parentId?: string;

  @ApiPropertyOptional({ default: 0 })
  @IsOptional()
  @IsInt()
  sortOrder?: number;

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  imageUrl?: string;
}

export class UpdateCategoryDto {
  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  name?: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  nameAr?: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsUUID()
  parentId?: string | null;

  @ApiPropertyOptional()
  @IsOptional()
  @IsInt()
  sortOrder?: number;

  @ApiPropertyOptional()
  @IsOptional()
  @IsBoolean()
  isActive?: boolean;
}

export class CreateBrandDto {
  @ApiProperty({ example: 'Almarai' })
  @IsString()
  @IsNotEmpty()
  name: string;

  @ApiPropertyOptional({ example: 'المراعي' })
  @IsOptional()
  @IsString()
  nameAr?: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  logoUrl?: string;
}

export class UpdateBrandDto {
  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  name?: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  nameAr?: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  logoUrl?: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsBoolean()
  isActive?: boolean;
}

export class CreateUnitDto {
  @ApiPropertyOptional({ example: 'PACK' })
  @IsOptional()
  @IsString()
  code?: string;

  @ApiProperty({ example: 'Pack' })
  @IsString()
  @IsNotEmpty()
  name: string;

  @ApiPropertyOptional({ example: 'عبوة' })
  @IsOptional()
  @IsString()
  nameAr?: string;

  @ApiProperty({ example: 'pk' })
  @IsString()
  @IsNotEmpty()
  symbol: string;

  @ApiPropertyOptional({ default: false })
  @IsOptional()
  @IsBoolean()
  isFractional?: boolean;
}

export class UpdateUnitDto {
  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  code?: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  name?: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  nameAr?: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  symbol?: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsBoolean()
  isFractional?: boolean;
}

export class ImportProductsCsvDto {
  @ApiProperty()
  @IsString()
  @IsNotEmpty()
  csvContent: string;
}
