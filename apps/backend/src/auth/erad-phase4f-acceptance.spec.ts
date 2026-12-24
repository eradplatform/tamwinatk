import * as crypto from 'crypto';
import { INestApplication } from '@nestjs/common';
import { Test } from '@nestjs/testing';
import { AppModule } from '../app.module';
import { PrismaService } from '../prisma/prisma.service';
import {
  ERAD_GATEWAY_AUDIENCE,
  ERAD_GATEWAY_ISSUER,
  ERAD_GATEWAY_PURPOSE,
  ERAD_SYNC_PURPOSE,
  ERAD_SYSTEM_SLUG,
} from './erad-exchange.service';
import {
  canonicalLeaseMessage,
  computeOperationHash,
  computePayloadHash,
  type EradOfflineLeasePayload,
} from '../sync/erad-offline-lease';

describe('Phase 4F — Multi-Customer, Subscription Lifecycle & Offline POS Acceptance', () => {
  let app: INestApplication;
  let prisma: PrismaService;
  let baseUrl: string;

  const gwKp = crypto.generateKeyPairSync('ed25519');
  const gwPriv = gwKp.privateKey.export({ type: 'pkcs8', format: 'pem' }).toString();
  const gwPub = gwKp.publicKey.export({ type: 'spki', format: 'pem' }).toString();
  const gwKid = 'p4f-gw-kid';

  const leaseKp = crypto.generateKeyPairSync('ed25519');
  const leasePriv = leaseKp.privateKey.export({ type: 'pkcs8', format: 'pem' }).toString();
  const leasePub = leaseKp.publicKey.export({ type: 'spki', format: 'pem' }).toString();
  const leaseKid = 'p4f-lease-kid';

  const prevGwEnv = process.env.ERAD_GATEWAY_PUBLIC_KEYS;
  const prevLeaseEnv = process.env.ERAD_OFFLINE_LEASE_PUBLIC_KEYS;

  const runId = crypto.randomBytes(4).toString('hex');
  const custA = `p4f-cust-a-${runId}`;
  const userA = `p4f-user-a-${runId}`;
  const custB = `p4f-cust-b-${runId}`;
  const userB = `p4f-user-b-${runId}`;
  const createdJtis: string[] = [];
  const createdIdemKeys: string[] = [];

  function signGateway(overrides: Record<string, unknown>): string {
    const nowSec = Math.floor(Date.now() / 1000);
    const jti = String(overrides.jti ?? `p4f-jti-${crypto.randomUUID()}`);
    createdJtis.push(jti);
    const claims = {
      iss: ERAD_GATEWAY_ISSUER,
      aud: ERAD_GATEWAY_AUDIENCE,
      sub: overrides.userId ?? userA,
      customerId: overrides.customerId ?? custA,
      appSlug: ERAD_SYSTEM_SLUG,
      userId: overrides.userId ?? userA,
      role: 'owner',
      subscriptionStatus: 'active',
      readOnly: false,
      expiresAt: new Date(Date.now() + 30 * 86_400_000).toISOString(),
      gracePeriodHours: 72,
      entitlements: { sales: true, inventory: true, reports_advanced: false },
      purpose: ERAD_GATEWAY_PURPOSE,
      snapshotAtMs: Date.now(),
      iat: nowSec,
      nbf: nowSec - 5,
      exp: nowSec + 300,
      jti,
      ...overrides,
    };
    const h = Buffer.from(JSON.stringify({ alg: 'EdDSA', typ: 'JWT', kid: gwKid })).toString('base64url');
    const p = Buffer.from(JSON.stringify(claims)).toString('base64url');
    const s = crypto.sign(null, Buffer.from(`${h}.${p}`), crypto.createPrivateKey(gwPriv)).toString('base64url');
    return `${h}.${p}.${s}`;
  }

  function signLease(overrides: Partial<EradOfflineLeasePayload> = {}) {
    const now = Date.now();
    const lease: EradOfflineLeasePayload = {
      leaseVersion: 1,
      kid: leaseKid,
      customerId: custA,
      subscriptionId: `sub-${runId}`,
      appSlug: 'grocery',
      deviceId: `erad-dev-${runId}`,
      status: 'active',
      entitlements: { sales: true, inventory: true, reports_advanced: false },
      issuedAt: now - 60_000,
      expiresAt: now + 3_600_000,
      gracePeriodHours: 72,
      graceUntil: now + 73 * 3_600_000,
      nonce: `nonce-${runId}`,
      ...overrides,
    };
    const signature = crypto
      .sign(null, Buffer.from(canonicalLeaseMessage(lease), 'utf8'), crypto.createPrivateKey(leasePriv))
      .toString('base64url');
    return { lease, signature };
  }

  beforeAll(async () => {
    process.env.ERAD_GATEWAY_PUBLIC_KEYS = JSON.stringify({ [gwKid]: gwPub });
    process.env.ERAD_OFFLINE_LEASE_PUBLIC_KEYS = JSON.stringify({ [leaseKid]: leasePub });

    const moduleRef = await Test.createTestingModule({
      imports: [AppModule],
    }).compile();

    app = moduleRef.createNestApplication();
    app.setGlobalPrefix('api/v1');
    await app.init();
    await app.listen(0, '127.0.0.1');
    baseUrl = (await app.getUrl()).replace('[::1]', '127.0.0.1');
    prisma = app.get(PrismaService);
  });

  afterAll(async () => {
    if (prevGwEnv === undefined) delete process.env.ERAD_GATEWAY_PUBLIC_KEYS;
    else process.env.ERAD_GATEWAY_PUBLIC_KEYS = prevGwEnv;
    if (prevLeaseEnv === undefined) delete process.env.ERAD_OFFLINE_LEASE_PUBLIC_KEYS;
    else process.env.ERAD_OFFLINE_LEASE_PUBLIC_KEYS = prevLeaseEnv;

    if (prisma) {
      await prisma.eradConsumedAssertion.deleteMany({ where: { jti: { in: createdJtis } } });
      await prisma.idempotencyKey.deleteMany({ where: { key: { in: createdIdemKeys } } });
      const tenants = await prisma.tenant.findMany({
        where: { eradCustomerId: { in: [custA, custB] } },
        select: { id: true },
      });
      const tIds = tenants.map((t) => t.id);
      if (tIds.length > 0) {
        const invIds = (
          await prisma.salesInvoice.findMany({
            where: { branch: { tenantId: { in: tIds } } },
            select: { id: true },
          })
        ).map((i) => i.id);
        await prisma.syncLog.deleteMany({ where: { device: { tenantId: { in: tIds } } } });
        await prisma.device.deleteMany({ where: { tenantId: { in: tIds } } });
        if (invIds.length > 0) {
          await prisma.salesPayment.deleteMany({ where: { salesInvoiceId: { in: invIds } } });
          await prisma.salesInvoiceItem.deleteMany({ where: { salesInvoiceId: { in: invIds } } });
          await prisma.salesInvoice.deleteMany({ where: { id: { in: invIds } } });
        }
        await prisma.stockMovement.deleteMany({ where: { product: { tenantId: { in: tIds } } } });
        await prisma.stockBalance.deleteMany({ where: { product: { tenantId: { in: tIds } } } });
        await prisma.product.deleteMany({ where: { tenantId: { in: tIds } } });
        await prisma.tenant.deleteMany({ where: { id: { in: tIds } } });
      }
    }
    if (app) await app.close();
  });

  it('passes full Customer A/B isolation, subscription lifecycle, real POS sale & inventory sync, grace, renewal recovery, and suspension override', async () => {
    const t0 = Date.now();
    // 1. Exchange Customer A & Customer B
    const exA = await fetch(`${baseUrl}/api/v1/auth/erad-exchange`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ assertion: signGateway({ customerId: custA, userId: userA, snapshotAtMs: t0 }) }),
    });
    expect(exA.status).toBe(201);
    const bodyA = (await exA.json()) as any;
    const tokenA = bodyA.accessToken as string;
    const tenantA = bodyA.user.tenantId as string;
    const branchA = bodyA.user.branchId as string;
    const companyA = bodyA.user.companyId as string;

    const exB = await fetch(`${baseUrl}/api/v1/auth/erad-exchange`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        assertion: signGateway({
          customerId: custB,
          userId: userB,
          entitlements: { sales: true, inventory: false, reports_advanced: true },
          snapshotAtMs: t0 + 10,
        }),
      }),
    });
    expect(exB.status).toBe(201);
    const bodyB = (await exB.json()) as any;
    const tokenB = bodyB.accessToken as string;
    const tenantB = bodyB.user.tenantId as string;
    expect(tenantB).not.toBe(tenantA);

    // 2. Seed real Product + StockBalance (qty 50) for Customer A
    const warehouseA = await prisma.warehouse.findFirstOrThrow({ where: { tenantId: tenantA } });
    const unitA = await prisma.unit.findFirstOrThrow({ where: { tenantId: tenantA } });
    const prodA = await prisma.product.create({
      data: {
        tenantId: tenantA,
        companyId: companyA,
        sku: `SKU-${runId}`,
        name: 'Test Rice 5kg',
        baseUnitId: unitA.id,
        costPrice: '20',
        salePrice: '30',
        taxRate: '0',
      },
    });
    await prisma.stockBalance.create({
      data: {
        warehouseId: warehouseA.id,
        productId: prodA.id,
        quantity: '50',
      },
    });

    // 3. Multi-customer isolation + entitlement checks
    const bProducts = await fetch(`${baseUrl}/api/v1/products`, {
      headers: { Authorization: `Bearer ${tokenB}` },
    });
    // Customer B has inventory: false -> 403!
    expect(bProducts.status).toBe(403);

    const bSpoof = await fetch(`${baseUrl}/api/v1/sales`, {
      headers: { Authorization: `Bearer ${tokenB}`, 'X-Tenant-Id': tenantA },
    });
    expect(bSpoof.status).toBe(403);

    const aReports = await fetch(`${baseUrl}/api/v1/reports/sales`, {
      headers: { Authorization: `Bearer ${tokenA}` },
    });
    expect(aReports.status).toBe(403);

    const aSwitchPlan = await fetch(`${baseUrl}/api/v1/tenants/subscription`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${tokenA}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ planCode: 'ENTERPRISE' }),
    });
    expect(aSwitchPlan.status).toBe(403);

    // 4. Register Device for Customer A
    const devReg = await fetch(`${baseUrl}/api/v1/devices/register`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${tokenA}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        branchId: branchA,
        deviceName: 'POS Counter 1',
        platform: 'ANDROID',
        eradDeviceId: `erad-dev-${runId}`,
      }),
    });
    expect(devReg.status).toBe(201);
    const devA = ((await devReg.json()) as any).id as string;

    // 5. Simulate expiry while offline (still within 72h graceUntil)
    await fetch(`${baseUrl}/api/v1/auth/erad-sync-entitlements`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        assertion: signGateway({
          customerId: custA,
          userId: userA,
          purpose: ERAD_SYNC_PURPOSE,
          subscriptionStatus: 'expired',
          readOnly: true,
          expiresAt: new Date(t0 - 3_600_000).toISOString(),
          snapshotAtMs: t0 + 100,
        }),
      }),
    });

    // Normal online POST /sales is blocked (402), GET /sales & /products/export remain 200
    const blockedSale = await fetch(`${baseUrl}/api/v1/sales`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${tokenA}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({}),
    });
    expect(blockedSale.status).toBe(402);
    expect((await fetch(`${baseUrl}/api/v1/products/export`, { headers: { Authorization: `Bearer ${tokenA}` } })).status).toBe(200);

    // 6. Offline POS sales queued with chained seq & prevOpHash, synced within graceUntil
    const graceLease = signLease({
      expiresAt: t0 - 3_600_000,
      graceUntil: t0 + 71 * 3_600_000,
      nonce: `grace-nonce-${runId}`,
    });
    const idem1 = `p4f-sale-1-${runId}`;
    const idem2 = `p4f-sale-2-${runId}`;
    createdIdemKeys.push(idem1, idem2);

    const payload1 = {
      branchId: branchA,
      warehouseId: warehouseA.id,
      items: [{ productId: prodA.id, unitId: unitA.id, quantity: '2', unitPrice: '30', discountAmount: '0' }],
      payments: [{ method: 'CASH', amount: '60' }],
    };
    const payload2 = {
      branchId: branchA,
      warehouseId: warehouseA.id,
      items: [{ productId: prodA.id, unitId: unitA.id, quantity: '3', unitPrice: '30', discountAmount: '0' }],
      payments: [{ method: 'CASH', amount: '90' }],
    };
    const pHash1 = computePayloadHash(payload1);
    const pHash2 = computePayloadHash(payload2);
    const opHash1 = computeOperationHash({
      operationId: 'op-1',
      entityType: 'POS_SALE',
      entityId: 's-1',
      idempotencyKey: idem1,
      payloadHash: pHash1,
      deviceId: `erad-dev-${runId}`,
      seq: 1,
      leaseNonce: graceLease.lease.nonce,
      prevOpHash: null,
      clientCreatedAt: new Date(t0).toISOString(),
    });
    const opHash2 = computeOperationHash({
      operationId: 'op-2',
      entityType: 'POS_SALE',
      entityId: 's-2',
      idempotencyKey: idem2,
      payloadHash: pHash2,
      deviceId: `erad-dev-${runId}`,
      seq: 2,
      leaseNonce: graceLease.lease.nonce,
      prevOpHash: opHash1,
      clientCreatedAt: new Date(t0 + 1).toISOString(),
    });

    const syncRes = await fetch(`${baseUrl}/api/v1/sync/push`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${tokenA}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        deviceId: devA,
        offlineLease: graceLease,
        items: [
          {
            operationId: 'op-1',
            idempotencyKey: idem1,
            entityType: 'POS_SALE',
            entityId: 's-1',
            payload: payload1,
            payloadHash: pHash1,
            opHash: opHash1,
            seq: 1,
            leaseNonce: graceLease.lease.nonce,
            clientCreatedAt: new Date(t0).toISOString(),
          },
          {
            operationId: 'op-2',
            idempotencyKey: idem2,
            entityType: 'POS_SALE',
            entityId: 's-2',
            payload: payload2,
            payloadHash: pHash2,
            opHash: opHash2,
            seq: 2,
            prevOpHash: opHash1,
            leaseNonce: graceLease.lease.nonce,
            clientCreatedAt: new Date(t0 + 1).toISOString(),
          },
        ],
      }),
    });
    expect(syncRes.status).toBe(201);
    const syncBody = (await syncRes.json()) as any;
    expect(syncBody.results.map((r: any) => r.status)).toEqual(['ACKED', 'ACKED']);

    // Verify real PostgreSQL sales count = 2 and StockBalance = 45 (50 - 2 - 3)
    expect(await prisma.salesInvoice.count({ where: { branchId: branchA } })).toBe(2);
    const balAfterSync = await prisma.stockBalance.findFirstOrThrow({
      where: { warehouseId: warehouseA.id, productId: prodA.id },
    });
    expect(Number(balAfterSync.quantity)).toBe(45);

    // 7. Duplicate sync request does NOT create extra sales or deduct stock
    const dupRes = await fetch(`${baseUrl}/api/v1/sync/push`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${tokenA}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        deviceId: devA,
        offlineLease: graceLease,
        items: [
          { operationId: 'op-1', idempotencyKey: idem1, entityType: 'POS_SALE', entityId: 's-1', payload: payload1, seq: 1 },
        ],
      }),
    });
    expect(dupRes.status).toBe(201);
    expect(await prisma.salesInvoice.count({ where: { branchId: branchA } })).toBe(2);
    expect(Number((await prisma.stockBalance.findFirstOrThrow({ where: { warehouseId: warehouseA.id, productId: prodA.id } })).quantity)).toBe(45);

    // 8. Tampered prevOpHash on seq 3 is rejected
    const badPrevRes = await fetch(`${baseUrl}/api/v1/sync/push`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${tokenA}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        deviceId: devA,
        offlineLease: graceLease,
        items: [
          {
            operationId: 'op-3',
            idempotencyKey: `p4f-bad-prev-${runId}`,
            entityType: 'POS_SALE',
            entityId: 's-3',
            payload: payload1,
            payloadHash: pHash1,
            seq: 3,
            prevOpHash: 'tampered-hash',
            leaseNonce: graceLease.lease.nonce,
          },
        ],
      }),
    });
    expect(badPrevRes.status).toBe(201);
    expect(((await badPrevRes.json()) as any).results[0].errorCode).toBe('PREV_OP_HASH_MISMATCH');

    // 9. Post-grace expiry rejects sync (402)
    const expiredGraceLease = signLease({
      expiresAt: t0 - 80 * 3_600_000,
      graceUntil: t0 - 8 * 3_600_000,
      nonce: `expired-nonce-${runId}`,
    });
    const postGraceRes = await fetch(`${baseUrl}/api/v1/sync/push`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${tokenA}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        deviceId: devA,
        offlineLease: expiredGraceLease,
        items: [{ idempotencyKey: `p4f-post-grace-${runId}`, entityType: 'POS_SALE', entityId: 's-4', payload: payload1 }],
      }),
    });
    expect(postGraceRes.status).toBe(402);

    // 10. Manual renewal restores active status + reconciles queued item even with old leaseNonce
    await fetch(`${baseUrl}/api/v1/auth/erad-sync-entitlements`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        assertion: signGateway({
          customerId: custA,
          userId: userA,
          purpose: ERAD_SYNC_PURPOSE,
          subscriptionStatus: 'active',
          readOnly: false,
          entitlements: { sales: true, inventory: true, reports_advanced: true },
          snapshotAtMs: t0 + 500,
        }),
      }),
    });

    const idem3 = `p4f-sale-3-${runId}`;
    createdIdemKeys.push(idem3);
    const recoverRes = await fetch(`${baseUrl}/api/v1/sync/push`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${tokenA}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        deviceId: devA,
        items: [
          {
            operationId: 'op-3-recover',
            idempotencyKey: idem3,
            entityType: 'POS_SALE',
            entityId: 's-3',
            payload: payload1,
            payloadHash: pHash1,
            seq: 3,
            prevOpHash: opHash2,
            leaseNonce: graceLease.lease.nonce,
          },
        ],
      }),
    });
    expect(recoverRes.status).toBe(201);
    expect(((await recoverRes.json()) as any).results[0].status).toBe('ACKED');
    expect(await prisma.salesInvoice.count({ where: { branchId: branchA } })).toBe(3);

    // 11. Suspended subscription overrides old valid lease
    await fetch(`${baseUrl}/api/v1/auth/erad-sync-entitlements`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        assertion: signGateway({
          customerId: custA,
          userId: userA,
          purpose: ERAD_SYNC_PURPOSE,
          subscriptionStatus: 'suspended',
          readOnly: true,
          snapshotAtMs: t0 + 1000,
        }),
      }),
    });
    const suspSync = await fetch(`${baseUrl}/api/v1/sync/push`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${tokenA}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        deviceId: devA,
        offlineLease: graceLease,
        items: [{ idempotencyKey: `p4f-susp-${runId}`, entityType: 'POS_SALE', entityId: 's-5', payload: payload1 }],
      }),
    });
    expect(suspSync.status).toBe(402);
  });
});
