import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { IsEmail, IsNotEmpty, IsNumberString, IsOptional, IsString } from 'class-validator';

/**
 * Request DTO for creating a customer profile with optional credit limit.
 */
export class CreateCustomerDto {
  // Optional unique customer account code (auto-generated if omitted)
  @ApiPropertyOptional({ example: 'CUST-0001' })
  @IsOptional()
  @IsString()
  code?: string;

  // Customer full name in English
  @ApiProperty({ example: 'Ahmed Hassan' })
  @IsString()
  @IsNotEmpty()
  name: string;

  // Optional customer full name in Arabic
  @ApiPropertyOptional({ example: 'أحمد حسن' })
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

  // Optional physical or delivery address
  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  address?: string;

  // Optional maximum receivable credit limit as a decimal string
  @ApiPropertyOptional({ example: '500.0000' })
  @IsOptional()
  @IsNumberString()
  creditLimit?: string;

  // Optional notes saved on customer profile
  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  notes?: string;
}

/**
 * Request DTO for updating an existing customer profile.
 */
export class UpdateCustomerDto {
  // Optional unique customer account code
  @ApiPropertyOptional({ example: 'CUST-0001' })
  @IsOptional()
  @IsString()
  code?: string;

  // Customer full name in English
  @ApiPropertyOptional({ example: 'Ahmed Hassan' })
  @IsOptional()
  @IsString()
  name?: string;

  // Optional customer full name in Arabic
  @ApiPropertyOptional({ example: 'أحمد حسن' })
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

  // Optional physical or delivery address
  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  address?: string;

  // Optional maximum receivable credit limit as a decimal string
  @ApiPropertyOptional({ example: '500.0000' })
  @IsOptional()
  @IsNumberString()
  creditLimit?: string;

  // Optional notes saved on customer profile
  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  notes?: string;
}
