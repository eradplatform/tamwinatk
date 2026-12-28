import 'package:decimal/decimal.dart';

/// Grocery unit of measure entity (`PCS`, `BOX`, `CTN`, `KG`, `G`, `L`, `ML`).
class UnitEntity {
  final String id;
  final String? code;
  final String name;
  final String? nameAr;
  final String symbol;
  final bool isFractional;

  const UnitEntity({
    required this.id,
    this.code,
    required this.name,
    this.nameAr,
    required this.symbol,
    this.isFractional = false,
  });

  factory UnitEntity.fromJson(Map<String, dynamic> json) => UnitEntity(
        id: json['id'] as String,
        code: json['code'] as String?,
        name: json['name'] as String? ?? '',
        nameAr: json['nameAr'] as String?,
        symbol: json['symbol'] as String? ?? '',
        isFractional: json['isFractional'] as bool? ?? false,
      );

  String displayName(bool isArabic) =>
      isArabic && nameAr != null && nameAr!.trim().isNotEmpty ? nameAr! : name;
}

/// Nested product category entity.
class CategoryEntity {
  final String id;
  final String? parentId;
  final String? parentName;
  final String name;
  final String? nameAr;
  final int sortOrder;
  final int productCount;
  final int childCount;

  const CategoryEntity({
    required this.id,
    this.parentId,
    this.parentName,
    required this.name,
    this.nameAr,
    this.sortOrder = 0,
    this.productCount = 0,
    this.childCount = 0,
  });

  factory CategoryEntity.fromJson(Map<String, dynamic> json) {
    final parent = json['parent'] as Map<String, dynamic>?;
    final countMap = json['_count'] as Map<String, dynamic>?;
    return CategoryEntity(
      id: json['id'] as String,
      parentId: json['parentId'] as String?,
      parentName: parent?['name'] as String?,
      name: json['name'] as String? ?? '',
      nameAr: json['nameAr'] as String?,
      sortOrder: int.tryParse('${json['sortOrder'] ?? 0}') ?? 0,
      productCount: int.tryParse('${countMap?['products'] ?? 0}') ?? 0,
      childCount: int.tryParse('${countMap?['children'] ?? 0}') ?? 0,
    );
  }
}

/// Barcode entry attached to a specific product & packaging unit.
class ProductBarcodeEntity {
  final String id;
  final String code;
  final String unitId;
  final String? unitSymbol;
  final bool isPrimary;

  const ProductBarcodeEntity({
    required this.id,
    required this.code,
    required this.unitId,
    this.unitSymbol,
    this.isPrimary = false,
  });

  factory ProductBarcodeEntity.fromJson(Map<String, dynamic> json) {
    final unit = json['unit'] as Map<String, dynamic>?;
    return ProductBarcodeEntity(
      id: json['id'] as String? ?? '',
      code: json['code'] as String? ?? '',
      unitId: json['unitId'] as String? ?? '',
      unitSymbol: unit?['symbol'] as String?,
      isPrimary: json['isPrimary'] as bool? ?? false,
    );
  }
}

/// Exact-Decimal unit conversion rule (e.g., 1 Box = 24 Pieces).
class ProductConversionEntity {
  final String id;
  final String unitId;
  final String? unitName;
  final String? unitSymbol;
  final Decimal conversionFactor;
  final Decimal? salePrice;
  final Decimal? costPrice;

  const ProductConversionEntity({
    required this.id,
    required this.unitId,
    this.unitName,
    this.unitSymbol,
    required this.conversionFactor,
    this.salePrice,
    this.costPrice,
  });

  factory ProductConversionEntity.fromJson(Map<String, dynamic> json) {
    final unit = json['unit'] as Map<String, dynamic>?;
    return ProductConversionEntity(
      id: json['id'] as String? ?? '',
      unitId: json['unitId'] as String? ?? '',
      unitName: unit?['name'] as String?,
      unitSymbol: unit?['symbol'] as String?,
      conversionFactor: Decimal.parse((json['conversionFactor'] ?? '1').toString()),
      salePrice: json['salePrice'] != null ? Decimal.parse(json['salePrice'].toString()) : null,
      costPrice: json['costPrice'] != null ? Decimal.parse(json['costPrice'].toString()) : null,
    );
  }
}

/// Pure Dart domain entity representing a grocery catalog product with exact Decimal pricing.
class ProductEntity {
  final String id;
  final String sku;
  final String name;
  final String? nameAr;
  final String? barcode;
  final Decimal costPrice;
  final Decimal salePrice;
  final Decimal? wholesalePrice;
  final Decimal taxRate;
  final Decimal minStockLevel;
  final double stockQty;
  final String? categoryId;
  final String? categoryName;
  final String? baseUnitId;
  final String? baseUnitName;
  final String? baseUnitSymbol;
  final bool trackBatches;
  final bool trackExpiry;
  final DateTime? expiryDate;
  final List<ProductBarcodeEntity> barcodes;
  final List<ProductConversionEntity> conversions;

  ProductEntity({
    required this.id,
    required this.sku,
    required this.name,
    this.nameAr,
    this.barcode,
    required this.costPrice,
    required this.salePrice,
    this.wholesalePrice,
    required this.taxRate,
    Decimal? minStockLevel,
    required this.stockQty,
    this.categoryId,
    this.categoryName,
    this.baseUnitId,
    this.baseUnitName,
    this.baseUnitSymbol,
    this.trackBatches = false,
    this.trackExpiry = false,
    this.expiryDate,
    this.barcodes = const [],
    this.conversions = const [],
  }) : minStockLevel = minStockLevel ?? Decimal.zero;

  factory ProductEntity.fromJson(Map<String, dynamic> json) {
    final rawBarcodes = (json['barcodes'] as List<dynamic>? ?? []);
    final parsedBarcodes = rawBarcodes
        .map((e) => ProductBarcodeEntity.fromJson(e as Map<String, dynamic>))
        .toList();
    final primaryBarcode = parsedBarcodes.where((b) => b.isPrimary).firstOrNull?.code ??
        (parsedBarcodes.isNotEmpty ? parsedBarcodes.first.code : null) ??
        json['barcode']?.toString();

    final rawConversions = (json['conversions'] as List<dynamic>? ?? []);
    final parsedConversions = rawConversions
        .map((e) => ProductConversionEntity.fromJson(e as Map<String, dynamic>))
        .toList();

    final category = json['category'] as Map<String, dynamic>?;
    final baseUnit = json['baseUnit'] as Map<String, dynamic>?;

    return ProductEntity(
      id: json['id'] as String,
      sku: json['sku'] as String,
      name: json['name'] as String,
      nameAr: json['nameAr'] as String?,
      barcode: primaryBarcode,
      costPrice: Decimal.parse(json['costPrice'].toString()),
      salePrice: Decimal.parse(json['salePrice'].toString()),
      wholesalePrice: json['wholesalePrice'] != null
          ? Decimal.parse(json['wholesalePrice'].toString())
          : null,
      taxRate: Decimal.parse((json['taxRate'] ?? '0').toString()),
      minStockLevel: Decimal.parse((json['minStockLevel'] ?? '0').toString()),
      stockQty: double.tryParse('${json['stockQty'] ?? 0}') ?? 0.0,
      categoryId: json['categoryId'] as String?,
      categoryName: category?['name'] as String?,
      baseUnitId: json['baseUnitId'] as String?,
      baseUnitName: baseUnit?['name'] as String?,
      baseUnitSymbol: baseUnit?['symbol'] as String?,
      trackBatches: json['trackBatches'] as bool? ?? false,
      trackExpiry: json['trackExpiry'] as bool? ?? false,
      expiryDate: json['expiryDate'] != null
          ? DateTime.tryParse(json['expiryDate'].toString())
          : null,
      barcodes: parsedBarcodes,
      conversions: parsedConversions,
    );
  }
}
