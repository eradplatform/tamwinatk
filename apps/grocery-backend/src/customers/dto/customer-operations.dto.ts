import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import {
  IsBoolean,
  IsIn,
  IsNotEmpty,
  IsNumberString,
  IsOptional,
  IsString,
  IsUUID,
} from 'class-validator';

/**
 * Ledger entry types that back-office users may create manually. Automatic
 * entries (sale cancellation reversals, loyalty accrual) are excluded.
 */
export const MANUAL_CUSTOMER_TRANSACTION_TYPES = [
  'SALE_CREDIT',
  'CUSTOMER_PAYMENT',
  'RETURN_CREDIT',
] as const;

export type ManualCustomerTransactionType =
  (typeof MANUAL_CUSTOMER_TRANSACTION_TYPES)[number];

/**
 * Request DTO for creating a customer segment/group such as retail, wholesale, or VIP.
 */
export class CreateCustomerGroupDto {
  // Display name unique within the company
  @ApiProperty({ example: 'Wholesale' })
  @IsString()
  @IsNotEmpty()
  name: string;

  // Optional Arabic display name
  @ApiPropertyOptional({ example: 'الجملة' })
  @IsOptional()
  @IsString()
  nameAr?: string;
}

/**
 * Request DTO for assigning or clearing a customer's group.
 */
export class AssignCustomerGroupDto {
  // Target group UUID; null clears the assignment
  @ApiPropertyOptional({ nullable: true })
  @IsOptional()
  @IsUUID()
  groupId?: string | null;
}

/**
 * Request DTO for recording a customer account payment against outstanding credit.
 */
export class CustomerPaymentDto {
  // Amount being paid down (decimal string)
  @ApiProperty({ example: '50.0000' })
  @IsNumberString()
  amount: string;

  // Optional external reference (receipt, transfer, cheque number)
  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  referenceNo?: string;

  // Optional audit note
  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  notes?: string;
}

/**
 * Request DTO for earning or redeeming loyalty points.
 */
export class LoyaltyPointsDto {
  // Points to earn or redeem (positive decimal string)
  @ApiProperty({ example: '10.00' })
  @IsNumberString()
  points: string;

  // Optional audit note
  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  notes?: string;
}

/**
 * Request DTO for posting a manual customer account ledger entry from the
 * back office (adds receivable credit, records a payment, or issues credit).
 */
export class CreateCustomerTransactionDto {
  // Customer whose account receives the movement
  @ApiProperty()
  @IsUUID()
  customerId: string;

  // Ledger type; sign of the balance change is derived from it
  @ApiProperty({ enum: MANUAL_CUSTOMER_TRANSACTION_TYPES })
  @IsIn([...MANUAL_CUSTOMER_TRANSACTION_TYPES])
  type: ManualCustomerTransactionType;

  // Positive amount in the customer's currency (decimal string)
  @ApiProperty({ example: '100.0000' })
  @IsNumberString()
  amount: string;

  // Optional external reference (invoice, receipt, transfer number)
  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  referenceNo?: string;

  // Optional audit note
  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  notes?: string;
}

/**
 * Request DTO for freezing or unfreezing a customer's account balance.
 */
export class SetCustomerFreezeDto {
  // True freezes all balance changes; false restores normal operation
  @ApiProperty({ example: true })
  @IsBoolean()
  frozen: boolean;
}
