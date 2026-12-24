import { NotFoundException } from '@nestjs/common';
import * as fs from 'fs';
import * as path from 'path';
import { BackupService } from './backup.service';

/**
 * Unit test suite for BackupService verifying snapshot creation, listing, verification, and path-traversal safety.
 */
describe('BackupService', () => {
  let service: BackupService;
  const createdFiles: string[] = [];
  const backupDir = path.resolve(process.cwd(), '../../backups');

  // Instantiate BackupService before each test
  beforeEach(() => {
    service = new BackupService();
  });

  // Remove any temporary .sql backup files created during tests
  afterEach(() => {
    for (const fileName of createdFiles.splice(0)) {
      const fullPath = path.join(backupDir, fileName);
      if (fs.existsSync(fullPath)) {
        fs.unlinkSync(fullPath);
      }
    }
  });

  // Verify snapshot creation, listing discovery, and restore pre-flight verification
  it('should create a backup snapshot, list it, and verify it for restore', () => {
    const created = service.createBackupSnapshot();
    createdFiles.push(created.fileName);

    expect(created.status).toBe('CREATED');
    expect(created.fileName).toMatch(/^grocery_erp_.*\.sql$/);

    const backups = service.listBackups();
    expect(backups.some((b) => b.fileName === created.fileName)).toBe(true);

    const verified = service.verifyBackupExists(created.fileName);
    expect(verified.status).toBe('RESTORE_QUEUED');
    expect(verified.id).toBe(created.fileName);
  });

  // Verify nonexistent or path-traversal backup IDs throw NotFoundException
  it('should throw NotFoundException when backup file does not exist', () => {
    expect(() => service.verifyBackupExists('../../nonexistent.sql')).toThrow(NotFoundException);
  });
});
