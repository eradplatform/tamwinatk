import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../sync/canonical_json.dart';
import 'connection/connection.dart';

// Generated Drift database implementation produced by build_runner
part 'app_database.g.dart';

/// Local offline cache of product catalog items, prices, barcodes, and stock snapshots.
class LocalProducts extends Table {
  /// Server-assigned product UUID
  TextColumn get id => text()();
  /// Owning company UUID
  TextColumn get companyId => text()();
  /// Unique product SKU
  TextColumn get sku => text()();
  /// English product display name
  TextColumn get name => text()();
  /// Optional Arabic product display name
  TextColumn get nameAr => text().nullable()();
  /// Primary scanned barcode value
  TextColumn get barcode => text().nullable()();
  /// Retail selling price stored as exact Decimal string
  TextColumn get salePrice => text()();
  /// Cost price stored as exact Decimal string
  TextColumn get costPrice => text()();
  /// Tax rate percentage stored as exact Decimal string
  TextColumn get taxRate => text().withDefault(const Constant('0'))();
  /// Cached warehouse stock quantity
  RealColumn get stockQty => real().withDefault(const Constant(0))();
  /// Optimistic concurrency version counter
  IntColumn get version => integer().withDefault(const Constant(1))();
  /// Last server update timestamp for incremental delta pulls
  DateTimeColumn get updatedAt => dateTime()();

  /// Primary key constraint on product UUID
  @override
  Set<Column> get primaryKey => {id};
}

/// Local offline persistence table for POS sales invoices and held carts.
class LocalSalesInvoices extends Table {
  /// Client-generated invoice UUID
  TextColumn get id => text()();
  /// Branch UUID where sale occurred
  TextColumn get branchId => text()();
  /// Warehouse UUID from which stock is deducted
  TextColumn get warehouseId => text()();
  /// Human-readable POS receipt number
  TextColumn get invoiceNumber => text()();
  /// Pre-discount, pre-tax subtotal stored as Decimal string
  TextColumn get subtotal => text()();
  /// Total discount amount stored as Decimal string
  TextColumn get discountAmount => text()();
  /// Total tax amount stored as Decimal string
  TextColumn get taxAmount => text()();
  /// Grand invoice total stored as Decimal string
  TextColumn get totalAmount => text()();
  /// Paid tender total stored as Decimal string
  TextColumn get paidAmount => text()();
  /// True when transaction is parked as a held cart
  BoolColumn get isHeld => boolean().withDefault(const Constant(false))();
  /// Unique idempotency UUID preventing duplicate server syncs
  TextColumn get idempotencyKey => text()();
  /// Local transaction creation timestamp
  DateTimeColumn get createdAt => dateTime()();

  /// Primary key constraint on invoice UUID
  @override
  Set<Column> get primaryKey => {id};
}

/// Durable local outbox queue holding offline mutations until acknowledged by the backend.
class SyncOutbox extends Table {
  /// Unique outbox entry UUID
  TextColumn get id => text()();
  /// Idempotency UUID sent to /sync/push
  TextColumn get idempotencyKey => text()();
  /// Mutated entity type (e.g., POS_SALE, CASH_SHIFT_CLOSE)
  TextColumn get entityType => text()();
  /// Target entity UUID
  TextColumn get entityId => text()();
  /// Canonical JSON payload snapshot
  TextColumn get payload => text()();
  /// Queue status: PENDING, IN_FLIGHT, ACKED, FAILED, FAILED_PERMANENT, AUTHORIZATION_REQUIRED
  TextColumn get status => text().withDefault(const Constant('PENDING'))();
  /// Number of failed sync attempts for exponential backoff
  IntColumn get retryCount => integer().withDefault(const Constant(0))();
  /// Scheduled timestamp for next automatic retry
  DateTimeColumn get nextRetryAt => dateTime().nullable()();
  /// Stable installation device ID bound to this operation
  TextColumn get deviceId => text().withDefault(const Constant(''))();
  /// ERAD offline lease nonce under which this operation was queued
  TextColumn get leaseNonce => text().nullable()();
  /// Monotonic per-device sequence number
  IntColumn get seq => integer().withDefault(const Constant(0))();
  /// Hash of the immediately preceding queued operation
  TextColumn get prevOpHash => text().nullable()();
  /// Deterministic SHA-256 hash of canonicalized payload
  TextColumn get payloadHash => text().withDefault(const Constant(''))();
  /// Deterministic SHA-256 hash of the full operation envelope
  TextColumn get opHash => text().withDefault(const Constant(''))();
  /// Last server error code (e.g., SUBSCRIPTION_EXPIRED_READONLY)
  TextColumn get lastErrorCode => text().nullable()();
  /// Last human-readable error message
  TextColumn get lastError => text().nullable()();
  /// Timestamp when mutation was queued locally
  DateTimeColumn get createdAt => dateTime()();

  /// Primary key constraint on outbox entry UUID
  @override
  Set<Column> get primaryKey => {id};
}

/// Persisted per-installation device identity, monotonic sequence state, and cached ERAD lease.
class LocalSyncState extends Table {
  TextColumn get id => text()();
  TextColumn get installationDeviceId => text()();
  IntColumn get nextSeq => integer().withDefault(const Constant(1))();
  TextColumn get lastOpHash => text().nullable()();
  TextColumn get signedLeaseJson => text().nullable()();
  TextColumn get publicKeysJson => text().nullable()();
  IntColumn get lastSeenServerTimeMs => integer().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Cross-platform Drift database (SQLite on Desktop/Mobile, Wasm/IndexedDB on Web).
@DriftDatabase(tables: [LocalProducts, LocalSalesInvoices, SyncOutbox, LocalSyncState])
class AppDatabase extends _$AppDatabase {
  /// Constructs AppDatabase using a platform-specific QueryExecutor.
  AppDatabase(super.e);

  /// Current Drift schema version for migrations.
  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) => m.createAll(),
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            await m.addColumn(syncOutbox, syncOutbox.deviceId);
            await m.addColumn(syncOutbox, syncOutbox.leaseNonce);
            await m.addColumn(syncOutbox, syncOutbox.seq);
            await m.addColumn(syncOutbox, syncOutbox.prevOpHash);
            await m.addColumn(syncOutbox, syncOutbox.payloadHash);
            await m.addColumn(syncOutbox, syncOutbox.opHash);
            await m.addColumn(syncOutbox, syncOutbox.lastErrorCode);
            await m.addColumn(syncOutbox, syncOutbox.lastError);
            await m.createTable(localSyncState);
          }
        },
      );

  /// Fetches up to [limit] queued PENDING outbox entries ordered oldest first (FIFO).
  Future<List<SyncOutboxData>> getPendingOutbox({int limit = 50}) {
    // Query SyncOutbox filtered by PENDING status in creation order
    return (select(syncOutbox)
          ..where((t) => t.status.equals('PENDING'))
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)])
          ..limit(limit))
        .get();
  }

  /// Counts all outbox entries that have not yet been acknowledged.
  Future<int> countPendingOutbox() async {
    final rows = await (select(syncOutbox)
          ..where((t) => t.status.isIn(['PENDING', 'CONFLICT', 'FAILED', 'AUTHORIZATION_REQUIRED'])))
        .get();
    return rows.length;
  }

  /// Fetches every outbox row still waiting for a server ACK in sequence/FIFO order.
  Future<List<SyncOutboxData>> getUnacknowledgedOutbox() {
    return (select(syncOutbox)
          ..where((t) => t.status.isIn([
                'PENDING',
                'FAILED',
                'FAILED_PERMANENT',
                'IN_FLIGHT',
                'AUTHORIZATION_REQUIRED',
              ]))
          ..orderBy([(t) => OrderingTerm.asc(t.seq), (t) => OrderingTerm.asc(t.createdAt)]))
        .get();
  }

  /// Retrieves or atomically initializes the installation's persistent sync state.
  Future<LocalSyncStateData> getOrInitSyncState(String Function() idGenerator) async {
    return transaction(() async {
      final existing = await (select(localSyncState)..where((t) => t.id.equals('default'))).getSingleOrNull();
      if (existing != null) return existing;
      final created = LocalSyncStateCompanion.insert(
        id: 'default',
        installationDeviceId: idGenerator(),
      );
      await into(localSyncState).insert(created);
      return (select(localSyncState)..where((t) => t.id.equals('default'))).getSingle();
    });
  }

  /// Persists the signed offline lease, public key map, and server timestamp.
  Future<void> saveSignedLeaseAndKeys({
    required String signedLeaseJson,
    required String publicKeysJson,
    required int serverTimeMs,
  }) async {
    await (update(localSyncState)..where((t) => t.id.equals('default'))).write(
      LocalSyncStateCompanion(
        signedLeaseJson: Value(signedLeaseJson),
        publicKeysJson: Value(publicKeysJson),
        lastSeenServerTimeMs: Value(serverTimeMs),
      ),
    );
  }

  /// Atomically reserves the next monotonic sequence number, chains `prevOpHash`,
  /// computes canonical `payloadHash` & `opHash`, and inserts the outbox entry.
  Future<SyncOutboxData> enqueueOutboxWithEnvelope({
    required String id,
    required String idempotencyKey,
    required String entityType,
    required String entityId,
    required Map<String, dynamic> payload,
    required DateTime createdAt,
    required String Function() deviceIdFallbackGenerator,
    String? leaseNonce,
  }) async {
    return transaction(() async {
      var st = await (select(localSyncState)..where((t) => t.id.equals('default'))).getSingleOrNull();
      if (st == null) {
        await into(localSyncState).insert(
          LocalSyncStateCompanion.insert(
            id: 'default',
            installationDeviceId: deviceIdFallbackGenerator(),
          ),
        );
        st = await (select(localSyncState)..where((t) => t.id.equals('default'))).getSingle();
      }

      final seq = st.nextSeq;
      final prevOpHash = st.lastOpHash;
      final payloadHash = computePayloadHash(payload);
      final createdIso = createdAt.toUtc().toIso8601String();
      final opHash = computeOperationHash(
        operationId: id,
        entityType: entityType,
        entityId: entityId,
        idempotencyKey: idempotencyKey,
        payloadHash: payloadHash,
        deviceId: st.installationDeviceId,
        seq: seq,
        leaseNonce: leaseNonce,
        prevOpHash: prevOpHash,
        clientCreatedAt: createdIso,
      );

      await into(syncOutbox).insert(
        SyncOutboxCompanion.insert(
          id: id,
          idempotencyKey: idempotencyKey,
          entityType: entityType,
          entityId: entityId,
          payload: canonicalJsonEncode(payload),
          deviceId: Value(st.installationDeviceId),
          leaseNonce: Value(leaseNonce),
          seq: Value(seq),
          prevOpHash: Value(prevOpHash),
          payloadHash: Value(payloadHash),
          opHash: Value(opHash),
          createdAt: createdAt,
        ),
      );

      await (update(localSyncState)..where((t) => t.id.equals('default'))).write(
        LocalSyncStateCompanion(
          nextSeq: Value(seq + 1),
          lastOpHash: Value(opHash),
        ),
      );

      return (select(syncOutbox)..where((t) => t.id.equals(id))).getSingle();
    });
  }

  /// Persists one queued mutation so it survives an app restart.
  Future<void> insertOutboxItem({
    required String id,
    required String idempotencyKey,
    required String entityType,
    required String entityId,
    required Map<String, dynamic> payload,
    required DateTime createdAt,
  }) {
    return into(syncOutbox).insert(
      SyncOutboxCompanion.insert(
        id: id,
        idempotencyKey: idempotencyKey,
        entityType: entityType,
        entityId: entityId,
        payload: canonicalJsonEncode(payload),
        payloadHash: Value(computePayloadHash(payload)),
        createdAt: createdAt,
      ),
    );
  }

  /// Updates the queue status and retry schedule of one outbox row.
  Future<void> markOutboxItem(
    String id, {
    required String status,
    int? retryCount,
    DateTime? nextRetryAt,
    String? lastErrorCode,
    String? lastError,
  }) {
    return (update(syncOutbox)..where((t) => t.id.equals(id))).write(
      SyncOutboxCompanion(
        status: Value(status),
        retryCount: retryCount == null ? const Value.absent() : Value(retryCount),
        nextRetryAt: Value(nextRetryAt),
        lastErrorCode: lastErrorCode == null ? const Value.absent() : Value(lastErrorCode),
        lastError: lastError == null ? const Value.absent() : Value(lastError),
      ),
    );
  }

  /// Deletes one acknowledged outbox row.
  Future<void> deleteOutboxItem(String id) {
    // Remove the row once the server acknowledged it
    return (delete(syncOutbox)..where((t) => t.id.equals(id))).go();
  }
}

/// Global provider exposing the single platform Drift database instance.
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  // Open the platform connection lazily and close it when the scope is disposed
  final database = AppDatabase(openConnection());
  ref.onDispose(database.close);
  return database;
});
