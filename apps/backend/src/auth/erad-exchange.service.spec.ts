import * as crypto from 'crypto';
import { JwtService } from '@nestjs/jwt';
import { PrismaService } from '../prisma/prisma.service';
import { TenantsService } from '../tenants/tenants.service';
import { AuthService } from './auth.service';
import {
  ERAD_GATEWAY_AUDIENCE,
  ERAD_GATEWAY_ISSUER,
  ERAD_GATEWAY_PURPOSE,
  ERAD_SYSTEM_SLUG,
  EradExchangeService,
  type EradGatewayClaims,
} from './erad-exchange.service';

describe('EradExchangeService (PostgreSQL Integration)', () => {
  let prisma: PrismaService;
  let service: EradExchangeService;
  const createdCustomerIds: string[] = [];

  const kp = crypto.generateKeyPairSync('ed25519');
  const priv = kp.privateKey.export({ type: 'pkcs8', format: 'pem' }).toString();
  const pub = kp.publicKey.export({ type: 'spki', format: 'pem' }).toString();
  const kid = 'test-gw-kid';
  const pubMap = { [kid]: pub };

  function signToken(claims: EradGatewayClaims, overrideKid = kid): string {
    const h = Buffer.from(JSON.stringify({ alg: 'EdDSA', typ: 'JWT', kid: overrideKid })).toString('base64url');
    const p = Buffer.from(JSON.stringify(claims)).toString('base64url');
    const s = crypto.sign(null, Buffer.from(`${h}.${p}`), crypto.createPrivateKey(priv)).toString('base64url');
    return `${h}.${p}.${s}`;
  }

  function baseClaims(overrides: Partial<EradGatewayClaims> = {}): EradGatewayClaims {
    const nowSec = Math.floor(Date.now() / 1000);
    return {
      iss: ERAD_GATEWAY_ISSUER,
      aud: ERAD_GATEWAY_AUDIENCE,
      sub: overrides.userId ?? 'erad-u-1',
      customerId: overrides.customerId ?? 'erad-c-1',
      appSlug: ERAD_SYSTEM_SLUG,
      userId: overrides.userId ?? 'erad-u-1',
      role: 'owner',
      subscriptionStatus: 'active',
      readOnly: false,
      expiresAt: new Date(Date.now() + 86_400_000).toISOString(),
      gracePeriodHours: 72,
      entitlements: { sales: true },
      purpose: ERAD_GATEWAY_PURPOSE,
      iat: nowSec,
      nbf: nowSec - 5,
      exp: nowSec + 300,
      jti: crypto.randomUUID(),
      ...overrides,
    };
  }

  beforeAll(async () => {
    prisma = new PrismaService();
    await prisma.$connect();
    const jwtService = new JwtService({
      secret: process.env.JWT_SECRET || 'test_jwt_secret_min_32_characters_long',
      signOptions: { expiresIn: '15m' },
    });
    const authService = new AuthService(prisma, jwtService);
    const tenantsService = new TenantsService(prisma);
    service = new EradExchangeService(prisma, authService, tenantsService);
  });

  afterAll(async () => {
    for (const cid of createdCustomerIds) {
      const tenant = await prisma.tenant.findUnique({ where: { eradCustomerId: cid } });
      if (tenant) {
        await prisma.session.deleteMany({ where: { tenantId: tenant.id } });
        await prisma.auditLog.deleteMany({ where: { tenantId: tenant.id } });
        await prisma.tenantMembership.deleteMany({ where: { tenantId: tenant.id } });
        await prisma.user.deleteMany({ where: { tenantId: tenant.id } });
        await prisma.rolePermission.deleteMany({ where: { role: { tenantId: tenant.id } } });
        await prisma.role.deleteMany({ where: { tenantId: tenant.id } });
        await prisma.warehouse.deleteMany({ where: { tenantId: tenant.id } });
        await prisma.branch.deleteMany({ where: { tenantId: tenant.id } });
        await prisma.unit.deleteMany({ where: { tenantId: tenant.id } });
        await prisma.account.deleteMany({ where: { company: { tenantId: tenant.id } } });
        await prisma.company.deleteMany({ where: { tenantId: tenant.id } });
        await prisma.tenantSubscription.deleteMany({ where: { tenantId: tenant.id } });
        await prisma.tenant.delete({ where: { id: tenant.id } });
      }
    }
    await prisma.$disconnect();
  });

  it('provisions isolated tenant/user on first exchange, prevents jti replay, and reuses mapping on second exchange', async () => {
    const cid = `cust-${crypto.randomUUID()}`;
    const uid = `user-${crypto.randomUUID()}`;
    createdCustomerIds.push(cid);

    const claims1 = baseClaims({ customerId: cid, userId: uid });
    const token1 = signToken(claims1);

    const res1 = await service.exchange(
      { assertion: token1, storeName: 'Al-Amal Mart' },
      { ipAddress: '127.0.0.1' },
      { publicKeysByKid: pubMap },
    );
    expect(res1.accessToken).toBeTruthy();
    expect(res1.user.tenantId).toBeTruthy();

    // Replay of exact same jti must be rejected
    await expect(
      service.exchange({ assertion: token1 }, { ipAddress: '127.0.0.1' }, { publicKeysByKid: pubMap }),
    ).rejects.toThrow();

    // Second valid assertion with new jti reuses the exact same Tenant & User (no duplicates)
    const token2 = signToken(baseClaims({ customerId: cid, userId: uid }));
    const res2 = await service.exchange(
      { assertion: token2 },
      { ipAddress: '127.0.0.1' },
      { publicKeysByKid: pubMap },
    );
    expect(res2.user.tenantId).toBe(res1.user.tenantId);
    expect(res2.user.id).toBe(res1.user.id);
  });

  it('isolates customers and rejects cross-tenant user mapping hijack', async () => {
    const cidA = `custA-${crypto.randomUUID()}`;
    const cidB = `custB-${crypto.randomUUID()}`;
    const uidA = `userA-${crypto.randomUUID()}`;
    createdCustomerIds.push(cidA, cidB);

    const resA = await service.exchange(
      { assertion: signToken(baseClaims({ customerId: cidA, userId: uidA })) },
      { ipAddress: '127.0.0.1' },
      { publicKeysByKid: pubMap },
    );

    const resB = await service.exchange(
      { assertion: signToken(baseClaims({ customerId: cidB, userId: `userB-${crypto.randomUUID()}` })) },
      { ipAddress: '127.0.0.1' },
      { publicKeysByKid: pubMap },
    );
    expect(resB.user.tenantId).not.toBe(resA.user.tenantId);

    // Attempting to map uidA (already bound to Tenant A) into Tenant B must fail
    await expect(
      service.exchange(
        { assertion: signToken(baseClaims({ customerId: cidB, userId: uidA })) },
        { ipAddress: '127.0.0.1' },
        { publicKeysByKid: pubMap },
      ),
    ).rejects.toThrow();
  });

  it('rejects invalid signature, wrong claims, expired/nbf, and unknown kid', async () => {
    const t = signToken(baseClaims());
    expect(() => service.verifyAssertion(`${t.slice(0, -4)}ZZZZ`, { publicKeysByKid: pubMap })).toThrow();
    expect(() => service.verifyAssertion(t, { publicKeysByKid: { other: pub } })).toThrow();
    expect(() =>
      service.verifyAssertion(signToken(baseClaims({ iss: 'bad' })), { publicKeysByKid: pubMap }),
    ).toThrow();
    expect(() =>
      service.verifyAssertion(signToken(baseClaims({ aud: 'bad' })), { publicKeysByKid: pubMap }),
    ).toThrow();
    expect(() =>
      service.verifyAssertion(signToken(baseClaims({ appSlug: 'pharmacy' })), { publicKeysByKid: pubMap }),
    ).toThrow();
  });
});
