import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { OperatingMode } from '@prisma/client';
import { IsEmail, IsEnum, IsNotEmpty, IsOptional, IsString, Matches, MinLength } from 'class-validator';

/**
 * DTO for self-service provisioning of a new SaaS Tenant, Company, Main Branch,
 * Main Warehouse, baseline RBAC roles, Chart of Accounts, and initial SuperAdmin user.
 */
export class RegisterTenantDto {
  @ApiProperty({ example: 'fresh-mart' })
  @IsString()
  @IsNotEmpty()
  @Matches(/^[a-z0-9-]+$/, { message: 'slug must contain lowercase letters, numbers, or hyphens' })
  slug: string;

  @ApiProperty({ example: 'Fresh Mart Retail Group' })
  @IsString()
  @IsNotEmpty()
  tenantName: string;

  @ApiPropertyOptional({ example: 'مجموعة فريش مارت للتجزئة' })
  @IsOptional()
  @IsString()
  tenantNameAr?: string;

  @ApiProperty({ example: 'Fresh Mart Supermarkets LLC' })
  @IsString()
  @IsNotEmpty()
  companyName: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  companyNameAr?: string;

  @ApiPropertyOptional({ example: 'YER', default: 'YER' })
  @IsOptional()
  @IsString()
  currency?: string;

  @ApiPropertyOptional({ example: 'UTC', default: 'UTC' })
  @IsOptional()
  @IsString()
  timezone?: string;

  @ApiPropertyOptional({ enum: OperatingMode, default: OperatingMode.CLOUD })
  @IsOptional()
  @IsEnum(OperatingMode)
  operatingMode?: OperatingMode;

  @ApiPropertyOptional({ example: 'STARTER', default: 'STARTER' })
  @IsOptional()
  @IsString()
  planCode?: string;

  @ApiProperty({ example: 'owner_freshmart' })
  @IsString()
  @IsNotEmpty()
  adminUsername: string;

  @ApiProperty({ example: 'owner@freshmart.com' })
  @IsEmail()
  adminEmail: string;

  @ApiProperty({ example: 'Sara Al-Mansoor' })
  @IsString()
  @IsNotEmpty()
  adminFullName: string;

  @ApiPropertyOptional({ example: '777000111' })
  @IsOptional()
  @IsString()
  phone?: string;

  @ApiProperty({ example: 'StrongPass@123' })
  @IsString()
  @MinLength(8)
  adminPassword: string;
}

/**
 * DTO for upgrading or changing a tenant's active SubscriptionPlan.
 */
export class UpdateSubscriptionDto {
  @ApiProperty({ example: 'GROWTH' })
  @IsString()
  @IsNotEmpty()
  planCode: string;
}
