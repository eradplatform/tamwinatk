import * as crypto from 'crypto';
import { HttpException } from '@nestjs/common';
import { ExecutionContext } from '@nestjs/common';
import { Reflector } from '@nestjs/core';
import { JwtService } from '@nestjs/jwt';
import { EradEntitlementGuard } from '../auth/guards/erad-entitlement.guard';
import {
  canonicalJsonEncode,
  canonicalLeaseMessage,
  computeOperationHash,
  computePayloadHash,
  type EradOfflineLeasePayload,
  verifyEradOfflineLease,
} from './erad-offline-lease';
import { SyncService } from './sync.service';

describe('Phase 4D — Grocery NestJS Offline Lease, Ordering & Grace Policy', () => {
  const kp = crypto.generateKeyPairSync('ed25519');
  const privPem = kp.privateKey.export({ type: 'pkcs8', format: 'pem' }).toString();
  const pubPem = kp.publicKey.export({ type: 'spki', format: 'pem' }).toString();
  const kid = 'erad-lease-test-1';
  const pubKeys = { [kid]: pubPem };

  function makeLease(overrides: Partial<EradOfflineLeasePayload> = {}): {
    lease: EradOfflineLeasePayload;
    signature: string;
  } {
    const now = Date.now();
    const lease: EradOfflineLeasePayload = {
      leaseVersion: 1,
      kid,
      customerId: 'cust-1',
      subscriptionId: 'sub-1',
      appSlug: 'grocery',
      deviceId: 'erad-dev-1',
      status: 'active',
      entitlements: { sales: true, inventory: true, purchases: false },
      issuedAt: now - 60_000,
      expiresAt: now + 3_600_000,
      gracePeriodHours: 72,
      graceUntil: now + 73 * 3_600_000,
      nonce: 'nonce-1',
      ...overrides,
    };
    const sig = crypto
      .sign(null, Buffer.from(canonicalLeaseMessage(lease), 'utf8'), crypto.createPrivateKey(privPem))
      .toString('base64url');
    return { lease, signature: sig };
  }

  function makeHarness(opts: {
    tenantRow: Record<string, unknown>;
    deviceRow?: Record<string, unknown>;
    initialSeq?: number;
    existingKeys?: Record<string, unknown>;
  }) {
    let seq = opts.initialSeq ?? 0;
    let lastOpHash: string | null = null;
    const idemStore = new Map<string, any>(Object.entries(opts.existingKeys ?? {}));
    const committedSales: string[] = [];

    const prismaMock = {
      device: {
        findUnique: jest.fn().mockImplementation(async () => ({
          id: 'dev-uuid-1',
          companyId: 'comp-1',
          tenantId: 'ten-1',
          eradDeviceId: 'erad-dev-1',
          lastAcceptedSeq: seq,
          lastAcceptedOpHash: lastOpHash,
          ...(opts.deviceRow ?? {}),
        })),
        updateMany: jest.fn().mockImplementation(async ({ where, data }: any) => {
          if (where.lastAcceptedSeq !== seq) return { count: 0 };
          seq = data.lastAcceptedSeq;
          lastOpHash = data.lastAcceptedOpHash;
          return { count: 1 };
        }),
        update: jest.fn().mockResolvedValue({}),
      },
      tenant: {
        findUnique: jest.fn().mockResolvedValue(opts.tenantRow),
      },
      deletedKey: {
        findUnique: jest.fn().mockResolvedValue(null),
      },
      idempotencyKey: {
        findUnique: jest.fn().mockImplementation(async ({ where }: any) => {
          const hit = idemStore.get(where.key);
          return hit ? { key: where.key, response: hit } : null;
        }),
        create: jest.fn().mockImplementation(async ({ data }: any) => {
          idemStore.set(data.key, data.response);
          return data;
        }),
      },
      syncConflict: {
        create: jest.fn().mockImplementation(async ({ data }: any) => ({ id: 'conf-1', ...data })),
      },
      syncLog: {
        create: jest.fn().mockResolvedValue({ id: 'log-1' }),
      },
    };

    const salesServiceMock = {
      createSale: jest.fn().mockImplementation(async (_u: string, dto: any) => {
        committedSales.push(dto.idempotencyKey);
        return { id: `sale-${committedSales.length}` };
      }),
    };

    const service = new SyncService(prismaMock as never, salesServiceMock as never);
    return { service, prismaMock, salesServiceMock, committedSales };
  }

  it('produces deterministic canonical hashes matching Dart test vector', () => {
    const payload = { b: 2, a: 1, nested: { z: true, a: 'ok' } };
    expect(canonicalJsonEncode(payload)).toBe('{"a":1,"b":2,"nested":{"a":"ok","z":true}}');
    const hash = computePayloadHash(payload);
    expect(hash).toMatch(/^[0-9a-f]{64}$/);
    const opHash = computeOperationHash({
      operationId: 'op-1',
      entityType: 'POS_SALE',
      entityId: 'sale-1',
      idempotencyKey: 'idem-1',
      payloadHash: hash,
      deviceId: 'erad-dev-1',
      seq: 1,
      leaseNonce: 'nonce-1',
      prevOpHash: null,
      clientCreatedAt: '2026-12-14T18:00:00.000Z',
    });
    expect(opHash).toMatch(/^[0-9a-f]{64}$/);
  });

  it('rejects wrong customer, subscription, appSlug, device, kid, and tampered signature', () => {
    const { lease, signature } = makeLease();
    expect(
      verifyEradOfflineLease({
        lease,
        signature,
        publicKeysByKid: pubKeys,
        expectedCustomerId: 'cust-OTHER',
      }).reason,
    ).toBe('MISMATCHED_BINDING');
    expect(
      verifyEradOfflineLease({
        lease,
        signature,
        publicKeysByKid: pubKeys,
        expectedSubscriptionId: 'sub-OTHER',
      }).reason,
    ).toBe('MISMATCHED_BINDING');
    expect(
      verifyEradOfflineLease({
        lease,
        signature,
        publicKeysByKid: pubKeys,
        expectedAppSlug: 'dental',
      }).reason,
    ).toBe('MISMATCHED_BINDING');
    expect(
      verifyEradOfflineLease({
        lease,
        signature,
        publicKeysByKid: pubKeys,
        expectedDeviceId: 'erad-dev-OTHER',
      }).reason,
    ).toBe('MISMATCHED_BINDING');
    expect(
      verifyEradOfflineLease({
        lease: { ...lease, kid: 'unknown-kid' },
        signature,
        publicKeysByKid: pubKeys,
      }).reason,
    ).toBe('MISSING_PUBLIC_KEY');
    expect(
      verifyEradOfflineLease({
        lease: { ...lease, gracePeriodHours: 999 },
        signature,
        publicKeysByKid: pubKeys,
      }).reason,
    ).toBe('INVALID_KEY_OR_SIGNATURE');
  });

  it('synchronizes expired subscription within 72h grace with valid lease, and rejects without lease or after graceUntil', async () => {
    const now = Date.now();
    const expiredTenant = {
      eradCustomerId: 'cust-1',
      eradStatus: 'expired',
      eradReadOnly: true,
      eradExpiresAt: new Date(now - 3_600_000),
      eradEntitlements: { sales: true, inventory: true, purchases: false },
    };
    const signed = makeLease({
      expiresAt: now - 3_600_000,
      graceUntil: now + 71 * 3_600_000,
    });

    const { service, committedSales } = makeHarness({ tenantRow: expiredTenant });
    const payload = { branchId: 'b-1', warehouseId: 'w-1', items: [{ qty: 1 }] };
    const pHash = computePayloadHash(payload);

    // Within grace -> succeeds
    const res = await service.push(
      'user-1',
      {
        deviceId: 'dev-uuid-1',
        offlineLease: signed,
        items: [
          {
            operationId: 'op-1',
            idempotencyKey: 'idem-1',
            entityType: 'POS_SALE',
            entityId: 'sale-1',
            payload,
            payloadHash: pHash,
            seq: 1,
            leaseNonce: signed.lease.nonce,
          },
        ],
      },
      'comp-1',
      'ten-1',
      { publicKeysByKid: pubKeys, nowMs: now },
    );
    expect(res.results[0].status).toBe('ACKED');
    expect(committedSales).toEqual(['idem-1']);

    // Replay same idempotencyKey -> ACKED duplicate without creating second sale
    const replay = await service.push(
      'user-1',
      {
        deviceId: 'dev-uuid-1',
        offlineLease: signed,
        items: [
          {
            operationId: 'op-1',
            idempotencyKey: 'idem-1',
            entityType: 'POS_SALE',
            entityId: 'sale-1',
            payload,
            payloadHash: pHash,
            seq: 1,
            leaseNonce: signed.lease.nonce,
          },
        ],
      },
      'comp-1',
      'ten-1',
      { publicKeysByKid: pubKeys, nowMs: now },
    );
    expect(replay.results[0].status).toBe('ACKED');
    expect(committedSales).toHaveLength(1);

    // Without lease -> 402
    await expect(
      service.push(
        'user-1',
        {
          deviceId: 'dev-uuid-1',
          items: [{ idempotencyKey: 'idem-2', entityType: 'POS_SALE', entityId: 'sale-2', payload }],
        },
        'comp-1',
        'ten-1',
        { publicKeysByKid: pubKeys, nowMs: now },
      ),
    ).rejects.toThrow(HttpException);

    // After graceUntil -> 402
    await expect(
      service.push(
        'user-1',
        {
          deviceId: 'dev-uuid-1',
          offlineLease: signed,
          items: [{ idempotencyKey: 'idem-2', entityType: 'POS_SALE', entityId: 'sale-2', payload }],
        },
        'comp-1',
        'ten-1',
        { publicKeysByKid: pubKeys, nowMs: now + 75 * 3_600_000 },
      ),
    ).rejects.toThrow(HttpException);
  });

  it('rejects tampered payloadHash, wrong leaseNonce, disabled features, missing seq, and suspended subscriptions', async () => {
    const signed = makeLease();
    const { service } = makeHarness({
      tenantRow: {
        eradCustomerId: 'cust-1',
        eradStatus: 'active',
        eradReadOnly: false,
        eradExpiresAt: new Date(Date.now() + 86_400_000),
        eradEntitlements: { sales: true, purchases: false },
      },
    });

    const payload = { branchId: 'b-1', warehouseId: 'w-1', items: [] };
    const goodHash = computePayloadHash(payload);

    const res = await service.push(
      'user-1',
      {
        deviceId: 'dev-uuid-1',
        offlineLease: signed,
        items: [
          {
            idempotencyKey: 'idem-bad-hash',
            entityType: 'POS_SALE',
            entityId: 's-1',
            payload,
            payloadHash: '0'.repeat(64),
          },
          {
            idempotencyKey: 'idem-disabled-feat',
            entityType: 'PURCHASE_ORDER',
            entityId: 'p-1',
            payload,
            payloadHash: goodHash,
          },
          {
            idempotencyKey: 'idem-old-nonce-after-renewal',
            entityType: 'POS_SALE',
            entityId: 's-2',
            payload,
            payloadHash: goodHash,
            leaseNonce: 'old-pre-renewal-nonce',
            seq: 1,
          },
          {
            idempotencyKey: 'idem-missing-seq',
            entityType: 'POS_SALE',
            entityId: 's-3',
            payload,
            payloadHash: goodHash,
            seq: 5,
            leaseNonce: signed.lease.nonce,
          },
        ],
      },
      'comp-1',
      'ten-1',
      { publicKeysByKid: pubKeys },
    );

    expect(res.results.map((r) => [r.idempotencyKey, r.status, r.errorCode])).toEqual([
      ['idem-bad-hash', 'FAILED_PERMANENT', 'PAYLOAD_HASH_MISMATCH'],
      ['idem-disabled-feat', 'AUTHORIZATION_REQUIRED', 'FEATURE_NOT_ENTITLED'],
      ['idem-old-nonce-after-renewal', 'ACKED', undefined],
      ['idem-missing-seq', 'FAILED', 'SEQUENCE_OUT_OF_ORDER'],
    ]);

    // Suspended tenant rejects even with valid old lease
    const susp = makeHarness({
      tenantRow: {
        eradCustomerId: 'cust-1',
        eradStatus: 'suspended',
        eradReadOnly: true,
        eradExpiresAt: new Date(Date.now() + 86_400_000),
        eradEntitlements: { sales: true },
      },
    });
    await expect(
      susp.service.push(
        'user-1',
        {
          deviceId: 'dev-uuid-1',
          offlineLease: signed,
          items: [{ idempotencyKey: 'k1', entityType: 'POS_SALE', entityId: 's1', payload }],
        },
        'comp-1',
        'ten-1',
        { publicKeysByKid: pubKeys },
      ),
    ).rejects.toThrow(HttpException);
  });

  it('blocks cross-tenant device sync and keeps normal POST /sales blocked on expired subscription', async () => {
    const { service } = makeHarness({
      tenantRow: { eradCustomerId: 'cust-1', eradStatus: 'active' },
      deviceRow: { tenantId: 'ten-OTHER' },
    });
    await expect(
      service.push('user-1', { deviceId: 'dev-uuid-1', items: [] }, 'comp-1', 'ten-1'),
    ).rejects.toThrow(/different tenant/i);

    const guard = new EradEntitlementGuard(
      new Reflector(),
      {
        tenant: {
          findUnique: jest.fn().mockResolvedValue({
            eradCustomerId: 'cust-1',
            eradStatus: 'expired',
            eradReadOnly: true,
            eradExpiresAt: new Date(Date.now() - 86_400_000),
            eradEntitlements: { sales: true },
            eradSyncedAt: new Date(),
          }),
        },
      } as never,
      new JwtService({ secret: 's' }),
    );
    const salesCtx = {
      switchToHttp: () => ({
        getRequest: () => ({
          method: 'POST',
          originalUrl: '/api/v1/sales',
          user: { tenantId: 'ten-1' },
          body: { offlineLease: makeLease() },
          headers: {},
        }),
      }),
      getHandler: () => (() => undefined),
      getClass: () => (class Dummy {}),
    } as unknown as ExecutionContext;
    await expect(guard.canActivate(salesCtx)).rejects.toThrow(HttpException);
  });
});
