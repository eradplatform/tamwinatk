import {
  IsBoolean,
  IsDateString,
  IsIn,
  IsInt,
  IsNotEmpty,
  IsNumber,
  IsObject,
  IsOptional,
  IsString,
  IsUUID,
  Min,
} from 'class-validator';
import { Type } from 'class-transformer';

export class RejectRegistrationDto {
  @IsOptional()
  @IsString()
  reason?: string;
}

export class UpdateCustomerStatusDto {
  @IsIn(['APPROVED', 'SUSPENDED', 'ACTIVE'])
  status: 'APPROVED' | 'SUSPENDED' | 'ACTIVE';

  @IsOptional()
  @IsString()
  reason?: string;

  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  @Min(0)
  customMonthlyPrice?: number | null;
}

export class CreatePlanDto {
  @IsString()
  @IsNotEmpty()
  code: string;

  @IsString()
  @IsNotEmpty()
  name: string;

  @IsOptional()
  @IsString()
  nameAr?: string;

  @IsOptional()
  @IsString()
  description?: string;

  @Type(() => Number)
  @IsNumber()
  @Min(0)
  monthlyPrice: number;

  @Type(() => Number)
  @IsNumber()
  @Min(0)
  annualPrice: number;

  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  customDurationDays?: number;

  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  @Min(0)
  discountPercent?: number;

  @Type(() => Number)
  @IsInt()
  @Min(1)
  maxCompanies: number;

  @Type(() => Number)
  @IsInt()
  @Min(1)
  maxBranches: number;

  @Type(() => Number)
  @IsInt()
  @Min(1)
  maxWarehouses: number;

  @Type(() => Number)
  @IsInt()
  @Min(1)
  maxUsers: number;

  @Type(() => Number)
  @IsInt()
  @Min(1)
  maxPosDevices: number;

  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  maxProducts?: number;

  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  maxStorageMb?: number;

  @IsOptional()
  @IsObject()
  featuresJson?: Record<string, boolean>;

  @IsOptional()
  @IsBoolean()
  isActive?: boolean;
}

export class UpdatePlanDto {
  @IsOptional()
  @IsString()
  name?: string;

  @IsOptional()
  @IsString()
  nameAr?: string;

  @IsOptional()
  @IsString()
  description?: string;

  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  @Min(0)
  monthlyPrice?: number;

  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  @Min(0)
  annualPrice?: number;

  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  customDurationDays?: number | null;

  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  @Min(0)
  discountPercent?: number;

  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  maxCompanies?: number;

  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  maxBranches?: number;

  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  maxWarehouses?: number;

  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  maxUsers?: number;

  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  maxPosDevices?: number;

  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  maxProducts?: number;

  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  maxStorageMb?: number;

  @IsOptional()
  @IsObject()
  featuresJson?: Record<string, boolean>;

  @IsOptional()
  @IsBoolean()
  isActive?: boolean;
}

export class AssignSubscriptionDto {
  @IsUUID()
  tenantId: string;

  @IsUUID()
  planId: string;

  @IsOptional()
  @IsIn(['MONTHLY', 'ANNUAL', 'CUSTOM'])
  billingCycle?: 'MONTHLY' | 'ANNUAL' | 'CUSTOM';

  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  @Min(0)
  agreedPrice?: number;

  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  @Min(0)
  discountAmount?: number;

  @IsOptional()
  @IsDateString()
  startsAt?: string;

  @IsOptional()
  @IsDateString()
  endsAt?: string;

  @IsOptional()
  @IsBoolean()
  activateNow?: boolean;

  @IsOptional()
  @IsString()
  notes?: string;
}

export class RenewSubscriptionDto {
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  months?: number;

  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  @Min(0)
  agreedPrice?: number;

  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  @Min(0)
  discountAmount?: number;

  @IsOptional()
  @IsString()
  notes?: string;
}

export class ExtendSubscriptionDto {
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  days?: number;

  @IsOptional()
  @IsDateString()
  newEndsAt?: string;

  @IsOptional()
  @IsString()
  notes?: string;
}

export class ChangeSubscriptionPlanDto {
  @IsUUID()
  planId: string;

  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  @Min(0)
  agreedPrice?: number;

  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  @Min(0)
  discountAmount?: number;

  @IsOptional()
  @IsString()
  notes?: string;
}

export class RecordSaasPaymentDto {
  @IsUUID()
  tenantId: string;

  @IsOptional()
  @IsUUID()
  subscriptionId?: string;

  @Type(() => Number)
  @IsNumber()
  @Min(0.01)
  amount: number;

  @IsIn(['CASH', 'BANK_TRANSFER', 'CARD', 'WALLET', 'OTHER'])
  paymentMethod: 'CASH' | 'BANK_TRANSFER' | 'CARD' | 'WALLET' | 'OTHER';

  @IsOptional()
  @IsString()
  referenceNo?: string;

  @IsOptional()
  @IsString()
  notes?: string;

  @IsOptional()
  @IsString()
  idempotencyKey?: string;

  @IsOptional()
  @IsDateString()
  paidAt?: string;
}

export class UpdatePlatformSettingsDto {
  @IsObject()
  settings: Record<string, string>;
}
