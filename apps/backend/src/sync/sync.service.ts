import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  HttpException,
  HttpStatus,
  Injectable,
  NotFoundException,
  Optional,
} from '@nestjs/common';
import { OperatingMode } from '@prisma/client';
import { CustomersService } from '../customers/customers.service';
import { InventoryService } from '../inventory/inventory.service';
import { PrismaService } from '../prisma/prisma.service';
import { SalesService } from '../sales/sales.service';
import { TenantsService } from '../tenants/tenants.service';
import {
  CreateDeletedKeyDto,
  HybridIngestDto,
  RegisterDeviceDto,
  ResolveConflictDto,
  SyncPushDto,
} from './dto/sync.dto';
import {
  computeOperationHash,
  computePayloadHash,
  type EradOfflineLeasePayload,
  syncEntityToEradFeature,
  verifyEradOfflineLease,
} from './erad-offline-lease';

export const PERMANENT_ERROR_CODES = new Set([
  'INVALID_PRODUCT',
  'INSUFFICIENT_STOCK',
  'INSUFFICIENT_BATCH_STOCK',
  'CREDIT_LIMIT_EXCEEDED',
  'BALANCE_FROZEN',
  'VALIDATION_ERROR',
  'DELETED_KEY',
  'SHIFT_CLOSED',
  'ACCOUNTING_PERIOD_CLOSED',
]);

export interface SyncPushItemResult {
  idempotencyKey: string;
  status: 'ACKED' | 'FAILED' | 'FAILED_PERMANENT' | 'AUTHORIZATION_REQUIRED';
  serverId?: string;
  duplicate?: boolean;
  errorCode?: string;
  error?: string;
  conflictId?: string;
}

/**
 * Service implementing the Offline-First & Hybrid Cloud-Local Synchronization Engine:
 * device registration with quota check, DeletedKey tombstone verification, idempotent replay,
 * permanent-error SyncConflict quarantine + manual resolution, and hybrid InboxEvent deduplication.
 */
@Injectable()
export class SyncService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly salesService: SalesService,
    @Optional() private readonly customersService?: CustomersService,
    @Optional() private readonly tenantsService?: TenantsService,
    @Optional() private readonly inventoryService?: InventoryService,
  ) {}

  private extractErrorInfo(err: any): {
    errorCode: string;
    message: string;
    isPermanent: boolean;
  } {
    const resp = err?.getResponse?.() ?? err?.response;
    let errorCode = typeof resp === 'object' && resp?.errorCode ? String(resp.errorCode) : '';
    const rawMessage =
      typeof resp === 'object' && resp?.message
        ? Array.isArray(resp.message)
          ? resp.message.join(', ')
          : String(resp.message)
        : String(err?.message ?? 'Sync error');

    if (!errorCode) {
      const prefixMatch = /^([A-Z0-9_]{3,}):/.exec(rawMessage);
      if (prefixMatch) {
        errorCode = prefixMatch[1];
      } else if (err instanceof BadRequestException || err instanceof ConflictException) {
        errorCode = 'VALIDATION_ERROR';
      } else {
        errorCode = 'TRANSIENT_ERROR';
      }
    }

    const isPermanent =
      PERMANENT_ERROR_CODES.has(errorCode) ||
      err instanceof BadRequestException ||
      err instanceof ConflictException ||
      err instanceof NotFoundException;

    return { errorCode, message: rawMessage, isPermanent };
  }

  private async executeMutation(
    userId: string,
    companyId: string | undefined,
    deviceId: string,
    item: { idempotencyKey: string; entityType: string; entityId: string; payload: Record<string, any> },
  ): Promise<any> {
    if (item.entityType === 'POS_SALE') {
      const sale = await this.salesService.createSale(userId, {
        ...(item.payload as any),
        idempotencyKey: item.idempotencyKey,
        deviceId,
      });
      return { id: sale.id, invoiceNumber: sale.invoiceNumber };
    }

    if (item.entityType === 'STOCK_ADJUSTMENT' && this.inventoryService) {
      if (!companyId) {
        throw new BadRequestException('VALIDATION_ERROR: company is required for stock adjustment');
      }
      const productId = String(item.payload.productId ?? item.entityId);

      // Reject products and warehouses outside the pushing device company
      const [product, warehouse] = await Promise.all([
        this.prisma.product.findFirst({
          where: { id: productId, companyId },
          select: { id: true },
        }),
        this.prisma.warehouse.findFirst({
          where: { id: String(item.payload.warehouseId), branch: { companyId } },
          select: { id: true },
        }),
      ]);
      if (!product) {
        throw new BadRequestException('INVALID_PRODUCT: product not found for company');
      }
      if (!warehouse) {
        throw new BadRequestException('INVALID_WAREHOUSE: warehouse not found for company');
      }

      const movement = await this.inventoryService.adjustStock(userId, {
        ...(item.payload as any),
        productId,
      });
      return { id: (movement as any)?.id ?? productId, accepted: true };
    }

    if (
      (item.entityType === 'CUSTOMER_PAYMENT' || item.entityType === 'CUSTOMER_TXN') &&
      this.customersService
    ) {
      const targetCompanyId = companyId ?? item.payload.companyId;
      const customerId = item.payload.customerId ?? item.entityId;
      const txn = await this.customersService.recordPayment(targetCompanyId, userId, customerId, {
        amount: String(item.payload.amount),
        referenceNo: item.payload.referenceNo,
        notes: item.payload.notes,
      });
      return { id: (txn as any)?.id ?? customerId, accepted: true };
    }

    if (item.entityType === 'LOYALTY_EARN' && this.customersService) {
      const targetCompanyId = companyId ?? item.payload.companyId;
      const customerId = item.payload.customerId ?? item.entityId;
      await this.customersService.earnLoyaltyPoints(targetCompanyId, userId, customerId, {
        points: String(item.payload.points),
        notes: item.payload.notes,
      });
      return { id: customerId, accepted: true };
    }

    if (item.entityType === 'LOYALTY_REDEEM' && this.customersService) {
      const targetCompanyId = companyId ?? item.payload.companyId;
      const customerId = item.payload.customerId ?? item.entityId;
      await this.customersService.redeemLoyaltyPoints(targetCompanyId, userId, customerId, {
        points: String(item.payload.points),
        notes: item.payload.notes,
      });
      return { id: customerId, accepted: true };
    }

    return { id: item.entityId, accepted: true };
  }

  /**
   * Lists registered devices scoped to the authenticated company.
   */
  listDevices(companyId: string) {
    return this.prisma.device.findMany({
      where: { companyId },
      orderBy: { registeredAt: 'desc' },
    });
  }

  /**
   * Registers a new client terminal under a company and branch after checking subscription device quota.
   */
  async registerDevice(companyId: string, dto: RegisterDeviceDto, tenantId?: string | null) {
    const company = await this.prisma.company?.findUnique({ where: { id: companyId } });
    const resolvedTenantId = tenantId ?? company?.tenantId ?? null;
    if (this.tenantsService && resolvedTenantId) {
      await this.tenantsService.assertQuota(resolvedTenantId, 'devices');
    }

    return this.prisma.device.create({
      data: {
        tenantId: resolvedTenantId,
        companyId,
        branchId: dto.branchId,
        deviceName: dto.deviceName,
        platform: dto.platform,
        operatingMode: dto.operatingMode ?? OperatingMode.CLOUD,
        eradDeviceId: dto.eradDeviceId ?? null,
      },
    });
  }

  /**
   * Lists recent synchronization log batches for the company.
   */
  listSyncLogs(companyId: string, limit = 50) {
    return this.prisma.syncLog.findMany({
      where: { device: { companyId } },
      include: { device: { select: { id: true, deviceName: true, platform: true } } },
      orderBy: { createdAt: 'desc' },
      take: limit,
    });
  }

  /**
   * Processes a batch of offline outbox items idempotently with DeletedKey tombstones
   * and permanent-error quarantine into SyncConflict.
   */
  async push(
    userId: string,
    dto: SyncPushDto,
    companyId?: string,
    tenantId?: string | null,
    opts?: { publicKeysByKid?: Record<string, string>; nowMs?: number },
  ) {
    const results: SyncPushItemResult[] = [];
    let resolvedCompanyId = companyId;
    let resolvedTenantId = tenantId ?? null;
    let deviceRecord: {
      id: string;
      companyId: string;
      tenantId: string | null;
      eradDeviceId?: string | null;
      lastAcceptedSeq?: number;
      lastAcceptedOpHash?: string | null;
    } | null = null;

    if (this.prisma.device?.findUnique) {
      deviceRecord = await this.prisma.device.findUnique({
        where: { id: dto.deviceId },
        select: {
          id: true,
          companyId: true,
          tenantId: true,
          eradDeviceId: true,
          lastAcceptedSeq: true,
          lastAcceptedOpHash: true,
        },
      });
      if (deviceRecord) {
        if (resolvedTenantId && deviceRecord.tenantId && deviceRecord.tenantId !== resolvedTenantId) {
          throw new ForbiddenException({
            errorCode: 'TENANT_ISOLATION_VIOLATION',
            message: 'Device belongs to a different tenant',
          });
        }
        if (resolvedCompanyId && deviceRecord.companyId !== resolvedCompanyId) {
          throw new ForbiddenException({
            errorCode: 'TENANT_ISOLATION_VIOLATION',
            message: 'Device belongs to a different company',
          });
        }
        resolvedCompanyId = resolvedCompanyId ?? deviceRecord.companyId;
        resolvedTenantId = resolvedTenantId ?? deviceRecord.tenantId ?? null;
      }
    }

    let eradTenant: {
      eradCustomerId: string | null;
      eradStatus: string | null;
      eradReadOnly: boolean;
      eradExpiresAt: Date | null;
      eradEntitlements: unknown;
    } | null = null;

    let verifiedLease: EradOfflineLeasePayload | null = null;
    let isExpired = false;
    const nowMs = opts?.nowMs ?? Date.now();

    if (resolvedTenantId && this.prisma.tenant?.findUnique) {
      eradTenant = await this.prisma.tenant.findUnique({
        where: { id: resolvedTenantId },
        select: {
          eradCustomerId: true,
          eradStatus: true,
          eradReadOnly: true,
          eradExpiresAt: true,
          eradEntitlements: true,
        },
      });
    }

    if (eradTenant?.eradCustomerId) {
      if (eradTenant.eradStatus === 'suspended' || eradTenant.eradStatus === 'cancelled') {
        throw new HttpException(
          {
            errorCode: 'SUBSCRIPTION_SUSPENDED',
            message: 'ERAD subscription is suspended or cancelled.',
          },
          HttpStatus.PAYMENT_REQUIRED,
        );
      }

      isExpired =
        eradTenant.eradReadOnly ||
        eradTenant.eradStatus === 'expired' ||
        (eradTenant.eradExpiresAt !== null && eradTenant.eradExpiresAt.getTime() <= nowMs);

      if (dto.offlineLease) {
        const expectedDevId = deviceRecord?.eradDeviceId ?? dto.deviceId;
        const ver = verifyEradOfflineLease({
          lease: dto.offlineLease.lease as EradOfflineLeasePayload,
          signature: dto.offlineLease.signature,
          publicKeysByKid: opts?.publicKeysByKid,
          expectedCustomerId: eradTenant.eradCustomerId,
          expectedAppSlug: 'grocery',
          expectedDeviceId: expectedDevId,
          nowMs,
        });
        if (!ver.valid) {
          throw new HttpException(
            {
              errorCode: ver.reason ?? 'OFFLINE_LEASE_INVALID',
              message: `Offline lease rejected: ${ver.reason ?? 'INVALID'}`,
            },
            HttpStatus.PAYMENT_REQUIRED,
          );
        }
        verifiedLease = dto.offlineLease.lease as EradOfflineLeasePayload;
      } else if (isExpired) {
        throw new HttpException(
          {
            errorCode: 'SUBSCRIPTION_EXPIRED_READONLY',
            message: 'Subscription expired and no valid offline lease was provided.',
          },
          HttpStatus.PAYMENT_REQUIRED,
        );
      }
    }

    const orderedItems = [...dto.items].sort((a, b) => (a.seq ?? 0) - (b.seq ?? 0));

    for (const item of orderedItems) {
      // 1. Check DeletedKey tombstone so deleted offline keys are never resurrected
      if (resolvedCompanyId && this.prisma.deletedKey?.findUnique) {
        const tombstone = await this.prisma.deletedKey.findUnique({
          where: {
            companyId_key: { companyId: resolvedCompanyId, key: item.idempotencyKey },
          },
        });
        if (tombstone) {
          let conflictId: string | undefined;
          if (this.prisma.syncConflict?.create) {
            const conflict = await this.prisma.syncConflict.create({
              data: {
                tenantId: resolvedTenantId,
                companyId: resolvedCompanyId,
                deviceId: dto.deviceId,
                idempotencyKey: item.idempotencyKey,
                entityType: item.entityType,
                entityId: item.entityId,
                errorCode: 'DELETED_KEY',
                errorMessage: `Key "${item.idempotencyKey}" was previously deleted (${tombstone.reason ?? 'tombstoned'})`,
                payloadJson: item.payload,
              },
            });
            conflictId = conflict.id;
          }
          results.push({
            idempotencyKey: item.idempotencyKey,
            status: 'FAILED_PERMANENT',
            errorCode: 'DELETED_KEY',
            error: `Key "${item.idempotencyKey}" was deleted on server`,
            ...(conflictId ? { conflictId } : {}),
          });
          continue;
        }
      }

      // 2. Check IdempotencyKey cache BEFORE sequence checks for safe replay
      const cached = await this.prisma.idempotencyKey.findUnique({
        where: { key: item.idempotencyKey },
      });
      if (cached) {
        results.push({
          idempotencyKey: item.idempotencyKey,
          status: 'ACKED',
          serverId: (cached.response as any)?.id,
        });
        continue;
      }

      // 3. Recompute payload hash and verify against client-supplied hash (never trust client hash alone)
      const computedPayloadHash = computePayloadHash(item.payload ?? {});
      if (item.payloadHash && item.payloadHash !== computedPayloadHash) {
        results.push({
          idempotencyKey: item.idempotencyKey,
          status: 'FAILED_PERMANENT',
          errorCode: 'PAYLOAD_HASH_MISMATCH',
          error: 'Operation payload hash does not match canonical payload',
        });
        continue;
      }

      // 4. Enforce ERAD per-operation feature entitlement (server entitlements AND lease entitlements)
      if (eradTenant?.eradCustomerId) {
        const featureKey = syncEntityToEradFeature(item.entityType);
        const serverEnt = (eradTenant.eradEntitlements ?? {}) as Record<string, unknown>;
        const leaseEnt = verifiedLease?.entitlements;
        const allowedOnServer = serverEnt[featureKey] === true;
        const allowedOnLease = leaseEnt ? leaseEnt[featureKey] === true : true;
        if (!allowedOnServer || !allowedOnLease) {
          results.push({
            idempotencyKey: item.idempotencyKey,
            status: 'AUTHORIZATION_REQUIRED',
            errorCode: 'FEATURE_NOT_ENTITLED',
            error: `Feature "${featureKey}" is not enabled for this subscription`,
          });
          continue;
        }
        if (isExpired && verifiedLease && item.leaseNonce && item.leaseNonce !== verifiedLease.nonce) {
          results.push({
            idempotencyKey: item.idempotencyKey,
            status: 'AUTHORIZATION_REQUIRED',
            errorCode: 'LEASE_NONCE_MISMATCH',
            error: 'Operation leaseNonce does not match the attached signed lease',
          });
          continue;
        }
      }

      // 5. Enforce atomic monotonic sequence & prevOpHash chain when envelope sequence is supplied
      if (typeof item.seq === 'number' && item.seq > 0 && deviceRecord && this.prisma.device?.updateMany) {
        const expectedPrevSeq = item.seq - 1;
        if ((deviceRecord.lastAcceptedSeq ?? 0) !== expectedPrevSeq) {
          results.push({
            idempotencyKey: item.idempotencyKey,
            status: 'FAILED',
            errorCode: 'SEQUENCE_OUT_OF_ORDER',
            error: `Expected sequence ${(deviceRecord.lastAcceptedSeq ?? 0) + 1}, got ${item.seq}`,
          });
          continue;
        }
        if (
          deviceRecord.lastAcceptedOpHash &&
          (item.prevOpHash ?? null) !== deviceRecord.lastAcceptedOpHash
        ) {
          results.push({
            idempotencyKey: item.idempotencyKey,
            status: 'FAILED',
            errorCode: 'PREV_OP_HASH_MISMATCH',
            error: `Expected prevOpHash ${deviceRecord.lastAcceptedOpHash}, got ${item.prevOpHash}`,
          });
          continue;
        }

        const nextOpHash =
          item.opHash ||
          computeOperationHash({
            operationId: item.operationId ?? item.idempotencyKey,
            entityType: item.entityType,
            entityId: item.entityId,
            idempotencyKey: item.idempotencyKey,
            payloadHash: computedPayloadHash,
            deviceId: deviceRecord.eradDeviceId ?? dto.deviceId,
            seq: item.seq,
            leaseNonce: item.leaseNonce ?? null,
            prevOpHash: item.prevOpHash ?? deviceRecord.lastAcceptedOpHash ?? null,
            clientCreatedAt: item.clientCreatedAt ?? '',
          });

        const claim = await this.prisma.device.updateMany({
          where: { id: dto.deviceId, lastAcceptedSeq: expectedPrevSeq },
          data: { lastAcceptedSeq: item.seq, lastAcceptedOpHash: nextOpHash },
        });
        if (claim.count !== 1) {
          results.push({
            idempotencyKey: item.idempotencyKey,
            status: 'FAILED',
            errorCode: 'SEQUENCE_OUT_OF_ORDER',
            error: `Expected sequence ${expectedPrevSeq + 1}, got ${item.seq}`,
          });
          continue;
        }
        deviceRecord.lastAcceptedSeq = item.seq;
        deviceRecord.lastAcceptedOpHash = nextOpHash;
      }

      // 6. Execute mutation & store idempotency response or quarantine permanent errors
      try {
        const response = await this.executeMutation(userId, resolvedCompanyId, dto.deviceId, item);
        await this.prisma.idempotencyKey.create({
          data: { key: item.idempotencyKey, response },
        });
        results.push({
          idempotencyKey: item.idempotencyKey,
          status: 'ACKED',
          serverId: response.id,
        });
      } catch (err: any) {
        const info = this.extractErrorInfo(err);
        if (info.isPermanent && resolvedCompanyId && this.prisma.syncConflict?.create) {
          const conflict = await this.prisma.syncConflict.create({
            data: {
              tenantId: resolvedTenantId,
              companyId: resolvedCompanyId,
              deviceId: dto.deviceId,
              idempotencyKey: item.idempotencyKey,
              entityType: item.entityType,
              entityId: item.entityId,
              errorCode: info.errorCode,
              errorMessage: info.message,
              payloadJson: item.payload,
            },
          });
          results.push({
            idempotencyKey: item.idempotencyKey,
            status: 'FAILED_PERMANENT',
            errorCode: info.errorCode,
            error: info.message,
            conflictId: conflict.id,
          });
        } else {
          results.push({
            idempotencyKey: item.idempotencyKey,
            status: info.isPermanent ? 'FAILED_PERMANENT' : 'FAILED',
            error: info.message,
            ...(info.isPermanent ? { errorCode: info.errorCode } : {}),
          });
        }
      }
    }

    const failedCount = results.filter((r) => r.status !== 'ACKED').length;
    await this.prisma.syncLog.create({
      data: {
        deviceId: dto.deviceId,
        direction: 'PUSH',
        itemCount: dto.items.length,
        status: failedCount === 0 ? 'SUCCESS' : failedCount === dto.items.length ? 'FAILED' : 'PARTIAL',
      },
    });

    await this.prisma.device.update({
      where: { id: dto.deviceId },
      data: { lastSyncAt: new Date() },
    });

    return { serverTimestamp: new Date().toISOString(), results };
  }

  /**
   * Pulls incremental master data, stock balances, active batches, and DeletedKey tombstones.
   */
  async pull(companyId: string, deviceId: string, since?: string) {
    const sinceDate = since ? new Date(since) : new Date(0);

    const [products, categories, customers, promotions, stockBalances, batches, deletedKeys] =
      await Promise.all([
        this.prisma.product.findMany({
          where: { companyId, updatedAt: { gt: sinceDate } },
          include: { barcodes: true, conversions: true },
        }),
        this.prisma.category.findMany({
          where: { companyId, updatedAt: { gt: sinceDate } },
        }),
        this.prisma.customer.findMany({
          where: { companyId, updatedAt: { gt: sinceDate } },
        }),
        this.prisma.promotion.findMany({
          where: { companyId, updatedAt: { gt: sinceDate } },
        }),
        this.prisma.stockBalance.findMany({
          where: { updatedAt: { gt: sinceDate }, product: { companyId } },
        }),
        this.prisma.batch.findMany({
          where: { updatedAt: { gt: sinceDate }, product: { companyId } },
        }),
        this.prisma.deletedKey.findMany({
          where: { companyId, deletedAt: { gt: sinceDate } },
        }),
      ]);

    const itemCount =
      products.length +
      categories.length +
      customers.length +
      promotions.length +
      stockBalances.length +
      batches.length +
      deletedKeys.length;

    await this.prisma.syncLog.create({
      data: {
        deviceId,
        direction: 'PULL',
        itemCount,
        status: 'SUCCESS',
      },
    });

    await this.prisma.device.update({
      where: { id: deviceId },
      data: { lastSyncAt: new Date() },
    });

    // Soft-deleted products and DeletedKey rows are returned as explicit tombstones
    // so clients can delete local rows instead of resurrecting them.
    const tombstones = [
      ...products
        .filter((product) => product.deletedAt !== null)
        .map((product) => ({
          entityType: 'PRODUCT',
          entityId: product.id,
          deletedAt: product.deletedAt,
        })),
      ...deletedKeys.map((key) => ({
        entityType: 'DELETED_KEY',
        entityId: key.key,
        deletedAt: key.deletedAt,
      })),
    ];

    // The cursor never moves backwards: it is the newest row timestamp, floored by
    // the previous cursor, so a pull with no new rows keeps the client in place.
    const timestamps = [sinceDate.getTime()];
    for (const row of [
      ...products,
      ...categories,
      ...customers,
      ...promotions,
      ...stockBalances,
      ...batches,
    ]) {
      if (row.updatedAt) timestamps.push(new Date(row.updatedAt).getTime());
    }
    for (const key of deletedKeys) {
      if (key.deletedAt) timestamps.push(new Date(key.deletedAt).getTime());
    }

    return {
      cursor: new Date(Math.max(...timestamps)).toISOString(),
      deltas: {
        products,
        categories,
        customers,
        promotions,
        stockBalances,
        batches,
        deletedKeys,
        tombstones,
      },
    };
  }

  /**
   * Lists sync conflicts for manager review, optionally filtered by status.
   */
  listConflicts(companyId: string, status?: string) {
    return this.prisma.syncConflict.findMany({
      where: { companyId, ...(status ? { status } : {}) },
      orderBy: { createdAt: 'desc' },
    });
  }

  /**
   * Resolves an open SyncConflict via RETRY, ACCEPT_SERVER, or DISCARD (+ DeletedKey tombstone).
   */
  async resolveConflict(
    companyId: string,
    tenantId: string | null | undefined,
    actorUserId: string,
    conflictId: string,
    dto: ResolveConflictDto,
  ) {
    const conflict = await this.prisma.syncConflict.findFirst({
      where: { id: conflictId, companyId },
    });
    if (!conflict) {
      throw new NotFoundException('Sync conflict not found');
    }
    if (conflict.status !== 'OPEN') {
      throw new BadRequestException('Sync conflict is already resolved');
    }

    if (dto.action === 'RETRY') {
      const response = await this.executeMutation(
        actorUserId,
        companyId,
        conflict.deviceId ?? conflict.id,
        {
          idempotencyKey: conflict.idempotencyKey,
          entityType: conflict.entityType,
          entityId: conflict.entityId,
          payload: conflict.payloadJson as Record<string, any>,
        },
      );
      await this.prisma.idempotencyKey.upsert({
        where: { key: conflict.idempotencyKey },
        update: { response },
        create: { key: conflict.idempotencyKey, response },
      });
      return this.prisma.syncConflict.update({
        where: { id: conflict.id },
        data: {
          status: 'RETRIED',
          resolutionNotes: dto.notes ?? 'Retried manually and succeeded',
          resolvedBy: actorUserId,
          resolvedAt: new Date(),
        },
      });
    }

    if (dto.action === 'ACCEPT_SERVER') {
      return this.prisma.syncConflict.update({
        where: { id: conflict.id },
        data: {
          status: 'ACCEPTED_SERVER',
          resolutionNotes: dto.notes ?? 'Accepted authoritative server state',
          resolvedBy: actorUserId,
          resolvedAt: new Date(),
        },
      });
    }

    // DISCARD -> record DeletedKey tombstone so client retries stop resurrecting the item
    return this.prisma.$transaction(async (tx) => {
      await tx.deletedKey.upsert({
        where: { companyId_key: { companyId, key: conflict.idempotencyKey } },
        update: { reason: dto.notes ?? 'Conflict discarded' },
        create: {
          tenantId: tenantId ?? conflict.tenantId ?? null,
          companyId,
          key: conflict.idempotencyKey,
          entityType: conflict.entityType,
          reason: dto.notes ?? 'Conflict discarded',
          deletedBy: actorUserId,
        },
      });

      return tx.syncConflict.update({
        where: { id: conflict.id },
        data: {
          status: 'DISCARDED',
          resolutionNotes: dto.notes ?? 'Discarded and tombstoned',
          resolvedBy: actorUserId,
          resolvedAt: new Date(),
        },
      });
    });
  }

  /**
   * Explicitly tombstones a key in DeletedKey to prevent offline resurrection.
   */
  recordDeletedKey(
    companyId: string,
    tenantId: string | null | undefined,
    actorUserId: string,
    dto: CreateDeletedKeyDto,
  ) {
    return this.prisma.deletedKey.upsert({
      where: { companyId_key: { companyId, key: dto.key } },
      update: { reason: dto.reason ?? null },
      create: {
        tenantId: tenantId ?? null,
        companyId,
        key: dto.key,
        entityType: dto.entityType,
        reason: dto.reason ?? null,
        deletedBy: actorUserId,
      },
    });
  }

  /**
   * Ingests hybrid branch/cloud replication events using InboxEvent exact-once deduplication.
   */
  async ingestHybridEvents(
    companyId: string,
    tenantId: string | null | undefined,
    dto: HybridIngestDto,
  ) {
    const results: Array<{ eventId: string; status: 'APPLIED' | 'DUPLICATE_IGNORED' }> = [];

    for (const evt of dto.events) {
      const existing = await this.prisma.inboxEvent.findUnique({ where: { id: evt.id } });
      if (existing) {
        results.push({ eventId: evt.id, status: 'DUPLICATE_IGNORED' });
        continue;
      }

      await this.prisma.inboxEvent.create({
        data: {
          id: evt.id,
          tenantId: tenantId ?? null,
          companyId,
          sourceNodeId: dto.sourceNodeId,
          aggregateType: evt.aggregateType,
          eventType: evt.eventType,
          resultStatus: 'APPLIED',
        },
      });
      results.push({ eventId: evt.id, status: 'APPLIED' });
    }

    return { sourceNodeId: dto.sourceNodeId, results };
  }
}
