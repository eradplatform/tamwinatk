import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_erp/core/database/app_database.dart';
import 'package:grocery_erp/core/sync/sync_engine.dart';
import 'package:grocery_erp/core/theme/app_theme.dart';
import 'package:grocery_erp/features/sync_monitor/presentation/sync_monitor_screen.dart';

void main() {
  test('SyncStatusNotifier enqueues outbox, computes exponential backoff, and quarantines permanent errors',
      () async {
    // In-memory Drift database so the queue write path runs for real
    final database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    final container = ProviderContainer(
      overrides: [appDatabaseProvider.overrideWithValue(database)],
    );
    addTearDown(container.dispose);

    expect(SyncStatusNotifier.computeBackoff(0), const Duration(seconds: 5));
    expect(SyncStatusNotifier.computeBackoff(1), const Duration(seconds: 10));
    expect(SyncStatusNotifier.computeBackoff(4), const Duration(seconds: 80));
    expect(SyncStatusNotifier.computeBackoff(10), const Duration(seconds: 300));

    final notifier = container.read(syncStatusProvider.notifier);
    final item1 = await notifier.enqueueOutbox(
      entityType: 'POS_SALE',
      entityId: 'sale-local-1',
      payload: {'total': '25.00'},
    );
    final item2 = await notifier.enqueueOutbox(
      entityType: 'POS_SALE',
      entityId: 'sale-local-2',
      payload: {'total': '9999.00'},
    );
    final item3 = await notifier.enqueueOutbox(
      entityType: 'CUSTOMER_PAYMENT',
      entityId: 'cust-1',
      payload: {'amount': '10.00'},
    );

    expect(container.read(syncStatusProvider).pendingCount, 3);

    await notifier.applyPushResults([
      {'idempotencyKey': item1.idempotencyKey, 'status': 'ACKED', 'serverId': 'srv-1'},
      {
        'idempotencyKey': item2.idempotencyKey,
        'status': 'FAILED_PERMANENT',
        'errorCode': 'CREDIT_LIMIT_EXCEEDED',
        'error': 'Credit limit exceeded',
      },
      {
        'idempotencyKey': item3.idempotencyKey,
        'status': 'FAILED',
        'error': 'Connection timeout',
      },
    ]);

    final next = container.read(syncStatusProvider);
    expect(next.outboxItems.length, 2); // item1 removed on ACK
    expect(next.conflictCount, 1); // item2 quarantined
    expect(next.pendingCount, 1); // item3 remains pending retry with backoff
    final transient = next.outboxItems.firstWhere((i) => i.id == item3.id);
    expect(transient.retryCount, 1);
    expect(transient.nextRetryAt, isNotNull);

    notifier.toggleSimulatedOffline();
    expect(container.read(syncStatusProvider).connectionState, SyncConnectionState.offline);

    // Simulate an app restart on the same database file: the queue is restored
    final restarted = ProviderContainer(
      overrides: [appDatabaseProvider.overrideWithValue(database)],
    );
    addTearDown(restarted.dispose);
    await restarted.read(syncStatusProvider.notifier).restoreFromDisk();
    final restored = restarted.read(syncStatusProvider);
    expect(restored.outboxItems.length, 2);
    expect(restored.conflictCount, 1);
    expect(restored.pendingCount, 1);
  });

  testWidgets('SyncMonitorScreen renders 3 tabs (Sync & Outbox, Conflict Center, Devices)',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          registeredDevicesProvider.overrideWith(
            (ref) async => [
              {
                'id': 'dev-1',
                'deviceName': 'Counter 1 POS',
                'platform': 'WINDOWS',
                'operatingMode': 'HYBRID',
                'isActive': true,
              },
            ],
          ),
          syncConflictsProvider.overrideWith(
            (ref) async => [
              {
                'id': 'conf-1',
                'entityType': 'POS_SALE',
                'idempotencyKey': 'idem-oos',
                'errorCode': 'INSUFFICIENT_STOCK',
                'errorMessage': 'Out of stock for SKU-0001',
                'status': 'OPEN',
              },
            ],
          ),
          syncLogsProvider.overrideWith(
            (ref) async => [
              {
                'id': 'log-1',
                'deviceId': 'dev-1',
                'direction': 'PUSH',
                'itemCount': 3,
                'status': 'SUCCESS',
                'device': {'deviceName': 'Counter 1 POS'},
              },
            ],
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const Scaffold(body: SyncMonitorScreen()),
        ),
      ),
    );

    await tester.pumpAndSettle();
    expect(find.text('Offline Sync, Conflicts & Devices'), findsOneWidget);
    expect(find.text('Counter 1 POS'), findsOneWidget);

    await tester.tap(find.text('Conflict Center'));
    await tester.pumpAndSettle();
    expect(find.text('INSUFFICIENT_STOCK'), findsOneWidget);

    await tester.tap(find.text('Devices'));
    await tester.pumpAndSettle();
    expect(find.text('WINDOWS'), findsOneWidget);
    expect(find.text('HYBRID'), findsOneWidget);
  });
}
