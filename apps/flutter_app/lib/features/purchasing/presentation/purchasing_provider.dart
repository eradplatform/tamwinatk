import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/dio_client.dart';
import '../domain/purchasing_models.dart';

/// Fetches company purchase orders from GET /purchases/orders.
final purchaseOrdersProvider =
    FutureProvider.autoDispose<List<PurchaseOrderRow>>((ref) async {
  final dio = ref.watch(dioProvider);
  final response = await dio.get('/purchases/orders', queryParameters: {'limit': '100'});
  final rows = response.data['items'] as List<dynamic>? ?? [];
  return rows
      .map((row) => PurchaseOrderRow.fromJson(row as Map<String, dynamic>))
      .toList();
});

/// Fetches purchase invoices from GET /purchases.
final purchaseInvoicesProvider =
    FutureProvider.autoDispose<List<PurchaseInvoiceRow>>((ref) async {
  final dio = ref.watch(dioProvider);
  final response = await dio.get('/purchases', queryParameters: {'limit': '100'});
  final rows = response.data['items'] as List<dynamic>? ?? [];
  return rows
      .map((row) => PurchaseInvoiceRow.fromJson(row as Map<String, dynamic>))
      .toList();
});

/// Fetches active suppliers for order creation and the supplier directory.
final purchasingSuppliersProvider =
    FutureProvider.autoDispose<List<PurchasingSupplierOption>>((ref) async {
  final dio = ref.watch(dioProvider);
  final response = await dio.get('/suppliers', queryParameters: {'limit': '200'});
  final rows = response.data['items'] as List<dynamic>? ?? [];
  return rows
      .map((row) => PurchasingSupplierOption.fromJson(row as Map<String, dynamic>))
      .toList();
});

/// Fetches active warehouses (with their branch) for order creation.
final purchasingWarehousesProvider =
    FutureProvider.autoDispose<List<PurchasingWarehouseOption>>((ref) async {
  final dio = ref.watch(dioProvider);
  final response = await dio.get('/warehouses');
  final rows = response.data as List<dynamic>? ?? [];
  return rows
      .map((row) => PurchasingWarehouseOption.fromJson(row as Map<String, dynamic>))
      .toList();
});

/// Fetches active products for purchase order line editors.
final purchasingProductsProvider =
    FutureProvider.autoDispose<List<PurchasingProductOption>>((ref) async {
  final dio = ref.watch(dioProvider);
  final response = await dio.get('/products', queryParameters: {'limit': '300'});
  final rows = response.data['items'] as List<dynamic>? ?? [];
  return rows
      .map((row) => PurchasingProductOption.fromJson(row as Map<String, dynamic>))
      .toList();
});
