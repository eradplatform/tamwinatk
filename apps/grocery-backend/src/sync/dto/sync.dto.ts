import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { OperatingMode } from '@prisma/client';
import { Type } from 'class-transformer';
import {
  IsArray,
  IsEnum,
  IsIn,
  IsNotEmpty,
  IsObject,
  IsOptional,
  IsString,
  IsUUID,
  ValidateNested,
} from 'class-validator';

/**
 * Request DTO for registering a client POS/ERP terminal device.
 */
export class RegisterDeviceDto {
  @ApiProperty()
  @IsUUID()
  branchId: string;

  @ApiProperty({ example: 'Checkout Counter 1 - Windows' })
  @IsString()
  @IsNotEmpty()
  deviceName: string;

  @ApiProperty({ enum: ['WINDOWS', 'ANDROID', 'IOS', 'WEB'] })
  @IsIn(['WINDOWS', 'ANDROID', 'IOS', 'WEB'])
  platform: string;

  @ApiPropertyOptional({ enum: OperatingMode, default: OperatingMode.CLOUD })
  @IsOptional()
  @IsEnum(OperatingMode)
  operatingMode?: OperatingMode;

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  eradDeviceId?: string;
}

/**
 * Single offline mutation envelope pushed from the client's local SyncOutbox queue.
 */
export class SyncOutboxItemDto {
  @ApiProperty()
  @IsString()
  @IsNotEmpty()
  idempotencyKey: string;

  @ApiProperty({ example: 'POS_SALE' })
  @IsString()
  @IsNotEmpty()
  entityType: string;

  @ApiProperty()
  @IsString()
  @IsNotEmpty()
  entityId: string;

  @ApiProperty()
  @IsObject()
  payload: Record<string, any>;

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  operationId?: string;

  @ApiPropertyOptional()
  @IsOptional()
  seq?: number;

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  prevOpHash?: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  payloadHash?: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  opHash?: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  leaseNonce?: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  clientCreatedAt?: string;
}

/**
 * Batch push request DTO containing up to 50 outbox items from a registered device.
 */
export class SyncPushDto {
  @ApiProperty()
  @IsUUID()
  deviceId: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsObject()
  offlineLease?: {
    lease: Record<string, any>;
    signature: string;
  };

  @ApiProperty({ type: [SyncOutboxItemDto] })
  @IsArray()
  @ValidateNested({ each: true })
  @Type(() => SyncOutboxItemDto)
  items: SyncOutboxItemDto[];
}

/**
 * Query DTO for pulling incremental master data and stock deltas since a cursor timestamp.
 */
export class SyncPullQueryDto {
  @ApiProperty()
  @IsUUID()
  deviceId: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  since?: string;
}

/**
 * Request DTO for manually resolving an open sync conflict.
 */
export class ResolveConflictDto {
  @ApiProperty({ enum: ['RETRY', 'ACCEPT_SERVER', 'DISCARD'] })
  @IsIn(['RETRY', 'ACCEPT_SERVER', 'DISCARD'])
  action: 'RETRY' | 'ACCEPT_SERVER' | 'DISCARD';

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  notes?: string;
}

/**
 * Request DTO for recording a DeletedKey tombstone so offline retries cannot resurrect deleted records.
 */
export class CreateDeletedKeyDto {
  @ApiProperty()
  @IsString()
  @IsNotEmpty()
  key: string;

  @ApiProperty({ example: 'SALES_INVOICE' })
  @IsString()
  @IsNotEmpty()
  entityType: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  reason?: string;
}

/**
 * Single hybrid cloud-branch replication event envelope.
 */
export class HybridEventDto {
  @ApiProperty()
  @IsUUID()
  id: string;

  @ApiProperty({ example: 'PRODUCT' })
  @IsString()
  @IsNotEmpty()
  aggregateType: string;

  @ApiProperty()
  @IsString()
  @IsNotEmpty()
  aggregateId: string;

  @ApiProperty({ example: 'UPSERTED' })
  @IsString()
  @IsNotEmpty()
  eventType: string;

  @ApiProperty()
  @IsObject()
  payloadJson: Record<string, any>;
}

/**
 * Batch hybrid replication ingestion request validated via InboxEvent exact-once deduplication.
 */
export class HybridIngestDto {
  @ApiProperty({ example: 'branch-node-01' })
  @IsString()
  @IsNotEmpty()
  sourceNodeId: string;

  @ApiProperty({ type: [HybridEventDto] })
  @IsArray()
  @ValidateNested({ each: true })
  @Type(() => HybridEventDto)
  events: HybridEventDto[];
}
