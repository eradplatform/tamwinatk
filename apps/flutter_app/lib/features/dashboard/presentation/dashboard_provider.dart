import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/providers/workspace_provider.dart';

/// Supported dashboard analytical time windows.
enum DashboardDateRange { today, d7, d30, custom }

/// Holds the active date range selection and optional custom date bounds.
class DashboardFilterState {
  final DashboardDateRange range;
  final DateTimeRange? customRange;

  const DashboardFilterState({
    this.range = DashboardDateRange.d30,
    this.customRange,
  });

  String get apiRange => switch (range) {
        DashboardDateRange.today => 'today',
        DashboardDateRange.d7 => '7d',
        DashboardDateRange.d30 => '30d',
        DashboardDateRange.custom => 'custom',
      };
}

/// Manages selected dashboard date range filter.
class DashboardFilterNotifier extends Notifier<DashboardFilterState> {
  @override
  DashboardFilterState build() => const DashboardFilterState();

  void setRange(DashboardDateRange next) {
    state = DashboardFilterState(range: next, customRange: state.customRange);
  }

  void setCustomRange(DateTimeRange custom) {
    state = DashboardFilterState(range: DashboardDateRange.custom, customRange: custom);
  }
}

final dashboardFilterProvider =
    NotifierProvider<DashboardFilterNotifier, DashboardFilterState>(
  DashboardFilterNotifier.new,
);

/// Fetches full BI analytics JSON from GET /dashboard/analytics reactive to date range and branch.
final dashboardAnalyticsProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
  final dio = ref.watch(dioProvider);
  final filter = ref.watch(dashboardFilterProvider);
  final branchId = ref.watch(selectedBranchIdProvider);

  final queryParams = <String, dynamic>{
    'range': filter.apiRange,
    if (branchId != null) 'branchId': branchId,
    if (filter.range == DashboardDateRange.custom && filter.customRange != null) ...{
      'from': filter.customRange!.start.toIso8601String(),
      'to': filter.customRange!.end.toIso8601String(),
    },
  };

  final res = await dio.get('/dashboard/analytics', queryParameters: queryParams);
  return res.data as Map<String, dynamic>;
});
