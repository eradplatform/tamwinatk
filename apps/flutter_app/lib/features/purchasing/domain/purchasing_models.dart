/// Parses numeric values that may arrive as JSON numbers or Decimal strings.
double _decimal(dynamic value) {
  if (value == null) return 0;
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString()) ?? 0;
}

/// Parses optional ISO timestamps safely.
DateTime? _date(dynamic value) {
  if (value == null) return null;
  if (value is DateTime) return value;
  return DateTime.tryParse(value.toString());
}

/// Reads a nested JSON object stored under [value].
Map<String, dynamic>? _nested(dynamic value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) return value.cast<String, dynamic>();
  return null;
}

/// Supplier option used by purchase order creation.
class PurchasingSupplierOption {
  final String id;
  final String name;
  final String code;
  final String? phone;
  final double balance;

  const PurchasingSupplierOption({
    required this.id,
    required this.name,
    required this.code,
    this.phone,
    required this.balance,
  });

  factory PurchasingSupplierOption.fromJson(Map<String, dynamic> json) {
    return PurchasingSupplierOption(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? 'Supplier',
      code: json['code']?.toString() ?? '-',
      phone: json['phone']?.toString(),
      balance: _decimal(json['balance']),
    );
  }
}

/// Warehouse option carrying its owning branch so orders can be routed correctly.
class PurchasingWarehouseOption {
  final String id;
  final String branchId;
  final String name;
  final String branchName;

  const PurchasingWarehouseOption({
    required this.id,
    required this.branchId,
    required this.name,
    this.branchName = '',
  });

  factory PurchasingWarehouseOption.fromJson(Map<String, dynamic> json) {
    final branch = _nested(json['branch']);
    return PurchasingWarehouseOption(
      id: json['id']?.toString() ?? '',
      branchId: json['branchId']?.toString() ?? branch?['id']?.toString() ?? '',
      name: json['name']?.toString() ?? 'Warehouse',
      branchName: branch?['name']?.toString() ?? '',
    );
  }
}

/// Product option used by purchase order line editors.
class PurchasingProductOption {
  final String id;
  final String name;
  final String sku;
  final double costPrice;
  final String baseUnitId;

  const PurchasingProductOption({
    required this.id,
    required this.name,
    required this.sku,
    required this.costPrice,
    required this.baseUnitId,
  });

  factory PurchasingProductOption.fromJson(Map<String, dynamic> json) {
    return PurchasingProductOption(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? 'Product',
      sku: json['sku']?.toString() ?? '-',
      costPrice: _decimal(json['costPrice']),
      baseUnitId: json['baseUnitId']?.toString() ?? '',
    );
  }
}

/// One ordered line on a purchase order with received progress.
class PurchaseOrderLine {
  final String id;
  final String productId;
  final String productName;
  final String sku;
  final String unitId;
  final double orderedQuantity;
  final double receivedQuantity;
  final double unitCost;
  final double taxAmount;

  const PurchaseOrderLine({
    required this.id,
    required this.productId,
    required this.productName,
    required this.sku,
    required this.unitId,
    required this.orderedQuantity,
    required this.receivedQuantity,
    required this.unitCost,
    required this.taxAmount,
  });

  factory PurchaseOrderLine.fromJson(Map<String, dynamic> json) {
    final product = _nested(json['product']);
    return PurchaseOrderLine(
      id: json['id']?.toString() ?? '',
      productId: json['productId']?.toString() ?? '',
      productName: product?['name']?.toString() ?? 'Unknown product',
      sku: product?['sku']?.toString() ?? '-',
      unitId: json['unitId']?.toString() ?? '',
      orderedQuantity: _decimal(json['orderedQuantity']),
      receivedQuantity: _decimal(json['receivedQuantity']),
      unitCost: _decimal(json['unitCost']),
      taxAmount: _decimal(json['taxAmount']),
    );
  }

  /// Quantity still outstanding on this ordered line.
  double get remainingQuantity {
    final remaining = orderedQuantity - receivedQuantity;
    return remaining > 0 ? remaining : 0;
  }
}

/// Purchase order header with its ordered lines and receipt progress.
class PurchaseOrderRow {
  final String id;
  final String orderNumber;
  final String status;
  final String supplierName;
  final String warehouseName;
  final DateTime? expectedDate;
  final DateTime? createdAt;
  final int invoiceCount;
  final List<PurchaseOrderLine> lines;

  const PurchaseOrderRow({
    required this.id,
    required this.orderNumber,
    required this.status,
    required this.supplierName,
    required this.warehouseName,
    this.expectedDate,
    this.createdAt,
    this.invoiceCount = 0,
    this.lines = const [],
  });

  factory PurchaseOrderRow.fromJson(Map<String, dynamic> json) {
    final supplier = _nested(json['supplier']);
    final warehouse = _nested(json['warehouse']);
    final rawLines = json['items'] as List<dynamic>? ?? [];
    final invoices = json['invoices'] as List<dynamic>? ?? [];
    return PurchaseOrderRow(
      id: json['id']?.toString() ?? '',
      orderNumber: json['orderNumber']?.toString() ?? '-',
      status: json['status']?.toString() ?? 'UNKNOWN',
      supplierName: supplier?['name']?.toString() ?? '-',
      warehouseName: warehouse?['name']?.toString() ?? '-',
      expectedDate: _date(json['expectedDate']),
      createdAt: _date(json['createdAt']),
      invoiceCount: invoices.length,
      lines: rawLines
          .map((line) => PurchaseOrderLine.fromJson(line as Map<String, dynamic>))
          .toList(),
    );
  }

  /// Total ordered quantity across every line.
  double get totalOrdered =>
      lines.fold<double>(0, (sum, line) => sum + line.orderedQuantity);

  /// Total received quantity across every line.
  double get totalReceived =>
      lines.fold<double>(0, (sum, line) => sum + line.receivedQuantity);

  /// Total ordered value including line tax.
  double get totalValue => lines.fold<double>(
        0,
        (sum, line) => sum + line.orderedQuantity * line.unitCost + line.taxAmount,
      );

  /// Whether the order can still receive stock.
  bool get canReceive => status == 'APPROVED' || status == 'PARTIALLY_RECEIVED';
}

/// One line snapshot on a purchase invoice used for capped returns.
class PurchaseInvoiceLine {
  final String productId;
  final String productName;
  final double quantity;
  final double unitCost;
  final String? batchNumber;

  const PurchaseInvoiceLine({
    required this.productId,
    required this.productName,
    required this.quantity,
    required this.unitCost,
    this.batchNumber,
  });

  factory PurchaseInvoiceLine.fromJson(Map<String, dynamic> json) {
    final product = _nested(json['product']);
    return PurchaseInvoiceLine(
      productId: json['productId']?.toString() ?? '',
      productName: product?['name']?.toString() ?? 'Unknown product',
      quantity: _decimal(json['quantity']),
      unitCost: _decimal(json['unitCost']),
      batchNumber: json['batchNumber']?.toString(),
    );
  }
}

/// Purchase invoice header with its lines and return eligibility.
class PurchaseInvoiceRow {
  final String id;
  final String invoiceNumber;
  final String supplierName;
  final String status;
  final bool isReturn;
  final double totalAmount;
  final double paidAmount;
  final DateTime? createdAt;
  final List<PurchaseInvoiceLine> lines;

  const PurchaseInvoiceRow({
    required this.id,
    required this.invoiceNumber,
    required this.supplierName,
    required this.status,
    required this.isReturn,
    required this.totalAmount,
    required this.paidAmount,
    this.createdAt,
    this.lines = const [],
  });

  factory PurchaseInvoiceRow.fromJson(Map<String, dynamic> json) {
    final supplier = _nested(json['supplier']);
    final rawLines = json['items'] as List<dynamic>? ?? [];
    return PurchaseInvoiceRow(
      id: json['id']?.toString() ?? '',
      invoiceNumber: json['invoiceNumber']?.toString() ?? '-',
      supplierName: supplier?['name']?.toString() ?? '-',
      status: json['status']?.toString() ?? 'UNKNOWN',
      isReturn: json['isReturn'] == true,
      totalAmount: _decimal(json['totalAmount']),
      paidAmount: _decimal(json['paidAmount']),
      createdAt: _date(json['createdAt']),
      lines: rawLines
          .map((line) => PurchaseInvoiceLine.fromJson(line as Map<String, dynamic>))
          .toList(),
    );
  }

  /// Outstanding amount still payable to the supplier.
  double get outstandingAmount {
    final outstanding = totalAmount - paidAmount;
    return outstanding > 0 ? outstanding : 0;
  }
}
