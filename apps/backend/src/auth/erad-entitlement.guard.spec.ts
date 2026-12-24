import * as crypto from 'crypto';
import { ConflictException, ExecutionContext, ForbiddenException, HttpException, HttpStatus } from '@nestjs/common';
import { Reflector } from '@nestjs/core';
import { JwtService } from '@nestjs/jwt';
import { EradEntitlementGuard, resolveGroceryFeatureKey } from './guards/erad-entitlement.guard';
import { ENTITLEMENTS_KEY } from './decorators/require-entitlement.decorator';
import { TenantsController } from '../tenants/tenants.controller';
import { TenantsService } from '../tenants/tenants.service';
import {
  ERAD_GATEWAY_AUDIENCE,
  ERAD_GATEWAY_ISSUER,
  ERAD_GATEWAY_PURPOSE,
  ERAD_SYNC_PURPOSE,
  ERAD_SYSTEM_SLUG,
  EradExchangeService,
} from './erad-exchange.service';

describe('EradEntitlementGuard & Billing Authority', () => {
  const reflector = new Reflector();
  const jwtService = new JwtService({ secret: 'test-secret' });

  function makeContext(opts: {
    method: string;
    url: string;
    tenantId?: string;
    headers?: Record<string, string>;
    requiredEntitlements?: string[];
  }): ExecutionContext {
    jest.spyOn(reflector, 'getAllAndOverride').mockReturnValue(opts.requiredEntitlements ?? []);
    const req = {
      method: opts.method,
      originalUrl: opts.url,
      url: opts.url,
      user: opts.tenantId ? { tenantId: opts.tenantId } : undefined,
      headers: opts.headers ?? {},
    };
    return {
      switchToHttp: () => ({ getRequest: () => req }),
      getHandler: () => (() => undefined),
      getClass: () => (class Dummy {}),
    } as unknown as ExecutionContext;
  }

  function makeGuard(tenantRow: Record<string, unknown> | null) {
    const prismaMock = {
      tenant: {
        findUnique: jest.fn().mockResolvedValue(tenantRow),
      },
    };
    return {
      guard: new EradEntitlementGuard(reflector, prismaMock as never, jwtService),
      prismaMock,
    };
  }

  afterEach(() => {
    jest.restoreAllMocks();
  });

  it('maps Grocery routes to canonical ERAD feature keys', () => {
    expect(resolveGroceryFeatureKey('POST', '/api/v1/sales')).toEqual({
      featureKey: 'sales',
      mode: 'write',
    });
    expect(resolveGroceryFeatureKey('POST', '/api/v1/purchases/orders')).toEqual({
      featureKey: 'purchases',
      mode: 'write',
    });
    expect(resolveGroceryFeatureKey('PATCH', '/api/v1/inventory/adjust')).toEqual({
      featureKey: 'inventory',
      mode: 'write',
    });
    expect(resolveGroceryFeatureKey('GET', '/api/v1/sales/export')).toEqual({
      featureKey: 'sales',
      mode: 'read',
    });
    expect(resolveGroceryFeatureKey('GET', '/api/v1/reports/sales/export')).toEqual({
      featureKey: 'reports_advanced',
      mode: 'read',
    });
    expect(resolveGroceryFeatureKey('GET', '/api/v1/employees')).toEqual({
      featureKey: 'employees',
      mode: 'read',
    });
    expect(resolveGroceryFeatureKey('GET', '/api/v1/branches')).toEqual({
      featureKey: 'multi_branch',
      mode: 'read',
    });
  });

  it('allows active subscription with enabled feature', async () => {
    const { guard } = makeGuard({
      eradCustomerId: 'cust-1',
      eradStatus: 'active',
      eradReadOnly: false,
      eradExpiresAt: new Date(Date.now() + 86_400_000),
      eradEntitlements: { sales: true, inventory: false },
    });

    const ok = await guard.canActivate(
      makeContext({ method: 'POST', url: '/api/v1/sales', tenantId: 't-1' }),
    );
    expect(ok).toBe(true);
  });

  it('blocks active subscription when feature is disabled (default-deny)', async () => {
    const { guard } = makeGuard({
      eradCustomerId: 'cust-1',
      eradStatus: 'active',
      eradReadOnly: false,
      eradExpiresAt: new Date(Date.now() + 86_400_000),
      eradEntitlements: { sales: true, inventory: false },
    });

    await expect(
      guard.canActivate(
        makeContext({ method: 'POST', url: '/api/v1/inventory/adjust', tenantId: 't-1' }),
      ),
    ).rejects.toThrow(ForbiddenException);
  });

  it('default-denies unknown feature keys from decorator', async () => {
    const { guard } = makeGuard({
      eradCustomerId: 'cust-1',
      eradStatus: 'active',
      eradReadOnly: false,
      eradExpiresAt: new Date(Date.now() + 86_400_000),
      eradEntitlements: { sales: true },
    });

    await expect(
      guard.canActivate(
        makeContext({
          method: 'GET',
          url: '/api/v1/custom',
          tenantId: 't-1',
          requiredEntitlements: ['unknown_feature_xyz'],
        }),
      ),
    ).rejects.toThrow(ForbiddenException);
  });

  it('allows historical GET reads and /export on expired subscription for entitled features, but blocks paid writes (402) and disabled GET features (403)', async () => {
    const { guard } = makeGuard({
      eradCustomerId: 'cust-1',
      eradStatus: 'expired',
      eradReadOnly: true,
      eradExpiresAt: new Date(Date.now() - 86_400_000),
      eradEntitlements: { sales: true, inventory: true, reports_advanced: false },
    });

    const readOk = await guard.canActivate(
      makeContext({ method: 'GET', url: '/api/v1/sales', tenantId: 't-1' }),
    );
    expect(readOk).toBe(true);

    const exportOk = await guard.canActivate(
      makeContext({ method: 'GET', url: '/api/v1/products/export', tenantId: 't-1' }),
    );
    expect(exportOk).toBe(true);

    await expect(
      guard.canActivate(
        makeContext({ method: 'GET', url: '/api/v1/reports/sales', tenantId: 't-1' }),
      ),
    ).rejects.toThrow(ForbiddenException);

    let caught: unknown;
    try {
      await guard.canActivate(
        makeContext({ method: 'POST', url: '/api/v1/sales', tenantId: 't-1' }),
      );
    } catch (e) {
      caught = e;
    }
    expect(caught).toBeInstanceOf(HttpException);
    expect((caught as HttpException).getStatus()).toBe(HttpStatus.PAYMENT_REQUIRED);
  });

  it('blocks GET requests for disabled features on active subscriptions (reports_advanced, employees, multi_branch)', async () => {
    const { guard } = makeGuard({
      eradCustomerId: 'cust-1',
      eradStatus: 'active',
      eradReadOnly: false,
      eradExpiresAt: new Date(Date.now() + 86_400_000),
      eradEntitlements: { sales: true, reports_advanced: false, employees: false, multi_branch: false },
    });

    await expect(
      guard.canActivate(makeContext({ method: 'GET', url: '/api/v1/reports/sales', tenantId: 't-1' })),
    ).rejects.toThrow(ForbiddenException);
    await expect(
      guard.canActivate(makeContext({ method: 'GET', url: '/api/v1/employees', tenantId: 't-1' })),
    ).rejects.toThrow(ForbiddenException);
    await expect(
      guard.canActivate(makeContext({ method: 'GET', url: '/api/v1/branches', tenantId: 't-1' })),
    ).rejects.toThrow(ForbiddenException);
  });

  it('blocks paid writes when ERAD snapshot is stale (> 24h)', async () => {
    const { guard } = makeGuard({
      eradCustomerId: 'cust-1',
      eradStatus: 'active',
      eradReadOnly: false,
      eradExpiresAt: new Date(Date.now() + 86_400_000),
      eradEntitlements: { sales: true },
      eradSyncedAt: new Date(Date.now() - 25 * 3600_000),
    });

    const readOk = await guard.canActivate(
      makeContext({ method: 'GET', url: '/api/v1/sales', tenantId: 't-1' }),
    );
    expect(readOk).toBe(true);

    await expect(
      guard.canActivate(makeContext({ method: 'POST', url: '/api/v1/sales', tenantId: 't-1' })),
    ).rejects.toThrow(HttpException);
  });

  it('blocks suspended subscription even on GET reads', async () => {
    const { guard } = makeGuard({
      eradCustomerId: 'cust-1',
      eradStatus: 'suspended',
      eradReadOnly: true,
      eradExpiresAt: new Date(Date.now() + 86_400_000),
      eradEntitlements: { sales: true },
    });

    await expect(
      guard.canActivate(makeContext({ method: 'GET', url: '/api/v1/sales', tenantId: 't-1' })),
    ).rejects.toThrow(HttpException);
  });

  it('rejects X-Tenant-Id mismatch against authenticated JWT tenantId', async () => {
    const { guard } = makeGuard({
      eradCustomerId: 'cust-1',
      eradStatus: 'active',
      eradReadOnly: false,
      eradExpiresAt: new Date(Date.now() + 86_400_000),
      eradEntitlements: { sales: true },
    });

    await expect(
      guard.canActivate(
        makeContext({
          method: 'GET',
          url: '/api/v1/sales',
          tenantId: 't-1',
          headers: { 'x-tenant-id': 't-other' },
        }),
      ),
    ).rejects.toThrow(ForbiddenException);
  });

  it('blocks local POST /tenants/subscription switching with ERAD_BILLING_AUTHORITY', () => {
    const controller = new TenantsController({} as unknown as TenantsService);
    expect(() => controller.updateSubscription()).toThrow(ForbiddenException);
  });

  it('syncEntitlements refreshes tenant state after manual ERAD renewal via signed assertion', async () => {
    const kp = crypto.generateKeyPairSync('ed25519');
    const priv = kp.privateKey.export({ type: 'pkcs8', format: 'pem' }).toString();
    const pub = kp.publicKey.export({ type: 'spki', format: 'pem' }).toString();
    const nowSec = Math.floor(Date.now() / 1000);
    const header = Buffer.from(JSON.stringify({ alg: 'EdDSA', typ: 'JWT', kid: 'gw-1' })).toString('base64url');
    const payload = Buffer.from(
      JSON.stringify({
        iss: ERAD_GATEWAY_ISSUER,
        aud: ERAD_GATEWAY_AUDIENCE,
        sub: 'erad-u-1',
        customerId: 'cust-1',
        appSlug: ERAD_SYSTEM_SLUG,
        userId: 'erad-u-1',
        role: 'owner',
        subscriptionStatus: 'active',
        readOnly: false,
        expiresAt: new Date(Date.now() + 30 * 86_400_000).toISOString(),
        gracePeriodHours: 72,
        entitlements: { sales: true, inventory: true },
        purpose: ERAD_SYNC_PURPOSE,
        snapshotAtMs: Date.now(),
        iat: nowSec,
        nbf: nowSec - 5,
        exp: nowSec + 300,
        jti: 'sync-jti-1',
      }),
    ).toString('base64url');
    const sig = crypto.sign(null, Buffer.from(`${header}.${payload}`), crypto.createPrivateKey(priv)).toString('base64url');
    const assertion = `${header}.${payload}.${sig}`;

    const update = jest.fn().mockResolvedValue({ id: 't-1' });
    const prismaMock = {
      eradConsumedAssertion: { create: jest.fn().mockResolvedValue({ jti: 'sync-jti-1' }) },
      tenant: {
        findUnique: jest.fn().mockResolvedValue({ id: 't-1', eradCustomerId: 'cust-1' }),
        update,
      },
    };
    const svc = new EradExchangeService(prismaMock as never, {} as never, {} as never);

    const res = await svc.syncEntitlements({ assertion }, { publicKeysByKid: { 'gw-1': pub } });

    expect(res.status).toBe('active');
    expect(res.readOnly).toBe(false);
    expect(res.entitlements).toEqual({ sales: true, inventory: true });
    expect(update).toHaveBeenCalledWith(
      expect.objectContaining({
        where: { id: 't-1' },
        data: expect.objectContaining({
          eradStatus: 'active',
          eradReadOnly: false,
          eradEntitlements: { sales: true, inventory: true },
        }),
      }),
    );
  });

  it('rejects out-of-order older snapshots in syncEntitlements (409 ConflictException)', async () => {
    const kp = crypto.generateKeyPairSync('ed25519');
    const priv = kp.privateKey.export({ type: 'pkcs8', format: 'pem' }).toString();
    const pub = kp.publicKey.export({ type: 'spki', format: 'pem' }).toString();
    const nowSec = Math.floor(Date.now() / 1000);
    const header = Buffer.from(JSON.stringify({ alg: 'EdDSA', typ: 'JWT', kid: 'gw-1' })).toString('base64url');
    const payload = Buffer.from(
      JSON.stringify({
        iss: ERAD_GATEWAY_ISSUER,
        aud: ERAD_GATEWAY_AUDIENCE,
        sub: 'erad-u-1',
        customerId: 'cust-1',
        appSlug: ERAD_SYSTEM_SLUG,
        userId: 'erad-u-1',
        role: 'owner',
        subscriptionStatus: 'active',
        readOnly: false,
        expiresAt: new Date(Date.now() + 30 * 86_400_000).toISOString(),
        gracePeriodHours: 72,
        entitlements: { sales: true },
        purpose: ERAD_SYNC_PURPOSE,
        snapshotAtMs: nowSec * 1000 - 10_000,
        iat: nowSec,
        nbf: nowSec - 5,
        exp: nowSec + 300,
        jti: 'sync-jti-old',
      }),
    ).toString('base64url');
    const sig = crypto.sign(null, Buffer.from(`${header}.${payload}`), crypto.createPrivateKey(priv)).toString('base64url');
    const assertion = `${header}.${payload}.${sig}`;

    const prismaMock = {
      eradConsumedAssertion: { create: jest.fn().mockResolvedValue({ jti: 'sync-jti-old' }) },
      tenant: {
        findUnique: jest.fn().mockResolvedValue({
          id: 't-1',
          eradCustomerId: 'cust-1',
          eradSyncedAt: new Date(nowSec * 1000),
        }),
      },
    };
    const svc = new EradExchangeService(prismaMock as never, {} as never, {} as never);

    await expect(
      svc.syncEntitlements({ assertion }, { publicKeysByKid: { 'gw-1': pub } }),
    ).rejects.toThrow(ConflictException);
  });

  it('reads ENTITLEMENTS_KEY metadata constant cleanly', () => {
    expect(ENTITLEMENTS_KEY).toBe('entitlements');
  });
});
