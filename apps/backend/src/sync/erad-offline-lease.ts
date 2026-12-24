import * as crypto from 'crypto';

export const ERAD_LEASE_DOMAIN = 'erad-offline-lease-v1';
export const CURRENT_LEASE_VERSION = 1;
const CLOCK_SKEW_TOLERANCE_MS = 60_000;

export interface EradOfflineLeasePayload {
  leaseVersion: number;
  kid: string;
  customerId: string;
  subscriptionId: string;
  appSlug: string;
  deviceId: string;
  status: string;
  entitlements: Record<string, boolean>;
  issuedAt: number;
  expiresAt: number | null;
  gracePeriodHours: number;
  graceUntil: number | null;
  nonce: string;
}

export interface SignedOfflineLeaseInput {
  lease: EradOfflineLeasePayload;
  signature: string;
}

export interface LeaseVerificationResult {
  valid: boolean;
  inGrace: boolean;
  readOnly: boolean;
  reason?: string;
}

/**
 * Deterministic canonical JSON encoder matching Dart `canonicalJsonEncode` 1:1.
 */
export function canonicalJsonEncode(value: unknown): string {
  if (value === null || typeof value === 'boolean' || typeof value === 'string') {
    return JSON.stringify(value);
  }
  if (typeof value === 'number') {
    if (!Number.isFinite(value)) return 'null';
    return JSON.stringify(value);
  }
  if (Array.isArray(value)) {
    return `[${value.map((v) => canonicalJsonEncode(v)).join(',')}]`;
  }
  if (typeof value === 'object') {
    const rec = value as Record<string, unknown>;
    const keys = Object.keys(rec).sort();
    const parts = keys.map((k) => `${JSON.stringify(k)}:${canonicalJsonEncode(rec[k])}`);
    return `{${parts.join(',')}}`;
  }
  return JSON.stringify(String(value));
}

export function sha256Hex(input: string): string {
  return crypto.createHash('sha256').update(input, 'utf8').digest('hex');
}

export function computePayloadHash(payload: Record<string, unknown>): string {
  return sha256Hex(canonicalJsonEncode(payload));
}

export function computeOperationHash(input: {
  operationId: string;
  entityType: string;
  entityId: string;
  idempotencyKey: string;
  payloadHash: string;
  deviceId: string;
  seq: number;
  leaseNonce: string | null;
  prevOpHash: string | null;
  clientCreatedAt: string;
}): string {
  return sha256Hex(
    canonicalJsonEncode({
      operationId: input.operationId,
      entityType: input.entityType,
      entityId: input.entityId,
      idempotencyKey: input.idempotencyKey,
      payloadHash: input.payloadHash,
      deviceId: input.deviceId,
      seq: input.seq,
      leaseNonce: input.leaseNonce,
      prevOpHash: input.prevOpHash,
      clientCreatedAt: input.clientCreatedAt,
    }),
  );
}

function normalisePem(raw: string): string {
  const unescaped = raw.includes('\\n') ? raw.replace(/\\n/g, '\n') : raw;
  return unescaped.endsWith('\n') ? unescaped : `${unescaped}\n`;
}

export function canonicalLeaseMessage(lease: EradOfflineLeasePayload): string {
  const sortedEntitlements = Object.keys(lease.entitlements ?? {})
    .sort()
    .reduce<Record<string, boolean>>((acc, key) => {
      acc[key] = lease.entitlements[key] === true;
      return acc;
    }, {});

  const payload = JSON.stringify({
    leaseVersion: lease.leaseVersion,
    kid: lease.kid,
    customerId: lease.customerId,
    subscriptionId: lease.subscriptionId,
    appSlug: lease.appSlug,
    deviceId: lease.deviceId,
    status: lease.status,
    entitlements: sortedEntitlements,
    issuedAt: lease.issuedAt,
    expiresAt: lease.expiresAt,
    gracePeriodHours: lease.gracePeriodHours,
    graceUntil: lease.graceUntil,
    nonce: lease.nonce,
  });
  return `${ERAD_LEASE_DOMAIN}:${payload}`;
}

export function getLeasePublicKeyByKid(
  kid: string,
  overrideKeys?: Record<string, string>,
): string | null {
  const cleanKid = kid.trim();
  if (!cleanKid) return null;
  if (overrideKeys) {
    const k = overrideKeys[cleanKid];
    return k ? normalisePem(k) : null;
  }
  const raw = process.env.ERAD_OFFLINE_LEASE_PUBLIC_KEYS?.trim();
  if (!raw) return null;
  try {
    const parsed = JSON.parse(raw) as Record<string, string>;
    const val = parsed[cleanKid];
    return typeof val === 'string' && val.trim() ? normalisePem(val) : null;
  } catch {
    return null;
  }
}

export function verifyEradOfflineLease(input: {
  lease: EradOfflineLeasePayload;
  signature: string;
  publicKeysByKid?: Record<string, string>;
  expectedCustomerId?: string;
  expectedSubscriptionId?: string;
  expectedAppSlug?: string;
  expectedDeviceId?: string;
  nowMs?: number;
}): LeaseVerificationResult {
  const { lease } = input;
  if (!lease || lease.leaseVersion !== CURRENT_LEASE_VERSION) {
    return { valid: false, inGrace: false, readOnly: true, reason: 'UNSUPPORTED_VERSION' };
  }

  if (
    (input.expectedCustomerId && lease.customerId !== input.expectedCustomerId) ||
    (input.expectedSubscriptionId && lease.subscriptionId !== input.expectedSubscriptionId) ||
    lease.appSlug !== (input.expectedAppSlug ?? 'grocery') ||
    (input.expectedDeviceId && lease.deviceId !== input.expectedDeviceId)
  ) {
    return { valid: false, inGrace: false, readOnly: true, reason: 'MISMATCHED_BINDING' };
  }

  const pubPem = getLeasePublicKeyByKid(lease.kid ?? '', input.publicKeysByKid);
  if (!pubPem) {
    return { valid: false, inGrace: false, readOnly: true, reason: 'MISSING_PUBLIC_KEY' };
  }

  try {
    const pubKey = crypto.createPublicKey(pubPem);
    const sigBytes = Buffer.from(input.signature, 'base64url');
    if (pubKey.asymmetricKeyType !== 'ed25519' || sigBytes.length !== 64) {
      return { valid: false, inGrace: false, readOnly: true, reason: 'INVALID_KEY_OR_SIGNATURE' };
    }
    const ok = crypto.verify(
      null,
      Buffer.from(canonicalLeaseMessage(lease), 'utf8'),
      pubKey,
      sigBytes,
    );
    if (!ok) {
      return { valid: false, inGrace: false, readOnly: true, reason: 'INVALID_KEY_OR_SIGNATURE' };
    }
  } catch {
    return { valid: false, inGrace: false, readOnly: true, reason: 'INVALID_KEY_OR_SIGNATURE' };
  }

  const now = input.nowMs ?? Date.now();
  if (lease.issuedAt > now + CLOCK_SKEW_TOLERANCE_MS) {
    return { valid: false, inGrace: false, readOnly: true, reason: 'LEASE_NOT_YET_VALID' };
  }

  if (lease.status === 'suspended' || lease.status === 'cancelled') {
    return { valid: false, inGrace: false, readOnly: true, reason: 'SUSPENDED' };
  }

  if (lease.expiresAt === null || now <= lease.expiresAt) {
    return { valid: true, inGrace: false, readOnly: false };
  }

  if (lease.graceUntil !== null && now <= lease.graceUntil) {
    return { valid: true, inGrace: true, readOnly: false };
  }

  return { valid: false, inGrace: false, readOnly: true, reason: 'GRACE_EXPIRED_READONLY' };
}

/**
 * Maps Grocery SyncOutbox entityType to canonical ERAD feature key.
 * Unknown entity types fail closed (`'__unknown__'`).
 */
export function syncEntityToEradFeature(entityType: string): string {
  const norm = entityType.trim().toUpperCase();
  if (
    norm === 'POS_SALE' ||
    norm === 'SALE_RETURN' ||
    norm === 'CUSTOMER_PAYMENT' ||
    norm === 'CUSTOMER_TXN' ||
    norm === 'LOYALTY_EARN' ||
    norm === 'LOYALTY_REDEEM' ||
    norm.startsWith('CASH_SHIFT')
  ) {
    return 'sales';
  }
  if (
    norm.startsWith('PURCHASE') ||
    norm.startsWith('SUPPLIER') ||
    norm.startsWith('EXPENSE') ||
    norm.startsWith('JOURNAL')
  ) {
    return 'purchases';
  }
  if (
    norm.startsWith('PRODUCT') ||
    norm.startsWith('INVENTORY') ||
    norm.startsWith('STOCKTAKE')
  ) {
    return 'inventory';
  }
  if (norm.startsWith('REPORT')) {
    return 'reports_advanced';
  }
  if (norm.startsWith('EMPLOYEE') || norm.startsWith('USER') || norm.startsWith('ATTENDANCE')) {
    return 'employees';
  }
  if (norm.startsWith('BRANCH') || norm.startsWith('WAREHOUSE')) {
    return 'multi_branch';
  }
  return '__unknown__';
}
