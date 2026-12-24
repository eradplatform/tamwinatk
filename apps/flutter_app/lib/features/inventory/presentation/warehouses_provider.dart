import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/dio_client.dart';

/// Fetches all active warehouses for the authenticated company (GET /warehouses).
///
/// Each warehouse belongs to a branch and holds its own stock balances, which is
/// how the system models multiple separate inventories per branch.
final warehousesListProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/warehouses');
  return (res.data as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
});

/// Fetches company branches (GET /branches) used when creating a warehouse.
final branchesListProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/branches');
  return (res.data as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
});
