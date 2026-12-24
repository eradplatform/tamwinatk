import { HttpException, UnauthorizedException } from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import { AccountStatus, TenantStatus } from '@prisma/client';
import * as bcrypt from 'bcrypt';
import * as crypto from 'crypto';
import { AuthService } from './auth.service';

/**
 * Unit test suite for hardened AuthService verifying IP throttling, account lockout,
 * account suspension, session creation, password reset, and forced password change.
 */
describe('AuthService', () => {
  let authService: AuthService;
  let prismaMock: any;
  let jwtServiceMock: any;

  beforeEach(() => {
    prismaMock = {
      user: {
        findUnique: jest.fn(),
        findFirst: jest.fn(),
        update: jest.fn(),
      },
      loginActivity: {
        count: jest.fn().mockResolvedValue(0),
        create: jest.fn().mockResolvedValue({ id: 'la-1' }),
      },
      session: {
        create: jest.fn().mockResolvedValue({ id: 'sess-1' }),
        findUnique: jest.fn(),
        update: jest.fn(),
        updateMany: jest.fn(),
      },
      tenantSubscription: {
        findFirst: jest.fn().mockResolvedValue({
          plan: { featuresJson: { multiWarehouse: true, hybridSync: true } },
        }),
      },
      passwordResetToken: {
        create: jest.fn(),
        findUnique: jest.fn(),
        update: jest.fn(),
      },
      auditLog: {
        create: jest.fn(),
      },
      $transaction: jest.fn(async (cb: any) => cb(prismaMock)),
    };
    jwtServiceMock = {
      signAsync: jest.fn().mockResolvedValue('mock-jwt-token'),
    };
    authService = new AuthService(prismaMock, jwtServiceMock as unknown as JwtService);
  });

  it('should reject unknown usernames with UnauthorizedException and log LoginActivity', async () => {
    prismaMock.user.findUnique.mockResolvedValue(null);

    await expect(
      authService.login({ username: 'unknown', password: 'password123' }, { ipAddress: '10.0.0.1' }),
    ).rejects.toThrow(UnauthorizedException);

    expect(prismaMock.loginActivity.create).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({
          usernameAttempted: 'unknown',
          succeeded: false,
          failureReason: 'USER_NOT_FOUND',
        }),
      }),
    );
  });

  it('should enforce IP rate limiting after 20 recent failed login attempts', async () => {
    prismaMock.loginActivity.count.mockResolvedValue(20);

    await expect(
      authService.login({ username: 'admin', password: 'WrongPassword' }, { ipAddress: '10.0.0.99' }),
    ).rejects.toThrow(HttpException);

    expect(prismaMock.loginActivity.create).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({
          ipAddress: '10.0.0.99',
          failureReason: 'IP_RATE_LIMITED',
        }),
      }),
    );
  });

  it('should lock the account on the 5th failed password attempt', async () => {
    const passwordHash = await bcrypt.hash('Correct@123', 10);
    prismaMock.user.findUnique.mockResolvedValue({
      id: 'user-1',
      tenantId: 'tenant-1',
      username: 'cashier1',
      passwordHash,
      isActive: true,
      status: AccountStatus.ACTIVE,
      failedLoginAttempts: 4,
      lockedUntil: null,
      tenant: { status: TenantStatus.ACTIVE },
      role: { name: 'Cashier', permissions: [] },
    });

    await expect(
      authService.login({ username: 'cashier1', password: 'WrongPassword' }, { ipAddress: '127.0.0.1' }),
    ).rejects.toThrow(UnauthorizedException);

    expect(prismaMock.user.update).toHaveBeenCalledWith(
      expect.objectContaining({
        where: { id: 'user-1' },
        data: expect.objectContaining({
          failedLoginAttempts: 5,
          status: AccountStatus.LOCKED,
          lockedUntil: expect.any(Date),
        }),
      }),
    );
  });

  it('should reject suspended users even with valid credentials', async () => {
    const passwordHash = await bcrypt.hash('Admin@123', 10);
    prismaMock.user.findUnique.mockResolvedValue({
      id: 'user-2',
      tenantId: 'tenant-1',
      username: 'suspended_user',
      passwordHash,
      isActive: false,
      status: AccountStatus.SUSPENDED,
      role: { name: 'Cashier', permissions: [] },
    });

    await expect(
      authService.login({ username: 'suspended_user', password: 'Admin@123' }),
    ).rejects.toThrow(UnauthorizedException);
  });

  it('should issue accessToken, refreshToken, sessionId, entitlements and reset fail counters on valid login', async () => {
    const passwordHash = await bcrypt.hash('Admin@123', 10);
    prismaMock.user.findUnique.mockResolvedValue({
      id: 'user-1',
      tenantId: 'tenant-1',
      companyId: 'comp-1',
      branchId: 'branch-1',
      roleId: 'role-1',
      username: 'admin',
      passwordHash,
      isActive: true,
      status: AccountStatus.ACTIVE,
      failedLoginAttempts: 2,
      mustChangePassword: false,
      fullName: 'Admin',
      fullNameAr: 'مدير',
      tenant: { status: TenantStatus.ACTIVE },
      role: {
        code: 'SUPER_ADMIN',
        name: 'SuperAdmin',
        permissions: [{ permission: { code: '*' } }],
      },
    });

    const result = await authService.login({ username: 'admin', password: 'Admin@123', rememberMe: true });

    expect(result.accessToken).toBe('mock-jwt-token');
    expect(result.refreshToken).toBeTruthy();
    expect(result.sessionId).toBe('sess-1');
    expect(result.user.permissions).toEqual(['*']);
    expect(result.user.entitlements).toEqual({ multiWarehouse: true, hybridSync: true });
    expect(prismaMock.user.update).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({ failedLoginAttempts: 0, lockedUntil: null }),
      }),
    );
    expect(prismaMock.session.create).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({ rememberMe: true }),
      }),
    );
  });

  it('should authenticate using email fallback when username lookup returns null', async () => {
    const passwordHash = await bcrypt.hash('Admin@123', 10);
    prismaMock.user.findUnique.mockResolvedValue(null);
    prismaMock.user.findFirst.mockResolvedValue({
      id: 'user-1',
      tenantId: 'tenant-1',
      companyId: 'comp-1',
      branchId: 'branch-1',
      roleId: 'role-1',
      username: 'admin',
      email: 'admin@groceryerp.local',
      passwordHash,
      isActive: true,
      status: AccountStatus.ACTIVE,
      failedLoginAttempts: 0,
      mustChangePassword: false,
      fullName: 'Admin',
      fullNameAr: 'مدير',
      tenant: { status: TenantStatus.ACTIVE },
      role: {
        code: 'SUPER_ADMIN',
        name: 'SuperAdmin',
        permissions: [{ permission: { code: '*' } }],
      },
    });

    const result = await authService.login({
      username: 'admin@groceryerp.local',
      password: 'Admin@123',
    });

    expect(result.accessToken).toBe('mock-jwt-token');
    expect(prismaMock.user.findFirst).toHaveBeenCalledWith(
      expect.objectContaining({
        where: { email: { equals: 'admin@groceryerp.local', mode: 'insensitive' } },
      }),
    );
  });

  it('should change password, clear mustChangePassword, and revoke other active sessions', async () => {
    const currentHash = await bcrypt.hash('OldPass@123', 10);
    prismaMock.user.findUnique.mockResolvedValue({
      id: 'user-1',
      tenantId: 'tenant-1',
      passwordHash: currentHash,
    });

    const res = await authService.changePassword('user-1', 'sess-active', {
      currentPassword: 'OldPass@123',
      newPassword: 'NewStrongPass@456',
    });

    expect(res).toEqual({ changed: true, mustChangePassword: false });
    expect(prismaMock.user.update).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({ mustChangePassword: false }),
      }),
    );
    expect(prismaMock.session.updateMany).toHaveBeenCalledWith(
      expect.objectContaining({
        where: expect.objectContaining({ userId: 'user-1', id: { not: 'sess-active' } }),
      }),
    );
  });

  it('should consume a valid reset token, clear lockouts, and revoke all sessions', async () => {
    const rawToken = 'plain-reset-token';
    const tokenHash = crypto.createHash('sha256').update(rawToken).digest('hex');
    prismaMock.passwordResetToken.findUnique.mockResolvedValue({
      id: 'prt-1',
      tenantId: 'tenant-1',
      userId: 'user-1',
      tokenHash,
      usedAt: null,
      expiresAt: new Date(Date.now() + 3600 * 1000),
      user: { id: 'user-1' },
    });

    const res = await authService.resetPassword({ token: rawToken, newPassword: 'ResetStrong@123' });

    expect(res).toEqual({ reset: true });
    expect(prismaMock.user.update).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({
          failedLoginAttempts: 0,
          lockedUntil: null,
          mustChangePassword: false,
          status: AccountStatus.ACTIVE,
        }),
      }),
    );
    expect(prismaMock.session.updateMany).toHaveBeenCalledWith(
      expect.objectContaining({
        where: { userId: 'user-1', revokedAt: null },
      }),
    );
  });
});
