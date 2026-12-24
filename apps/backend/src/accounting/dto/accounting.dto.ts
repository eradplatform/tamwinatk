import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { AccountType } from '@prisma/client';
import { Type } from 'class-transformer';
import {
  IsArray,
  IsDateString,
  IsEnum,
  IsIn,
  IsNotEmpty,
  IsNumberString,
  IsOptional,
  IsString,
  IsUUID,
  ValidateNested,
} from 'class-validator';

/**
 * Request DTO for adding an account to the company's Chart of Accounts.
 */
export class CreateAccountDto {
  // Unique numeric or alphanumeric GL account code (e.g., 1050)
  @ApiProperty({ example: '1050' })
  @IsString()
  @IsNotEmpty()
  code: string;

  // English account title
  @ApiProperty({ example: 'Bank Account' })
  @IsString()
  @IsNotEmpty()
  name: string;

  // Optional Arabic account title
  @ApiPropertyOptional({ example: 'الحساب البنكي' })
  @IsOptional()
  @IsString()
  nameAr?: string;

  // Accounting classification (ASSET, LIABILITY, EQUITY, REVENUE, EXPENSE)
  @ApiProperty({ enum: AccountType })
  @IsEnum(AccountType)
  type: AccountType;

  // Optional parent account UUID for hierarchical CoA structures
  @ApiPropertyOptional()
  @IsOptional()
  @IsUUID()
  parentId?: string;
}

/**
 * Single debit or credit line inside a double-entry journal posting.
 */
export class JournalLineDto {
  // Target general ledger account UUID
  @ApiProperty()
  @IsUUID()
  accountId: string;

  // Non-negative debit amount as a decimal string
  @ApiProperty({ example: '100.0000' })
  @IsNumberString()
  debit: string;

  // Non-negative credit amount as a decimal string
  @ApiProperty({ example: '0.0000' })
  @IsNumberString()
  credit: string;

  // Optional line-level memo
  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  notes?: string;
}

/**
 * Request DTO for posting a balanced double-entry journal entry.
 */
export class CreateJournalEntryDto {
  // Branch UUID associated with the accounting entry
  @ApiProperty()
  @IsUUID()
  branchId: string;

  // Human-readable accounting narration
  @ApiProperty({ example: 'Rent payment for December' })
  @IsString()
  @IsNotEmpty()
  description: string;

  // Optional source document type (defaults to MANUAL)
  @ApiPropertyOptional({ example: 'MANUAL' })
  @IsOptional()
  @IsString()
  referenceType?: string;

  // Optional source document UUID
  @ApiPropertyOptional()
  @IsOptional()
  @IsUUID()
  referenceId?: string;

  // Optional accounting entry date (ISO-8601; defaults to now)
  @ApiPropertyOptional({ example: '2026-12-06T00:00:00.000Z' })
  @IsOptional()
  @IsDateString()
  entryDate?: string;

  // Validated array of debit/credit lines (minimum 2, must balance)
  @ApiProperty({ type: [JournalLineDto] })
  @IsArray()
  @ValidateNested({ each: true })
  @Type(() => JournalLineDto)
  lines: JournalLineDto[];
}

/**
 * Request DTO for recording an operational expense or miscellaneous income entry.
 */
export class CreateExpenseIncomeDto {
  // Branch UUID where the expense/income occurred
  @ApiProperty()
  @IsUUID()
  branchId: string;

  // Linked GL account UUID
  @ApiProperty()
  @IsUUID()
  accountId: string;

  // Entry direction (EXPENSE or INCOME)
  @ApiProperty({ enum: ['EXPENSE', 'INCOME'] })
  @IsIn(['EXPENSE', 'INCOME'])
  type: string;

  // Monetary amount as a decimal string
  @ApiProperty({ example: '250.0000' })
  @IsNumberString()
  amount: string;

  // Description of the expense or income item
  @ApiProperty({ example: 'Electricity bill' })
  @IsString()
  @IsNotEmpty()
  description: string;

  // Optional settlement cash/bank GL account UUID (defaults to system Cash 1000)
  @ApiPropertyOptional()
  @IsOptional()
  @IsUUID()
  paymentAccountId?: string;
}

/**
 * Request DTO for opening a fiscal accounting period.
 */
export class CreateAccountingPeriodDto {
  @ApiProperty({ example: '2026-Q4' })
  @IsString()
  @IsNotEmpty()
  name: string;

  @ApiProperty({ example: '2026-10-01T00:00:00.000Z' })
  @IsDateString()
  startDate: string;

  @ApiProperty({ example: '2026-12-31T23:59:59.999Z' })
  @IsDateString()
  endDate: string;
}
