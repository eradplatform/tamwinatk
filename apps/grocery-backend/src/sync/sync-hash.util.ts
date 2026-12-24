import * as crypto from 'crypto';

/**
 * Deterministic canonical JSON serializer (sorted object keys, no extra whitespace).
 */
export function canonicalJsonStringify(value: unknown): string {
  if (value === null || typeof value !== 'object') {
    return JSON.stringify(value);
  }
  if (Array.isArray(value)) {
    return `[${value.map((v) => canonicalJsonStringify(v)).join(',')}]`;
  }
  const obj = value as Record<string, unknown>;
  const keys = Object.keys(obj)
    .filter((k) => obj[k] !== undefined)
    .sort();
  return `{${keys.map((k) => `${JSON.stringify(k)}:${canonicalJsonStringify(obj[k])}`).join(',')}}`;
}

export function computePayloadHash(payload: unknown): string {
  return crypto.createHash('sha256').update(canonicalJsonStringify(payload)).digest('hex');
}

export function computeOperationHash(params: {
  operationId?: string;
  idempotencyKey?: string;
  deviceId?: string;
  entityType: string;
  entityId?: string;
  operation?: string;
  seq: number;
  payloadHash: string;
  prevOpHash: string | null;
  leaseNonce?: string | null;
  clientCreatedAt?: string;
}): string {
  const id = params.operationId ?? params.idempotencyKey ?? '';
  const input = `${id}|${params.entityType}|${params.operation}|${params.seq}|${params.payloadHash}|${params.prevOpHash ?? 'GENESIS'}`;
  return crypto.createHash('sha256').update(input).digest('hex');
}
