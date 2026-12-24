import {
  Body,
  Controller,
  Delete,
  Get,
  Param,
  Patch,
  Post,
  Query,
  Req,
  Res,
  StreamableFile,
  UseGuards,
} from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import type { Response } from 'express';
import * as fs from 'fs';
import { RequirePermissions } from '../auth/decorators/require-permissions.decorator';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { PermissionsGuard } from '../auth/guards/permissions.guard';
import { TenantBranchGuard } from '../auth/guards/tenant-branch.guard';
import { AdminService } from './admin.service';
import { BackupService } from './backup.service';
import {
  AdminResetUserPasswordDto,
  CreateRoleDto,
  CreateUserDto,
  UpdateRoleDto,
  UpdateUserDto,
} from './dto/admin.dto';

/**
 * REST controller exposing promotions, users & employees, attendance, custom RBAC roles,
 * notifications, tenant-scoped audit logs, settings, and backups.
 */
@ApiTags('Administration, HR, Promotions & Audit')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard, PermissionsGuard, TenantBranchGuard)
@Controller()
export class AdminController {
  constructor(
    private readonly adminService: AdminService,
    private readonly backupService: BackupService,
  ) {}

  @Get('promotions')
  listPromotions(@Req() req: any) {
    return this.adminService.listPromotions(req.user.companyId);
  }

  @Post('promotions')
  createPromotion(@Req() req: any, @Body() body: any) {
    return this.adminService.createPromotion(req.user.companyId, body);
  }

  @Get('employees')
  listEmployees(@Req() req: any) {
    return this.adminService.listEmployees(req.user.companyId);
  }

  @Get('users')
  @RequirePermissions('users.view')
  @ApiOperation({ summary: 'List all users and memberships in tenant' })
  listUsers(@Req() req: any) {
    return this.adminService.listUsers(req.user.tenantId);
  }

  @Post('users')
  @RequirePermissions('users.manage')
  @ApiOperation({ summary: 'Create user in tenant (enforces plan user quota)' })
  createUser(@Req() req: any, @Body() dto: CreateUserDto) {
    return this.adminService.createUser(
      req.user.tenantId,
      req.user.companyId,
      req.user.userId,
      dto,
      req.ip,
    );
  }

  @Patch('users/:id')
  @RequirePermissions('users.manage')
  @ApiOperation({ summary: 'Update user role, branch, status (suspend/activate), or unlock account' })
  updateUser(@Req() req: any, @Param('id') id: string, @Body() dto: UpdateUserDto) {
    return this.adminService.updateUser(req.user.tenantId, req.user.userId, id, dto, req.ip);
  }

  @Post('users/:id/reset-password')
  @RequirePermissions('users.manage')
  @ApiOperation({ summary: 'Reset user password with temporary password and optional forced change' })
  resetUserPassword(@Req() req: any, @Param('id') id: string, @Body() dto: AdminResetUserPasswordDto) {
    return this.adminService.adminResetPassword(
      req.user.tenantId,
      req.user.userId,
      id,
      dto,
      req.ip,
    );
  }

  @Get('attendance')
  @ApiOperation({ summary: 'List employee attendance logs with worked minutes/hours' })
  listAttendance(
    @Req() req: any,
    @Query('branchId') branchId?: string,
    @Query('userId') userId?: string,
    @Query('from') from?: string,
    @Query('to') to?: string,
  ) {
    return this.adminService.listAttendance(req.user.companyId, { branchId, userId, from, to });
  }

  @Post('attendance/clock-in')
  clockIn(@Req() req: any, @Body() body: { branchId?: string; notes?: string }) {
    return this.adminService.clockIn(
      req.user.userId,
      body?.branchId || req.user.branchId,
      body?.notes,
    );
  }

  @Post('attendance/clock-out')
  clockOut(@Req() req: any) {
    return this.adminService.clockOut(req.user.userId);
  }

  @Get('roles')
  @RequirePermissions('roles.view')
  listRoles(@Req() req: any) {
    return this.adminService.listRoles(req.user.companyId, req.user.tenantId);
  }

  @Post('roles')
  @RequirePermissions('roles.manage')
  @ApiOperation({ summary: 'Create custom tenant RBAC role' })
  createRole(@Req() req: any, @Body() dto: CreateRoleDto) {
    return this.adminService.createRole(
      req.user.tenantId,
      req.user.companyId,
      req.user.userId,
      dto,
      req.ip,
    );
  }

  @Patch('roles/:id')
  @RequirePermissions('roles.manage')
  @ApiOperation({ summary: 'Update role metadata or permissions matrix' })
  updateRole(@Req() req: any, @Param('id') id: string, @Body() dto: UpdateRoleDto) {
    return this.adminService.updateRole(req.user.tenantId, req.user.userId, id, dto, req.ip);
  }

  @Delete('roles/:id')
  @RequirePermissions('roles.manage')
  @ApiOperation({ summary: 'Delete unused custom tenant role' })
  deleteRole(@Req() req: any, @Param('id') id: string) {
    return this.adminService.deleteRole(req.user.tenantId, req.user.userId, id, req.ip);
  }

  @Get('permissions')
  @RequirePermissions('roles.view')
  listPermissions() {
    return this.adminService.listPermissions();
  }

  @Get('notifications')
  listNotifications(@Req() req: any) {
    return this.adminService.listNotifications(req.user.userId);
  }

  @Post('notifications/scan')
  @ApiOperation({ summary: 'Scan live inventory/PO/customer conditions and create deduplicated alerts' })
  scanNotifications(@Req() req: any) {
    return this.adminService.scanConditionNotifications(
      req.user.companyId,
      req.user.tenantId,
      req.user.userId,
    );
  }

  @Patch('notifications/read-all')
  @ApiOperation({ summary: 'Mark all unread notifications as read for current user' })
  markAllRead(@Req() req: any) {
    return this.adminService.markAllNotificationsRead(req.user.userId);
  }

  @Patch('notifications/:id/read')
  markRead(@Param('id') id: string) {
    return this.adminService.markNotificationRead(id);
  }

  @Get('search')
  @ApiOperation({ summary: 'RBAC-scoped cross-entity global search (products, customers, suppliers, sales, POs)' })
  globalSearch(@Req() req: any, @Query('q') q?: string) {
    return this.adminService.globalSearch(
      req.user.companyId,
      req.user.permissions ?? [],
      q ?? '',
    );
  }

  @Get('audit-logs')
  @RequirePermissions('audit.view')
  listAuditLogs(
    @Req() req: any,
    @Query('entityType') entityType?: string,
    @Query('action') action?: string,
    @Query('limit') limit?: string,
  ) {
    return this.adminService.listAuditLogs(
      req.user.tenantId,
      limit ? Number(limit) : 100,
      { entityType, action },
    );
  }

  @Get('settings')
  listSettings(@Req() req: any) {
    return this.adminService.listSettings(req.user.companyId);
  }

  @Patch('settings')
  @ApiOperation({ summary: 'Upsert company setting key/value' })
  upsertSetting(@Req() req: any, @Body() body: { key: string; value: string }) {
    return this.adminService.upsertSetting(req.user.companyId, body.key, body.value);
  }

  @Get('backups')
  @RequirePermissions('backups.manage')
  @ApiOperation({ summary: 'List available database backups' })
  listBackups() {
    return this.backupService.listBackups();
  }

  @Post('backups/create')
  @RequirePermissions('backups.manage')
  @ApiOperation({ summary: 'Create a database backup snapshot' })
  createBackup(@Req() req: any) {
    return this.backupService.createBackupWithRecord({
      tenantId: req.user?.tenantId,
      companyId: req.user?.companyId,
      userId: req.user?.userId,
    });
  }

  @Get('backups/:id/download')
  @RequirePermissions('backups.manage')
  @ApiOperation({ summary: 'Stream download a backup snapshot file' })
  downloadBackup(@Param('id') id: string, @Res({ passthrough: true }) res: Response) {
    const { fileName, fullPath } = this.backupService.getBackupFilePath(id);
    res.set({
      'Content-Type': 'application/sql',
      'Content-Disposition': `attachment; filename="${fileName}"`,
    });
    return new StreamableFile(fs.createReadStream(fullPath));
  }

  @Post('backups/:id/restore')
  @RequirePermissions('backups.manage')
  @ApiOperation({ summary: 'Verify and queue database restoration from backup' })
  restoreBackup(@Param('id') id: string) {
    return this.backupService.verifyBackupExists(id);
  }
}
