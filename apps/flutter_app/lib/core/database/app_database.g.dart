// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_database.dart';

// ignore_for_file: type=lint
class $LocalProductsTable extends LocalProducts
    with TableInfo<$LocalProductsTable, LocalProduct> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalProductsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
      'id', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _companyIdMeta =
      const VerificationMeta('companyId');
  @override
  late final GeneratedColumn<String> companyId = GeneratedColumn<String>(
      'company_id', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _skuMeta = const VerificationMeta('sku');
  @override
  late final GeneratedColumn<String> sku = GeneratedColumn<String>(
      'sku', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
      'name', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _nameArMeta = const VerificationMeta('nameAr');
  @override
  late final GeneratedColumn<String> nameAr = GeneratedColumn<String>(
      'name_ar', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _barcodeMeta =
      const VerificationMeta('barcode');
  @override
  late final GeneratedColumn<String> barcode = GeneratedColumn<String>(
      'barcode', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _salePriceMeta =
      const VerificationMeta('salePrice');
  @override
  late final GeneratedColumn<String> salePrice = GeneratedColumn<String>(
      'sale_price', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _costPriceMeta =
      const VerificationMeta('costPrice');
  @override
  late final GeneratedColumn<String> costPrice = GeneratedColumn<String>(
      'cost_price', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _taxRateMeta =
      const VerificationMeta('taxRate');
  @override
  late final GeneratedColumn<String> taxRate = GeneratedColumn<String>(
      'tax_rate', aliasedName, false,
      type: DriftSqlType.string,
      requiredDuringInsert: false,
      defaultValue: const Constant('0'));
  static const VerificationMeta _stockQtyMeta =
      const VerificationMeta('stockQty');
  @override
  late final GeneratedColumn<double> stockQty = GeneratedColumn<double>(
      'stock_qty', aliasedName, false,
      type: DriftSqlType.double,
      requiredDuringInsert: false,
      defaultValue: const Constant(0));
  static const VerificationMeta _versionMeta =
      const VerificationMeta('version');
  @override
  late final GeneratedColumn<int> version = GeneratedColumn<int>(
      'version', aliasedName, false,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultValue: const Constant(1));
  static const VerificationMeta _updatedAtMeta =
      const VerificationMeta('updatedAt');
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
      'updated_at', aliasedName, false,
      type: DriftSqlType.dateTime, requiredDuringInsert: true);
  @override
  List<GeneratedColumn> get $columns => [
        id,
        companyId,
        sku,
        name,
        nameAr,
        barcode,
        salePrice,
        costPrice,
        taxRate,
        stockQty,
        version,
        updatedAt
      ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_products';
  @override
  VerificationContext validateIntegrity(Insertable<LocalProduct> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('company_id')) {
      context.handle(_companyIdMeta,
          companyId.isAcceptableOrUnknown(data['company_id']!, _companyIdMeta));
    } else if (isInserting) {
      context.missing(_companyIdMeta);
    }
    if (data.containsKey('sku')) {
      context.handle(
          _skuMeta, sku.isAcceptableOrUnknown(data['sku']!, _skuMeta));
    } else if (isInserting) {
      context.missing(_skuMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
          _nameMeta, name.isAcceptableOrUnknown(data['name']!, _nameMeta));
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('name_ar')) {
      context.handle(_nameArMeta,
          nameAr.isAcceptableOrUnknown(data['name_ar']!, _nameArMeta));
    }
    if (data.containsKey('barcode')) {
      context.handle(_barcodeMeta,
          barcode.isAcceptableOrUnknown(data['barcode']!, _barcodeMeta));
    }
    if (data.containsKey('sale_price')) {
      context.handle(_salePriceMeta,
          salePrice.isAcceptableOrUnknown(data['sale_price']!, _salePriceMeta));
    } else if (isInserting) {
      context.missing(_salePriceMeta);
    }
    if (data.containsKey('cost_price')) {
      context.handle(_costPriceMeta,
          costPrice.isAcceptableOrUnknown(data['cost_price']!, _costPriceMeta));
    } else if (isInserting) {
      context.missing(_costPriceMeta);
    }
    if (data.containsKey('tax_rate')) {
      context.handle(_taxRateMeta,
          taxRate.isAcceptableOrUnknown(data['tax_rate']!, _taxRateMeta));
    }
    if (data.containsKey('stock_qty')) {
      context.handle(_stockQtyMeta,
          stockQty.isAcceptableOrUnknown(data['stock_qty']!, _stockQtyMeta));
    }
    if (data.containsKey('version')) {
      context.handle(_versionMeta,
          version.isAcceptableOrUnknown(data['version']!, _versionMeta));
    }
    if (data.containsKey('updated_at')) {
      context.handle(_updatedAtMeta,
          updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta));
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  LocalProduct map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalProduct(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      companyId: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}company_id'])!,
      sku: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}sku'])!,
      name: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}name'])!,
      nameAr: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}name_ar']),
      barcode: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}barcode']),
      salePrice: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}sale_price'])!,
      costPrice: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}cost_price'])!,
      taxRate: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}tax_rate'])!,
      stockQty: attachedDatabase.typeMapping
          .read(DriftSqlType.double, data['${effectivePrefix}stock_qty'])!,
      version: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}version'])!,
      updatedAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}updated_at'])!,
    );
  }

  @override
  $LocalProductsTable createAlias(String alias) {
    return $LocalProductsTable(attachedDatabase, alias);
  }
}

class LocalProduct extends DataClass implements Insertable<LocalProduct> {
  /// Server-assigned product UUID
  final String id;

  /// Owning company UUID
  final String companyId;

  /// Unique product SKU
  final String sku;

  /// English product display name
  final String name;

  /// Optional Arabic product display name
  final String? nameAr;

  /// Primary scanned barcode value
  final String? barcode;

  /// Retail selling price stored as exact Decimal string
  final String salePrice;

  /// Cost price stored as exact Decimal string
  final String costPrice;

  /// Tax rate percentage stored as exact Decimal string
  final String taxRate;

  /// Cached warehouse stock quantity
  final double stockQty;

  /// Optimistic concurrency version counter
  final int version;

  /// Last server update timestamp for incremental delta pulls
  final DateTime updatedAt;
  const LocalProduct(
      {required this.id,
      required this.companyId,
      required this.sku,
      required this.name,
      this.nameAr,
      this.barcode,
      required this.salePrice,
      required this.costPrice,
      required this.taxRate,
      required this.stockQty,
      required this.version,
      required this.updatedAt});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['company_id'] = Variable<String>(companyId);
    map['sku'] = Variable<String>(sku);
    map['name'] = Variable<String>(name);
    if (!nullToAbsent || nameAr != null) {
      map['name_ar'] = Variable<String>(nameAr);
    }
    if (!nullToAbsent || barcode != null) {
      map['barcode'] = Variable<String>(barcode);
    }
    map['sale_price'] = Variable<String>(salePrice);
    map['cost_price'] = Variable<String>(costPrice);
    map['tax_rate'] = Variable<String>(taxRate);
    map['stock_qty'] = Variable<double>(stockQty);
    map['version'] = Variable<int>(version);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  LocalProductsCompanion toCompanion(bool nullToAbsent) {
    return LocalProductsCompanion(
      id: Value(id),
      companyId: Value(companyId),
      sku: Value(sku),
      name: Value(name),
      nameAr:
          nameAr == null && nullToAbsent ? const Value.absent() : Value(nameAr),
      barcode: barcode == null && nullToAbsent
          ? const Value.absent()
          : Value(barcode),
      salePrice: Value(salePrice),
      costPrice: Value(costPrice),
      taxRate: Value(taxRate),
      stockQty: Value(stockQty),
      version: Value(version),
      updatedAt: Value(updatedAt),
    );
  }

  factory LocalProduct.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalProduct(
      id: serializer.fromJson<String>(json['id']),
      companyId: serializer.fromJson<String>(json['companyId']),
      sku: serializer.fromJson<String>(json['sku']),
      name: serializer.fromJson<String>(json['name']),
      nameAr: serializer.fromJson<String?>(json['nameAr']),
      barcode: serializer.fromJson<String?>(json['barcode']),
      salePrice: serializer.fromJson<String>(json['salePrice']),
      costPrice: serializer.fromJson<String>(json['costPrice']),
      taxRate: serializer.fromJson<String>(json['taxRate']),
      stockQty: serializer.fromJson<double>(json['stockQty']),
      version: serializer.fromJson<int>(json['version']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'companyId': serializer.toJson<String>(companyId),
      'sku': serializer.toJson<String>(sku),
      'name': serializer.toJson<String>(name),
      'nameAr': serializer.toJson<String?>(nameAr),
      'barcode': serializer.toJson<String?>(barcode),
      'salePrice': serializer.toJson<String>(salePrice),
      'costPrice': serializer.toJson<String>(costPrice),
      'taxRate': serializer.toJson<String>(taxRate),
      'stockQty': serializer.toJson<double>(stockQty),
      'version': serializer.toJson<int>(version),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  LocalProduct copyWith(
          {String? id,
          String? companyId,
          String? sku,
          String? name,
          Value<String?> nameAr = const Value.absent(),
          Value<String?> barcode = const Value.absent(),
          String? salePrice,
          String? costPrice,
          String? taxRate,
          double? stockQty,
          int? version,
          DateTime? updatedAt}) =>
      LocalProduct(
        id: id ?? this.id,
        companyId: companyId ?? this.companyId,
        sku: sku ?? this.sku,
        name: name ?? this.name,
        nameAr: nameAr.present ? nameAr.value : this.nameAr,
        barcode: barcode.present ? barcode.value : this.barcode,
        salePrice: salePrice ?? this.salePrice,
        costPrice: costPrice ?? this.costPrice,
        taxRate: taxRate ?? this.taxRate,
        stockQty: stockQty ?? this.stockQty,
        version: version ?? this.version,
        updatedAt: updatedAt ?? this.updatedAt,
      );
  LocalProduct copyWithCompanion(LocalProductsCompanion data) {
    return LocalProduct(
      id: data.id.present ? data.id.value : this.id,
      companyId: data.companyId.present ? data.companyId.value : this.companyId,
      sku: data.sku.present ? data.sku.value : this.sku,
      name: data.name.present ? data.name.value : this.name,
      nameAr: data.nameAr.present ? data.nameAr.value : this.nameAr,
      barcode: data.barcode.present ? data.barcode.value : this.barcode,
      salePrice: data.salePrice.present ? data.salePrice.value : this.salePrice,
      costPrice: data.costPrice.present ? data.costPrice.value : this.costPrice,
      taxRate: data.taxRate.present ? data.taxRate.value : this.taxRate,
      stockQty: data.stockQty.present ? data.stockQty.value : this.stockQty,
      version: data.version.present ? data.version.value : this.version,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalProduct(')
          ..write('id: $id, ')
          ..write('companyId: $companyId, ')
          ..write('sku: $sku, ')
          ..write('name: $name, ')
          ..write('nameAr: $nameAr, ')
          ..write('barcode: $barcode, ')
          ..write('salePrice: $salePrice, ')
          ..write('costPrice: $costPrice, ')
          ..write('taxRate: $taxRate, ')
          ..write('stockQty: $stockQty, ')
          ..write('version: $version, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, companyId, sku, name, nameAr, barcode,
      salePrice, costPrice, taxRate, stockQty, version, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalProduct &&
          other.id == this.id &&
          other.companyId == this.companyId &&
          other.sku == this.sku &&
          other.name == this.name &&
          other.nameAr == this.nameAr &&
          other.barcode == this.barcode &&
          other.salePrice == this.salePrice &&
          other.costPrice == this.costPrice &&
          other.taxRate == this.taxRate &&
          other.stockQty == this.stockQty &&
          other.version == this.version &&
          other.updatedAt == this.updatedAt);
}

class LocalProductsCompanion extends UpdateCompanion<LocalProduct> {
  final Value<String> id;
  final Value<String> companyId;
  final Value<String> sku;
  final Value<String> name;
  final Value<String?> nameAr;
  final Value<String?> barcode;
  final Value<String> salePrice;
  final Value<String> costPrice;
  final Value<String> taxRate;
  final Value<double> stockQty;
  final Value<int> version;
  final Value<DateTime> updatedAt;
  final Value<int> rowid;
  const LocalProductsCompanion({
    this.id = const Value.absent(),
    this.companyId = const Value.absent(),
    this.sku = const Value.absent(),
    this.name = const Value.absent(),
    this.nameAr = const Value.absent(),
    this.barcode = const Value.absent(),
    this.salePrice = const Value.absent(),
    this.costPrice = const Value.absent(),
    this.taxRate = const Value.absent(),
    this.stockQty = const Value.absent(),
    this.version = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalProductsCompanion.insert({
    required String id,
    required String companyId,
    required String sku,
    required String name,
    this.nameAr = const Value.absent(),
    this.barcode = const Value.absent(),
    required String salePrice,
    required String costPrice,
    this.taxRate = const Value.absent(),
    this.stockQty = const Value.absent(),
    this.version = const Value.absent(),
    required DateTime updatedAt,
    this.rowid = const Value.absent(),
  })  : id = Value(id),
        companyId = Value(companyId),
        sku = Value(sku),
        name = Value(name),
        salePrice = Value(salePrice),
        costPrice = Value(costPrice),
        updatedAt = Value(updatedAt);
  static Insertable<LocalProduct> custom({
    Expression<String>? id,
    Expression<String>? companyId,
    Expression<String>? sku,
    Expression<String>? name,
    Expression<String>? nameAr,
    Expression<String>? barcode,
    Expression<String>? salePrice,
    Expression<String>? costPrice,
    Expression<String>? taxRate,
    Expression<double>? stockQty,
    Expression<int>? version,
    Expression<DateTime>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (companyId != null) 'company_id': companyId,
      if (sku != null) 'sku': sku,
      if (name != null) 'name': name,
      if (nameAr != null) 'name_ar': nameAr,
      if (barcode != null) 'barcode': barcode,
      if (salePrice != null) 'sale_price': salePrice,
      if (costPrice != null) 'cost_price': costPrice,
      if (taxRate != null) 'tax_rate': taxRate,
      if (stockQty != null) 'stock_qty': stockQty,
      if (version != null) 'version': version,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LocalProductsCompanion copyWith(
      {Value<String>? id,
      Value<String>? companyId,
      Value<String>? sku,
      Value<String>? name,
      Value<String?>? nameAr,
      Value<String?>? barcode,
      Value<String>? salePrice,
      Value<String>? costPrice,
      Value<String>? taxRate,
      Value<double>? stockQty,
      Value<int>? version,
      Value<DateTime>? updatedAt,
      Value<int>? rowid}) {
    return LocalProductsCompanion(
      id: id ?? this.id,
      companyId: companyId ?? this.companyId,
      sku: sku ?? this.sku,
      name: name ?? this.name,
      nameAr: nameAr ?? this.nameAr,
      barcode: barcode ?? this.barcode,
      salePrice: salePrice ?? this.salePrice,
      costPrice: costPrice ?? this.costPrice,
      taxRate: taxRate ?? this.taxRate,
      stockQty: stockQty ?? this.stockQty,
      version: version ?? this.version,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (companyId.present) {
      map['company_id'] = Variable<String>(companyId.value);
    }
    if (sku.present) {
      map['sku'] = Variable<String>(sku.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (nameAr.present) {
      map['name_ar'] = Variable<String>(nameAr.value);
    }
    if (barcode.present) {
      map['barcode'] = Variable<String>(barcode.value);
    }
    if (salePrice.present) {
      map['sale_price'] = Variable<String>(salePrice.value);
    }
    if (costPrice.present) {
      map['cost_price'] = Variable<String>(costPrice.value);
    }
    if (taxRate.present) {
      map['tax_rate'] = Variable<String>(taxRate.value);
    }
    if (stockQty.present) {
      map['stock_qty'] = Variable<double>(stockQty.value);
    }
    if (version.present) {
      map['version'] = Variable<int>(version.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalProductsCompanion(')
          ..write('id: $id, ')
          ..write('companyId: $companyId, ')
          ..write('sku: $sku, ')
          ..write('name: $name, ')
          ..write('nameAr: $nameAr, ')
          ..write('barcode: $barcode, ')
          ..write('salePrice: $salePrice, ')
          ..write('costPrice: $costPrice, ')
          ..write('taxRate: $taxRate, ')
          ..write('stockQty: $stockQty, ')
          ..write('version: $version, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LocalSalesInvoicesTable extends LocalSalesInvoices
    with TableInfo<$LocalSalesInvoicesTable, LocalSalesInvoice> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalSalesInvoicesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
      'id', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _branchIdMeta =
      const VerificationMeta('branchId');
  @override
  late final GeneratedColumn<String> branchId = GeneratedColumn<String>(
      'branch_id', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _warehouseIdMeta =
      const VerificationMeta('warehouseId');
  @override
  late final GeneratedColumn<String> warehouseId = GeneratedColumn<String>(
      'warehouse_id', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _invoiceNumberMeta =
      const VerificationMeta('invoiceNumber');
  @override
  late final GeneratedColumn<String> invoiceNumber = GeneratedColumn<String>(
      'invoice_number', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _subtotalMeta =
      const VerificationMeta('subtotal');
  @override
  late final GeneratedColumn<String> subtotal = GeneratedColumn<String>(
      'subtotal', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _discountAmountMeta =
      const VerificationMeta('discountAmount');
  @override
  late final GeneratedColumn<String> discountAmount = GeneratedColumn<String>(
      'discount_amount', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _taxAmountMeta =
      const VerificationMeta('taxAmount');
  @override
  late final GeneratedColumn<String> taxAmount = GeneratedColumn<String>(
      'tax_amount', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _totalAmountMeta =
      const VerificationMeta('totalAmount');
  @override
  late final GeneratedColumn<String> totalAmount = GeneratedColumn<String>(
      'total_amount', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _paidAmountMeta =
      const VerificationMeta('paidAmount');
  @override
  late final GeneratedColumn<String> paidAmount = GeneratedColumn<String>(
      'paid_amount', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _isHeldMeta = const VerificationMeta('isHeld');
  @override
  late final GeneratedColumn<bool> isHeld = GeneratedColumn<bool>(
      'is_held', aliasedName, false,
      type: DriftSqlType.bool,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('CHECK ("is_held" IN (0, 1))'),
      defaultValue: const Constant(false));
  static const VerificationMeta _idempotencyKeyMeta =
      const VerificationMeta('idempotencyKey');
  @override
  late final GeneratedColumn<String> idempotencyKey = GeneratedColumn<String>(
      'idempotency_key', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _createdAtMeta =
      const VerificationMeta('createdAt');
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
      'created_at', aliasedName, false,
      type: DriftSqlType.dateTime, requiredDuringInsert: true);
  @override
  List<GeneratedColumn> get $columns => [
        id,
        branchId,
        warehouseId,
        invoiceNumber,
        subtotal,
        discountAmount,
        taxAmount,
        totalAmount,
        paidAmount,
        isHeld,
        idempotencyKey,
        createdAt
      ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_sales_invoices';
  @override
  VerificationContext validateIntegrity(Insertable<LocalSalesInvoice> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('branch_id')) {
      context.handle(_branchIdMeta,
          branchId.isAcceptableOrUnknown(data['branch_id']!, _branchIdMeta));
    } else if (isInserting) {
      context.missing(_branchIdMeta);
    }
    if (data.containsKey('warehouse_id')) {
      context.handle(
          _warehouseIdMeta,
          warehouseId.isAcceptableOrUnknown(
              data['warehouse_id']!, _warehouseIdMeta));
    } else if (isInserting) {
      context.missing(_warehouseIdMeta);
    }
    if (data.containsKey('invoice_number')) {
      context.handle(
          _invoiceNumberMeta,
          invoiceNumber.isAcceptableOrUnknown(
              data['invoice_number']!, _invoiceNumberMeta));
    } else if (isInserting) {
      context.missing(_invoiceNumberMeta);
    }
    if (data.containsKey('subtotal')) {
      context.handle(_subtotalMeta,
          subtotal.isAcceptableOrUnknown(data['subtotal']!, _subtotalMeta));
    } else if (isInserting) {
      context.missing(_subtotalMeta);
    }
    if (data.containsKey('discount_amount')) {
      context.handle(
          _discountAmountMeta,
          discountAmount.isAcceptableOrUnknown(
              data['discount_amount']!, _discountAmountMeta));
    } else if (isInserting) {
      context.missing(_discountAmountMeta);
    }
    if (data.containsKey('tax_amount')) {
      context.handle(_taxAmountMeta,
          taxAmount.isAcceptableOrUnknown(data['tax_amount']!, _taxAmountMeta));
    } else if (isInserting) {
      context.missing(_taxAmountMeta);
    }
    if (data.containsKey('total_amount')) {
      context.handle(
          _totalAmountMeta,
          totalAmount.isAcceptableOrUnknown(
              data['total_amount']!, _totalAmountMeta));
    } else if (isInserting) {
      context.missing(_totalAmountMeta);
    }
    if (data.containsKey('paid_amount')) {
      context.handle(
          _paidAmountMeta,
          paidAmount.isAcceptableOrUnknown(
              data['paid_amount']!, _paidAmountMeta));
    } else if (isInserting) {
      context.missing(_paidAmountMeta);
    }
    if (data.containsKey('is_held')) {
      context.handle(_isHeldMeta,
          isHeld.isAcceptableOrUnknown(data['is_held']!, _isHeldMeta));
    }
    if (data.containsKey('idempotency_key')) {
      context.handle(
          _idempotencyKeyMeta,
          idempotencyKey.isAcceptableOrUnknown(
              data['idempotency_key']!, _idempotencyKeyMeta));
    } else if (isInserting) {
      context.missing(_idempotencyKeyMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(_createdAtMeta,
          createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta));
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  LocalSalesInvoice map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalSalesInvoice(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      branchId: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}branch_id'])!,
      warehouseId: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}warehouse_id'])!,
      invoiceNumber: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}invoice_number'])!,
      subtotal: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}subtotal'])!,
      discountAmount: attachedDatabase.typeMapping.read(
          DriftSqlType.string, data['${effectivePrefix}discount_amount'])!,
      taxAmount: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}tax_amount'])!,
      totalAmount: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}total_amount'])!,
      paidAmount: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}paid_amount'])!,
      isHeld: attachedDatabase.typeMapping
          .read(DriftSqlType.bool, data['${effectivePrefix}is_held'])!,
      idempotencyKey: attachedDatabase.typeMapping.read(
          DriftSqlType.string, data['${effectivePrefix}idempotency_key'])!,
      createdAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}created_at'])!,
    );
  }

  @override
  $LocalSalesInvoicesTable createAlias(String alias) {
    return $LocalSalesInvoicesTable(attachedDatabase, alias);
  }
}

class LocalSalesInvoice extends DataClass
    implements Insertable<LocalSalesInvoice> {
  /// Client-generated invoice UUID
  final String id;

  /// Branch UUID where sale occurred
  final String branchId;

  /// Warehouse UUID from which stock is deducted
  final String warehouseId;

  /// Human-readable POS receipt number
  final String invoiceNumber;

  /// Pre-discount, pre-tax subtotal stored as Decimal string
  final String subtotal;

  /// Total discount amount stored as Decimal string
  final String discountAmount;

  /// Total tax amount stored as Decimal string
  final String taxAmount;

  /// Grand invoice total stored as Decimal string
  final String totalAmount;

  /// Paid tender total stored as Decimal string
  final String paidAmount;

  /// True when transaction is parked as a held cart
  final bool isHeld;

  /// Unique idempotency UUID preventing duplicate server syncs
  final String idempotencyKey;

  /// Local transaction creation timestamp
  final DateTime createdAt;
  const LocalSalesInvoice(
      {required this.id,
      required this.branchId,
      required this.warehouseId,
      required this.invoiceNumber,
      required this.subtotal,
      required this.discountAmount,
      required this.taxAmount,
      required this.totalAmount,
      required this.paidAmount,
      required this.isHeld,
      required this.idempotencyKey,
      required this.createdAt});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['branch_id'] = Variable<String>(branchId);
    map['warehouse_id'] = Variable<String>(warehouseId);
    map['invoice_number'] = Variable<String>(invoiceNumber);
    map['subtotal'] = Variable<String>(subtotal);
    map['discount_amount'] = Variable<String>(discountAmount);
    map['tax_amount'] = Variable<String>(taxAmount);
    map['total_amount'] = Variable<String>(totalAmount);
    map['paid_amount'] = Variable<String>(paidAmount);
    map['is_held'] = Variable<bool>(isHeld);
    map['idempotency_key'] = Variable<String>(idempotencyKey);
    map['created_at'] = Variable<DateTime>(createdAt);
    return map;
  }

  LocalSalesInvoicesCompanion toCompanion(bool nullToAbsent) {
    return LocalSalesInvoicesCompanion(
      id: Value(id),
      branchId: Value(branchId),
      warehouseId: Value(warehouseId),
      invoiceNumber: Value(invoiceNumber),
      subtotal: Value(subtotal),
      discountAmount: Value(discountAmount),
      taxAmount: Value(taxAmount),
      totalAmount: Value(totalAmount),
      paidAmount: Value(paidAmount),
      isHeld: Value(isHeld),
      idempotencyKey: Value(idempotencyKey),
      createdAt: Value(createdAt),
    );
  }

  factory LocalSalesInvoice.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalSalesInvoice(
      id: serializer.fromJson<String>(json['id']),
      branchId: serializer.fromJson<String>(json['branchId']),
      warehouseId: serializer.fromJson<String>(json['warehouseId']),
      invoiceNumber: serializer.fromJson<String>(json['invoiceNumber']),
      subtotal: serializer.fromJson<String>(json['subtotal']),
      discountAmount: serializer.fromJson<String>(json['discountAmount']),
      taxAmount: serializer.fromJson<String>(json['taxAmount']),
      totalAmount: serializer.fromJson<String>(json['totalAmount']),
      paidAmount: serializer.fromJson<String>(json['paidAmount']),
      isHeld: serializer.fromJson<bool>(json['isHeld']),
      idempotencyKey: serializer.fromJson<String>(json['idempotencyKey']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'branchId': serializer.toJson<String>(branchId),
      'warehouseId': serializer.toJson<String>(warehouseId),
      'invoiceNumber': serializer.toJson<String>(invoiceNumber),
      'subtotal': serializer.toJson<String>(subtotal),
      'discountAmount': serializer.toJson<String>(discountAmount),
      'taxAmount': serializer.toJson<String>(taxAmount),
      'totalAmount': serializer.toJson<String>(totalAmount),
      'paidAmount': serializer.toJson<String>(paidAmount),
      'isHeld': serializer.toJson<bool>(isHeld),
      'idempotencyKey': serializer.toJson<String>(idempotencyKey),
      'createdAt': serializer.toJson<DateTime>(createdAt),
    };
  }

  LocalSalesInvoice copyWith(
          {String? id,
          String? branchId,
          String? warehouseId,
          String? invoiceNumber,
          String? subtotal,
          String? discountAmount,
          String? taxAmount,
          String? totalAmount,
          String? paidAmount,
          bool? isHeld,
          String? idempotencyKey,
          DateTime? createdAt}) =>
      LocalSalesInvoice(
        id: id ?? this.id,
        branchId: branchId ?? this.branchId,
        warehouseId: warehouseId ?? this.warehouseId,
        invoiceNumber: invoiceNumber ?? this.invoiceNumber,
        subtotal: subtotal ?? this.subtotal,
        discountAmount: discountAmount ?? this.discountAmount,
        taxAmount: taxAmount ?? this.taxAmount,
        totalAmount: totalAmount ?? this.totalAmount,
        paidAmount: paidAmount ?? this.paidAmount,
        isHeld: isHeld ?? this.isHeld,
        idempotencyKey: idempotencyKey ?? this.idempotencyKey,
        createdAt: createdAt ?? this.createdAt,
      );
  LocalSalesInvoice copyWithCompanion(LocalSalesInvoicesCompanion data) {
    return LocalSalesInvoice(
      id: data.id.present ? data.id.value : this.id,
      branchId: data.branchId.present ? data.branchId.value : this.branchId,
      warehouseId:
          data.warehouseId.present ? data.warehouseId.value : this.warehouseId,
      invoiceNumber: data.invoiceNumber.present
          ? data.invoiceNumber.value
          : this.invoiceNumber,
      subtotal: data.subtotal.present ? data.subtotal.value : this.subtotal,
      discountAmount: data.discountAmount.present
          ? data.discountAmount.value
          : this.discountAmount,
      taxAmount: data.taxAmount.present ? data.taxAmount.value : this.taxAmount,
      totalAmount:
          data.totalAmount.present ? data.totalAmount.value : this.totalAmount,
      paidAmount:
          data.paidAmount.present ? data.paidAmount.value : this.paidAmount,
      isHeld: data.isHeld.present ? data.isHeld.value : this.isHeld,
      idempotencyKey: data.idempotencyKey.present
          ? data.idempotencyKey.value
          : this.idempotencyKey,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalSalesInvoice(')
          ..write('id: $id, ')
          ..write('branchId: $branchId, ')
          ..write('warehouseId: $warehouseId, ')
          ..write('invoiceNumber: $invoiceNumber, ')
          ..write('subtotal: $subtotal, ')
          ..write('discountAmount: $discountAmount, ')
          ..write('taxAmount: $taxAmount, ')
          ..write('totalAmount: $totalAmount, ')
          ..write('paidAmount: $paidAmount, ')
          ..write('isHeld: $isHeld, ')
          ..write('idempotencyKey: $idempotencyKey, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
      id,
      branchId,
      warehouseId,
      invoiceNumber,
      subtotal,
      discountAmount,
      taxAmount,
      totalAmount,
      paidAmount,
      isHeld,
      idempotencyKey,
      createdAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalSalesInvoice &&
          other.id == this.id &&
          other.branchId == this.branchId &&
          other.warehouseId == this.warehouseId &&
          other.invoiceNumber == this.invoiceNumber &&
          other.subtotal == this.subtotal &&
          other.discountAmount == this.discountAmount &&
          other.taxAmount == this.taxAmount &&
          other.totalAmount == this.totalAmount &&
          other.paidAmount == this.paidAmount &&
          other.isHeld == this.isHeld &&
          other.idempotencyKey == this.idempotencyKey &&
          other.createdAt == this.createdAt);
}

class LocalSalesInvoicesCompanion extends UpdateCompanion<LocalSalesInvoice> {
  final Value<String> id;
  final Value<String> branchId;
  final Value<String> warehouseId;
  final Value<String> invoiceNumber;
  final Value<String> subtotal;
  final Value<String> discountAmount;
  final Value<String> taxAmount;
  final Value<String> totalAmount;
  final Value<String> paidAmount;
  final Value<bool> isHeld;
  final Value<String> idempotencyKey;
  final Value<DateTime> createdAt;
  final Value<int> rowid;
  const LocalSalesInvoicesCompanion({
    this.id = const Value.absent(),
    this.branchId = const Value.absent(),
    this.warehouseId = const Value.absent(),
    this.invoiceNumber = const Value.absent(),
    this.subtotal = const Value.absent(),
    this.discountAmount = const Value.absent(),
    this.taxAmount = const Value.absent(),
    this.totalAmount = const Value.absent(),
    this.paidAmount = const Value.absent(),
    this.isHeld = const Value.absent(),
    this.idempotencyKey = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalSalesInvoicesCompanion.insert({
    required String id,
    required String branchId,
    required String warehouseId,
    required String invoiceNumber,
    required String subtotal,
    required String discountAmount,
    required String taxAmount,
    required String totalAmount,
    required String paidAmount,
    this.isHeld = const Value.absent(),
    required String idempotencyKey,
    required DateTime createdAt,
    this.rowid = const Value.absent(),
  })  : id = Value(id),
        branchId = Value(branchId),
        warehouseId = Value(warehouseId),
        invoiceNumber = Value(invoiceNumber),
        subtotal = Value(subtotal),
        discountAmount = Value(discountAmount),
        taxAmount = Value(taxAmount),
        totalAmount = Value(totalAmount),
        paidAmount = Value(paidAmount),
        idempotencyKey = Value(idempotencyKey),
        createdAt = Value(createdAt);
  static Insertable<LocalSalesInvoice> custom({
    Expression<String>? id,
    Expression<String>? branchId,
    Expression<String>? warehouseId,
    Expression<String>? invoiceNumber,
    Expression<String>? subtotal,
    Expression<String>? discountAmount,
    Expression<String>? taxAmount,
    Expression<String>? totalAmount,
    Expression<String>? paidAmount,
    Expression<bool>? isHeld,
    Expression<String>? idempotencyKey,
    Expression<DateTime>? createdAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (branchId != null) 'branch_id': branchId,
      if (warehouseId != null) 'warehouse_id': warehouseId,
      if (invoiceNumber != null) 'invoice_number': invoiceNumber,
      if (subtotal != null) 'subtotal': subtotal,
      if (discountAmount != null) 'discount_amount': discountAmount,
      if (taxAmount != null) 'tax_amount': taxAmount,
      if (totalAmount != null) 'total_amount': totalAmount,
      if (paidAmount != null) 'paid_amount': paidAmount,
      if (isHeld != null) 'is_held': isHeld,
      if (idempotencyKey != null) 'idempotency_key': idempotencyKey,
      if (createdAt != null) 'created_at': createdAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LocalSalesInvoicesCompanion copyWith(
      {Value<String>? id,
      Value<String>? branchId,
      Value<String>? warehouseId,
      Value<String>? invoiceNumber,
      Value<String>? subtotal,
      Value<String>? discountAmount,
      Value<String>? taxAmount,
      Value<String>? totalAmount,
      Value<String>? paidAmount,
      Value<bool>? isHeld,
      Value<String>? idempotencyKey,
      Value<DateTime>? createdAt,
      Value<int>? rowid}) {
    return LocalSalesInvoicesCompanion(
      id: id ?? this.id,
      branchId: branchId ?? this.branchId,
      warehouseId: warehouseId ?? this.warehouseId,
      invoiceNumber: invoiceNumber ?? this.invoiceNumber,
      subtotal: subtotal ?? this.subtotal,
      discountAmount: discountAmount ?? this.discountAmount,
      taxAmount: taxAmount ?? this.taxAmount,
      totalAmount: totalAmount ?? this.totalAmount,
      paidAmount: paidAmount ?? this.paidAmount,
      isHeld: isHeld ?? this.isHeld,
      idempotencyKey: idempotencyKey ?? this.idempotencyKey,
      createdAt: createdAt ?? this.createdAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (branchId.present) {
      map['branch_id'] = Variable<String>(branchId.value);
    }
    if (warehouseId.present) {
      map['warehouse_id'] = Variable<String>(warehouseId.value);
    }
    if (invoiceNumber.present) {
      map['invoice_number'] = Variable<String>(invoiceNumber.value);
    }
    if (subtotal.present) {
      map['subtotal'] = Variable<String>(subtotal.value);
    }
    if (discountAmount.present) {
      map['discount_amount'] = Variable<String>(discountAmount.value);
    }
    if (taxAmount.present) {
      map['tax_amount'] = Variable<String>(taxAmount.value);
    }
    if (totalAmount.present) {
      map['total_amount'] = Variable<String>(totalAmount.value);
    }
    if (paidAmount.present) {
      map['paid_amount'] = Variable<String>(paidAmount.value);
    }
    if (isHeld.present) {
      map['is_held'] = Variable<bool>(isHeld.value);
    }
    if (idempotencyKey.present) {
      map['idempotency_key'] = Variable<String>(idempotencyKey.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalSalesInvoicesCompanion(')
          ..write('id: $id, ')
          ..write('branchId: $branchId, ')
          ..write('warehouseId: $warehouseId, ')
          ..write('invoiceNumber: $invoiceNumber, ')
          ..write('subtotal: $subtotal, ')
          ..write('discountAmount: $discountAmount, ')
          ..write('taxAmount: $taxAmount, ')
          ..write('totalAmount: $totalAmount, ')
          ..write('paidAmount: $paidAmount, ')
          ..write('isHeld: $isHeld, ')
          ..write('idempotencyKey: $idempotencyKey, ')
          ..write('createdAt: $createdAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SyncOutboxTable extends SyncOutbox
    with TableInfo<$SyncOutboxTable, SyncOutboxData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SyncOutboxTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
      'id', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _idempotencyKeyMeta =
      const VerificationMeta('idempotencyKey');
  @override
  late final GeneratedColumn<String> idempotencyKey = GeneratedColumn<String>(
      'idempotency_key', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _entityTypeMeta =
      const VerificationMeta('entityType');
  @override
  late final GeneratedColumn<String> entityType = GeneratedColumn<String>(
      'entity_type', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _entityIdMeta =
      const VerificationMeta('entityId');
  @override
  late final GeneratedColumn<String> entityId = GeneratedColumn<String>(
      'entity_id', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _payloadMeta =
      const VerificationMeta('payload');
  @override
  late final GeneratedColumn<String> payload = GeneratedColumn<String>(
      'payload', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
      'status', aliasedName, false,
      type: DriftSqlType.string,
      requiredDuringInsert: false,
      defaultValue: const Constant('PENDING'));
  static const VerificationMeta _retryCountMeta =
      const VerificationMeta('retryCount');
  @override
  late final GeneratedColumn<int> retryCount = GeneratedColumn<int>(
      'retry_count', aliasedName, false,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultValue: const Constant(0));
  static const VerificationMeta _nextRetryAtMeta =
      const VerificationMeta('nextRetryAt');
  @override
  late final GeneratedColumn<DateTime> nextRetryAt = GeneratedColumn<DateTime>(
      'next_retry_at', aliasedName, true,
      type: DriftSqlType.dateTime, requiredDuringInsert: false);
  static const VerificationMeta _deviceIdMeta =
      const VerificationMeta('deviceId');
  @override
  late final GeneratedColumn<String> deviceId = GeneratedColumn<String>(
      'device_id', aliasedName, false,
      type: DriftSqlType.string,
      requiredDuringInsert: false,
      defaultValue: const Constant(''));
  static const VerificationMeta _leaseNonceMeta =
      const VerificationMeta('leaseNonce');
  @override
  late final GeneratedColumn<String> leaseNonce = GeneratedColumn<String>(
      'lease_nonce', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _seqMeta = const VerificationMeta('seq');
  @override
  late final GeneratedColumn<int> seq = GeneratedColumn<int>(
      'seq', aliasedName, false,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultValue: const Constant(0));
  static const VerificationMeta _prevOpHashMeta =
      const VerificationMeta('prevOpHash');
  @override
  late final GeneratedColumn<String> prevOpHash = GeneratedColumn<String>(
      'prev_op_hash', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _payloadHashMeta =
      const VerificationMeta('payloadHash');
  @override
  late final GeneratedColumn<String> payloadHash = GeneratedColumn<String>(
      'payload_hash', aliasedName, false,
      type: DriftSqlType.string,
      requiredDuringInsert: false,
      defaultValue: const Constant(''));
  static const VerificationMeta _opHashMeta = const VerificationMeta('opHash');
  @override
  late final GeneratedColumn<String> opHash = GeneratedColumn<String>(
      'op_hash', aliasedName, false,
      type: DriftSqlType.string,
      requiredDuringInsert: false,
      defaultValue: const Constant(''));
  static const VerificationMeta _lastErrorCodeMeta =
      const VerificationMeta('lastErrorCode');
  @override
  late final GeneratedColumn<String> lastErrorCode = GeneratedColumn<String>(
      'last_error_code', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _lastErrorMeta =
      const VerificationMeta('lastError');
  @override
  late final GeneratedColumn<String> lastError = GeneratedColumn<String>(
      'last_error', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _createdAtMeta =
      const VerificationMeta('createdAt');
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
      'created_at', aliasedName, false,
      type: DriftSqlType.dateTime, requiredDuringInsert: true);
  @override
  List<GeneratedColumn> get $columns => [
        id,
        idempotencyKey,
        entityType,
        entityId,
        payload,
        status,
        retryCount,
        nextRetryAt,
        deviceId,
        leaseNonce,
        seq,
        prevOpHash,
        payloadHash,
        opHash,
        lastErrorCode,
        lastError,
        createdAt
      ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'sync_outbox';
  @override
  VerificationContext validateIntegrity(Insertable<SyncOutboxData> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('idempotency_key')) {
      context.handle(
          _idempotencyKeyMeta,
          idempotencyKey.isAcceptableOrUnknown(
              data['idempotency_key']!, _idempotencyKeyMeta));
    } else if (isInserting) {
      context.missing(_idempotencyKeyMeta);
    }
    if (data.containsKey('entity_type')) {
      context.handle(
          _entityTypeMeta,
          entityType.isAcceptableOrUnknown(
              data['entity_type']!, _entityTypeMeta));
    } else if (isInserting) {
      context.missing(_entityTypeMeta);
    }
    if (data.containsKey('entity_id')) {
      context.handle(_entityIdMeta,
          entityId.isAcceptableOrUnknown(data['entity_id']!, _entityIdMeta));
    } else if (isInserting) {
      context.missing(_entityIdMeta);
    }
    if (data.containsKey('payload')) {
      context.handle(_payloadMeta,
          payload.isAcceptableOrUnknown(data['payload']!, _payloadMeta));
    } else if (isInserting) {
      context.missing(_payloadMeta);
    }
    if (data.containsKey('status')) {
      context.handle(_statusMeta,
          status.isAcceptableOrUnknown(data['status']!, _statusMeta));
    }
    if (data.containsKey('retry_count')) {
      context.handle(
          _retryCountMeta,
          retryCount.isAcceptableOrUnknown(
              data['retry_count']!, _retryCountMeta));
    }
    if (data.containsKey('next_retry_at')) {
      context.handle(
          _nextRetryAtMeta,
          nextRetryAt.isAcceptableOrUnknown(
              data['next_retry_at']!, _nextRetryAtMeta));
    }
    if (data.containsKey('device_id')) {
      context.handle(_deviceIdMeta,
          deviceId.isAcceptableOrUnknown(data['device_id']!, _deviceIdMeta));
    }
    if (data.containsKey('lease_nonce')) {
      context.handle(
          _leaseNonceMeta,
          leaseNonce.isAcceptableOrUnknown(
              data['lease_nonce']!, _leaseNonceMeta));
    }
    if (data.containsKey('seq')) {
      context.handle(
          _seqMeta, seq.isAcceptableOrUnknown(data['seq']!, _seqMeta));
    }
    if (data.containsKey('prev_op_hash')) {
      context.handle(
          _prevOpHashMeta,
          prevOpHash.isAcceptableOrUnknown(
              data['prev_op_hash']!, _prevOpHashMeta));
    }
    if (data.containsKey('payload_hash')) {
      context.handle(
          _payloadHashMeta,
          payloadHash.isAcceptableOrUnknown(
              data['payload_hash']!, _payloadHashMeta));
    }
    if (data.containsKey('op_hash')) {
      context.handle(_opHashMeta,
          opHash.isAcceptableOrUnknown(data['op_hash']!, _opHashMeta));
    }
    if (data.containsKey('last_error_code')) {
      context.handle(
          _lastErrorCodeMeta,
          lastErrorCode.isAcceptableOrUnknown(
              data['last_error_code']!, _lastErrorCodeMeta));
    }
    if (data.containsKey('last_error')) {
      context.handle(_lastErrorMeta,
          lastError.isAcceptableOrUnknown(data['last_error']!, _lastErrorMeta));
    }
    if (data.containsKey('created_at')) {
      context.handle(_createdAtMeta,
          createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta));
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  SyncOutboxData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SyncOutboxData(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      idempotencyKey: attachedDatabase.typeMapping.read(
          DriftSqlType.string, data['${effectivePrefix}idempotency_key'])!,
      entityType: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}entity_type'])!,
      entityId: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}entity_id'])!,
      payload: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}payload'])!,
      status: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}status'])!,
      retryCount: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}retry_count'])!,
      nextRetryAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}next_retry_at']),
      deviceId: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}device_id'])!,
      leaseNonce: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}lease_nonce']),
      seq: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}seq'])!,
      prevOpHash: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}prev_op_hash']),
      payloadHash: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}payload_hash'])!,
      opHash: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}op_hash'])!,
      lastErrorCode: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}last_error_code']),
      lastError: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}last_error']),
      createdAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}created_at'])!,
    );
  }

  @override
  $SyncOutboxTable createAlias(String alias) {
    return $SyncOutboxTable(attachedDatabase, alias);
  }
}

class SyncOutboxData extends DataClass implements Insertable<SyncOutboxData> {
  /// Unique outbox entry UUID
  final String id;

  /// Idempotency UUID sent to /sync/push
  final String idempotencyKey;

  /// Mutated entity type (e.g., POS_SALE, CASH_SHIFT_CLOSE)
  final String entityType;

  /// Target entity UUID
  final String entityId;

  /// Canonical JSON payload snapshot
  final String payload;

  /// Queue status: PENDING, IN_FLIGHT, ACKED, FAILED, FAILED_PERMANENT, AUTHORIZATION_REQUIRED
  final String status;

  /// Number of failed sync attempts for exponential backoff
  final int retryCount;

  /// Scheduled timestamp for next automatic retry
  final DateTime? nextRetryAt;

  /// Stable installation device ID bound to this operation
  final String deviceId;

  /// ERAD offline lease nonce under which this operation was queued
  final String? leaseNonce;

  /// Monotonic per-device sequence number
  final int seq;

  /// Hash of the immediately preceding queued operation
  final String? prevOpHash;

  /// Deterministic SHA-256 hash of canonicalized payload
  final String payloadHash;

  /// Deterministic SHA-256 hash of the full operation envelope
  final String opHash;

  /// Last server error code (e.g., SUBSCRIPTION_EXPIRED_READONLY)
  final String? lastErrorCode;

  /// Last human-readable error message
  final String? lastError;

  /// Timestamp when mutation was queued locally
  final DateTime createdAt;
  const SyncOutboxData(
      {required this.id,
      required this.idempotencyKey,
      required this.entityType,
      required this.entityId,
      required this.payload,
      required this.status,
      required this.retryCount,
      this.nextRetryAt,
      required this.deviceId,
      this.leaseNonce,
      required this.seq,
      this.prevOpHash,
      required this.payloadHash,
      required this.opHash,
      this.lastErrorCode,
      this.lastError,
      required this.createdAt});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['idempotency_key'] = Variable<String>(idempotencyKey);
    map['entity_type'] = Variable<String>(entityType);
    map['entity_id'] = Variable<String>(entityId);
    map['payload'] = Variable<String>(payload);
    map['status'] = Variable<String>(status);
    map['retry_count'] = Variable<int>(retryCount);
    if (!nullToAbsent || nextRetryAt != null) {
      map['next_retry_at'] = Variable<DateTime>(nextRetryAt);
    }
    map['device_id'] = Variable<String>(deviceId);
    if (!nullToAbsent || leaseNonce != null) {
      map['lease_nonce'] = Variable<String>(leaseNonce);
    }
    map['seq'] = Variable<int>(seq);
    if (!nullToAbsent || prevOpHash != null) {
      map['prev_op_hash'] = Variable<String>(prevOpHash);
    }
    map['payload_hash'] = Variable<String>(payloadHash);
    map['op_hash'] = Variable<String>(opHash);
    if (!nullToAbsent || lastErrorCode != null) {
      map['last_error_code'] = Variable<String>(lastErrorCode);
    }
    if (!nullToAbsent || lastError != null) {
      map['last_error'] = Variable<String>(lastError);
    }
    map['created_at'] = Variable<DateTime>(createdAt);
    return map;
  }

  SyncOutboxCompanion toCompanion(bool nullToAbsent) {
    return SyncOutboxCompanion(
      id: Value(id),
      idempotencyKey: Value(idempotencyKey),
      entityType: Value(entityType),
      entityId: Value(entityId),
      payload: Value(payload),
      status: Value(status),
      retryCount: Value(retryCount),
      nextRetryAt: nextRetryAt == null && nullToAbsent
          ? const Value.absent()
          : Value(nextRetryAt),
      deviceId: Value(deviceId),
      leaseNonce: leaseNonce == null && nullToAbsent
          ? const Value.absent()
          : Value(leaseNonce),
      seq: Value(seq),
      prevOpHash: prevOpHash == null && nullToAbsent
          ? const Value.absent()
          : Value(prevOpHash),
      payloadHash: Value(payloadHash),
      opHash: Value(opHash),
      lastErrorCode: lastErrorCode == null && nullToAbsent
          ? const Value.absent()
          : Value(lastErrorCode),
      lastError: lastError == null && nullToAbsent
          ? const Value.absent()
          : Value(lastError),
      createdAt: Value(createdAt),
    );
  }

  factory SyncOutboxData.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SyncOutboxData(
      id: serializer.fromJson<String>(json['id']),
      idempotencyKey: serializer.fromJson<String>(json['idempotencyKey']),
      entityType: serializer.fromJson<String>(json['entityType']),
      entityId: serializer.fromJson<String>(json['entityId']),
      payload: serializer.fromJson<String>(json['payload']),
      status: serializer.fromJson<String>(json['status']),
      retryCount: serializer.fromJson<int>(json['retryCount']),
      nextRetryAt: serializer.fromJson<DateTime?>(json['nextRetryAt']),
      deviceId: serializer.fromJson<String>(json['deviceId']),
      leaseNonce: serializer.fromJson<String?>(json['leaseNonce']),
      seq: serializer.fromJson<int>(json['seq']),
      prevOpHash: serializer.fromJson<String?>(json['prevOpHash']),
      payloadHash: serializer.fromJson<String>(json['payloadHash']),
      opHash: serializer.fromJson<String>(json['opHash']),
      lastErrorCode: serializer.fromJson<String?>(json['lastErrorCode']),
      lastError: serializer.fromJson<String?>(json['lastError']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'idempotencyKey': serializer.toJson<String>(idempotencyKey),
      'entityType': serializer.toJson<String>(entityType),
      'entityId': serializer.toJson<String>(entityId),
      'payload': serializer.toJson<String>(payload),
      'status': serializer.toJson<String>(status),
      'retryCount': serializer.toJson<int>(retryCount),
      'nextRetryAt': serializer.toJson<DateTime?>(nextRetryAt),
      'deviceId': serializer.toJson<String>(deviceId),
      'leaseNonce': serializer.toJson<String?>(leaseNonce),
      'seq': serializer.toJson<int>(seq),
      'prevOpHash': serializer.toJson<String?>(prevOpHash),
      'payloadHash': serializer.toJson<String>(payloadHash),
      'opHash': serializer.toJson<String>(opHash),
      'lastErrorCode': serializer.toJson<String?>(lastErrorCode),
      'lastError': serializer.toJson<String?>(lastError),
      'createdAt': serializer.toJson<DateTime>(createdAt),
    };
  }

  SyncOutboxData copyWith(
          {String? id,
          String? idempotencyKey,
          String? entityType,
          String? entityId,
          String? payload,
          String? status,
          int? retryCount,
          Value<DateTime?> nextRetryAt = const Value.absent(),
          String? deviceId,
          Value<String?> leaseNonce = const Value.absent(),
          int? seq,
          Value<String?> prevOpHash = const Value.absent(),
          String? payloadHash,
          String? opHash,
          Value<String?> lastErrorCode = const Value.absent(),
          Value<String?> lastError = const Value.absent(),
          DateTime? createdAt}) =>
      SyncOutboxData(
        id: id ?? this.id,
        idempotencyKey: idempotencyKey ?? this.idempotencyKey,
        entityType: entityType ?? this.entityType,
        entityId: entityId ?? this.entityId,
        payload: payload ?? this.payload,
        status: status ?? this.status,
        retryCount: retryCount ?? this.retryCount,
        nextRetryAt: nextRetryAt.present ? nextRetryAt.value : this.nextRetryAt,
        deviceId: deviceId ?? this.deviceId,
        leaseNonce: leaseNonce.present ? leaseNonce.value : this.leaseNonce,
        seq: seq ?? this.seq,
        prevOpHash: prevOpHash.present ? prevOpHash.value : this.prevOpHash,
        payloadHash: payloadHash ?? this.payloadHash,
        opHash: opHash ?? this.opHash,
        lastErrorCode:
            lastErrorCode.present ? lastErrorCode.value : this.lastErrorCode,
        lastError: lastError.present ? lastError.value : this.lastError,
        createdAt: createdAt ?? this.createdAt,
      );
  SyncOutboxData copyWithCompanion(SyncOutboxCompanion data) {
    return SyncOutboxData(
      id: data.id.present ? data.id.value : this.id,
      idempotencyKey: data.idempotencyKey.present
          ? data.idempotencyKey.value
          : this.idempotencyKey,
      entityType:
          data.entityType.present ? data.entityType.value : this.entityType,
      entityId: data.entityId.present ? data.entityId.value : this.entityId,
      payload: data.payload.present ? data.payload.value : this.payload,
      status: data.status.present ? data.status.value : this.status,
      retryCount:
          data.retryCount.present ? data.retryCount.value : this.retryCount,
      nextRetryAt:
          data.nextRetryAt.present ? data.nextRetryAt.value : this.nextRetryAt,
      deviceId: data.deviceId.present ? data.deviceId.value : this.deviceId,
      leaseNonce:
          data.leaseNonce.present ? data.leaseNonce.value : this.leaseNonce,
      seq: data.seq.present ? data.seq.value : this.seq,
      prevOpHash:
          data.prevOpHash.present ? data.prevOpHash.value : this.prevOpHash,
      payloadHash:
          data.payloadHash.present ? data.payloadHash.value : this.payloadHash,
      opHash: data.opHash.present ? data.opHash.value : this.opHash,
      lastErrorCode: data.lastErrorCode.present
          ? data.lastErrorCode.value
          : this.lastErrorCode,
      lastError: data.lastError.present ? data.lastError.value : this.lastError,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SyncOutboxData(')
          ..write('id: $id, ')
          ..write('idempotencyKey: $idempotencyKey, ')
          ..write('entityType: $entityType, ')
          ..write('entityId: $entityId, ')
          ..write('payload: $payload, ')
          ..write('status: $status, ')
          ..write('retryCount: $retryCount, ')
          ..write('nextRetryAt: $nextRetryAt, ')
          ..write('deviceId: $deviceId, ')
          ..write('leaseNonce: $leaseNonce, ')
          ..write('seq: $seq, ')
          ..write('prevOpHash: $prevOpHash, ')
          ..write('payloadHash: $payloadHash, ')
          ..write('opHash: $opHash, ')
          ..write('lastErrorCode: $lastErrorCode, ')
          ..write('lastError: $lastError, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
      id,
      idempotencyKey,
      entityType,
      entityId,
      payload,
      status,
      retryCount,
      nextRetryAt,
      deviceId,
      leaseNonce,
      seq,
      prevOpHash,
      payloadHash,
      opHash,
      lastErrorCode,
      lastError,
      createdAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SyncOutboxData &&
          other.id == this.id &&
          other.idempotencyKey == this.idempotencyKey &&
          other.entityType == this.entityType &&
          other.entityId == this.entityId &&
          other.payload == this.payload &&
          other.status == this.status &&
          other.retryCount == this.retryCount &&
          other.nextRetryAt == this.nextRetryAt &&
          other.deviceId == this.deviceId &&
          other.leaseNonce == this.leaseNonce &&
          other.seq == this.seq &&
          other.prevOpHash == this.prevOpHash &&
          other.payloadHash == this.payloadHash &&
          other.opHash == this.opHash &&
          other.lastErrorCode == this.lastErrorCode &&
          other.lastError == this.lastError &&
          other.createdAt == this.createdAt);
}

class SyncOutboxCompanion extends UpdateCompanion<SyncOutboxData> {
  final Value<String> id;
  final Value<String> idempotencyKey;
  final Value<String> entityType;
  final Value<String> entityId;
  final Value<String> payload;
  final Value<String> status;
  final Value<int> retryCount;
  final Value<DateTime?> nextRetryAt;
  final Value<String> deviceId;
  final Value<String?> leaseNonce;
  final Value<int> seq;
  final Value<String?> prevOpHash;
  final Value<String> payloadHash;
  final Value<String> opHash;
  final Value<String?> lastErrorCode;
  final Value<String?> lastError;
  final Value<DateTime> createdAt;
  final Value<int> rowid;
  const SyncOutboxCompanion({
    this.id = const Value.absent(),
    this.idempotencyKey = const Value.absent(),
    this.entityType = const Value.absent(),
    this.entityId = const Value.absent(),
    this.payload = const Value.absent(),
    this.status = const Value.absent(),
    this.retryCount = const Value.absent(),
    this.nextRetryAt = const Value.absent(),
    this.deviceId = const Value.absent(),
    this.leaseNonce = const Value.absent(),
    this.seq = const Value.absent(),
    this.prevOpHash = const Value.absent(),
    this.payloadHash = const Value.absent(),
    this.opHash = const Value.absent(),
    this.lastErrorCode = const Value.absent(),
    this.lastError = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SyncOutboxCompanion.insert({
    required String id,
    required String idempotencyKey,
    required String entityType,
    required String entityId,
    required String payload,
    this.status = const Value.absent(),
    this.retryCount = const Value.absent(),
    this.nextRetryAt = const Value.absent(),
    this.deviceId = const Value.absent(),
    this.leaseNonce = const Value.absent(),
    this.seq = const Value.absent(),
    this.prevOpHash = const Value.absent(),
    this.payloadHash = const Value.absent(),
    this.opHash = const Value.absent(),
    this.lastErrorCode = const Value.absent(),
    this.lastError = const Value.absent(),
    required DateTime createdAt,
    this.rowid = const Value.absent(),
  })  : id = Value(id),
        idempotencyKey = Value(idempotencyKey),
        entityType = Value(entityType),
        entityId = Value(entityId),
        payload = Value(payload),
        createdAt = Value(createdAt);
  static Insertable<SyncOutboxData> custom({
    Expression<String>? id,
    Expression<String>? idempotencyKey,
    Expression<String>? entityType,
    Expression<String>? entityId,
    Expression<String>? payload,
    Expression<String>? status,
    Expression<int>? retryCount,
    Expression<DateTime>? nextRetryAt,
    Expression<String>? deviceId,
    Expression<String>? leaseNonce,
    Expression<int>? seq,
    Expression<String>? prevOpHash,
    Expression<String>? payloadHash,
    Expression<String>? opHash,
    Expression<String>? lastErrorCode,
    Expression<String>? lastError,
    Expression<DateTime>? createdAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (idempotencyKey != null) 'idempotency_key': idempotencyKey,
      if (entityType != null) 'entity_type': entityType,
      if (entityId != null) 'entity_id': entityId,
      if (payload != null) 'payload': payload,
      if (status != null) 'status': status,
      if (retryCount != null) 'retry_count': retryCount,
      if (nextRetryAt != null) 'next_retry_at': nextRetryAt,
      if (deviceId != null) 'device_id': deviceId,
      if (leaseNonce != null) 'lease_nonce': leaseNonce,
      if (seq != null) 'seq': seq,
      if (prevOpHash != null) 'prev_op_hash': prevOpHash,
      if (payloadHash != null) 'payload_hash': payloadHash,
      if (opHash != null) 'op_hash': opHash,
      if (lastErrorCode != null) 'last_error_code': lastErrorCode,
      if (lastError != null) 'last_error': lastError,
      if (createdAt != null) 'created_at': createdAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SyncOutboxCompanion copyWith(
      {Value<String>? id,
      Value<String>? idempotencyKey,
      Value<String>? entityType,
      Value<String>? entityId,
      Value<String>? payload,
      Value<String>? status,
      Value<int>? retryCount,
      Value<DateTime?>? nextRetryAt,
      Value<String>? deviceId,
      Value<String?>? leaseNonce,
      Value<int>? seq,
      Value<String?>? prevOpHash,
      Value<String>? payloadHash,
      Value<String>? opHash,
      Value<String?>? lastErrorCode,
      Value<String?>? lastError,
      Value<DateTime>? createdAt,
      Value<int>? rowid}) {
    return SyncOutboxCompanion(
      id: id ?? this.id,
      idempotencyKey: idempotencyKey ?? this.idempotencyKey,
      entityType: entityType ?? this.entityType,
      entityId: entityId ?? this.entityId,
      payload: payload ?? this.payload,
      status: status ?? this.status,
      retryCount: retryCount ?? this.retryCount,
      nextRetryAt: nextRetryAt ?? this.nextRetryAt,
      deviceId: deviceId ?? this.deviceId,
      leaseNonce: leaseNonce ?? this.leaseNonce,
      seq: seq ?? this.seq,
      prevOpHash: prevOpHash ?? this.prevOpHash,
      payloadHash: payloadHash ?? this.payloadHash,
      opHash: opHash ?? this.opHash,
      lastErrorCode: lastErrorCode ?? this.lastErrorCode,
      lastError: lastError ?? this.lastError,
      createdAt: createdAt ?? this.createdAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (idempotencyKey.present) {
      map['idempotency_key'] = Variable<String>(idempotencyKey.value);
    }
    if (entityType.present) {
      map['entity_type'] = Variable<String>(entityType.value);
    }
    if (entityId.present) {
      map['entity_id'] = Variable<String>(entityId.value);
    }
    if (payload.present) {
      map['payload'] = Variable<String>(payload.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (retryCount.present) {
      map['retry_count'] = Variable<int>(retryCount.value);
    }
    if (nextRetryAt.present) {
      map['next_retry_at'] = Variable<DateTime>(nextRetryAt.value);
    }
    if (deviceId.present) {
      map['device_id'] = Variable<String>(deviceId.value);
    }
    if (leaseNonce.present) {
      map['lease_nonce'] = Variable<String>(leaseNonce.value);
    }
    if (seq.present) {
      map['seq'] = Variable<int>(seq.value);
    }
    if (prevOpHash.present) {
      map['prev_op_hash'] = Variable<String>(prevOpHash.value);
    }
    if (payloadHash.present) {
      map['payload_hash'] = Variable<String>(payloadHash.value);
    }
    if (opHash.present) {
      map['op_hash'] = Variable<String>(opHash.value);
    }
    if (lastErrorCode.present) {
      map['last_error_code'] = Variable<String>(lastErrorCode.value);
    }
    if (lastError.present) {
      map['last_error'] = Variable<String>(lastError.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SyncOutboxCompanion(')
          ..write('id: $id, ')
          ..write('idempotencyKey: $idempotencyKey, ')
          ..write('entityType: $entityType, ')
          ..write('entityId: $entityId, ')
          ..write('payload: $payload, ')
          ..write('status: $status, ')
          ..write('retryCount: $retryCount, ')
          ..write('nextRetryAt: $nextRetryAt, ')
          ..write('deviceId: $deviceId, ')
          ..write('leaseNonce: $leaseNonce, ')
          ..write('seq: $seq, ')
          ..write('prevOpHash: $prevOpHash, ')
          ..write('payloadHash: $payloadHash, ')
          ..write('opHash: $opHash, ')
          ..write('lastErrorCode: $lastErrorCode, ')
          ..write('lastError: $lastError, ')
          ..write('createdAt: $createdAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LocalSyncStateTable extends LocalSyncState
    with TableInfo<$LocalSyncStateTable, LocalSyncStateData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalSyncStateTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
      'id', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _installationDeviceIdMeta =
      const VerificationMeta('installationDeviceId');
  @override
  late final GeneratedColumn<String> installationDeviceId =
      GeneratedColumn<String>('installation_device_id', aliasedName, false,
          type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _nextSeqMeta =
      const VerificationMeta('nextSeq');
  @override
  late final GeneratedColumn<int> nextSeq = GeneratedColumn<int>(
      'next_seq', aliasedName, false,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultValue: const Constant(1));
  static const VerificationMeta _lastOpHashMeta =
      const VerificationMeta('lastOpHash');
  @override
  late final GeneratedColumn<String> lastOpHash = GeneratedColumn<String>(
      'last_op_hash', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _signedLeaseJsonMeta =
      const VerificationMeta('signedLeaseJson');
  @override
  late final GeneratedColumn<String> signedLeaseJson = GeneratedColumn<String>(
      'signed_lease_json', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _publicKeysJsonMeta =
      const VerificationMeta('publicKeysJson');
  @override
  late final GeneratedColumn<String> publicKeysJson = GeneratedColumn<String>(
      'public_keys_json', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _lastSeenServerTimeMsMeta =
      const VerificationMeta('lastSeenServerTimeMs');
  @override
  late final GeneratedColumn<int> lastSeenServerTimeMs = GeneratedColumn<int>(
      'last_seen_server_time_ms', aliasedName, true,
      type: DriftSqlType.int, requiredDuringInsert: false);
  @override
  List<GeneratedColumn> get $columns => [
        id,
        installationDeviceId,
        nextSeq,
        lastOpHash,
        signedLeaseJson,
        publicKeysJson,
        lastSeenServerTimeMs
      ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_sync_state';
  @override
  VerificationContext validateIntegrity(Insertable<LocalSyncStateData> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('installation_device_id')) {
      context.handle(
          _installationDeviceIdMeta,
          installationDeviceId.isAcceptableOrUnknown(
              data['installation_device_id']!, _installationDeviceIdMeta));
    } else if (isInserting) {
      context.missing(_installationDeviceIdMeta);
    }
    if (data.containsKey('next_seq')) {
      context.handle(_nextSeqMeta,
          nextSeq.isAcceptableOrUnknown(data['next_seq']!, _nextSeqMeta));
    }
    if (data.containsKey('last_op_hash')) {
      context.handle(
          _lastOpHashMeta,
          lastOpHash.isAcceptableOrUnknown(
              data['last_op_hash']!, _lastOpHashMeta));
    }
    if (data.containsKey('signed_lease_json')) {
      context.handle(
          _signedLeaseJsonMeta,
          signedLeaseJson.isAcceptableOrUnknown(
              data['signed_lease_json']!, _signedLeaseJsonMeta));
    }
    if (data.containsKey('public_keys_json')) {
      context.handle(
          _publicKeysJsonMeta,
          publicKeysJson.isAcceptableOrUnknown(
              data['public_keys_json']!, _publicKeysJsonMeta));
    }
    if (data.containsKey('last_seen_server_time_ms')) {
      context.handle(
          _lastSeenServerTimeMsMeta,
          lastSeenServerTimeMs.isAcceptableOrUnknown(
              data['last_seen_server_time_ms']!, _lastSeenServerTimeMsMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  LocalSyncStateData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalSyncStateData(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      installationDeviceId: attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}installation_device_id'])!,
      nextSeq: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}next_seq'])!,
      lastOpHash: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}last_op_hash']),
      signedLeaseJson: attachedDatabase.typeMapping.read(
          DriftSqlType.string, data['${effectivePrefix}signed_lease_json']),
      publicKeysJson: attachedDatabase.typeMapping.read(
          DriftSqlType.string, data['${effectivePrefix}public_keys_json']),
      lastSeenServerTimeMs: attachedDatabase.typeMapping.read(
          DriftSqlType.int, data['${effectivePrefix}last_seen_server_time_ms']),
    );
  }

  @override
  $LocalSyncStateTable createAlias(String alias) {
    return $LocalSyncStateTable(attachedDatabase, alias);
  }
}

class LocalSyncStateData extends DataClass
    implements Insertable<LocalSyncStateData> {
  final String id;
  final String installationDeviceId;
  final int nextSeq;
  final String? lastOpHash;
  final String? signedLeaseJson;
  final String? publicKeysJson;
  final int? lastSeenServerTimeMs;
  const LocalSyncStateData(
      {required this.id,
      required this.installationDeviceId,
      required this.nextSeq,
      this.lastOpHash,
      this.signedLeaseJson,
      this.publicKeysJson,
      this.lastSeenServerTimeMs});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['installation_device_id'] = Variable<String>(installationDeviceId);
    map['next_seq'] = Variable<int>(nextSeq);
    if (!nullToAbsent || lastOpHash != null) {
      map['last_op_hash'] = Variable<String>(lastOpHash);
    }
    if (!nullToAbsent || signedLeaseJson != null) {
      map['signed_lease_json'] = Variable<String>(signedLeaseJson);
    }
    if (!nullToAbsent || publicKeysJson != null) {
      map['public_keys_json'] = Variable<String>(publicKeysJson);
    }
    if (!nullToAbsent || lastSeenServerTimeMs != null) {
      map['last_seen_server_time_ms'] = Variable<int>(lastSeenServerTimeMs);
    }
    return map;
  }

  LocalSyncStateCompanion toCompanion(bool nullToAbsent) {
    return LocalSyncStateCompanion(
      id: Value(id),
      installationDeviceId: Value(installationDeviceId),
      nextSeq: Value(nextSeq),
      lastOpHash: lastOpHash == null && nullToAbsent
          ? const Value.absent()
          : Value(lastOpHash),
      signedLeaseJson: signedLeaseJson == null && nullToAbsent
          ? const Value.absent()
          : Value(signedLeaseJson),
      publicKeysJson: publicKeysJson == null && nullToAbsent
          ? const Value.absent()
          : Value(publicKeysJson),
      lastSeenServerTimeMs: lastSeenServerTimeMs == null && nullToAbsent
          ? const Value.absent()
          : Value(lastSeenServerTimeMs),
    );
  }

  factory LocalSyncStateData.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalSyncStateData(
      id: serializer.fromJson<String>(json['id']),
      installationDeviceId:
          serializer.fromJson<String>(json['installationDeviceId']),
      nextSeq: serializer.fromJson<int>(json['nextSeq']),
      lastOpHash: serializer.fromJson<String?>(json['lastOpHash']),
      signedLeaseJson: serializer.fromJson<String?>(json['signedLeaseJson']),
      publicKeysJson: serializer.fromJson<String?>(json['publicKeysJson']),
      lastSeenServerTimeMs:
          serializer.fromJson<int?>(json['lastSeenServerTimeMs']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'installationDeviceId': serializer.toJson<String>(installationDeviceId),
      'nextSeq': serializer.toJson<int>(nextSeq),
      'lastOpHash': serializer.toJson<String?>(lastOpHash),
      'signedLeaseJson': serializer.toJson<String?>(signedLeaseJson),
      'publicKeysJson': serializer.toJson<String?>(publicKeysJson),
      'lastSeenServerTimeMs': serializer.toJson<int?>(lastSeenServerTimeMs),
    };
  }

  LocalSyncStateData copyWith(
          {String? id,
          String? installationDeviceId,
          int? nextSeq,
          Value<String?> lastOpHash = const Value.absent(),
          Value<String?> signedLeaseJson = const Value.absent(),
          Value<String?> publicKeysJson = const Value.absent(),
          Value<int?> lastSeenServerTimeMs = const Value.absent()}) =>
      LocalSyncStateData(
        id: id ?? this.id,
        installationDeviceId: installationDeviceId ?? this.installationDeviceId,
        nextSeq: nextSeq ?? this.nextSeq,
        lastOpHash: lastOpHash.present ? lastOpHash.value : this.lastOpHash,
        signedLeaseJson: signedLeaseJson.present
            ? signedLeaseJson.value
            : this.signedLeaseJson,
        publicKeysJson:
            publicKeysJson.present ? publicKeysJson.value : this.publicKeysJson,
        lastSeenServerTimeMs: lastSeenServerTimeMs.present
            ? lastSeenServerTimeMs.value
            : this.lastSeenServerTimeMs,
      );
  LocalSyncStateData copyWithCompanion(LocalSyncStateCompanion data) {
    return LocalSyncStateData(
      id: data.id.present ? data.id.value : this.id,
      installationDeviceId: data.installationDeviceId.present
          ? data.installationDeviceId.value
          : this.installationDeviceId,
      nextSeq: data.nextSeq.present ? data.nextSeq.value : this.nextSeq,
      lastOpHash:
          data.lastOpHash.present ? data.lastOpHash.value : this.lastOpHash,
      signedLeaseJson: data.signedLeaseJson.present
          ? data.signedLeaseJson.value
          : this.signedLeaseJson,
      publicKeysJson: data.publicKeysJson.present
          ? data.publicKeysJson.value
          : this.publicKeysJson,
      lastSeenServerTimeMs: data.lastSeenServerTimeMs.present
          ? data.lastSeenServerTimeMs.value
          : this.lastSeenServerTimeMs,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalSyncStateData(')
          ..write('id: $id, ')
          ..write('installationDeviceId: $installationDeviceId, ')
          ..write('nextSeq: $nextSeq, ')
          ..write('lastOpHash: $lastOpHash, ')
          ..write('signedLeaseJson: $signedLeaseJson, ')
          ..write('publicKeysJson: $publicKeysJson, ')
          ..write('lastSeenServerTimeMs: $lastSeenServerTimeMs')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, installationDeviceId, nextSeq, lastOpHash,
      signedLeaseJson, publicKeysJson, lastSeenServerTimeMs);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalSyncStateData &&
          other.id == this.id &&
          other.installationDeviceId == this.installationDeviceId &&
          other.nextSeq == this.nextSeq &&
          other.lastOpHash == this.lastOpHash &&
          other.signedLeaseJson == this.signedLeaseJson &&
          other.publicKeysJson == this.publicKeysJson &&
          other.lastSeenServerTimeMs == this.lastSeenServerTimeMs);
}

class LocalSyncStateCompanion extends UpdateCompanion<LocalSyncStateData> {
  final Value<String> id;
  final Value<String> installationDeviceId;
  final Value<int> nextSeq;
  final Value<String?> lastOpHash;
  final Value<String?> signedLeaseJson;
  final Value<String?> publicKeysJson;
  final Value<int?> lastSeenServerTimeMs;
  final Value<int> rowid;
  const LocalSyncStateCompanion({
    this.id = const Value.absent(),
    this.installationDeviceId = const Value.absent(),
    this.nextSeq = const Value.absent(),
    this.lastOpHash = const Value.absent(),
    this.signedLeaseJson = const Value.absent(),
    this.publicKeysJson = const Value.absent(),
    this.lastSeenServerTimeMs = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalSyncStateCompanion.insert({
    required String id,
    required String installationDeviceId,
    this.nextSeq = const Value.absent(),
    this.lastOpHash = const Value.absent(),
    this.signedLeaseJson = const Value.absent(),
    this.publicKeysJson = const Value.absent(),
    this.lastSeenServerTimeMs = const Value.absent(),
    this.rowid = const Value.absent(),
  })  : id = Value(id),
        installationDeviceId = Value(installationDeviceId);
  static Insertable<LocalSyncStateData> custom({
    Expression<String>? id,
    Expression<String>? installationDeviceId,
    Expression<int>? nextSeq,
    Expression<String>? lastOpHash,
    Expression<String>? signedLeaseJson,
    Expression<String>? publicKeysJson,
    Expression<int>? lastSeenServerTimeMs,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (installationDeviceId != null)
        'installation_device_id': installationDeviceId,
      if (nextSeq != null) 'next_seq': nextSeq,
      if (lastOpHash != null) 'last_op_hash': lastOpHash,
      if (signedLeaseJson != null) 'signed_lease_json': signedLeaseJson,
      if (publicKeysJson != null) 'public_keys_json': publicKeysJson,
      if (lastSeenServerTimeMs != null)
        'last_seen_server_time_ms': lastSeenServerTimeMs,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LocalSyncStateCompanion copyWith(
      {Value<String>? id,
      Value<String>? installationDeviceId,
      Value<int>? nextSeq,
      Value<String?>? lastOpHash,
      Value<String?>? signedLeaseJson,
      Value<String?>? publicKeysJson,
      Value<int?>? lastSeenServerTimeMs,
      Value<int>? rowid}) {
    return LocalSyncStateCompanion(
      id: id ?? this.id,
      installationDeviceId: installationDeviceId ?? this.installationDeviceId,
      nextSeq: nextSeq ?? this.nextSeq,
      lastOpHash: lastOpHash ?? this.lastOpHash,
      signedLeaseJson: signedLeaseJson ?? this.signedLeaseJson,
      publicKeysJson: publicKeysJson ?? this.publicKeysJson,
      lastSeenServerTimeMs: lastSeenServerTimeMs ?? this.lastSeenServerTimeMs,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (installationDeviceId.present) {
      map['installation_device_id'] =
          Variable<String>(installationDeviceId.value);
    }
    if (nextSeq.present) {
      map['next_seq'] = Variable<int>(nextSeq.value);
    }
    if (lastOpHash.present) {
      map['last_op_hash'] = Variable<String>(lastOpHash.value);
    }
    if (signedLeaseJson.present) {
      map['signed_lease_json'] = Variable<String>(signedLeaseJson.value);
    }
    if (publicKeysJson.present) {
      map['public_keys_json'] = Variable<String>(publicKeysJson.value);
    }
    if (lastSeenServerTimeMs.present) {
      map['last_seen_server_time_ms'] =
          Variable<int>(lastSeenServerTimeMs.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalSyncStateCompanion(')
          ..write('id: $id, ')
          ..write('installationDeviceId: $installationDeviceId, ')
          ..write('nextSeq: $nextSeq, ')
          ..write('lastOpHash: $lastOpHash, ')
          ..write('signedLeaseJson: $signedLeaseJson, ')
          ..write('publicKeysJson: $publicKeysJson, ')
          ..write('lastSeenServerTimeMs: $lastSeenServerTimeMs, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $LocalProductsTable localProducts = $LocalProductsTable(this);
  late final $LocalSalesInvoicesTable localSalesInvoices =
      $LocalSalesInvoicesTable(this);
  late final $SyncOutboxTable syncOutbox = $SyncOutboxTable(this);
  late final $LocalSyncStateTable localSyncState = $LocalSyncStateTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities =>
      [localProducts, localSalesInvoices, syncOutbox, localSyncState];
}

typedef $$LocalProductsTableCreateCompanionBuilder = LocalProductsCompanion
    Function({
  required String id,
  required String companyId,
  required String sku,
  required String name,
  Value<String?> nameAr,
  Value<String?> barcode,
  required String salePrice,
  required String costPrice,
  Value<String> taxRate,
  Value<double> stockQty,
  Value<int> version,
  required DateTime updatedAt,
  Value<int> rowid,
});
typedef $$LocalProductsTableUpdateCompanionBuilder = LocalProductsCompanion
    Function({
  Value<String> id,
  Value<String> companyId,
  Value<String> sku,
  Value<String> name,
  Value<String?> nameAr,
  Value<String?> barcode,
  Value<String> salePrice,
  Value<String> costPrice,
  Value<String> taxRate,
  Value<double> stockQty,
  Value<int> version,
  Value<DateTime> updatedAt,
  Value<int> rowid,
});

class $$LocalProductsTableFilterComposer
    extends Composer<_$AppDatabase, $LocalProductsTable> {
  $$LocalProductsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get companyId => $composableBuilder(
      column: $table.companyId, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get sku => $composableBuilder(
      column: $table.sku, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get name => $composableBuilder(
      column: $table.name, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get nameAr => $composableBuilder(
      column: $table.nameAr, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get barcode => $composableBuilder(
      column: $table.barcode, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get salePrice => $composableBuilder(
      column: $table.salePrice, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get costPrice => $composableBuilder(
      column: $table.costPrice, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get taxRate => $composableBuilder(
      column: $table.taxRate, builder: (column) => ColumnFilters(column));

  ColumnFilters<double> get stockQty => $composableBuilder(
      column: $table.stockQty, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get version => $composableBuilder(
      column: $table.version, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
      column: $table.updatedAt, builder: (column) => ColumnFilters(column));
}

class $$LocalProductsTableOrderingComposer
    extends Composer<_$AppDatabase, $LocalProductsTable> {
  $$LocalProductsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get companyId => $composableBuilder(
      column: $table.companyId, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get sku => $composableBuilder(
      column: $table.sku, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get name => $composableBuilder(
      column: $table.name, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get nameAr => $composableBuilder(
      column: $table.nameAr, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get barcode => $composableBuilder(
      column: $table.barcode, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get salePrice => $composableBuilder(
      column: $table.salePrice, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get costPrice => $composableBuilder(
      column: $table.costPrice, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get taxRate => $composableBuilder(
      column: $table.taxRate, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<double> get stockQty => $composableBuilder(
      column: $table.stockQty, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get version => $composableBuilder(
      column: $table.version, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
      column: $table.updatedAt, builder: (column) => ColumnOrderings(column));
}

class $$LocalProductsTableAnnotationComposer
    extends Composer<_$AppDatabase, $LocalProductsTable> {
  $$LocalProductsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get companyId =>
      $composableBuilder(column: $table.companyId, builder: (column) => column);

  GeneratedColumn<String> get sku =>
      $composableBuilder(column: $table.sku, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get nameAr =>
      $composableBuilder(column: $table.nameAr, builder: (column) => column);

  GeneratedColumn<String> get barcode =>
      $composableBuilder(column: $table.barcode, builder: (column) => column);

  GeneratedColumn<String> get salePrice =>
      $composableBuilder(column: $table.salePrice, builder: (column) => column);

  GeneratedColumn<String> get costPrice =>
      $composableBuilder(column: $table.costPrice, builder: (column) => column);

  GeneratedColumn<String> get taxRate =>
      $composableBuilder(column: $table.taxRate, builder: (column) => column);

  GeneratedColumn<double> get stockQty =>
      $composableBuilder(column: $table.stockQty, builder: (column) => column);

  GeneratedColumn<int> get version =>
      $composableBuilder(column: $table.version, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$LocalProductsTableTableManager extends RootTableManager<
    _$AppDatabase,
    $LocalProductsTable,
    LocalProduct,
    $$LocalProductsTableFilterComposer,
    $$LocalProductsTableOrderingComposer,
    $$LocalProductsTableAnnotationComposer,
    $$LocalProductsTableCreateCompanionBuilder,
    $$LocalProductsTableUpdateCompanionBuilder,
    (
      LocalProduct,
      BaseReferences<_$AppDatabase, $LocalProductsTable, LocalProduct>
    ),
    LocalProduct,
    PrefetchHooks Function()> {
  $$LocalProductsTableTableManager(_$AppDatabase db, $LocalProductsTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalProductsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LocalProductsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LocalProductsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> id = const Value.absent(),
            Value<String> companyId = const Value.absent(),
            Value<String> sku = const Value.absent(),
            Value<String> name = const Value.absent(),
            Value<String?> nameAr = const Value.absent(),
            Value<String?> barcode = const Value.absent(),
            Value<String> salePrice = const Value.absent(),
            Value<String> costPrice = const Value.absent(),
            Value<String> taxRate = const Value.absent(),
            Value<double> stockQty = const Value.absent(),
            Value<int> version = const Value.absent(),
            Value<DateTime> updatedAt = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) =>
              LocalProductsCompanion(
            id: id,
            companyId: companyId,
            sku: sku,
            name: name,
            nameAr: nameAr,
            barcode: barcode,
            salePrice: salePrice,
            costPrice: costPrice,
            taxRate: taxRate,
            stockQty: stockQty,
            version: version,
            updatedAt: updatedAt,
            rowid: rowid,
          ),
          createCompanionCallback: ({
            required String id,
            required String companyId,
            required String sku,
            required String name,
            Value<String?> nameAr = const Value.absent(),
            Value<String?> barcode = const Value.absent(),
            required String salePrice,
            required String costPrice,
            Value<String> taxRate = const Value.absent(),
            Value<double> stockQty = const Value.absent(),
            Value<int> version = const Value.absent(),
            required DateTime updatedAt,
            Value<int> rowid = const Value.absent(),
          }) =>
              LocalProductsCompanion.insert(
            id: id,
            companyId: companyId,
            sku: sku,
            name: name,
            nameAr: nameAr,
            barcode: barcode,
            salePrice: salePrice,
            costPrice: costPrice,
            taxRate: taxRate,
            stockQty: stockQty,
            version: version,
            updatedAt: updatedAt,
            rowid: rowid,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ));
}

typedef $$LocalProductsTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $LocalProductsTable,
    LocalProduct,
    $$LocalProductsTableFilterComposer,
    $$LocalProductsTableOrderingComposer,
    $$LocalProductsTableAnnotationComposer,
    $$LocalProductsTableCreateCompanionBuilder,
    $$LocalProductsTableUpdateCompanionBuilder,
    (
      LocalProduct,
      BaseReferences<_$AppDatabase, $LocalProductsTable, LocalProduct>
    ),
    LocalProduct,
    PrefetchHooks Function()>;
typedef $$LocalSalesInvoicesTableCreateCompanionBuilder
    = LocalSalesInvoicesCompanion Function({
  required String id,
  required String branchId,
  required String warehouseId,
  required String invoiceNumber,
  required String subtotal,
  required String discountAmount,
  required String taxAmount,
  required String totalAmount,
  required String paidAmount,
  Value<bool> isHeld,
  required String idempotencyKey,
  required DateTime createdAt,
  Value<int> rowid,
});
typedef $$LocalSalesInvoicesTableUpdateCompanionBuilder
    = LocalSalesInvoicesCompanion Function({
  Value<String> id,
  Value<String> branchId,
  Value<String> warehouseId,
  Value<String> invoiceNumber,
  Value<String> subtotal,
  Value<String> discountAmount,
  Value<String> taxAmount,
  Value<String> totalAmount,
  Value<String> paidAmount,
  Value<bool> isHeld,
  Value<String> idempotencyKey,
  Value<DateTime> createdAt,
  Value<int> rowid,
});

class $$LocalSalesInvoicesTableFilterComposer
    extends Composer<_$AppDatabase, $LocalSalesInvoicesTable> {
  $$LocalSalesInvoicesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get branchId => $composableBuilder(
      column: $table.branchId, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get warehouseId => $composableBuilder(
      column: $table.warehouseId, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get invoiceNumber => $composableBuilder(
      column: $table.invoiceNumber, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get subtotal => $composableBuilder(
      column: $table.subtotal, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get discountAmount => $composableBuilder(
      column: $table.discountAmount,
      builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get taxAmount => $composableBuilder(
      column: $table.taxAmount, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get totalAmount => $composableBuilder(
      column: $table.totalAmount, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get paidAmount => $composableBuilder(
      column: $table.paidAmount, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get isHeld => $composableBuilder(
      column: $table.isHeld, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get idempotencyKey => $composableBuilder(
      column: $table.idempotencyKey,
      builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
      column: $table.createdAt, builder: (column) => ColumnFilters(column));
}

class $$LocalSalesInvoicesTableOrderingComposer
    extends Composer<_$AppDatabase, $LocalSalesInvoicesTable> {
  $$LocalSalesInvoicesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get branchId => $composableBuilder(
      column: $table.branchId, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get warehouseId => $composableBuilder(
      column: $table.warehouseId, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get invoiceNumber => $composableBuilder(
      column: $table.invoiceNumber,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get subtotal => $composableBuilder(
      column: $table.subtotal, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get discountAmount => $composableBuilder(
      column: $table.discountAmount,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get taxAmount => $composableBuilder(
      column: $table.taxAmount, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get totalAmount => $composableBuilder(
      column: $table.totalAmount, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get paidAmount => $composableBuilder(
      column: $table.paidAmount, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get isHeld => $composableBuilder(
      column: $table.isHeld, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get idempotencyKey => $composableBuilder(
      column: $table.idempotencyKey,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
      column: $table.createdAt, builder: (column) => ColumnOrderings(column));
}

class $$LocalSalesInvoicesTableAnnotationComposer
    extends Composer<_$AppDatabase, $LocalSalesInvoicesTable> {
  $$LocalSalesInvoicesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get branchId =>
      $composableBuilder(column: $table.branchId, builder: (column) => column);

  GeneratedColumn<String> get warehouseId => $composableBuilder(
      column: $table.warehouseId, builder: (column) => column);

  GeneratedColumn<String> get invoiceNumber => $composableBuilder(
      column: $table.invoiceNumber, builder: (column) => column);

  GeneratedColumn<String> get subtotal =>
      $composableBuilder(column: $table.subtotal, builder: (column) => column);

  GeneratedColumn<String> get discountAmount => $composableBuilder(
      column: $table.discountAmount, builder: (column) => column);

  GeneratedColumn<String> get taxAmount =>
      $composableBuilder(column: $table.taxAmount, builder: (column) => column);

  GeneratedColumn<String> get totalAmount => $composableBuilder(
      column: $table.totalAmount, builder: (column) => column);

  GeneratedColumn<String> get paidAmount => $composableBuilder(
      column: $table.paidAmount, builder: (column) => column);

  GeneratedColumn<bool> get isHeld =>
      $composableBuilder(column: $table.isHeld, builder: (column) => column);

  GeneratedColumn<String> get idempotencyKey => $composableBuilder(
      column: $table.idempotencyKey, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);
}

class $$LocalSalesInvoicesTableTableManager extends RootTableManager<
    _$AppDatabase,
    $LocalSalesInvoicesTable,
    LocalSalesInvoice,
    $$LocalSalesInvoicesTableFilterComposer,
    $$LocalSalesInvoicesTableOrderingComposer,
    $$LocalSalesInvoicesTableAnnotationComposer,
    $$LocalSalesInvoicesTableCreateCompanionBuilder,
    $$LocalSalesInvoicesTableUpdateCompanionBuilder,
    (
      LocalSalesInvoice,
      BaseReferences<_$AppDatabase, $LocalSalesInvoicesTable, LocalSalesInvoice>
    ),
    LocalSalesInvoice,
    PrefetchHooks Function()> {
  $$LocalSalesInvoicesTableTableManager(
      _$AppDatabase db, $LocalSalesInvoicesTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalSalesInvoicesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LocalSalesInvoicesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LocalSalesInvoicesTableAnnotationComposer(
                  $db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> id = const Value.absent(),
            Value<String> branchId = const Value.absent(),
            Value<String> warehouseId = const Value.absent(),
            Value<String> invoiceNumber = const Value.absent(),
            Value<String> subtotal = const Value.absent(),
            Value<String> discountAmount = const Value.absent(),
            Value<String> taxAmount = const Value.absent(),
            Value<String> totalAmount = const Value.absent(),
            Value<String> paidAmount = const Value.absent(),
            Value<bool> isHeld = const Value.absent(),
            Value<String> idempotencyKey = const Value.absent(),
            Value<DateTime> createdAt = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) =>
              LocalSalesInvoicesCompanion(
            id: id,
            branchId: branchId,
            warehouseId: warehouseId,
            invoiceNumber: invoiceNumber,
            subtotal: subtotal,
            discountAmount: discountAmount,
            taxAmount: taxAmount,
            totalAmount: totalAmount,
            paidAmount: paidAmount,
            isHeld: isHeld,
            idempotencyKey: idempotencyKey,
            createdAt: createdAt,
            rowid: rowid,
          ),
          createCompanionCallback: ({
            required String id,
            required String branchId,
            required String warehouseId,
            required String invoiceNumber,
            required String subtotal,
            required String discountAmount,
            required String taxAmount,
            required String totalAmount,
            required String paidAmount,
            Value<bool> isHeld = const Value.absent(),
            required String idempotencyKey,
            required DateTime createdAt,
            Value<int> rowid = const Value.absent(),
          }) =>
              LocalSalesInvoicesCompanion.insert(
            id: id,
            branchId: branchId,
            warehouseId: warehouseId,
            invoiceNumber: invoiceNumber,
            subtotal: subtotal,
            discountAmount: discountAmount,
            taxAmount: taxAmount,
            totalAmount: totalAmount,
            paidAmount: paidAmount,
            isHeld: isHeld,
            idempotencyKey: idempotencyKey,
            createdAt: createdAt,
            rowid: rowid,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ));
}

typedef $$LocalSalesInvoicesTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $LocalSalesInvoicesTable,
    LocalSalesInvoice,
    $$LocalSalesInvoicesTableFilterComposer,
    $$LocalSalesInvoicesTableOrderingComposer,
    $$LocalSalesInvoicesTableAnnotationComposer,
    $$LocalSalesInvoicesTableCreateCompanionBuilder,
    $$LocalSalesInvoicesTableUpdateCompanionBuilder,
    (
      LocalSalesInvoice,
      BaseReferences<_$AppDatabase, $LocalSalesInvoicesTable, LocalSalesInvoice>
    ),
    LocalSalesInvoice,
    PrefetchHooks Function()>;
typedef $$SyncOutboxTableCreateCompanionBuilder = SyncOutboxCompanion Function({
  required String id,
  required String idempotencyKey,
  required String entityType,
  required String entityId,
  required String payload,
  Value<String> status,
  Value<int> retryCount,
  Value<DateTime?> nextRetryAt,
  Value<String> deviceId,
  Value<String?> leaseNonce,
  Value<int> seq,
  Value<String?> prevOpHash,
  Value<String> payloadHash,
  Value<String> opHash,
  Value<String?> lastErrorCode,
  Value<String?> lastError,
  required DateTime createdAt,
  Value<int> rowid,
});
typedef $$SyncOutboxTableUpdateCompanionBuilder = SyncOutboxCompanion Function({
  Value<String> id,
  Value<String> idempotencyKey,
  Value<String> entityType,
  Value<String> entityId,
  Value<String> payload,
  Value<String> status,
  Value<int> retryCount,
  Value<DateTime?> nextRetryAt,
  Value<String> deviceId,
  Value<String?> leaseNonce,
  Value<int> seq,
  Value<String?> prevOpHash,
  Value<String> payloadHash,
  Value<String> opHash,
  Value<String?> lastErrorCode,
  Value<String?> lastError,
  Value<DateTime> createdAt,
  Value<int> rowid,
});

class $$SyncOutboxTableFilterComposer
    extends Composer<_$AppDatabase, $SyncOutboxTable> {
  $$SyncOutboxTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get idempotencyKey => $composableBuilder(
      column: $table.idempotencyKey,
      builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get entityType => $composableBuilder(
      column: $table.entityType, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get entityId => $composableBuilder(
      column: $table.entityId, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get payload => $composableBuilder(
      column: $table.payload, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get status => $composableBuilder(
      column: $table.status, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get retryCount => $composableBuilder(
      column: $table.retryCount, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get nextRetryAt => $composableBuilder(
      column: $table.nextRetryAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get deviceId => $composableBuilder(
      column: $table.deviceId, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get leaseNonce => $composableBuilder(
      column: $table.leaseNonce, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get seq => $composableBuilder(
      column: $table.seq, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get prevOpHash => $composableBuilder(
      column: $table.prevOpHash, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get payloadHash => $composableBuilder(
      column: $table.payloadHash, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get opHash => $composableBuilder(
      column: $table.opHash, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get lastErrorCode => $composableBuilder(
      column: $table.lastErrorCode, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get lastError => $composableBuilder(
      column: $table.lastError, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
      column: $table.createdAt, builder: (column) => ColumnFilters(column));
}

class $$SyncOutboxTableOrderingComposer
    extends Composer<_$AppDatabase, $SyncOutboxTable> {
  $$SyncOutboxTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get idempotencyKey => $composableBuilder(
      column: $table.idempotencyKey,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get entityType => $composableBuilder(
      column: $table.entityType, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get entityId => $composableBuilder(
      column: $table.entityId, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get payload => $composableBuilder(
      column: $table.payload, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get status => $composableBuilder(
      column: $table.status, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get retryCount => $composableBuilder(
      column: $table.retryCount, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get nextRetryAt => $composableBuilder(
      column: $table.nextRetryAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get deviceId => $composableBuilder(
      column: $table.deviceId, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get leaseNonce => $composableBuilder(
      column: $table.leaseNonce, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get seq => $composableBuilder(
      column: $table.seq, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get prevOpHash => $composableBuilder(
      column: $table.prevOpHash, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get payloadHash => $composableBuilder(
      column: $table.payloadHash, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get opHash => $composableBuilder(
      column: $table.opHash, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get lastErrorCode => $composableBuilder(
      column: $table.lastErrorCode,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get lastError => $composableBuilder(
      column: $table.lastError, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
      column: $table.createdAt, builder: (column) => ColumnOrderings(column));
}

class $$SyncOutboxTableAnnotationComposer
    extends Composer<_$AppDatabase, $SyncOutboxTable> {
  $$SyncOutboxTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get idempotencyKey => $composableBuilder(
      column: $table.idempotencyKey, builder: (column) => column);

  GeneratedColumn<String> get entityType => $composableBuilder(
      column: $table.entityType, builder: (column) => column);

  GeneratedColumn<String> get entityId =>
      $composableBuilder(column: $table.entityId, builder: (column) => column);

  GeneratedColumn<String> get payload =>
      $composableBuilder(column: $table.payload, builder: (column) => column);

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<int> get retryCount => $composableBuilder(
      column: $table.retryCount, builder: (column) => column);

  GeneratedColumn<DateTime> get nextRetryAt => $composableBuilder(
      column: $table.nextRetryAt, builder: (column) => column);

  GeneratedColumn<String> get deviceId =>
      $composableBuilder(column: $table.deviceId, builder: (column) => column);

  GeneratedColumn<String> get leaseNonce => $composableBuilder(
      column: $table.leaseNonce, builder: (column) => column);

  GeneratedColumn<int> get seq =>
      $composableBuilder(column: $table.seq, builder: (column) => column);

  GeneratedColumn<String> get prevOpHash => $composableBuilder(
      column: $table.prevOpHash, builder: (column) => column);

  GeneratedColumn<String> get payloadHash => $composableBuilder(
      column: $table.payloadHash, builder: (column) => column);

  GeneratedColumn<String> get opHash =>
      $composableBuilder(column: $table.opHash, builder: (column) => column);

  GeneratedColumn<String> get lastErrorCode => $composableBuilder(
      column: $table.lastErrorCode, builder: (column) => column);

  GeneratedColumn<String> get lastError =>
      $composableBuilder(column: $table.lastError, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);
}

class $$SyncOutboxTableTableManager extends RootTableManager<
    _$AppDatabase,
    $SyncOutboxTable,
    SyncOutboxData,
    $$SyncOutboxTableFilterComposer,
    $$SyncOutboxTableOrderingComposer,
    $$SyncOutboxTableAnnotationComposer,
    $$SyncOutboxTableCreateCompanionBuilder,
    $$SyncOutboxTableUpdateCompanionBuilder,
    (
      SyncOutboxData,
      BaseReferences<_$AppDatabase, $SyncOutboxTable, SyncOutboxData>
    ),
    SyncOutboxData,
    PrefetchHooks Function()> {
  $$SyncOutboxTableTableManager(_$AppDatabase db, $SyncOutboxTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SyncOutboxTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SyncOutboxTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SyncOutboxTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> id = const Value.absent(),
            Value<String> idempotencyKey = const Value.absent(),
            Value<String> entityType = const Value.absent(),
            Value<String> entityId = const Value.absent(),
            Value<String> payload = const Value.absent(),
            Value<String> status = const Value.absent(),
            Value<int> retryCount = const Value.absent(),
            Value<DateTime?> nextRetryAt = const Value.absent(),
            Value<String> deviceId = const Value.absent(),
            Value<String?> leaseNonce = const Value.absent(),
            Value<int> seq = const Value.absent(),
            Value<String?> prevOpHash = const Value.absent(),
            Value<String> payloadHash = const Value.absent(),
            Value<String> opHash = const Value.absent(),
            Value<String?> lastErrorCode = const Value.absent(),
            Value<String?> lastError = const Value.absent(),
            Value<DateTime> createdAt = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) =>
              SyncOutboxCompanion(
            id: id,
            idempotencyKey: idempotencyKey,
            entityType: entityType,
            entityId: entityId,
            payload: payload,
            status: status,
            retryCount: retryCount,
            nextRetryAt: nextRetryAt,
            deviceId: deviceId,
            leaseNonce: leaseNonce,
            seq: seq,
            prevOpHash: prevOpHash,
            payloadHash: payloadHash,
            opHash: opHash,
            lastErrorCode: lastErrorCode,
            lastError: lastError,
            createdAt: createdAt,
            rowid: rowid,
          ),
          createCompanionCallback: ({
            required String id,
            required String idempotencyKey,
            required String entityType,
            required String entityId,
            required String payload,
            Value<String> status = const Value.absent(),
            Value<int> retryCount = const Value.absent(),
            Value<DateTime?> nextRetryAt = const Value.absent(),
            Value<String> deviceId = const Value.absent(),
            Value<String?> leaseNonce = const Value.absent(),
            Value<int> seq = const Value.absent(),
            Value<String?> prevOpHash = const Value.absent(),
            Value<String> payloadHash = const Value.absent(),
            Value<String> opHash = const Value.absent(),
            Value<String?> lastErrorCode = const Value.absent(),
            Value<String?> lastError = const Value.absent(),
            required DateTime createdAt,
            Value<int> rowid = const Value.absent(),
          }) =>
              SyncOutboxCompanion.insert(
            id: id,
            idempotencyKey: idempotencyKey,
            entityType: entityType,
            entityId: entityId,
            payload: payload,
            status: status,
            retryCount: retryCount,
            nextRetryAt: nextRetryAt,
            deviceId: deviceId,
            leaseNonce: leaseNonce,
            seq: seq,
            prevOpHash: prevOpHash,
            payloadHash: payloadHash,
            opHash: opHash,
            lastErrorCode: lastErrorCode,
            lastError: lastError,
            createdAt: createdAt,
            rowid: rowid,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ));
}

typedef $$SyncOutboxTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $SyncOutboxTable,
    SyncOutboxData,
    $$SyncOutboxTableFilterComposer,
    $$SyncOutboxTableOrderingComposer,
    $$SyncOutboxTableAnnotationComposer,
    $$SyncOutboxTableCreateCompanionBuilder,
    $$SyncOutboxTableUpdateCompanionBuilder,
    (
      SyncOutboxData,
      BaseReferences<_$AppDatabase, $SyncOutboxTable, SyncOutboxData>
    ),
    SyncOutboxData,
    PrefetchHooks Function()>;
typedef $$LocalSyncStateTableCreateCompanionBuilder = LocalSyncStateCompanion
    Function({
  required String id,
  required String installationDeviceId,
  Value<int> nextSeq,
  Value<String?> lastOpHash,
  Value<String?> signedLeaseJson,
  Value<String?> publicKeysJson,
  Value<int?> lastSeenServerTimeMs,
  Value<int> rowid,
});
typedef $$LocalSyncStateTableUpdateCompanionBuilder = LocalSyncStateCompanion
    Function({
  Value<String> id,
  Value<String> installationDeviceId,
  Value<int> nextSeq,
  Value<String?> lastOpHash,
  Value<String?> signedLeaseJson,
  Value<String?> publicKeysJson,
  Value<int?> lastSeenServerTimeMs,
  Value<int> rowid,
});

class $$LocalSyncStateTableFilterComposer
    extends Composer<_$AppDatabase, $LocalSyncStateTable> {
  $$LocalSyncStateTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get installationDeviceId => $composableBuilder(
      column: $table.installationDeviceId,
      builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get nextSeq => $composableBuilder(
      column: $table.nextSeq, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get lastOpHash => $composableBuilder(
      column: $table.lastOpHash, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get signedLeaseJson => $composableBuilder(
      column: $table.signedLeaseJson,
      builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get publicKeysJson => $composableBuilder(
      column: $table.publicKeysJson,
      builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get lastSeenServerTimeMs => $composableBuilder(
      column: $table.lastSeenServerTimeMs,
      builder: (column) => ColumnFilters(column));
}

class $$LocalSyncStateTableOrderingComposer
    extends Composer<_$AppDatabase, $LocalSyncStateTable> {
  $$LocalSyncStateTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get installationDeviceId => $composableBuilder(
      column: $table.installationDeviceId,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get nextSeq => $composableBuilder(
      column: $table.nextSeq, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get lastOpHash => $composableBuilder(
      column: $table.lastOpHash, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get signedLeaseJson => $composableBuilder(
      column: $table.signedLeaseJson,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get publicKeysJson => $composableBuilder(
      column: $table.publicKeysJson,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get lastSeenServerTimeMs => $composableBuilder(
      column: $table.lastSeenServerTimeMs,
      builder: (column) => ColumnOrderings(column));
}

class $$LocalSyncStateTableAnnotationComposer
    extends Composer<_$AppDatabase, $LocalSyncStateTable> {
  $$LocalSyncStateTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get installationDeviceId => $composableBuilder(
      column: $table.installationDeviceId, builder: (column) => column);

  GeneratedColumn<int> get nextSeq =>
      $composableBuilder(column: $table.nextSeq, builder: (column) => column);

  GeneratedColumn<String> get lastOpHash => $composableBuilder(
      column: $table.lastOpHash, builder: (column) => column);

  GeneratedColumn<String> get signedLeaseJson => $composableBuilder(
      column: $table.signedLeaseJson, builder: (column) => column);

  GeneratedColumn<String> get publicKeysJson => $composableBuilder(
      column: $table.publicKeysJson, builder: (column) => column);

  GeneratedColumn<int> get lastSeenServerTimeMs => $composableBuilder(
      column: $table.lastSeenServerTimeMs, builder: (column) => column);
}

class $$LocalSyncStateTableTableManager extends RootTableManager<
    _$AppDatabase,
    $LocalSyncStateTable,
    LocalSyncStateData,
    $$LocalSyncStateTableFilterComposer,
    $$LocalSyncStateTableOrderingComposer,
    $$LocalSyncStateTableAnnotationComposer,
    $$LocalSyncStateTableCreateCompanionBuilder,
    $$LocalSyncStateTableUpdateCompanionBuilder,
    (
      LocalSyncStateData,
      BaseReferences<_$AppDatabase, $LocalSyncStateTable, LocalSyncStateData>
    ),
    LocalSyncStateData,
    PrefetchHooks Function()> {
  $$LocalSyncStateTableTableManager(
      _$AppDatabase db, $LocalSyncStateTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalSyncStateTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LocalSyncStateTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LocalSyncStateTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> id = const Value.absent(),
            Value<String> installationDeviceId = const Value.absent(),
            Value<int> nextSeq = const Value.absent(),
            Value<String?> lastOpHash = const Value.absent(),
            Value<String?> signedLeaseJson = const Value.absent(),
            Value<String?> publicKeysJson = const Value.absent(),
            Value<int?> lastSeenServerTimeMs = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) =>
              LocalSyncStateCompanion(
            id: id,
            installationDeviceId: installationDeviceId,
            nextSeq: nextSeq,
            lastOpHash: lastOpHash,
            signedLeaseJson: signedLeaseJson,
            publicKeysJson: publicKeysJson,
            lastSeenServerTimeMs: lastSeenServerTimeMs,
            rowid: rowid,
          ),
          createCompanionCallback: ({
            required String id,
            required String installationDeviceId,
            Value<int> nextSeq = const Value.absent(),
            Value<String?> lastOpHash = const Value.absent(),
            Value<String?> signedLeaseJson = const Value.absent(),
            Value<String?> publicKeysJson = const Value.absent(),
            Value<int?> lastSeenServerTimeMs = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) =>
              LocalSyncStateCompanion.insert(
            id: id,
            installationDeviceId: installationDeviceId,
            nextSeq: nextSeq,
            lastOpHash: lastOpHash,
            signedLeaseJson: signedLeaseJson,
            publicKeysJson: publicKeysJson,
            lastSeenServerTimeMs: lastSeenServerTimeMs,
            rowid: rowid,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ));
}

typedef $$LocalSyncStateTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $LocalSyncStateTable,
    LocalSyncStateData,
    $$LocalSyncStateTableFilterComposer,
    $$LocalSyncStateTableOrderingComposer,
    $$LocalSyncStateTableAnnotationComposer,
    $$LocalSyncStateTableCreateCompanionBuilder,
    $$LocalSyncStateTableUpdateCompanionBuilder,
    (
      LocalSyncStateData,
      BaseReferences<_$AppDatabase, $LocalSyncStateTable, LocalSyncStateData>
    ),
    LocalSyncStateData,
    PrefetchHooks Function()>;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$LocalProductsTableTableManager get localProducts =>
      $$LocalProductsTableTableManager(_db, _db.localProducts);
  $$LocalSalesInvoicesTableTableManager get localSalesInvoices =>
      $$LocalSalesInvoicesTableTableManager(_db, _db.localSalesInvoices);
  $$SyncOutboxTableTableManager get syncOutbox =>
      $$SyncOutboxTableTableManager(_db, _db.syncOutbox);
  $$LocalSyncStateTableTableManager get localSyncState =>
      $$LocalSyncStateTableTableManager(_db, _db.localSyncState);
}
