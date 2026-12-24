import { Body, Controller, Get, Param, Post, Query, Req, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { RequirePermissions } from '../auth/decorators/require-permissions.decorator';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { PermissionsGuard } from '../auth/guards/permissions.guard';
import { TenantBranchGuard } from '../auth/guards/tenant-branch.guard';
import {
  CreateDeletedKeyDto,
  HybridIngestDto,
  RegisterDeviceDto,
  ResolveConflictDto,
  SyncPushDto,
} from './dto/sync.dto';
import { SyncService } from './sync.service';

/**
 * REST controller for client device registration, offline outbox push/pull,
 * DeletedKey tombstones, conflict resolution, and hybrid InboxEvent replication.
 */
@ApiTags('Offline Synchronization & Devices')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard, PermissionsGuard, TenantBranchGuard)
@Controller()
export class SyncController {
  constructor(private readonly syncService: SyncService) {}

  @Get('devices')
  @ApiOperation({ summary: 'List registered client POS/ERP devices' })
  listDevices(@Req() req: any) {
    return this.syncService.listDevices(req.user.companyId);
  }

  @Post('devices/register')
  @ApiOperation({ summary: 'Register client device (enforces plan device quota)' })
  registerDevice(@Req() req: any, @Body() dto: RegisterDeviceDto) {
    return this.syncService.registerDevice(req.user.companyId, dto, req.user.tenantId);
  }

  @Post('sync/push')
  @ApiOperation({ summary: 'Idempotent push of offline outbox mutations with conflict quarantine' })
  push(@Req() req: any, @Body() dto: SyncPushDto) {
    return this.syncService.push(req.user.userId, dto, req.user.companyId, req.user.tenantId);
  }

  @Get('sync/pull')
  @ApiOperation({ summary: 'Pull incremental master data, batches, stock, and DeletedKey tombstones' })
  pull(
    @Req() req: any,
    @Query('deviceId') deviceId: string,
    @Query('since') since?: string,
  ) {
    return this.syncService.pull(req.user.companyId, deviceId, since);
  }

  @Get('sync/logs')
  @ApiOperation({ summary: 'List recent PUSH/PULL sync logs for company' })
  listLogs(@Req() req: any, @Query('limit') limit = '50') {
    return this.syncService.listSyncLogs(req.user.companyId, +limit);
  }

  @Get('sync/conflicts')
  @ApiOperation({ summary: 'List quarantined sync conflicts' })
  listConflicts(@Req() req: any, @Query('status') status?: string) {
    return this.syncService.listConflicts(req.user.companyId, status);
  }

  @Post('sync/conflicts/:id/resolve')
  @RequirePermissions('sync.manage')
  @ApiOperation({ summary: 'Resolve an open sync conflict (RETRY, ACCEPT_SERVER, or DISCARD)' })
  resolveConflict(
    @Req() req: any,
    @Param('id') id: string,
    @Body() dto: ResolveConflictDto,
  ) {
    return this.syncService.resolveConflict(
      req.user.companyId,
      req.user.tenantId,
      req.user.userId,
      id,
      dto,
    );
  }

  @Post('sync/deleted-keys')
  @RequirePermissions('sync.manage')
  @ApiOperation({ summary: 'Record DeletedKey tombstone preventing offline resurrection' })
  recordDeletedKey(@Req() req: any, @Body() dto: CreateDeletedKeyDto) {
    return this.syncService.recordDeletedKey(
      req.user.companyId,
      req.user.tenantId,
      req.user.userId,
      dto,
    );
  }

  @Post('sync/hybrid/ingest')
  @RequirePermissions('sync.access')
  @ApiOperation({ summary: 'Ingest hybrid branch-cloud OutboxEvents using InboxEvent deduplication' })
  ingestHybrid(@Req() req: any, @Body() dto: HybridIngestDto) {
    return this.syncService.ingestHybridEvents(req.user.companyId, req.user.tenantId, dto);
  }
}
