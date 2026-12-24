import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show DoUpdate, Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../features/auth/presentation/auth_provider.dart';
import '../database/app_database.dart';
import '../storage/local_kv_storage.dart';
import '../sync/canonical_json.dart';
import '../sync/sync_engine.dart';

/// Local offline-first data engine + Dio interceptor.
///
/// When the app is offline or configured against Supabase Edge Functions
/// (`supabase.co/functions/v1`), all ERP/POS business endpoints (`/products`,
/// `/customers`, `/sales`, `/dashboard`, `/reports/*`, `/branches`, etc.)
/// execute directly against local persisted storage (`LocalKvStorage` + Drift
/// `AppDatabase`) and enqueue mutations to `SyncOutbox` for `saas-sync`.
class OfflineLocalDbService {
  OfflineLocalDbService._();
  static final OfflineLocalDbService instance = OfflineLocalDbService._();
  static const _uuid = Uuid();

  final Map<String, List<Map<String, dynamic>>> _listCache = {};
  final Map<String, Map<String, dynamic>> _mapCache = {};
  final Set<String> _initializedTenants = {};

  String _key(String tenantId, String collection) =>
      'offline_db_${tenantId.isEmpty ? 'default' : tenantId}_$collection';

  List<Map<String, dynamic>> readList(String tenantId, String collection) {
    final k = _key(tenantId, collection);
    final cached = _listCache[k];
    if (cached != null) {
      return cached.map((e) => Map<String, dynamic>.from(e)).toList();
    }
    final raw = readLocalKv(k);
    if (raw == null || raw.isEmpty) {
      _listCache[k] = [];
      return [];
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        final list = decoded
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _listCache[k] = list.map((e) => Map<String, dynamic>.from(e)).toList();
        return list;
      }
    } catch (_) {}
    return [];
  }

  void writeList(
    String tenantId,
    String collection,
    List<Map<String, dynamic>> items,
  ) {
    final k = _key(tenantId, collection);
    _listCache[k] = items.map((e) => Map<String, dynamic>.from(e)).toList();
    writeLocalKv(k, jsonEncode(items));
  }

  Map<String, dynamic> readMap(String tenantId, String collection) {
    final k = _key(tenantId, collection);
    final cached = _mapCache[k];
    if (cached != null) {
      return Map<String, dynamic>.from(cached);
    }
    final raw = readLocalKv(k);
    if (raw == null || raw.isEmpty) {
      _mapCache[k] = {};
      return {};
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        final map = Map<String, dynamic>.from(decoded);
        _mapCache[k] = Map<String, dynamic>.from(map);
        return map;
      }
    } catch (_) {}
    return {};
  }

  void writeMap(
    String tenantId,
    String collection,
    Map<String, dynamic> value,
  ) {
    final k = _key(tenantId, collection);
    _mapCache[k] = Map<String, dynamic>.from(value);
    writeLocalKv(k, jsonEncode(value));
  }

  void ensureDefaults(String tenantId) {
    final tKey = tenantId.isEmpty ? 'default' : tenantId;
    if (_initializedTenants.contains(tKey)) return;
    _initializedTenants.add(tKey);
    if (readList(tenantId, 'units').isEmpty) {
      writeList(tenantId, 'units', [
        {'id': 'unit-piece', 'code': 'PCS', 'name': 'Piece', 'nameAr': 'قطعة', 'isActive': true},
        {'id': 'unit-carton', 'code': 'CTN', 'name': 'Carton', 'nameAr': 'كرتون', 'isActive': true},
        {'id': 'unit-kg', 'code': 'KG', 'name': 'Kilogram', 'nameAr': 'كيلو', 'isActive': true},
        {'id': 'unit-pack', 'code': 'PCK', 'name': 'Pack', 'nameAr': 'عبوة', 'isActive': true},
      ]);
    }
    if (readList(tenantId, 'categories').isEmpty) {
      writeList(tenantId, 'categories', [
        {'id': 'cat-general', 'name': 'General', 'nameAr': 'عام', 'parentId': null, 'isActive': true},
      ]);
    }
    if (readList(tenantId, 'branches').isEmpty) {
      writeList(tenantId, 'branches', [
        {'id': 'branch-main', 'code': 'MAIN', 'name': 'Main Branch', 'nameAr': 'الفرع الرئيسي', 'isMain': true, 'isActive': true},
      ]);
    }
    if (readList(tenantId, 'warehouses').isEmpty) {
      writeList(tenantId, 'warehouses', [
        {'id': 'wh-main', 'code': 'WH-1', 'name': 'Main Warehouse', 'nameAr': 'المستودع الرئيسي', 'branchId': 'branch-main', 'isMain': true, 'isActive': true},
      ]);
    }
    if (readList(tenantId, 'cash_registers').isEmpty) {
      writeList(tenantId, 'cash_registers', [
        {'id': 'reg-main', 'code': 'POS-1', 'name': 'Main Cash Register', 'nameAr': 'الصندوق الرئيسي', 'branchId': 'branch-main', 'balance': 0, 'isActive': true},
      ]);
    }
  }

  /// Seeds local storage + Drift `LocalProducts` from `saas-activate` `initialData`.
  Future<void> seedFromInitialData(
    String tenantId,
    Map<String, dynamic> initialData, {
    AppDatabase? db,
  }) async {
    ensureDefaults(tenantId);
    final categories = (initialData['categories'] as List<dynamic>? ?? [])
        .whereType<Map>()
        .map((e) => {
              'id': e['id']?.toString() ?? _uuid.v4(),
              'name': e['name'] ?? e['name_ar'] ?? 'Category',
              'nameAr': e['name_ar'] ?? e['name'],
              'parentId': e['parent_id'],
              'isActive': true,
            })
        .toList();
    if (categories.isNotEmpty) writeList(tenantId, 'categories', categories);

    final products = (initialData['products'] as List<dynamic>? ?? [])
        .whereType<Map>()
        .map((e) => {
              'id': e['id']?.toString() ?? _uuid.v4(),
              'sku': e['sku'] ?? '',
              'barcode': e['barcode'],
              'name': e['name'] ?? e['name_ar'] ?? '',
              'nameAr': e['name_ar'] ?? e['name'],
              'categoryId': e['category_id'],
              'unitId': e['unit_id'] ?? 'unit-piece',
              'costPrice': e['cost_price'] ?? 0,
              'salePrice': e['sale_price'] ?? 0,
              'wholesalePrice': e['wholesale_price'] ?? 0,
              'stockQty': e['stock_qty'] ?? 0,
              'taxRate': e['tax_rate'] ?? 0,
              'expiryDate': e['expiry_date'],
              'isActive': e['is_active'] ?? true,
              'updatedAt': e['updated_at'] ?? DateTime.now().toUtc().toIso8601String(),
            })
        .toList();
    if (products.isNotEmpty) {
      writeList(tenantId, 'products', products);
      if (db != null) {
        await db.batch((batch) {
          for (final p in products) {
            batch.insert(
              db.localProducts,
              LocalProductsCompanion.insert(
                id: p['id'].toString(),
                companyId: tenantId,
                sku: (p['sku'] ?? '').toString(),
                name: (p['name'] ?? '').toString(),
                nameAr: Value(p['nameAr']?.toString()),
                barcode: Value(p['barcode']?.toString()),
                salePrice: (p['salePrice'] ?? '0').toString(),
                costPrice: (p['costPrice'] ?? '0').toString(),
                taxRate: Value((p['taxRate'] ?? '0').toString()),
                stockQty: Value(double.tryParse('${p['stockQty'] ?? 0}') ?? 0),
                updatedAt: DateTime.tryParse('${p['updatedAt']}') ?? DateTime.now().toUtc(),
              ),
              onConflict: DoUpdate((_) => LocalProductsCompanion(
                    sku: Value((p['sku'] ?? '').toString()),
                    name: Value((p['name'] ?? '').toString()),
                    nameAr: Value(p['nameAr']?.toString()),
                    barcode: Value(p['barcode']?.toString()),
                    salePrice: Value((p['salePrice'] ?? '0').toString()),
                    costPrice: Value((p['costPrice'] ?? '0').toString()),
                    taxRate: Value((p['taxRate'] ?? '0').toString()),
                    stockQty: Value(double.tryParse('${p['stockQty'] ?? 0}') ?? 0),
                    updatedAt: Value(DateTime.tryParse('${p['updatedAt']}') ?? DateTime.now().toUtc()),
                  )),
            );
          }
        });
      }
    }

    final customers = (initialData['customers'] as List<dynamic>? ?? [])
        .whereType<Map>()
        .map((e) => {
              'id': e['id']?.toString() ?? _uuid.v4(),
              'code': e['code'] ?? 'CUS-001',
              'name': e['name'] ?? '',
              'phone': e['phone'] ?? '',
              'creditLimit': e['credit_limit'] ?? 0,
              'balance': e['balance'] ?? 0,
              'isFrozen': e['is_frozen'] ?? false,
              'notes': e['notes'],
              'createdAt': e['created_at'] ?? DateTime.now().toUtc().toIso8601String(),
            })
        .toList();
    if (customers.isNotEmpty) writeList(tenantId, 'customers', customers);

    final invoices = (initialData['invoices'] as List<dynamic>? ?? [])
        .whereType<Map>()
        .map((e) => {
              'id': e['id']?.toString() ?? _uuid.v4(),
              'invoiceId': e['id']?.toString() ?? '',
              'idempotencyKey': e['idempotency_key'] ?? e['id']?.toString() ?? '',
              'invoiceNumber': e['invoice_number'] ?? '',
              'customerId': e['customer_id'],
              'subtotal': e['subtotal'] ?? 0,
              'discountAmount': e['discount_amount'] ?? 0,
              'taxAmount': e['tax_amount'] ?? 0,
              'totalAmount': e['total_amount'] ?? 0,
              'paidAmount': e['paid_amount'] ?? 0,
              'paymentStatus': e['status'] ?? 'PAID',
              'status': e['status'] ?? 'PAID',
              'createdAt': e['created_at'] ?? DateTime.now().toUtc().toIso8601String(),
            })
        .toList();
    if (invoices.isNotEmpty) writeList(tenantId, 'sales', invoices);
  }

  /// Applies incremental events pulled from `saas-sync` to local storage.
  void applyPulledEvents(String tenantId, List<Map<String, dynamic>> events) {
    if (events.isEmpty) return;
    final products = readList(tenantId, 'products');
    final customers = readList(tenantId, 'customers');
    final sales = readList(tenantId, 'sales');
    bool pDirty = false;
    bool cDirty = false;
    bool sDirty = false;

    for (final ev in events) {
      final type = (ev['entity_type'] ?? '').toString();
      final entityId = (ev['entity_id'] ?? '').toString();
      final payload = ev['payload'] is Map
          ? Map<String, dynamic>.from(ev['payload'] as Map)
          : <String, dynamic>{};

      if (type == 'PRODUCT_UPSERT' && entityId.isNotEmpty) {
        final idx = products.indexWhere((p) => p['id'] == entityId);
        final row = {'id': entityId, ...payload};
        if (idx >= 0) {
          products[idx] = row;
        } else {
          products.insert(0, row);
        }
        pDirty = true;
      } else if (type == 'CUSTOMER_UPSERT' && entityId.isNotEmpty) {
        final idx = customers.indexWhere((c) => c['id'] == entityId);
        final row = {'id': entityId, ...payload};
        if (idx >= 0) {
          customers[idx] = row;
        } else {
          customers.insert(0, row);
        }
        cDirty = true;
      } else if (type == 'POS_SALE' && entityId.isNotEmpty) {
        final exists = sales.any((s) =>
            s['id'] == entityId ||
            (payload['idempotencyKey'] != null &&
                s['idempotencyKey'] == payload['idempotencyKey']));
        if (!exists) {
          sales.insert(0, {'id': entityId, ...payload});
          sDirty = true;
        }
      }
    }
    if (pDirty) writeList(tenantId, 'products', products);
    if (cDirty) writeList(tenantId, 'customers', customers);
    if (sDirty) writeList(tenantId, 'sales', sales);
  }

  Future<void> _enqueueOutbox(
    AppDatabase? db, {
    required String entityType,
    required String entityId,
    required Map<String, dynamic> payload,
    String? idempotencyKey,
  }) async {
    if (db == null) return;
    try {
      final idem = idempotencyKey ?? _uuid.v4();
      final payloadJson = jsonEncode(payload);
      await db.into(db.syncOutbox).insert(
            SyncOutboxCompanion.insert(
              id: _uuid.v4(),
              idempotencyKey: idem,
              entityType: entityType,
              entityId: entityId,
              payload: payloadJson,
              payloadHash: Value(computePayloadHash(payload)),
              opHash: Value(sha256Hex('$entityType:$entityId:$idem')),
              createdAt: DateTime.now().toUtc(),
            ),
          );
    } catch (_) {}
  }

  Future<dynamic> handleRequest(
    RequestOptions options, {
    required String tenantId,
    AppDatabase? db,
  }) async {
    ensureDefaults(tenantId);
    final path = options.path.split('?').first;
    final method = options.method.toUpperCase();
    final qp = options.queryParameters;
    final body = options.data is Map
        ? Map<String, dynamic>.from(options.data as Map)
        : <String, dynamic>{};

    // 1. Products & Catalog
    if (path == '/products/categories') {
      final list = readList(tenantId, 'categories');
      if (method == 'GET') return list;
      if (method == 'POST') {
        final item = {'id': _uuid.v4(), ...body, 'createdAt': DateTime.now().toUtc().toIso8601String()};
        list.insert(0, item);
        writeList(tenantId, 'categories', list);
        await _enqueueOutbox(db, entityType: 'CATEGORY_UPSERT', entityId: item['id'].toString(), payload: item);
        return item;
      }
    }
    if (path.startsWith('/products/categories/') && method == 'DELETE') {
      final id = path.split('/').last;
      final list = readList(tenantId, 'categories')..removeWhere((e) => e['id'] == id);
      writeList(tenantId, 'categories', list);
      return {'deleted': true};
    }
    if (path == '/products/units') {
      final list = readList(tenantId, 'units');
      if (method == 'GET') return list;
      if (method == 'POST') {
        final item = {'id': _uuid.v4(), ...body};
        list.add(item);
        writeList(tenantId, 'units', list);
        return item;
      }
    }
    if (path == '/products/export') {
      return {'items': readList(tenantId, 'products')};
    }
    if (path == '/products') {
      final list = readList(tenantId, 'products');
      final cats = readList(tenantId, 'categories');
      final units = readList(tenantId, 'units');

      Map<String, dynamic> normalizeProduct(Map<String, dynamic> p) {
        final out = Map<String, dynamic>.from(p);
        final unitId = (out['baseUnitId'] ?? out['unitId'] ?? 'unit-piece').toString();
        final catId = out['categoryId']?.toString();
        final bc = out['barcode']?.toString().trim();
        final existingBarcodes = (out['barcodes'] as List<dynamic>? ?? []);
        if (bc != null && bc.isNotEmpty && existingBarcodes.isEmpty) {
          out['barcodes'] = [
            {'id': 'bc-${out['id']}', 'code': bc, 'unitId': unitId, 'isPrimary': true},
          ];
        }
        if (out['baseUnit'] == null) {
          final u = units.where((e) => e['id'] == unitId).firstOrNull;
          if (u != null) out['baseUnit'] = {'id': u['id'], 'name': u['name'], 'symbol': u['code'] ?? u['nameAr'] ?? 'PCS'};
        }
        if (out['category'] == null && catId != null) {
          final c = cats.where((e) => e['id'] == catId).firstOrNull;
          if (c != null) out['category'] = {'id': c['id'], 'name': c['nameAr'] ?? c['name']};
        }
        return out;
      }

      if (method == 'GET') {
        final search = (qp['search'] ?? '').toString().trim().toLowerCase();
        final normalized = list.map(normalizeProduct).toList();
        final filtered = search.isEmpty
            ? normalized
            : normalized.where((p) =>
                '${p['name']} ${p['nameAr']} ${p['sku']} ${p['barcode']}'.toLowerCase().contains(search)).toList();
        return {'items': filtered, 'total': filtered.length};
      }
      if (method == 'POST') {
        final id = (body['id'] ?? _uuid.v4()).toString();
        final sku = (body['sku'] ?? 'SKU-${DateTime.now().millisecondsSinceEpoch}').toString();
        final bc = body['barcode']?.toString().trim();
        final unitId = (body['baseUnitId'] ?? body['unitId'] ?? 'unit-piece').toString();
        final item = normalizeProduct({
          'id': id,
          'sku': sku,
          ...body,
          if (bc != null && bc.isNotEmpty)
            'barcodes': [
              {'id': _uuid.v4(), 'code': bc, 'unitId': unitId, 'isPrimary': true},
            ],
          'stockQty': double.tryParse('${body['stockQty'] ?? body['initialStock'] ?? 0}') ?? 0,
          'isActive': body['isActive'] ?? true,
          'updatedAt': DateTime.now().toUtc().toIso8601String(),
        });
        final idx = list.indexWhere((e) => e['id'] == id);
        if (idx >= 0) {
          list[idx] = item;
        } else {
          list.insert(0, item);
        }
        writeList(tenantId, 'products', list);
        await _enqueueOutbox(db, entityType: 'PRODUCT_UPSERT', entityId: id, payload: {
          ...item,
          'sellingPrice': item['salePrice'] ?? 0,
        });
        return item;
      }
    }
    if (path.startsWith('/products/')) {
      final parts = path.split('/').where((s) => s.isNotEmpty).toList();
      final id = parts.length >= 2 ? parts[1] : '';
      final list = readList(tenantId, 'products');
      if (parts.length == 3 && parts[2] == 'barcodes' && method == 'POST') {
        final idx = list.indexWhere((e) => e['id'] == id);
        if (idx >= 0) {
          final barcodes = ((list[idx]['barcodes'] as List<dynamic>?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
          final bcEntry = {
            'id': _uuid.v4(),
            'code': (body['code'] ?? body['barcode'] ?? '').toString().trim(),
            'unitId': (body['unitId'] ?? list[idx]['baseUnitId'] ?? 'unit-piece').toString(),
            'isPrimary': body['isPrimary'] ?? barcodes.isEmpty,
          };
          barcodes.add(bcEntry);
          list[idx]['barcodes'] = barcodes;
          if (bcEntry['isPrimary'] == true) list[idx]['barcode'] = bcEntry['code'];
          writeList(tenantId, 'products', list);
          return bcEntry;
        }
      }
      if (parts.length == 4 && parts[2] == 'barcodes' && method == 'DELETE') {
        final bcId = parts[3];
        final idx = list.indexWhere((e) => e['id'] == id);
        if (idx >= 0) {
          final barcodes = ((list[idx]['barcodes'] as List<dynamic>?) ?? []).where((e) => e['id'] != bcId).toList();
          list[idx]['barcodes'] = barcodes;
          writeList(tenantId, 'products', list);
          return {'deleted': true};
        }
      }
      if (method == 'PATCH' || method == 'PUT') {
        final idx = list.indexWhere((e) => e['id'] == id);
        if (idx >= 0) {
          final bc = body['barcode']?.toString().trim();
          final unitId = (body['baseUnitId'] ?? list[idx]['baseUnitId'] ?? 'unit-piece').toString();
          list[idx] = {
            ...list[idx],
            ...body,
            if (bc != null && bc.isNotEmpty)
              'barcodes': [
                {'id': _uuid.v4(), 'code': bc, 'unitId': unitId, 'isPrimary': true},
              ],
            'updatedAt': DateTime.now().toUtc().toIso8601String(),
          };
          writeList(tenantId, 'products', list);
          await _enqueueOutbox(db, entityType: 'PRODUCT_UPSERT', entityId: id, payload: list[idx]);
          return list[idx];
        }
      }
      if (method == 'DELETE') {
        list.removeWhere((e) => e['id'] == id);
        writeList(tenantId, 'products', list);
        return {'deleted': true};
      }
    }

    // 2. Customers & Ledger
    if (path == '/customers') {
      final list = readList(tenantId, 'customers').map((c) {
        final frozen = c['isBalanceFrozen'] == true || c['isFrozen'] == true;
        return {...c, 'isBalanceFrozen': frozen, 'isFrozen': frozen};
      }).toList();
      if (method == 'GET') {
        final frozenOnly = qp['frozenOnly'] == 'true';
        final filtered = frozenOnly ? list.where((c) => c['isBalanceFrozen'] == true).toList() : list;
        return {'items': filtered, 'total': filtered.length};
      }
      if (method == 'POST') {
        final id = (body['id'] ?? _uuid.v4()).toString();
        final nextNum = (list.length + 1).toString().padLeft(4, '0');
        final item = {
          'id': id,
          'code': body['code'] ?? 'CUS-$nextNum',
          'balance': 0,
          'isFrozen': false,
          'isBalanceFrozen': false,
          ...body,
          'createdAt': DateTime.now().toUtc().toIso8601String(),
        };
        list.insert(0, item);
        writeList(tenantId, 'customers', list);
        await _enqueueOutbox(db, entityType: 'CUSTOMER_UPSERT', entityId: id, payload: {
          ...item,
          'currentBalance': item['balance'] ?? 0,
        });
        return item;
      }
    }
    if (path == '/customers/transactions/summary' && method == 'GET') {
      final custs = readList(tenantId, 'customers');
      final txs = readList(tenantId, 'customer_transactions');
      final search = (qp['search'] ?? '').toString().trim().toLowerCase();
      final filteredCusts = search.isEmpty
          ? custs
          : custs.where((c) => '${c['name']} ${c['code']} ${c['phone']}'.toLowerCase().contains(search)).toList();

      final rows = <Map<String, dynamic>>[];
      for (final c in filteredCusts) {
        final cid = c['id']?.toString() ?? '';
        final cTxs = txs.where((t) => t['customerId']?.toString() == cid).toList();
        double totalDebit = 0;
        double totalCredit = 0;
        String? lastTxAt;
        for (final t in cTxs) {
          final amt = double.tryParse('${t['amount'] ?? 0}') ?? 0;
          final type = (t['type'] ?? '').toString().toUpperCase();
          final isCredit = type == 'PAYMENT' || type == 'CUSTOMER_PAYMENT' || type == 'CREDIT_NOTE' || type == 'SETTLEMENT';
          if (isCredit) {
            totalCredit += amt;
          } else {
            totalDebit += amt;
          }
          final dt = t['createdAt']?.toString();
          if (dt != null && dt.isNotEmpty && (lastTxAt == null || dt.compareTo(lastTxAt) > 0)) {
            lastTxAt = dt;
          }
        }
        final balance = double.tryParse('${c['balance'] ?? (totalDebit - totalCredit)}') ?? (totalDebit - totalCredit);
        final frozen = c['isBalanceFrozen'] == true || c['isFrozen'] == true;
        rows.add({
          'id': cid,
          'name': c['name'] ?? '',
          'code': c['code'] ?? '',
          'phone': c['phone'] ?? '',
          'isBalanceFrozen': frozen,
          'isFrozen': frozen,
          'transactionCount': cTxs.length,
          'totalDebit': totalDebit,
          'totalCredit': totalCredit,
          'balance': balance,
          'lastTransactionAt': lastTxAt,
        });
      }
      rows.sort((a, b) {
        final ad = a['lastTransactionAt']?.toString() ?? '';
        final bd = b['lastTransactionAt']?.toString() ?? '';
        if (ad != bd) return bd.compareTo(ad);
        return (a['name'] ?? '').toString().compareTo((b['name'] ?? '').toString());
      });
      return {'items': rows, 'total': rows.length};
    }
    if (path == '/customers/transactions') {
      final txs = readList(tenantId, 'customer_transactions');
      if (method == 'GET') return {'items': txs, 'total': txs.length};
      if (method == 'POST') {
        final amount = double.tryParse('${body['amount'] ?? 0}') ?? 0;
        final type = (body['type'] ?? 'PAYMENT').toString().toUpperCase();
        final customerId = body['customerId']?.toString();
        final tx = {
          'id': _uuid.v4(),
          ...body,
          'amount': amount,
          'type': type,
          'createdAt': DateTime.now().toUtc().toIso8601String(),
        };
        txs.insert(0, tx);
        writeList(tenantId, 'customer_transactions', txs);
        if (customerId != null) {
          final custs = readList(tenantId, 'customers');
          final idx = custs.indexWhere((c) => c['id'] == customerId);
          if (idx >= 0) {
            final cur = double.tryParse('${custs[idx]['balance'] ?? 0}') ?? 0;
            final isCredit = type == 'PAYMENT' || type == 'CUSTOMER_PAYMENT' || type == 'CREDIT_NOTE' || type == 'SETTLEMENT';
            final delta = isCredit ? -amount : amount;
            custs[idx]['balance'] = cur + delta;
            writeList(tenantId, 'customers', custs);
          }
        }
        await _enqueueOutbox(db, entityType: 'CUSTOMER_PAYMENT', entityId: tx['id'].toString(), payload: tx);
        return tx;
      }
    }
    if (path.startsWith('/customers/')) {
      final parts = path.split('/').where((s) => s.isNotEmpty).toList();
      final id = parts.length >= 2 ? parts[1] : '';
      final custs = readList(tenantId, 'customers');
      final txs = readList(tenantId, 'customer_transactions');
      final invs = readList(tenantId, 'sales');
      if (parts.length == 3 && parts[2] == 'ledger') {
        final cust = custs.firstWhere((c) => c['id'] == id, orElse: () => {'id': id, 'name': 'Customer', 'balance': 0});
        return {
          'customer': cust,
          'transactions': txs.where((t) => t['customerId'] == id).toList(),
          'invoices': invs.where((i) => i['customerId'] == id).toList(),
        };
      }
      if (parts.length == 3 && parts[2] == 'freeze' && method == 'PATCH') {
        final idx = custs.indexWhere((c) => c['id'] == id);
        if (idx >= 0) {
          final frozen = body['frozen'] == true;
          custs[idx]['isBalanceFrozen'] = frozen;
          custs[idx]['isFrozen'] = frozen;
          writeList(tenantId, 'customers', custs);
          return custs[idx];
        }
      }
      if (parts.length == 3 && parts[2] == 'settle' && method == 'POST') {
        final idx = custs.indexWhere((c) => c['id'] == id);
        if (idx >= 0) {
          final bal = double.tryParse('${custs[idx]['balance'] ?? 0}') ?? 0;
          custs[idx]['balance'] = 0;
          writeList(tenantId, 'customers', custs);
          if (bal != 0) {
            txs.insert(0, {'id': _uuid.v4(), 'customerId': id, 'type': 'PAYMENT', 'amount': bal, 'notes': 'Full settlement', 'createdAt': DateTime.now().toUtc().toIso8601String()});
            writeList(tenantId, 'customer_transactions', txs);
          }
          return custs[idx];
        }
      }
      if (method == 'PATCH') {
        final idx = custs.indexWhere((c) => c['id'] == id);
        if (idx >= 0) {
          custs[idx] = {...custs[idx], ...body};
          writeList(tenantId, 'customers', custs);
          return custs[idx];
        }
      }
      if (method == 'DELETE') {
        custs.removeWhere((c) => c['id'] == id);
        writeList(tenantId, 'customers', custs);
        return {'deleted': true};
      }
    }

    // 3. Sales & POS
    if (path == '/sales' || path == '/sales/invoices' || path == '/pos/checkout') {
      final sales = readList(tenantId, 'sales');
      if (method == 'GET') {
        return {'items': sales, 'total': sales.length};
      }
      if (method == 'POST') {
        final id = (body['id'] ?? _uuid.v4()).toString();
        final items = (body['items'] as List<dynamic>? ?? []).whereType<Map>().toList();
        final payments = (body['payments'] as List<dynamic>? ?? []).whereType<Map>().toList();
        double subtotal = 0;
        double tax = 0;
        double lineDisc = 0;
        final products = readList(tenantId, 'products');
        for (final line in items) {
          final q = double.tryParse('${line['quantity'] ?? 1}') ?? 1;
          final up = double.tryParse('${line['unitPrice'] ?? 0}') ?? 0;
          final ld = double.tryParse('${line['discountAmount'] ?? 0}') ?? 0;
          final lt = double.tryParse('${line['taxAmount'] ?? 0}') ?? 0;
          subtotal += q * up;
          lineDisc += ld;
          tax += lt;
          final pIdx = products.indexWhere((p) => p['id'] == line['productId']);
          if (pIdx >= 0) {
            final curStock = double.tryParse('${products[pIdx]['stockQty'] ?? 0}') ?? 0;
            products[pIdx]['stockQty'] = (curStock - q).clamp(0, double.infinity);
          }
        }
        writeList(tenantId, 'products', products);

        final cartDisc = double.tryParse('${body['cartDiscountAmount'] ?? 0}') ?? 0;
        final totalDiscount = lineDisc + cartDisc;
        final grandTotal = (subtotal - totalDiscount + tax).clamp(0, double.infinity);
        double paidAmount = 0;
        double creditAmount = 0;
        for (final p in payments) {
          final amt = double.tryParse('${p['amount'] ?? 0}') ?? 0;
          if ((p['method'] ?? '').toString().toUpperCase() == 'CREDIT') {
            creditAmount += amt;
          } else {
            paidAmount += amt;
          }
        }
        final custId = body['customerId']?.toString();
        String? custName;
        if (custId != null && custId.isNotEmpty) {
          final custs = readList(tenantId, 'customers');
          final cIdx = custs.indexWhere((c) => c['id'] == custId);
          if (cIdx >= 0) {
            custName = custs[cIdx]['name']?.toString();
            if (creditAmount > 0) {
              final curBal = double.tryParse('${custs[cIdx]['balance'] ?? 0}') ?? 0;
              custs[cIdx]['balance'] = curBal + creditAmount;
              custs[cIdx]['lastPurchaseAt'] = DateTime.now().toUtc().toIso8601String();
              writeList(tenantId, 'customers', custs);
              final txs = readList(tenantId, 'customer_transactions');
              txs.insert(0, {
                'id': _uuid.v4(),
                'customerId': custId,
                'type': 'INVOICE_DEBT',
                'amount': creditAmount,
                'referenceNo': body['invoiceNumber'],
                'createdAt': DateTime.now().toUtc().toIso8601String(),
              });
              writeList(tenantId, 'customer_transactions', txs);
            }
          }
        }

        final invoice = {
          'id': id,
          'invoiceId': id,
          'idempotencyKey': body['idempotencyKey'] ?? id,
          'invoiceNumber': body['invoiceNumber'] ?? 'POS-${DateTime.now().millisecondsSinceEpoch}',
          'customerId': custId,
          'customerName': custName ?? 'Walk-in',
          'subtotal': subtotal,
          'discountAmount': totalDiscount,
          'taxAmount': tax,
          'totalAmount': grandTotal,
          'paidAmount': paidAmount,
          'creditAmount': creditAmount,
          'paymentStatus': creditAmount > 0 ? (paidAmount > 0 ? 'PARTIAL' : 'CREDIT') : 'PAID',
          'status': creditAmount > 0 ? (paidAmount > 0 ? 'PARTIAL' : 'CREDIT') : 'PAID',
          'payments': payments,
          'items': items,
          'notes': body['notes'],
          'createdAt': DateTime.now().toUtc().toIso8601String(),
        };
        sales.insert(0, invoice);
        writeList(tenantId, 'sales', sales);

        if (db != null) {
          try {
            await db.into(db.localSalesInvoices).insertOnConflictUpdate(
                  LocalSalesInvoicesCompanion.insert(
                    id: id,
                    branchId: (body['branchId'] ?? 'branch-main').toString(),
                    warehouseId: (body['warehouseId'] ?? 'wh-main').toString(),
                    invoiceNumber: invoice['invoiceNumber'].toString(),
                    subtotal: subtotal.toStringAsFixed(2),
                    discountAmount: totalDiscount.toStringAsFixed(2),
                    taxAmount: tax.toStringAsFixed(2),
                    totalAmount: grandTotal.toStringAsFixed(2),
                    paidAmount: paidAmount.toStringAsFixed(2),
                    idempotencyKey: (body['idempotencyKey'] ?? id).toString(),
                    createdAt: DateTime.now().toUtc(),
                  ),
                );
          } catch (_) {}
        }
        await _enqueueOutbox(
          db,
          entityType: 'POS_SALE',
          entityId: id,
          payload: invoice,
          idempotencyKey: body['idempotencyKey']?.toString(),
        );
        return invoice;
      }
    }

    // 3b. Sales held & lifecycle
    if (path == '/sales/held' && method == 'GET') {
      final held = readList(tenantId, 'sales').where((s) => s['isHeld'] == true).toList();
      return {'items': held, 'total': held.length};
    }
    if (path.startsWith('/sales/') && path.endsWith('/cancel') && method == 'POST') {
      final id = path.split('/')[2];
      final sales = readList(tenantId, 'sales');
      final idx = sales.indexWhere((s) => s['id'] == id);
      if (idx >= 0) {
        sales[idx]['status'] = 'CANCELLED';
        sales[idx]['paymentStatus'] = 'CANCELLED';
        writeList(tenantId, 'sales', sales);
        return sales[idx];
      }
    }

    // 3c. Inventory balances, batches & expiring
    if (path == '/inventory/balances' && method == 'GET') {
      final prods = readList(tenantId, 'products');
      final whs = readList(tenantId, 'warehouses');
      final wh = whs.isNotEmpty ? whs.first : {'id': 'wh-main', 'name': 'Main Warehouse', 'nameAr': 'المستودع الرئيسي'};
      return prods.map((p) => {
        'id': 'bal-${p['id']}',
        'productId': p['id'],
        'warehouseId': wh['id'],
        'quantity': p['stockQty'] ?? 0,
        'product': p,
        'warehouse': wh,
      }).toList();
    }
    if ((path == '/inventory/batches' || path == '/inventory/batches/expiring') && method == 'GET') {
      final prods = readList(tenantId, 'products').where((p) => p['expiryDate'] != null).toList();
      return prods.map((p) => {
        'id': 'batch-${p['id']}',
        'batchNumber': 'B-${p['sku']}',
        'productId': p['id'],
        'quantity': p['stockQty'] ?? 0,
        'expiryDate': p['expiryDate'],
        'product': p,
      }).toList();
    }

    // 3d. Accounting summary endpoints
    if (path == '/accounting/trial-balance' && method == 'GET') {
      final accounts = readList(tenantId, 'accounts');
      return accounts.map((a) => {
        'id': a['id'],
        'code': a['code'] ?? '',
        'name': a['name'] ?? a['nameAr'] ?? '',
        'type': a['type'] ?? 'ASSET',
        'debit': double.tryParse('${a['debit'] ?? a['balance'] ?? 0}') ?? 0,
        'credit': double.tryParse('${a['credit'] ?? 0}') ?? 0,
      }).toList();
    }
    if (path == '/accounting/profit-loss' && method == 'GET') {
      final sales = readList(tenantId, 'sales');
      final expenses = readList(tenantId, 'expenses_income');
      final revenue = sales.fold<double>(0, (s, e) => s + (double.tryParse('${e['totalAmount'] ?? 0}') ?? 0));
      final expTotal = expenses.fold<double>(0, (s, e) => s + (double.tryParse('${e['amount'] ?? 0}') ?? 0));
      return {
        'revenue': revenue,
        'expenses': expTotal,
        'netProfit': revenue - expTotal,
        'accounts': <Map<String, dynamic>>[],
      };
    }
    if (path == '/accounting/balance-sheet' && method == 'GET') {
      final sales = readList(tenantId, 'sales');
      final customers = readList(tenantId, 'customers');
      final cash = sales.fold<double>(0, (s, e) => s + (double.tryParse('${e['paidAmount'] ?? 0}') ?? 0));
      final receivables = customers.fold<double>(0, (s, c) => s + (double.tryParse('${c['balance'] ?? 0}') ?? 0));
      final totalAssets = cash + receivables;
      return {
        'assets': {'total': totalAssets.toStringAsFixed(2), 'accounts': <Map<String, dynamic>>[]},
        'liabilities': {'total': '0.00', 'accounts': <Map<String, dynamic>>[]},
        'equity': {'total': totalAssets.toStringAsFixed(2), 'accounts': <Map<String, dynamic>>[]},
      };
    }

    // 4. Generic collections: endpoints expecting a direct List vs {items, total}
    final listEndpoints = <String, String>{
      '/branches': 'branches',
      '/warehouses': 'warehouses',
      '/inventory/transfers': 'stock_transfers',
      '/inventory/stocktakes': 'stocktakes',
      '/journal-entries': 'journal_entries',
      '/accounting/periods': 'accounting_periods',
      '/expenses-income': 'expenses_income',
      '/users': 'users',
      '/roles': 'roles',
      '/permissions': 'permissions',
      '/audit-logs': 'audit_logs',
      '/backups': 'backups',
      '/devices': 'devices',
      '/sync/conflicts': 'sync_conflicts',
      '/sync/logs': 'sync_logs',
    };
    final pagedEndpoints = <String, String>{
      '/suppliers': 'suppliers',
      '/purchases': 'purchases',
      '/purchases/orders': 'purchase_orders',
      '/purchase-orders': 'purchase_orders',
      '/sales/returns': 'sales_returns',
      '/accounts': 'accounts',
      '/cash-registers': 'cash_registers',
      '/inventory': 'products',
      '/inventory/movements': 'stock_movements',
    };
    final allCollections = <String, String>{...listEndpoints, ...pagedEndpoints};
    for (final entry in allCollections.entries) {
      if (path == entry.key) {
        final list = readList(tenantId, entry.value);
        if (method == 'GET') {
          if (listEndpoints.containsKey(entry.key)) return list;
          return {'items': list, 'total': list.length};
        }
        if (method == 'POST') {
          final item = {'id': _uuid.v4(), ...body, 'createdAt': DateTime.now().toUtc().toIso8601String()};
          list.insert(0, item);
          writeList(tenantId, entry.value, list);
          return item;
        }
      }
      if (path.startsWith('${entry.key}/')) {
        final id = path.split('/').last;
        final list = readList(tenantId, entry.value);
        if (method == 'PATCH' || method == 'PUT') {
          final idx = list.indexWhere((e) => e['id'] == id);
          if (idx >= 0) {
            list[idx] = {...list[idx], ...body};
            writeList(tenantId, entry.value, list);
            return list[idx];
          }
        }
        if (method == 'DELETE') {
          list.removeWhere((e) => e['id'] == id);
          writeList(tenantId, entry.value, list);
          return {'deleted': true};
        }
      }
    }

    // 5. Settings
    if (path == '/settings') {
      final settings = readMap(tenantId, 'settings');
      if (method == 'GET') {
        final merged = <String, dynamic>{
          'businessName': settings['businessName'] ?? 'تمويناتك',
          'currency': settings['currency'] ?? 'YER',
          'taxRate': settings['taxRate'] ?? 0,
          ...settings,
        };
        return merged.entries
            .map((e) => {'key': e.key, 'value': '${e.value}'})
            .toList();
      }
      if (method == 'PATCH' || method == 'PUT' || method == 'POST') {
        final updated = {...settings};
        if (body.containsKey('key') && body.containsKey('value')) {
          updated[body['key'].toString()] = body['value'];
        } else {
          updated.addAll(body);
        }
        writeMap(tenantId, 'settings', updated);
        return updated;
      }
    }

    // 5b. Workspace, Tenant, Plans & Notifications
    if (path == '/companies/current' && method == 'GET') {
      final settings = readMap(tenantId, 'settings');
      final branches = readList(tenantId, 'branches');
      return {
        'id': 'comp-main',
        'name': settings['businessName'] ?? 'تمويناتك',
        'nameAr': settings['businessName'] ?? 'تمويناتك',
        'currency': settings['currency'] ?? 'YER',
        'branches': branches,
      };
    }
    if (path == '/tenants/current' && method == 'GET') {
      final settings = readMap(tenantId, 'settings');
      final branches = readList(tenantId, 'branches');
      final warehouses = readList(tenantId, 'warehouses');
      final users = readList(tenantId, 'users');
      return {
        'tenant': {
          'id': tenantId,
          'slug': 'tamwinatak',
          'name': settings['businessName'] ?? 'تمويناتك',
          'nameAr': settings['businessName'] ?? 'تمويناتك',
          'operatingMode': 'OFFLINE_FIRST',
        },
        'subscription': null,
        'usage': {
          'companies': 1,
          'branches': branches.length,
          'warehouses': warehouses.length,
          'users': users.length,
          'devices': 1,
        },
      };
    }
    if (path == '/plans' && method == 'GET') {
      return <Map<String, dynamic>>[];
    }
    if (path == '/notifications' && method == 'GET') {
      return <Map<String, dynamic>>[];
    }

    // 6. Dashboard Analytics & Reports (computed from local offline data!)
    if (path == '/dashboard/analytics') {
      final sales = readList(tenantId, 'sales');
      final products = readList(tenantId, 'products');
      final customers = readList(tenantId, 'customers');
      final expenses = readList(tenantId, 'expenses_income');
      final registers = readList(tenantId, 'cash_registers');
      final totalRevenue = sales.fold<double>(0, (s, e) => s + (double.tryParse('${e['totalAmount'] ?? 0}') ?? 0));
      final totalExpenses = expenses.fold<double>(0, (s, e) => s + (double.tryParse('${e['amount'] ?? 0}') ?? 0));
      final netProfit = totalRevenue - totalExpenses;
      final aov = sales.isEmpty ? 0.0 : totalRevenue / sales.length;
      final grossMargin = totalRevenue <= 0 ? 0.0 : ((netProfit / totalRevenue) * 100);
      final lowStock = products.where((p) => (double.tryParse('${p['stockQty'] ?? 0}') ?? 0) <= 5).length;
      final now = DateTime.now();
      final soon = now.add(const Duration(days: 30));
      final expiring = products.where((p) {
        final exp = DateTime.tryParse('${p['expiryDate'] ?? ''}');
        return exp != null && exp.isBefore(soon);
      }).length;
      final totalDebt = customers.fold<double>(0, (s, c) => s + (double.tryParse('${c['balance'] ?? 0}') ?? 0));

      Map<String, dynamic> kpi(num v, {int decimals = 2}) => {
            'value': v is int ? '$v' : v.toStringAsFixed(decimals),
            'previousValue': v is int ? '0' : '0.00',
            'changePercent': 0.0,
          };

      return {
        'kpis': {
          'totalRevenue': kpi(totalRevenue),
          'netProfit': kpi(netProfit),
          'totalSales': kpi(sales.length),
          'averageOrderValue': kpi(aov),
          'grossProfitMargin': kpi(grossMargin, decimals: 1),
          'totalProducts': kpi(products.length),
          'lowStockProducts': kpi(lowStock),
          'expiringProducts': kpi(expiring),
          'outstandingCustomerDebts': kpi(totalDebt),
          'openCashSessions': kpi(registers.length),
        },
        'revenueSeries': <Map<String, dynamic>>[],
        'salesByPaymentMethod': <Map<String, dynamic>>[],
        'salesByCashier': <Map<String, dynamic>>[],
        'topProducts': <Map<String, dynamic>>[],
        'leastProducts': <Map<String, dynamic>>[],
        'categoryPerformance': <Map<String, dynamic>>[],
        'inventoryAnalytics': {
          'totalSkus': products.length,
          'lowStockCount': lowStock,
          'expiringCount': expiring,
        },
        'financialSummary': {
          'revenue': totalRevenue,
          'expenses': totalExpenses,
          'netProfit': netProfit,
        },
        'branchPerformance': <Map<String, dynamic>>[],
      };
    }

    if (path.startsWith('/reports/')) {
      final sales = readList(tenantId, 'sales');
      final products = readList(tenantId, 'products');
      final customers = readList(tenantId, 'customers');
      final purchases = readList(tenantId, 'purchases');
      final expenses = readList(tenantId, 'expenses_income');
      final suppliers = readList(tenantId, 'suppliers');
      final totalSales = sales.fold<double>(0, (s, e) => s + (double.tryParse('${e['totalAmount'] ?? 0}') ?? 0));
      final totalDiscount = sales.fold<double>(0, (s, e) => s + (double.tryParse('${e['discountAmount'] ?? 0}') ?? 0));
      final totalTax = sales.fold<double>(0, (s, e) => s + (double.tryParse('${e['taxAmount'] ?? 0}') ?? 0));
      final totalCollected = sales.fold<double>(0, (s, e) => s + (double.tryParse('${e['paidAmount'] ?? 0}') ?? 0));
      final totalExp = expenses.fold<double>(0, (s, e) => s + (double.tryParse('${e['amount'] ?? 0}') ?? 0));
      return {
        'items': path.contains('purchases')
            ? purchases
            : path.contains('inventory') || path.contains('products')
                ? products
                : path.contains('customers')
                    ? customers
                    : path.contains('suppliers')
                        ? suppliers
                        : path.contains('expenses')
                            ? expenses
                            : sales,
        'summary': {
          'grossSales': totalSales,
          'netSales': totalSales - totalDiscount,
          'invoiceCount': sales.length,
          'totalDiscount': totalDiscount,
          'totalTax': totalTax,
          'collectedAmount': totalCollected,
          'outstandingAmount': (totalSales - totalCollected).clamp(0, double.infinity),
          'totalExpenses': totalExp,
          'netProfit': totalSales - totalExp,
        },
      };
    }

    return {'items': const [], 'total': 0};
  }
}

/// Dio interceptor that transparently routes ERP business calls to the local
/// offline database when offline or when running in Supabase SaaS mode.
class OfflineLocalDbInterceptor extends Interceptor {
  final Ref _ref;
  OfflineLocalDbInterceptor(this._ref);

  static bool _isRemoteAuthOrSaasUrl(RequestOptions options) {
    final full = '${options.baseUrl}${options.path}'.toLowerCase();
    return full.contains('/auth/v1/') ||
        full.contains('/saas-') ||
        full.contains('/auth/login') ||
        full.contains('/auth/register') ||
        full.contains('/auth/refresh');
  }

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (_isRemoteAuthOrSaasUrl(options)) {
      return handler.next(options);
    }
    // In Supabase-only mode, Edge Functions host saas-* endpoints while all POS/ERP
    // business data lives locally in Drift/LocalKvStorage and syncs via saas-sync.
    final isSupabaseBase = options.baseUrl.toLowerCase().contains('supabase.co');
    if (!isSupabaseBase) {
      return handler.next(options);
    }
    try {
      final tenantId = _ref.read(authProvider).tenantId ?? 'default';
      final db = _ref.read(appDatabaseProvider);
      final data = await OfflineLocalDbService.instance.handleRequest(
        options,
        tenantId: tenantId,
        db: db,
      );
      final upperMethod = options.method.toUpperCase();
      if (upperMethod != 'GET') {
        _ref.read(syncStatusProvider.notifier).scheduleBackgroundSync();
      }
      return handler.resolve(
        Response<dynamic>(
          requestOptions: options,
          statusCode: upperMethod == 'POST' ? 201 : 200,
          data: data,
        ),
      );
    } catch (e) {
      return handler.next(options);
    }
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    if (_isRemoteAuthOrSaasUrl(err.requestOptions)) {
      return handler.next(err);
    }
    if (err.type == DioExceptionType.connectionError ||
        err.type == DioExceptionType.connectionTimeout ||
        err.type == DioExceptionType.receiveTimeout ||
        err.response?.statusCode == 404) {
      try {
        final tenantId = _ref.read(authProvider).tenantId ?? 'default';
        final db = _ref.read(appDatabaseProvider);
        final data = await OfflineLocalDbService.instance.handleRequest(
          err.requestOptions,
          tenantId: tenantId,
          db: db,
        );
        return handler.resolve(
          Response<dynamic>(
            requestOptions: err.requestOptions,
            statusCode: 200,
            data: data,
          ),
        );
      } catch (_) {}
    }
    return handler.next(err);
  }
}
