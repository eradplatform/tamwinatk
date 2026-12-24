import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { IsEmail, IsIn, IsNotEmpty, IsNumberString, IsOptional, IsString, IsUUID } from 'class-validator';

/**
 * Request DTO for creating a supplier vendor account.
 */
export class CreateSupplierDto {
  // Unique supplier code within the company
  @ApiProperty({ example: 'SUP-001' })
  @IsString()
  @IsNotEmpty()
  code: string;

  // English supplier name
  @ApiProperty({ example: 'Al-Marai Distribution' })
  @IsString()
  @IsNotEmpty()
  name: string;

  // Optional Arabic supplier name
  @ApiPropertyOptional({ example: 'توزيع المراعي' })
  @IsOptional()
  @IsString()
  nameAr?: string;

  // Optional contact phone number
  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  phone?: string;

  // Optional validated email address
  @ApiPropertyOptional()
  @IsOptional()
  @IsEmail()
  email?: string;

  // Optional supplier VAT/tax registration number
  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  taxNumber?: string;

  // Optional business address
  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  address?: string;
}

/**
 * Request DTO for recording a payment disbursed to a supplier.
 */
export class CreateSupplierPaymentDto {
  // Target supplier UUID receiving payment
  @ApiProperty()
  @IsUUID()
  supplierId: string;

  // Branch UUID issuing the payment
  @ApiProperty()
  @IsUUID()
  branchId: string;

  // Payment amount encoded as a decimal string
  @ApiProperty({ example: '500.0000' })
  @IsNumberString()
  amount: string;

  // Payment tender method
  @ApiProperty({ enum: ['CASH', 'BANK_TRANSFER', 'CHEQUE'] })
  @IsIn(['CASH', 'BANK_TRANSFER', 'CHEQUE'])
  paymentMethod: string;

  // Optional bank transfer or cheque reference number
  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  referenceNo?: string;

  // Optional memo or payment description
  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  notes?: string;
}
