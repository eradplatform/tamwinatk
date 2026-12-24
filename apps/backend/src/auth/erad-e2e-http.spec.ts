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

describe('ERAD <-> Grocery Full HTTP E2E (PC1 Local)', () => {
  let app: INestApplication;
  let prisma: PrismaService;
  let baseUrl: string;

  const kp = crypto.generateKeyPairSync('ed25519');
  const priv = kp.privateKey.export({ type: 'pkcs8', format: 'pem' }).toString();
  const pub = kp.publicKey.export({ type: 'spki', format: 'pem' }).toString();
  const kid = 'e2e-gw-kid';
  const prevKeysEnv = process.env.ERAD_GATEWAY_PUBLIC_KEYS;

  const runId = crypto.randomBytes(4).toString('hex');
  const cust1 = `e2e-cust-1-${runId}`;
  const user1 = `e2e-user-1-${runId}`;
  const cust2 = `e2e-cust-2-${runId}`;
  const user2 = `e2e-user-2-${runId}`;
  const createdJtis: string[] = [];

  function signAssertion(overrides: Record<string, unknown>): string {
    const nowSec = Math.floor(Date.now() / 1000);
    const jti = String(overrides.jti ?? `e2e-jti-${crypto.randomUUID()}`);
    createdJtis.push(jti);
    const claims = {
      iss: ERAD_GATEWAY_ISSUER,
      aud: ERAD_GATEWAY_AUDIENCE,
      sub: overrides.userId ?? user1,
      customerId: overrides.customerId ?? cust1,
      appSlug: ERAD_SYSTEM_SLUG,
      userId: overrides.userId ?? user1,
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
    const h = Buffer.from(JSON.stringify({ alg: 'EdDSA', typ: 'JWT', kid })).toString('base64url');
    const p = Buffer.from(JSON.stringify(claims)).toString('base64url');
    const s = crypto.sign(null, Buffer.from(`${h}.${p}`), crypto.createPrivateKey(priv)).toString('base64url');
    return `${h}.${p}.${s}`;
  }

  beforeAll(async () => {
    process.env.ERAD_GATEWAY_PUBLIC_KEYS = JSON.stringify({ [kid]: pub });
    const moduleRef = await Test.createTestingModule({
      imports: [AppModule],
    }).compile();

    app = moduleRef.createNestApplication();
    app.setGlobalPrefix('api/v1');
    await app.init();
    await app.listen(0, '127.0.0.1');
    baseUrl = (await app.getUrl()).replace('[::1]', '127.0.0.1');
    prisma = app.get(PrismaService);
  }, 30000);

  afterAll(async () => {
    if (prevKeysEnv === undefined) {
      delete process.env.ERAD_GATEWAY_PUBLIC_KEYS;
    } else {
      process.env.ERAD_GATEWAY_PUBLIC_KEYS = prevKeysEnv;
    }
    if (prisma) {
      await prisma.eradConsumedAssertion.deleteMany({ where: { jti: { in: createdJtis } } });
      await prisma.tenant.deleteMany({ where: { eradCustomerId: { in: [cust1, cust2] } } });
    }
    if (app) await app.close();
  });

  it('verifies exchange, dashboard, GET/write entitlements, expiry read-only, renewal sync, stale rejection, logout, and cross-customer isolation over HTTP', async () => {
    const t0 = Date.now();
    // 1-4. Exchange for Customer 1
    const ex1 = await fetch(`${baseUrl}/api/v1/auth/erad-exchange`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        assertion: signAssertion({ customerId: cust1, userId: user1, snapshotAtMs: t0 }),
      }),
    });
    expect(ex1.status).toBe(201);
    const body1 = (await ex1.json()) as any;
    const token1 = body1.accessToken as string;
    const tenant1 = body1.user.tenantId as string;
    expect(token1).toBeTruthy();
    expect(tenant1).toBeTruthy();

    // 5. Dashboard loads
    const dash = await fetch(`${baseUrl}/api/v1/dashboard/summary`, {
      headers: { Authorization: `Bearer ${token1}` },
    });
    expect(dash.status).toBe(200);

    // 6. Entitled GET /sales works; disabled GET /reports/sales is 403
    const salesRead = await fetch(`${baseUrl}/api/v1/sales`, {
      headers: { Authorization: `Bearer ${token1}` },
    });
    expect(salesRead.status).toBe(200);

    const reportsRead = await fetch(`${baseUrl}/api/v1/reports/sales`, {
      headers: { Authorization: `Bearer ${token1}` },
    });
    expect(reportsRead.status).toBe(403);

    // 7. Expired subscription sync -> read-only & export allowed, writes 402
    const expSync = await fetch(`${baseUrl}/api/v1/auth/erad-sync-entitlements`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        assertion: signAssertion({
          customerId: cust1,
          userId: user1,
          purpose: ERAD_SYNC_PURPOSE,
          subscriptionStatus: 'expired',
          readOnly: true,
          expiresAt: new Date(Date.now() - 86_400_000).toISOString(),
          snapshotAtMs: t0 + 1000,
        }),
      }),
    });
    expect(expSync.status).toBe(201);

    const expSalesRead = await fetch(`${baseUrl}/api/v1/sales`, {
      headers: { Authorization: `Bearer ${token1}` },
    });
    expect(expSalesRead.status).toBe(200);

    const expExport = await fetch(`${baseUrl}/api/v1/products/export`, {
      headers: { Authorization: `Bearer ${token1}` },
    });
    expect(expExport.status).toBe(200);

    const expSalesWrite = await fetch(`${baseUrl}/api/v1/sales`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${token1}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({}),
    });
    expect(expSalesWrite.status).toBe(402);

    // 8. Manual renewal sync -> restores active + enables reports_advanced
    const renewSync = await fetch(`${baseUrl}/api/v1/auth/erad-sync-entitlements`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        assertion: signAssertion({
          customerId: cust1,
          userId: user1,
          purpose: ERAD_SYNC_PURPOSE,
          subscriptionStatus: 'active',
          readOnly: false,
          entitlements: { sales: true, inventory: true, reports_advanced: true },
          snapshotAtMs: t0 + 2000,
        }),
      }),
    });
    expect(renewSync.status).toBe(201);

    const renewedReports = await fetch(`${baseUrl}/api/v1/reports/sales`, {
      headers: { Authorization: `Bearer ${token1}` },
    });
    expect(renewedReports.status).toBe(200);

    // 9. Out-of-order older snapshot is rejected with 409
    const staleSync = await fetch(`${baseUrl}/api/v1/auth/erad-sync-entitlements`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        assertion: signAssertion({
          customerId: cust1,
          userId: user1,
          purpose: ERAD_SYNC_PURPOSE,
          subscriptionStatus: 'expired',
          readOnly: true,
          snapshotAtMs: t0 + 500,
        }),
      }),
    });
    expect(staleSync.status).toBe(409);

    // 10. Customer 2 isolated tenant + X-Tenant-Id spoofing blocked
    const ex2 = await fetch(`${baseUrl}/api/v1/auth/erad-exchange`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        assertion: signAssertion({ customerId: cust2, userId: user2, snapshotAtMs: t0 + 3000 }),
      }),
    });
    expect(ex2.status).toBe(201);
    const body2 = (await ex2.json()) as any;
    const token2 = body2.accessToken as string;
    const tenant2 = body2.user.tenantId as string;
    expect(tenant2).not.toBe(tenant1);

    const crossTenant = await fetch(`${baseUrl}/api/v1/sales`, {
      headers: { Authorization: `Bearer ${token2}`, 'X-Tenant-Id': tenant1 },
    });
    expect(crossTenant.status).toBe(403);

    // 11. Logout clears/revokes Customer 1 session
    const logoutRes = await fetch(`${baseUrl}/api/v1/auth/logout`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${token1}` },
    });
    expect([200, 201]).toContain(logoutRes.status);
  });
});
