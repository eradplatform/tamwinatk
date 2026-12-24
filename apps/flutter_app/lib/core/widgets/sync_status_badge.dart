import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../sync/sync_engine.dart';

/// Compact AppBar action chip displaying live connectivity status and triggering manual sync on tap.
class SyncStatusBadge extends ConsumerWidget {
  /// Creates a SyncStatusBadge widget.
  const SyncStatusBadge({super.key});

  /// Builds the colored status dot and label reflecting SyncStatusNotifier state.
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Subscribe to reactive sync status state
    final sync = ref.watch(syncStatusProvider);
    // Map connection state to semantic indicator color
    final color = switch (sync.connectionState) {
      SyncConnectionState.online => Colors.green,
      SyncConnectionState.offline => Colors.red,
      SyncConnectionState.syncing => Colors.amber,
    };
    // Map connection state and pending count to user-friendly label
    final label = switch (sync.connectionState) {
      SyncConnectionState.online => 'Online',
      SyncConnectionState.offline => 'Offline (${sync.pendingCount})',
      SyncConnectionState.syncing => 'Syncing...',
    };

    // Render clickable chip that triggers immediate manual sync
    return ActionChip(
      avatar: Icon(Icons.circle, size: 10, color: color),
      label: Text(label),
      onPressed: () => ref.read(syncStatusProvider.notifier).triggerManualSync(),
    );
  }
}
