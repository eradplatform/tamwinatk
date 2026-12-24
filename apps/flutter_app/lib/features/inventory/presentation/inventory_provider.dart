import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/dio_client.dart';
import '../domain/inventory_models.dart';

/// Fetches current warehouse stock balances from GET /inventory/balances.
final inventoryBalancesProvider =
    FutureProvider.autoDispose<List<StockBalanceRow>>((ref) async {
  final dio = ref.watch(dioProvider);
  final response = await dio.get('/inventory/balances');
  final rows = response.data as List<dynamic>? ?? [];
  return rows
      .map((row) => StockBalanceRow.fromJson(row as Map<String, dynamic>))
      .toList();
});

/// Fetches all batches from GET /inventory/batches.
final inventoryBatchesProvider =
    FutureProvider.autoDispose<List<BatchRow>>((ref) async {
  final dio = ref.watch(dioProvider);
  final response = await dio.get('/inventory/batches');
  final rows = response.data as List<dynamic>? ?? [];
  return rows.map((row) => BatchRow.fromJson(row as Map<String, dynamic>)).toList();
});

/// Fetches batches expiring within 30 days from GET /inventory/batches/expiring.
final expiringBatchesProvider =
    FutureProvider.autoDispose<List<BatchRow>>((ref) async {
  final dio = ref.watch(dioProvider);
  final response =
      await dio.get('/inventory/batches/expiring', queryParameters: {'days': '30'});
  final rows = response.data as List<dynamic>? ?? [];
  return rows.map((row) => BatchRow.fromJson(row as Map<String, dynamic>)).toList();
});

/// Fetches company stock transfers from GET /inventory/transfers.
final inventoryTransfersProvider =
    FutureProvider.autoDispose<List<StockTransferRow>>((ref) async {
  final dio = ref.watch(dioProvider);
  final response = await dio.get('/inventory/transfers');
  final rows = response.data as List<dynamic>? ?? [];
  return rows
      .map((row) => StockTransferRow.fromJson(row as Map<String, dynamic>))
      .toList();
});

/// Fetches company stocktake sessions from GET /inventory/stocktakes.
final inventoryStocktakesProvider =
    FutureProvider.autoDispose<List<StocktakeRow>>((ref) async {
  final dio = ref.watch(dioProvider);
  final response = await dio.get('/inventory/stocktakes');
  final rows = response.data as List<dynamic>? ?? [];
  return rows.map((row) => StocktakeRow.fromJson(row as Map<String, dynamic>)).toList();
});

/// Fetches active products for transfer and stocktake line editors.
final inventoryProductsProvider =
    FutureProvider.autoDispose<List<ProductOption>>((ref) async {
  final dio = ref.watch(dioProvider);
  final response =
      await dio.get('/products', queryParameters: {'limit': '200'});
  final rows = response.data['items'] as List<dynamic>? ?? [];
  return rows.map((row) => ProductOption.fromJson(row as Map<String, dynamic>)).toList();
});

/// Fetches active warehouses for transfer and stocktake selectors.
final inventoryWarehousesProvider =
    FutureProvider.autoDispose<List<WarehouseOption>>((ref) async {
  final dio = ref.watch(dioProvider);
  final response = await dio.get('/warehouses');
  final rows = response.data as List<dynamic>? ?? [];
  return rows
      .map((row) => WarehouseOption.fromJson(row as Map<String, dynamic>))
      .toList();
});

/// Immutable filter/pagination state for the stock movement ledger query.
class MovementQuery {
  final String? warehouseId;
  final String? type;
  final DateTime? from;
  final DateTime? to;
  final String search;
  final int page;
  final int limit;

  const MovementQuery({
    this.warehouseId,
    this.type,
    this.from,
    this.to,
    this.search = '',
    this.page = 1,
    this.limit = 25,
  });

  /// ISO `yyyy-MM-dd` helper used by both the query and date pickers.
  static String? dateOnly(DateTime? value) {
    if (value == null) return null;
    final y = value.year.toString().padLeft(4, '0');
    final m = value.month.toString().padLeft(2, '0');
    final d = value.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  Map<String, dynamic> toQueryParameters() => {
        if (warehouseId != null && warehouseId!.isNotEmpty)
          'warehouseId': warehouseId,
        if (type != null && type!.isNotEmpty) 'type': type,
        if (from != null) 'from': dateOnly(from),
        if (to != null) 'to': dateOnly(to),
        if (search.trim().isNotEmpty) 'search': search.trim(),
        'page': '$page',
        'limit': '$limit',
      };

  MovementQuery copyWith({
    String? warehouseId,
    bool clearWarehouse = false,
    String? type,
    bool clearType = false,
    DateTime? from,
    bool clearFrom = false,
    DateTime? to,
    bool clearTo = false,
    String? search,
    int? page,
    int? limit,
  }) {
    return MovementQuery(
      warehouseId: clearWarehouse ? null : (warehouseId ?? this.warehouseId),
      type: clearType ? null : (type ?? this.type),
      from: clearFrom ? null : (from ?? this.from),
      to: clearTo ? null : (to ?? this.to),
      search: search ?? this.search,
      page: page ?? this.page,
      limit: limit ?? this.limit,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is MovementQuery &&
      other.warehouseId == warehouseId &&
      other.type == type &&
      other.from == from &&
      other.to == to &&
      other.search == search &&
      other.page == page &&
      other.limit == limit;

  @override
  int get hashCode => Object.hash(
        warehouseId,
        type,
        from,
        to,
        search,
        page,
        limit,
      );
}

/// Fetches a company-scoped page of stock movements with filters and totals.
final stockMovementsProvider = FutureProvider.autoDispose
    .family<StockMovementPage, MovementQuery>((ref, query) async {
  final dio = ref.watch(dioProvider);
  final response = await dio.get(
    '/inventory/movements',
    queryParameters: query.toQueryParameters(),
  );
  final data = response.data;
  // Newer backend returns { items, total, page, limit, summary }; tolerate a raw list.
  if (data is Map<String, dynamic>) {
    return StockMovementPage.fromJson(data);
  }
  if (data is Map) {
    return StockMovementPage.fromJson(data.cast<String, dynamic>());
  }
  final rows = (data as List<dynamic>? ?? []);
  final items = rows
      .map((row) => StockMovementRow.fromJson(row as Map<String, dynamic>))
      .toList();
  return StockMovementPage(
    items: items,
    total: items.length,
    page: query.page,
    limit: query.limit,
    inboundQuantity:
        items.where((m) => m.quantityDelta > 0).fold(0.0, (s, m) => s + m.quantityDelta),
    outboundQuantity:
        items.where((m) => m.quantityDelta < 0).fold(0.0, (s, m) => s + m.quantityDelta),
  );
});

