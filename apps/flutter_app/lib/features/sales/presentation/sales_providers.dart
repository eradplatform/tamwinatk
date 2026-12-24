import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/dio_client.dart';

/// Fetches posted & returned sales invoices from GET /sales.
final salesInvoicesProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/sales', queryParameters: {'limit': '100'});
  return ((res.data as Map<String, dynamic>)['items'] as List<dynamic>? ?? [])
      .cast<Map<String, dynamic>>();
});

/// Full invoice archive (larger page) used by the Invoices & Orders screen.
final salesInvoiceArchiveProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/sales', queryParameters: {'limit': '500'});
  return ((res.data as Map<String, dynamic>)['items'] as List<dynamic>? ?? [])
      .cast<Map<String, dynamic>>();
});

/// Fetches held/parked POS transactions from GET /sales/held.
final heldSalesProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/sales/held');
  return ((res.data as Map<String, dynamic>)['items'] as List<dynamic>? ?? [])
      .cast<Map<String, dynamic>>();
});
