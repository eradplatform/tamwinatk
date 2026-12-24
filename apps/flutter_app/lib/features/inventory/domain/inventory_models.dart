/// Parses numeric values that may arrive as JSON numbers or Decimal strings.
double parseDecimal(dynamic value) {
  if (value == null) return 0;
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString()) ?? 0;
}

/// Parses optional ISO timestamps safely.
DateTime? parseDate(dynamic value) {
  if (value == null) return null;
  if (value is DateTime) return value;
  return DateTime.tryParse(value.toString());
}

/// Reads a nested JSON object stored under [key].
Map<String, dynamic>? nestedMap(dynamic value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) return value.cast<String, dynamic>();
  return null;
}

/// Warehouse option used by transfer and stocktake selectors.
class WarehouseOption {
  final String id;
  final String name;
  final String nameAr;
  final String branchName;

  const WarehouseOption({
    required this.id,
    required this.name,
    this.nameAr = '',
    this.branchName = '',
  });

  factory WarehouseOption.fromJson(Map<String, dynamic> json) {
    final branch = nestedMap(json['branch']);
    return WarehouseOption(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? 'Warehouse',
      nameAr: json['nameAr']?.toString() ?? '',
      branchName: branch?['name']?.toString() ?? '',
    );
  }

  /// Locale-aware warehouse name with a safe fallback chain.
  String displayName(bool isArabic) {
    if (isArabic) return nameAr.isNotEmpty ? nameAr : name;
    return name.isNotEmpty ? name : nameAr;
  }
}

/// Product option used by transfer and stocktake line editors.
class ProductOption {
  final String id;
  final String name;
  final String sku;
  final double costPrice;

  const ProductOption({
    required this.id,
    required this.name,
    required this.sku,
    required this.costPrice,
  });

  factory ProductOption.fromJson(Map<String, dynamic> json) {
    return ProductOption(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? 'Product',
      sku: json['sku']?.toString() ?? '',
      costPrice: parseDecimal(json['costPrice']),
    );
  }
}

/// Current stock balance for one product in one warehouse.
class StockBalanceRow {
  final String id;
  final String productName;
  final String sku;
  final String warehouseName;
  final double quantity;
  final DateTime? updatedAt;

  const StockBalanceRow({
    required this.id,
    required this.productName,
    required this.sku,
    required this.warehouseName,
    required this.quantity,
    this.updatedAt,
  });

  factory StockBalanceRow.fromJson(Map<String, dynamic> json) {
    final product = nestedMap(json['product']);
    final warehouse = nestedMap(json['warehouse']);
    return StockBalanceRow(
      id: json['id']?.toString() ?? '',
      productName: product?['name']?.toString() ?? 'Unknown product',
      sku: product?['sku']?.toString() ?? '-',
      warehouseName: warehouse?['name']?.toString() ?? '-',
      quantity: parseDecimal(json['quantity']),
      updatedAt: parseDate(json['updatedAt']),
    );
  }
}

/// Batch/lot row with expiry and remaining quantity.
class BatchRow {
  final String id;
  final String batchNumber;
  final String productName;
  final String sku;
  final String warehouseName;
  final double quantity;
  final double costPrice;
  final DateTime? expiryDate;

  const BatchRow({
    required this.id,
    required this.batchNumber,
    required this.productName,
    required this.sku,
    required this.warehouseName,
    required this.quantity,
    required this.costPrice,
    this.expiryDate,
  });

  factory BatchRow.fromJson(Map<String, dynamic> json) {
    final product = nestedMap(json['product']);
    final warehouse = nestedMap(json['warehouse']);
    return BatchRow(
      id: json['id']?.toString() ?? '',
      batchNumber: json['batchNumber']?.toString() ?? '-',
      productName: product?['name']?.toString() ?? 'Unknown product',
      sku: product?['sku']?.toString() ?? '-',
      warehouseName: warehouse?['name']?.toString() ?? '-',
      quantity: parseDecimal(json['quantity']),
      costPrice: parseDecimal(json['costPrice']),
      expiryDate: parseDate(json['expiryDate']),
    );
  }

  /// Days until expiry (negative when already expired, null when no expiry).
  int? get daysToExpiry {
    if (expiryDate == null) return null;
    final now = DateTime.now();
    return expiryDate!.difference(DateTime(now.year, now.month, now.day)).inDays;
  }
}

/// Transfer lifecycle states returned by the backend.
class StockTransferRow {
  final String id;
  final String transferNumber;
  final String status;
  final String fromWarehouseName;
  final String toWarehouseName;
  final String? notes;
  final int itemCount;
  final DateTime? createdAt;

  const StockTransferRow({
    required this.id,
    required this.transferNumber,
    required this.status,
    required this.fromWarehouseName,
    required this.toWarehouseName,
    this.notes,
    this.itemCount = 0,
    this.createdAt,
  });

  factory StockTransferRow.fromJson(Map<String, dynamic> json) {
    final from = nestedMap(json['fromWarehouse']);
    final to = nestedMap(json['toWarehouse']);
    final items = json['items'] as List<dynamic>? ?? [];
    return StockTransferRow(
      id: json['id']?.toString() ?? '',
      transferNumber: json['transferNumber']?.toString() ?? '-',
      status: json['status']?.toString() ?? 'UNKNOWN',
      fromWarehouseName: from?['name']?.toString() ?? '-',
      toWarehouseName: to?['name']?.toString() ?? '-',
      notes: json['notes']?.toString(),
      itemCount: items.length,
      createdAt: parseDate(json['createdAt']),
    );
  }
}

/// Completed stocktake snapshot with aggregate variance.
class StocktakeRow {
  final String id;
  final String stocktakeNumber;
  final String status;
  final String warehouseName;
  final int itemCount;
  final double totalVariance;
  final double totalCounted;
  final DateTime? createdAt;

  const StocktakeRow({
    required this.id,
    required this.stocktakeNumber,
    required this.status,
    required this.warehouseName,
    this.itemCount = 0,
    this.totalVariance = 0,
    this.totalCounted = 0,
    this.createdAt,
  });

  factory StocktakeRow.fromJson(Map<String, dynamic> json) {
    final warehouse = nestedMap(json['warehouse']);
    final items = json['items'] as List<dynamic>? ?? [];
    var variance = 0.0;
    var counted = 0.0;
    for (final raw in items) {
      final item = nestedMap(raw) ?? const <String, dynamic>{};
      variance += parseDecimal(item['variance']).abs();
      counted += parseDecimal(item['countedQuantity']);
    }
    return StocktakeRow(
      id: json['id']?.toString() ?? '',
      stocktakeNumber: json['stocktakeNumber']?.toString() ?? '-',
      status: json['status']?.toString() ?? 'UNKNOWN',
      warehouseName: warehouse?['name']?.toString() ?? '-',
      itemCount: items.length,
      totalVariance: variance,
      totalCounted: counted,
      createdAt: parseDate(json['createdAt']),
    );
  }
}

/// One immutable stock movement ledger row with the related product/warehouse.
class StockMovementRow {
  final String id;
  final String type;
  final String productName;
  final String productNameAr;
  final String sku;
  final String unitSymbol;
  final String warehouseName;
  final String warehouseNameAr;
  final double quantityDelta;
  final double unitCost;
  final String referenceType;
  final String referenceId;
  final String? notes;
  final DateTime? createdAt;

  const StockMovementRow({
    required this.id,
    required this.type,
    required this.productName,
    required this.productNameAr,
    required this.sku,
    required this.unitSymbol,
    required this.warehouseName,
    required this.warehouseNameAr,
    required this.quantityDelta,
    required this.unitCost,
    required this.referenceType,
    required this.referenceId,
    this.notes,
    this.createdAt,
  });

  factory StockMovementRow.fromJson(Map<String, dynamic> json) {
    final product = nestedMap(json['product']);
    final warehouse = nestedMap(json['warehouse']);
    final baseUnit = nestedMap(product?['baseUnit']);
    return StockMovementRow(
      id: json['id']?.toString() ?? '',
      type: json['type']?.toString() ?? 'UNKNOWN',
      productName: product?['name']?.toString() ?? '',
      productNameAr: product?['nameAr']?.toString() ?? '',
      sku: product?['sku']?.toString() ?? '-',
      unitSymbol: baseUnit?['symbol']?.toString() ?? '',
      warehouseName: warehouse?['name']?.toString() ?? '-',
      warehouseNameAr: warehouse?['nameAr']?.toString() ?? '',
      quantityDelta: parseDecimal(json['quantityDelta']),
      unitCost: parseDecimal(json['unitCost']),
      referenceType: json['referenceType']?.toString() ?? '',
      referenceId: json['referenceId']?.toString() ?? '',
      notes: json['notes']?.toString(),
      createdAt: parseDate(json['createdAt']),
    );
  }

  /// Whether the movement increased stock (non-negative delta).
  bool get isInbound => quantityDelta >= 0;

  /// Locale-aware product name with a safe fallback chain.
  String productDisplayName(bool isArabic) {
    if (isArabic) return productNameAr.isNotEmpty ? productNameAr : productName;
    return productName.isNotEmpty ? productName : productNameAr;
  }

  /// Locale-aware warehouse name with a safe fallback chain.
  String warehouseDisplayName(bool isArabic) {
    if (isArabic) {
      return warehouseNameAr.isNotEmpty ? warehouseNameAr : warehouseName;
    }
    return warehouseName;
  }
}

/// One page of stock movements plus aggregate directional totals.
class StockMovementPage {
  final List<StockMovementRow> items;
  final int total;
  final int page;
  final int limit;
  final double inboundQuantity;
  final double outboundQuantity;

  const StockMovementPage({
    required this.items,
    required this.total,
    required this.page,
    required this.limit,
    required this.inboundQuantity,
    required this.outboundQuantity,
  });

  factory StockMovementPage.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'] as List<dynamic>? ?? [];
    final summary = nestedMap(json['summary']);
    return StockMovementPage(
      items: rawItems
          .map((raw) => StockMovementRow.fromJson(raw as Map<String, dynamic>))
          .toList(),
      total: (json['total'] as num?)?.toInt() ?? rawItems.length,
      page: (json['page'] as num?)?.toInt() ?? 1,
      limit: (json['limit'] as num?)?.toInt() ?? rawItems.length,
      inboundQuantity: parseDecimal(summary?['inboundQuantity']),
      outboundQuantity: parseDecimal(summary?['outboundQuantity']),
    );
  }

  /// Net quantity change across the current filter selection.
  double get netQuantity => inboundQuantity + outboundQuantity;
}
