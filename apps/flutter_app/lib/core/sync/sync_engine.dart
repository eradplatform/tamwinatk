import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../database/app_database.dart';
import '../licensing/signed_license_service.dart';
import '../network/dio_client.dart';
import '../network/offline_local_db_interceptor.dart';
import 'erad_offline_lease.dart';
import 'supabase_sync_service.dart';

/// Connectivity and active synchronization state for the offline-first sync engine.
enum SyncConnectionState { online, offline, syncing }

/// Single local offline mutation queued for replay against `/sync/push`.
class OfflineOutboxItem {
  final String id;
  final String idempotencyKey;
  final String entityType;
  final String entityId;
  final Map<String, dynamic> payload;
  final String status; // PENDING | FAILED | FAILED_PERMANENT | AUTHORIZATION_REQUIRED | ACKED
  final int retryCount;
  final DateTime? nextRetryAt;
  final String deviceId;
  final String? leaseNonce;
  final int seq;
  final String? prevOpHash;
  final String payloadHash;
  final String opHash;
  final String? lastErrorCode;
  final String? lastError;
  final DateTime createdAt;

  const OfflineOutboxItem({
    required this.id,
    required this.idempotencyKey,
    required this.entityType,
    required this.entityId,
    required this.payload,
    this.status = 'PENDING',
    this.retryCount = 0,
    this.nextRetryAt,
    this.deviceId = '',
    this.leaseNonce,
    this.seq = 0,
    this.prevOpHash,
    this.payloadHash = '',
    this.opHash = '',
    this.lastErrorCode,
    this.lastError,
    required this.createdAt,
  });

  OfflineOutboxItem copyWith({
    String? status,
    int? retryCount,
    DateTime? nextRetryAt,
    String? lastErrorCode,
    String? lastError,
  }) {
    return OfflineOutboxItem(
      id: id,
      idempotencyKey: idempotencyKey,
      entityType: entityType,
      entityId: entityId,
      payload: payload,
      status: status ?? this.status,
      retryCount: retryCount ?? this.retryCount,
      nextRetryAt: nextRetryAt ?? this.nextRetryAt,
      deviceId: deviceId,
      leaseNonce: leaseNonce,
      seq: seq,
      prevOpHash: prevOpHash,
      payloadHash: payloadHash,
      opHash: opHash,
      lastErrorCode: lastErrorCode ?? this.lastErrorCode,
      lastError: lastError ?? this.lastError,
      createdAt: createdAt,
    );
  }
}

/// Immutable snapshot of connectivity status, outbox queue, conflicts, cursor, and sync timestamps.
class SyncStatus {
  final SyncConnectionState connectionState;
  final int pendingCount;
  final int conflictCount;
  final int authRequiredCount;
  final DateTime? lastSyncAt;
  final String? lastCursor;
  final String? registeredDeviceId;
  final bool simulatedOffline;
  final EradSignedLease? offlineLease;
  final EradLeaseVerificationResult? leaseVerification;
  final List<OfflineOutboxItem> outboxItems;

  const SyncStatus({
    this.connectionState = SyncConnectionState.online,
    this.pendingCount = 0,
    this.conflictCount = 0,
    this.authRequiredCount = 0,
    this.lastSyncAt,
    this.lastCursor,
    this.registeredDeviceId,
    this.simulatedOffline = false,
    this.offlineLease,
    this.leaseVerification,
    this.outboxItems = const [],
  });

  bool get isOfflineReadOnly {
    if (leaseVerification == null) return false;
    return !leaseVerification!.valid || leaseVerification!.readOnly;
  }

  SyncStatus copyWith({
    SyncConnectionState? connectionState,
    int? pendingCount,
    int? conflictCount,
    int? authRequiredCount,
    DateTime? lastSyncAt,
    String? lastCursor,
    String? registeredDeviceId,
    bool? simulatedOffline,
    EradSignedLease? offlineLease,
    EradLeaseVerificationResult? leaseVerification,
    List<OfflineOutboxItem>? outboxItems,
  }) {
    return SyncStatus(
      connectionState: connectionState ?? this.connectionState,
      pendingCount: pendingCount ?? this.pendingCount,
      conflictCount: conflictCount ?? this.conflictCount,
      authRequiredCount: authRequiredCount ?? this.authRequiredCount,
      lastSyncAt: lastSyncAt ?? this.lastSyncAt,
      lastCursor: lastCursor ?? this.lastCursor,
      registeredDeviceId: registeredDeviceId ?? this.registeredDeviceId,
      simulatedOffline: simulatedOffline ?? this.simulatedOffline,
      offlineLease: offlineLease ?? this.offlineLease,
      leaseVerification: leaseVerification ?? this.leaseVerification,
      outboxItems: outboxItems ?? this.outboxItems,
    );
  }
}

/// Riverpod Notifier managing local outbox mutations, exponential retry backoff,
/// permanent-error quarantine, and live `/sync/push` + `/sync/pull` execution.
class SyncStatusNotifier extends Notifier<SyncStatus> {
  static const _uuid = Uuid();
  bool _isSyncing = false;
  Timer? _autoSyncTimer;

  /// Refreshes outbox counts from Drift immediately and triggers a debounced
  /// background sync when online so local writes sync automatically.
  void scheduleBackgroundSync() {
    restoreFromDisk().then((_) {
      if (state.simulatedOffline || state.connectionState == SyncConnectionState.offline) {
        return;
      }
      _autoSyncTimer?.cancel();
      _autoSyncTimer = Timer(const Duration(milliseconds: 400), () {
        if (!state.simulatedOffline && state.connectionState != SyncConnectionState.offline) {
          triggerManualSync();
        }
      });
    });
  }

  @override
  SyncStatus build() => const SyncStatus();

  /// Computes bounded exponential backoff (`5s * 2^retryCount`, max `300s`).
  static Duration computeBackoff(int retryCount) {
    final seconds = (5 * math.pow(2, retryCount)).toInt().clamp(5, 300);
    return Duration(seconds: seconds);
  }

  /// Updates the active connection state (online, offline, or syncing).
  void setConnectionState(SyncConnectionState next) {
    state = state.copyWith(connectionState: next);
  }

  /// Toggles offline simulation for QA / cashiers testing disconnected POS mode.
  void toggleSimulatedOffline() {
    final nextOffline = !state.simulatedOffline;
    state = state.copyWith(
      simulatedOffline: nextOffline,
      connectionState: nextOffline ? SyncConnectionState.offline : SyncConnectionState.online,
    );
  }

  /// Associates a registered backend Device UUID with this client session.
  void setRegisteredDevice(String deviceId) {
    state = state.copyWith(registeredDeviceId: deviceId);
  }

  /// Updates pending outbox and conflict badge counts displayed in the app bar and Sync Monitor.
  void updateCounts({int? pending, int? conflicts}) {
    state = state.copyWith(
      pendingCount: pending ?? state.pendingCount,
      conflictCount: conflicts ?? state.conflictCount,
    );
  }

  /// Opens the local Drift database that persists the outbox across restarts.
  AppDatabase get _db => ref.read(appDatabaseProvider);

  /// Restores installation device ID, cached ERAD offline lease, and durable outbox queue.
  Future<void> initialize() async {
    final syncState = await _db.getOrInitSyncState(_uuid.v4);
    var nextDeviceId = state.registeredDeviceId ?? syncState.installationDeviceId;
    EradSignedLease? restoredLease;
    EradLeaseVerificationResult? leaseVer;
    if (syncState.signedLeaseJson != null && syncState.publicKeysJson != null) {
      try {
        restoredLease = EradSignedLease.fromJson(
          jsonDecode(syncState.signedLeaseJson!) as Map<String, dynamic>,
        );
        final rawKeys = jsonDecode(syncState.publicKeysJson!) as Map<String, dynamic>;
        final pubKeys = rawKeys.map((k, v) => MapEntry(k, v.toString()));
        leaseVer = await verifyEradOfflineLease(
          lease: restoredLease.lease,
          signature: restoredLease.signature,
          publicKeysByKid: pubKeys,
          expectedDeviceId: nextDeviceId,
          lastSeenServerTimeMs: syncState.lastSeenServerTimeMs,
        );
      } catch (_) {
        leaseVer = const EradLeaseVerificationResult(
          valid: false,
          inGrace: false,
          readOnly: true,
          reason: 'INVALID_KEY_OR_SIGNATURE',
        );
      }
    }
    state = state.copyWith(
      registeredDeviceId: nextDeviceId,
      offlineLease: restoredLease,
      leaseVerification: leaseVer,
    );
    await restoreFromDisk();
    if (state.pendingCount > 0 && !state.simulatedOffline) {
      await triggerManualSync();
    }
  }

  /// Verifies and persists an ERAD Ed25519 offline lease in Drift.
  Future<EradLeaseVerificationResult> applyOfflineLease({
    required EradSignedLease signedLease,
    required Map<String, String> publicKeysByKid,
    required String expectedCustomerId,
    String? expectedDeviceId,
    int? localNowMs,
  }) async {
    final syncState = await _db.getOrInitSyncState(_uuid.v4);
    final deviceId = expectedDeviceId ?? state.registeredDeviceId ?? syncState.installationDeviceId;
    final result = await verifyEradOfflineLease(
      lease: signedLease.lease,
      signature: signedLease.signature,
      publicKeysByKid: publicKeysByKid,
      expectedCustomerId: expectedCustomerId,
      expectedAppSlug: 'grocery',
      expectedDeviceId: deviceId,
      localNowMs: localNowMs,
      lastSeenServerTimeMs: syncState.lastSeenServerTimeMs,
    );

    if (result.valid) {
      await _db.saveSignedLeaseAndKeys(
        signedLeaseJson: jsonEncode(signedLease.toJson()),
        publicKeysJson: jsonEncode(publicKeysByKid),
        serverTimeMs: signedLease.lease.issuedAt,
      );
    }

    state = state.copyWith(
      registeredDeviceId: deviceId,
      offlineLease: signedLease,
      leaseVerification: result,
    );
    return result;
  }

  /// Loads unacknowledged Drift outbox rows into the reactive state.
  Future<void> restoreFromDisk() async {
    final rows = await _db.getUnacknowledgedOutbox();
    final knownIds = state.outboxItems.map((i) => i.id).toSet();
    final restored = rows.where((row) => !knownIds.contains(row.id)).map((row) {
      return OfflineOutboxItem(
        id: row.id,
        idempotencyKey: row.idempotencyKey,
        entityType: row.entityType,
        entityId: row.entityId,
        payload: _decodePayload(row.payload),
        status: row.status,
        retryCount: row.retryCount,
        nextRetryAt: row.nextRetryAt,
        deviceId: row.deviceId,
        leaseNonce: row.leaseNonce,
        seq: row.seq,
        prevOpHash: row.prevOpHash,
        payloadHash: row.payloadHash,
        opHash: row.opHash,
        lastErrorCode: row.lastErrorCode,
        lastError: row.lastError,
        createdAt: row.createdAt,
      );
    }).toList();
    final merged = [...restored, ...state.outboxItems];
    state = state.copyWith(
      outboxItems: merged,
      pendingCount: _countPending(merged),
      conflictCount: _countQuarantined(merged),
      authRequiredCount: _countAuthRequired(merged),
    );
  }

  /// Enqueues an offline mutation into the durable outbox with monotonic sequence & hash chain.
  Future<OfflineOutboxItem> enqueueOutbox({
    required String entityType,
    required String entityId,
    required Map<String, dynamic> payload,
  }) async {
    if (state.isOfflineReadOnly) {
      throw StateError(
        'OFFLINE_READ_ONLY: ${state.leaseVerification?.reason ?? 'Offline lease expired or invalid'}',
      );
    }
    final id = _uuid.v4();
    final idempotencyKey = _uuid.v4();
    final createdAt = DateTime.now();
    final row = await _db.enqueueOutboxWithEnvelope(
      id: id,
      idempotencyKey: idempotencyKey,
      entityType: entityType,
      entityId: entityId,
      payload: payload,
      createdAt: createdAt,
      deviceIdFallbackGenerator: _uuid.v4,
      leaseNonce: state.offlineLease?.lease.nonce,
    );
    final item = OfflineOutboxItem(
      id: row.id,
      idempotencyKey: row.idempotencyKey,
      entityType: row.entityType,
      entityId: row.entityId,
      payload: payload,
      deviceId: row.deviceId,
      leaseNonce: row.leaseNonce,
      seq: row.seq,
      prevOpHash: row.prevOpHash,
      payloadHash: row.payloadHash,
      opHash: row.opHash,
      createdAt: row.createdAt,
    );
    final updated = [...state.outboxItems, item];
    state = state.copyWith(
      registeredDeviceId: state.registeredDeviceId ?? row.deviceId,
      outboxItems: updated,
      pendingCount: _countPending(updated),
      conflictCount: _countQuarantined(updated),
      authRequiredCount: _countAuthRequired(updated),
    );
    return item;
  }

  /// Re-enables AUTHORIZATION_REQUIRED outbox items after manual ERAD renewal.
  Future<void> reconcileAuthorizationRestored() async {
    final nextItems = <OfflineOutboxItem>[];
    for (final item in state.outboxItems) {
      if (item.status == 'AUTHORIZATION_REQUIRED') {
        await _db.markOutboxItem(item.id, status: 'PENDING', nextRetryAt: null);
        nextItems.add(item.copyWith(status: 'PENDING', nextRetryAt: null));
      } else {
        nextItems.add(item);
      }
    }
    state = state.copyWith(
      outboxItems: nextItems,
      pendingCount: _countPending(nextItems),
      conflictCount: _countQuarantined(nextItems),
      authRequiredCount: _countAuthRequired(nextItems),
    );
  }

  /// Applies server `/sync/push` acknowledgements: removes `ACKED` items, quarantines
  /// `FAILED_PERMANENT`, and schedules exponential backoff on transient `FAILED` items.
  Future<void> applyPushResults(List<Map<String, dynamic>> results) async {
    final resultByKey = {
      for (final r in results) r['idempotencyKey'].toString(): r,
    };

    final nextItems = <OfflineOutboxItem>[];
    for (final item in state.outboxItems) {
      final res = resultByKey[item.idempotencyKey];
      if (res == null) {
        nextItems.add(item);
        continue;
      }

      final status = res['status']?.toString() ?? 'FAILED';
      if (status == 'ACKED') {
        // Successfully processed or duplicate ACK -> drop the durable row too
        await _db.deleteOutboxItem(item.id);
        continue;
      }

      if (status == 'AUTHORIZATION_REQUIRED') {
        await _db.markOutboxItem(
          item.id,
          status: 'AUTHORIZATION_REQUIRED',
          lastErrorCode: res['errorCode']?.toString(),
          lastError: res['error']?.toString(),
        );
        nextItems.add(
          item.copyWith(
            status: 'AUTHORIZATION_REQUIRED',
            lastErrorCode: res['errorCode']?.toString(),
            lastError: res['error']?.toString(),
          ),
        );
      } else if (status == 'FAILED_PERMANENT') {
        await _db.markOutboxItem(
          item.id,
          status: 'FAILED_PERMANENT',
          lastErrorCode: res['errorCode']?.toString(),
          lastError: res['error']?.toString(),
        );
        nextItems.add(
          item.copyWith(
            status: 'FAILED_PERMANENT',
            lastErrorCode: res['errorCode']?.toString(),
            lastError: res['error']?.toString(),
          ),
        );
      } else {
        final nextRetry = item.retryCount + 1;
        final nextRetryAt = DateTime.now().add(computeBackoff(item.retryCount));
        await _db.markOutboxItem(
          item.id,
          status: 'FAILED',
          retryCount: nextRetry,
          nextRetryAt: nextRetryAt,
          lastErrorCode: res['errorCode']?.toString(),
          lastError: res['error']?.toString(),
        );
        nextItems.add(
          item.copyWith(
            status: 'FAILED',
            retryCount: nextRetry,
            nextRetryAt: nextRetryAt,
            lastErrorCode: res['errorCode']?.toString() ?? 'TRANSIENT_ERROR',
            lastError: res['error']?.toString(),
          ),
        );
      }
    }

    state = state.copyWith(
      outboxItems: nextItems,
      pendingCount: _countPending(nextItems),
      conflictCount: _countQuarantined(nextItems),
      authRequiredCount: _countAuthRequired(nextItems),
    );
  }

  /// Replays due outbox items against `/sync/push` and pulls deltas from `/sync/pull`.
  Future<void> triggerManualSync() async {
    if (_isSyncing) return;
    if (state.simulatedOffline) {
      state = state.copyWith(connectionState: SyncConnectionState.offline);
      return;
    }

    _isSyncing = true;
    state = state.copyWith(connectionState: SyncConnectionState.syncing);
    try {
      await restoreFromDisk();
      final dio = ref.read(dioProvider);
      final now = DateTime.now();
      final dueItems = state.outboxItems
          .where(
            (i) =>
                (i.status == 'PENDING' || i.status == 'FAILED') &&
                (i.nextRetryAt == null || !i.nextRetryAt!.isAfter(now)),
          )
          .toList()
        ..sort((a, b) => a.seq.compareTo(b.seq));

      if (dio.options.baseUrl.toLowerCase().contains('supabase.co')) {
        final license = SignedLicenseService.instance.loadLicense();
        if (license != null) {
          final events = dueItems
              .map(
                (i) => {
                  'eventId': i.idempotencyKey,
                  'entityType': i.entityType,
                  'entityId': i.entityId,
                  'operation': 'UPSERT',
                  'payload': i.payload,
                },
              )
              .toList();
          final res = await SupabaseSyncService.instance.syncWithSupabase(events);
          if (res.ackedEventIds.isNotEmpty) {
            await applyPushResults(
              res.ackedEventIds
                  .map((id) => {'idempotencyKey': id, 'status': 'ACKED'})
                  .toList(),
            );
          }
          if (res.pulledEvents.isNotEmpty) {
            OfflineLocalDbService.instance.applyPulledEvents(
              license.tenantId,
              res.pulledEvents,
            );
          }
          state = state.copyWith(
            registeredDeviceId: license.deviceId,
            connectionState: SyncConnectionState.online,
            lastSyncAt: DateTime.now(),
            lastCursor: '${res.cursor}',
          );
          return;
        }
      }

      final deviceId = state.registeredDeviceId;
      if (deviceId != null && deviceId.isNotEmpty) {
        if (dueItems.isNotEmpty) {
          try {
            final pushRes = await dio.post(
              '/sync/push',
              data: {
                'deviceId': deviceId,
                if (state.offlineLease != null)
                  'offlineLease': {
                    'lease': state.offlineLease!.lease.toJson(),
                    'signature': state.offlineLease!.signature,
                  },
                'items': dueItems
                    .map(
                      (i) => {
                        'operationId': i.id,
                        'idempotencyKey': i.idempotencyKey,
                        'entityType': i.entityType,
                        'entityId': i.entityId,
                        'payload': i.payload,
                        'seq': i.seq,
                        if (i.prevOpHash != null) 'prevOpHash': i.prevOpHash,
                        if (i.payloadHash.isNotEmpty) 'payloadHash': i.payloadHash,
                        if (i.opHash.isNotEmpty) 'opHash': i.opHash,
                        if (i.leaseNonce != null) 'leaseNonce': i.leaseNonce,
                        'clientCreatedAt': i.createdAt.toUtc().toIso8601String(),
                      },
                    )
                    .toList(),
              },
            );
            final pushData = pushRes.data as Map<String, dynamic>;
            final results = (pushData['results'] as List<dynamic>? ?? [])
                .cast<Map<String, dynamic>>();
            await applyPushResults(results);
          } on DioException catch (e) {
            if (e.response?.statusCode == 402 || e.response?.statusCode == 403) {
              final data = e.response?.data;
              final code = data is Map ? data['errorCode']?.toString() : 'AUTHORIZATION_REQUIRED';
              final msg = data is Map ? data['message']?.toString() : 'Authorization required';
              await applyPushResults(
                dueItems
                    .map(
                      (i) => {
                        'idempotencyKey': i.idempotencyKey,
                        'status': 'AUTHORIZATION_REQUIRED',
                        'errorCode': code ?? 'AUTHORIZATION_REQUIRED',
                        'error': msg ?? 'Authorization required',
                      },
                    )
                    .toList(),
              );
              state = state.copyWith(connectionState: SyncConnectionState.online);
              return;
            }
            rethrow;
          }
        }

        final pullRes = await dio.get(
          '/sync/pull',
          queryParameters: {
            'deviceId': deviceId,
            if (state.lastCursor != null) 'since': state.lastCursor,
          },
        );
        final pullData = pullRes.data as Map<String, dynamic>;
        state = state.copyWith(lastCursor: pullData['cursor']?.toString());
      }

      state = state.copyWith(
        connectionState: SyncConnectionState.online,
        lastSyncAt: DateTime.now(),
      );
    } on DioException {
      state = state.copyWith(connectionState: SyncConnectionState.offline);
    } catch (_) {
      state = state.copyWith(connectionState: SyncConnectionState.offline);
    } finally {
      _isSyncing = false;
    }
  }

  /// Decodes a stored outbox payload, treating corrupt JSON as an empty payload.
  Map<String, dynamic> _decodePayload(String raw) {
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};
    } on FormatException {
      return <String, dynamic>{};
    }
  }

  int _countPending(List<OfflineOutboxItem> items) =>
      items.where((i) => i.status == 'PENDING' || i.status == 'FAILED').length;

  int _countQuarantined(List<OfflineOutboxItem> items) =>
      items.where((i) => i.status == 'FAILED_PERMANENT').length;

  int _countAuthRequired(List<OfflineOutboxItem> items) =>
      items.where((i) => i.status == 'AUTHORIZATION_REQUIRED').length;
}

/// Global Riverpod provider exposing reactive SyncStatus and SyncStatusNotifier actions.
final syncStatusProvider = NotifierProvider<SyncStatusNotifier, SyncStatus>(
  SyncStatusNotifier.new,
);
