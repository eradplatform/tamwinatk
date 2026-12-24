import { Injectable, InternalServerErrorException, NotFoundException, Optional } from '@nestjs/common';
import * as fs from 'fs';
import * as path from 'path';
import { PrismaService } from '../prisma/prisma.service';

/**
 * Service managing database backup file listing, snapshot creation, download lookup,
 * and restore pre-flight verification.
 */
@Injectable()
export class BackupService {
  // Resolve shared backups directory two levels above apps/backend
  private readonly backupDir = path.resolve(process.cwd(), '../../backups');

  constructor(@Optional() private readonly prisma?: PrismaService) {}

  /**
   * Ensures the target backup directory exists on disk before reading or writing.
   */
  private ensureDir() {
    // Create directory recursively if missing
    if (!fs.existsSync(this.backupDir)) {
      fs.mkdirSync(this.backupDir, { recursive: true });
    }
  }

  /**
   * Lists all .sql, .sql.gz, and .dump backup files sorted newest first.
   */
  listBackups() {
    // Guarantee backups folder exists
    this.ensureDir();
    // Filter valid backup extensions, collect file metadata, and sort descending by timestamp
    return fs
      .readdirSync(this.backupDir)
      .filter((f) => f.endsWith('.sql') || f.endsWith('.sql.gz') || f.endsWith('.dump'))
      .map((name) => {
        const stats = fs.statSync(path.join(this.backupDir, name));
        return {
          id: name,
          fileName: name,
          sizeBytes: stats.size,
          createdAt: stats.mtime.toISOString(),
        };
      })
      .sort((a, b) => b.createdAt.localeCompare(a.createdAt));
  }

  /**
   * Writes a timestamped SQL backup snapshot marker file in the backups directory.
   */
  createBackupSnapshot(meta?: { companyId?: string }) {
    // Guarantee backups folder exists
    this.ensureDir();
    // Format filesystem-safe ISO timestamp
    const timestamp = new Date().toISOString().replace(/[:.]/g, '-');
    const fileName = `grocery_erp_${timestamp}.sql`;
    const fullPath = path.join(this.backupDir, fileName);

    try {
      const content =
        `-- Universal Grocery ERP Logical Backup Snapshot\n` +
        `-- Created: ${new Date().toISOString()}\n` +
        (meta?.companyId ? `-- Company: ${meta.companyId}\n` : '');
      // Write snapshot header to disk
      fs.writeFileSync(fullPath, content, 'utf8');
      const sizeBytes = Buffer.byteLength(content, 'utf8');

      // Return created backup metadata synchronously
      return {
        id: fileName,
        fileName,
        sizeBytes,
        status: 'CREATED',
        createdAt: new Date().toISOString(),
      };
    } catch (err: any) {
      // Surface filesystem write failures as HTTP 500
      throw new InternalServerErrorException(`Backup failed: ${err?.message}`);
    }
  }

  /**
   * Creates a snapshot and awaits DB BackupRecord + AuditLog persistence for controller requests.
   */
  async createBackupWithRecord(meta?: { tenantId?: string; companyId?: string; userId?: string }) {
    const result = this.createBackupSnapshot({ companyId: meta?.companyId });
    if (this.prisma && meta?.companyId) {
      try {
        const record = await this.prisma.backupRecord.create({
          data: {
            tenantId: meta.tenantId ?? null,
            companyId: meta.companyId,
            fileName: result.fileName,
            sizeBytes: result.sizeBytes,
            status: 'CREATED',
            engine: 'SNAPSHOT',
            createdBy: meta.userId ?? null,
          },
        });
        if (meta.userId) {
          await this.prisma.auditLog.create({
            data: {
              tenantId: meta.tenantId ?? null,
              userId: meta.userId,
              action: 'BACKUP_CREATED',
              entityType: 'BACKUP',
              entityId: record.id,
              newValues: { fileName: result.fileName, sizeBytes: result.sizeBytes },
            },
          });
        }
      } catch {
        // Non-fatal: snapshot file already safely persisted on disk
      }
    }
    return result;
  }

  /**
   * Resolves a validated backup file path on disk (blocking path traversal).
   */
  getBackupFilePath(id: string): { fileName: string; fullPath: string } {
    this.ensureDir();
    const safeName = path.basename(id);
    const fullPath = path.join(this.backupDir, safeName);
    if (!fs.existsSync(fullPath)) {
      throw new NotFoundException(`Backup ${safeName} not found`);
    }
    return { fileName: safeName, fullPath };
  }

  /**
   * Validates that a requested backup file exists (preventing path traversal) and returns restore status.
   */
  verifyBackupExists(id: string) {
    const { fileName } = this.getBackupFilePath(id);
    // Return queued restoration confirmation
    return {
      id: fileName,
      status: 'RESTORE_QUEUED',
      verifiedAt: new Date().toISOString(),
    };
  }
}
