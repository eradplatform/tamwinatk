import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show DoUpdate, Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../features/auth/presentation/auth_provider.dart';
import '../database/app_database.dart';
import '../licensing/offline_auth_service.dart';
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
    if (readList(tenantId, 'permissions').isEmpty) {
      writeList(tenantId, 'permissions', [
        {'id': 'perm-all', 'code': '*', 'module': 'users', 'description': 'Full access to all system modules'},
        {'id': 'perm-dash', 'code': 'dashboard.view', 'module': 'dashboard', 'description': 'View dashboard & KPI analytics'},
        {'id': 'perm-pos-co', 'code': 'pos.checkout', 'module': 'pos', 'description': 'Complete POS checkout sales'},
        {'id': 'perm-pos-ret', 'code': 'pos.return', 'module': 'pos', 'description': 'Process POS returns'},
        {'id': 'perm-sales-v', 'code': 'sales.view', 'module': 'sales', 'description': 'View sales invoices'},
        {'id': 'perm-sales-c', 'code': 'sales.cancel', 'module': 'sales', 'description': 'Cancel sales invoices'},
        {'id': 'perm-sales-r', 'code': 'sales.return', 'module': 'sales', 'description': 'Process sales returns'},
        {'id': 'perm-cash-v', 'code': 'cash.view', 'module': 'cash', 'description': 'View cash registers & shifts'},
        {'id': 'perm-cash-m', 'code': 'cash.manage', 'module': 'cash', 'description': 'Manage cash registers & shifts'},
        {'id': 'perm-prod-v', 'code': 'products.view', 'module': 'products', 'description': 'View products, categories & units'},
        {'id': 'perm-prod-m', 'code': 'products.manage', 'module': 'products', 'description': 'Create & edit products, categories & units'},
        {'id': 'perm-prod-e', 'code': 'products.export', 'module': 'products', 'description': 'Export product catalog'},
        {'id': 'perm-inv-v', 'code': 'inventory.view', 'module': 'inventory', 'description': 'View inventory balances & batches'},
        {'id': 'perm-inv-a', 'code': 'inventory.adjust', 'module': 'inventory', 'description': 'Adjust inventory stock quantities'},
        {'id': 'perm-inv-t', 'code': 'inventory.transfer', 'module': 'inventory', 'description': 'Create & receive stock transfers'},
        {'id': 'perm-inv-s', 'code': 'inventory.stocktake', 'module': 'inventory', 'description': 'Perform physical stocktakes'},
        {'id': 'perm-sup-v', 'code': 'suppliers.view', 'module': 'suppliers', 'description': 'View suppliers'},
        {'id': 'perm-sup-m', 'code': 'suppliers.manage', 'module': 'suppliers', 'description': 'Manage suppliers'},
        {'id': 'perm-pur-v', 'code': 'purchases.view', 'module': 'purchasing', 'description': 'View purchase orders & invoices'},
        {'id': 'perm-pur-m', 'code': 'purchases.manage', 'module': 'purchasing', 'description': 'Create & approve purchase orders'},
        {'id': 'perm-pur-r', 'code': 'purchases.receive', 'module': 'purchasing', 'description': 'Receive goods into warehouse'},
        {'id': 'perm-cust-v', 'code': 'customers.view', 'module': 'customers', 'description': 'View customers & account statements'},
        {'id': 'perm-cust-m', 'code': 'customers.manage', 'module': 'customers', 'description': 'Manage customers & credit limits'},
        {'id': 'perm-cust-c', 'code': 'customers.collect', 'module': 'customers', 'description': 'Collect customer debt payments'},
        {'id': 'perm-acc-v', 'code': 'accounting.view', 'module': 'accounting', 'description': 'View chart of accounts & ledgers'},
        {'id': 'perm-acc-m', 'code': 'accounting.manage', 'module': 'accounting', 'description': 'Manage chart of accounts'},
        {'id': 'perm-acc-j', 'code': 'accounting.journal', 'module': 'accounting', 'description': 'Create double-entry journal entries'},
        {'id': 'perm-exp-m', 'code': 'expenses.manage', 'module': 'accounting', 'description': 'Record & classify expenses'},
        {'id': 'perm-rep-v', 'code': 'reports.view', 'module': 'reports', 'description': 'View operational & financial reports'},
        {'id': 'perm-rep-e', 'code': 'reports.export', 'module': 'reports', 'description': 'Export reports (PDF / Excel / CSV)'},
        {'id': 'perm-usr-v', 'code': 'users.view', 'module': 'users', 'description': 'View users & login activity'},
        {'id': 'perm-usr-m', 'code': 'users.manage', 'module': 'users', 'description': 'Create, suspend & unlock users'},
        {'id': 'perm-rol-v', 'code': 'roles.view', 'module': 'roles', 'description': 'View roles & permissions'},
        {'id': 'perm-rol-m', 'code': 'roles.manage', 'module': 'roles', 'description': 'Manage custom RBAC roles'},
        {'id': 'perm-org-v', 'code': 'org.view', 'module': 'organization', 'description': 'View branches & warehouses'},
        {'id': 'perm-org-m', 'code': 'org.manage', 'module': 'organization', 'description': 'Manage branches & warehouses'},
        {'id': 'perm-aud-v', 'code': 'audit.view', 'module': 'audit', 'description': 'View compliance audit logs'},
        {'id': 'perm-set-m', 'code': 'settings.manage', 'module': 'settings', 'description': 'Manage store settings'},
        {'id': 'perm-bak-m', 'code': 'backups.manage', 'module': 'backups', 'description': 'Create & restore backups'},
        {'id': 'perm-syn-a', 'code': 'sync.access', 'module': 'sync', 'description': 'Synchronize offline data'},
        {'id': 'perm-syn-m', 'code': 'sync.manage', 'module': 'sync', 'description': 'Manage sync conflicts & devices'},
      ]);
    }
    if (readList(tenantId, 'roles').isEmpty) {
      final allPerms = readList(tenantId, 'permissions');
      List<Map<String, dynamic>> pick(List<String> codes) =>
          allPerms.where((p) => codes.contains(p['code'])).toList();
      writeList(tenantId, 'roles', [
        {
          'id': 'role-super-admin',
          'code': 'SUPER_ADMIN',
          'name': 'مدير النظام (المالك)',
          'description': 'صلاحية كاملة على جميع وحدات النظام',
          'isSystem': true,
          'permissions': allPerms,
        },
        {
          'id': 'role-manager',
          'code': 'MANAGER',
          'name': 'مدير فرع',
          'description': 'إدارة المبيعات والمخزون والمشتريات والعملاء والتقارير',
          'isSystem': true,
          'permissions': pick([
            'dashboard.view', 'pos.checkout', 'pos.return', 'sales.view', 'sales.cancel',
            'sales.return', 'cash.view', 'cash.manage', 'products.view', 'products.manage',
            'inventory.view', 'inventory.adjust', 'inventory.transfer', 'inventory.stocktake',
            'suppliers.view', 'suppliers.manage', 'purchases.view', 'purchases.manage',
            'purchases.receive', 'customers.view', 'customers.manage', 'customers.collect',
            'reports.view', 'reports.export',
          ]),
        },
        {
          'id': 'role-cashier',
          'code': 'CASHIER',
          'name': 'كاشير',
          'description': 'نقطة البيع وتحصيل المدفوعات وعرض المنتجات',
          'isSystem': true,
          'permissions': pick([
            'pos.checkout', 'pos.return', 'sales.view', 'cash.view',
            'products.view', 'customers.view', 'customers.collect',
          ]),
        },
        {
          'id': 'role-accountant',
          'code': 'ACCOUNTANT',
          'name': 'محاسب',
          'description': 'المحاسبة والقيود والمصروفات والتقارير المالية',
          'isSystem': true,
          'permissions': pick([
            'dashboard.view', 'sales.view', 'purchases.view', 'customers.view',
            'customers.collect', 'accounting.view', 'accounting.manage',
            'accounting.journal', 'expenses.manage', 'reports.view', 'reports.export',
          ]),
        },
        {
          'id': 'role-stock',
          'code': 'STOCK_KEEPER',
          'name': 'أمين مخزون',
          'description': 'إدارة المخزون والجرد والتحويلات واستلام المشتريات',
          'isSystem': true,
          'permissions': pick([
            'products.view', 'products.manage', 'inventory.view', 'inventory.adjust',
            'inventory.transfer', 'inventory.stocktake', 'purchases.view', 'purchases.receive',
          ]),
        },
      ]);
    }
    if (readList(tenantId, 'users').isEmpty) {
      final roles = readList(tenantId, 'roles');
      final localUsers = OfflineAuthService.instance
          .loadUsers()
          .where((u) => tenantId == 'default' || u.tenantId == tenantId)
          .toList();
      if (localUsers.isNotEmpty) {
        writeList(
          tenantId,
          'users',
          localUsers.map((u) {
            final role = roles.firstWhere(
              (r) => r['code'] == u.roleCode,
              orElse: () => roles.first,
            );
            return {
              'id': u.id,
              'username': u.username,
              'fullName': u.fullName,
              'status': u.isActive ? 'ACTIVE' : 'SUSPENDED',
              'roleId': role['id'],
              'role': {'id': role['id'], 'code': role['code'], 'name': role['name']},
              'branchId': 'branch-main',
              'createdAt': DateTime.now().toUtc().toIso8601String(),
            };
          }).toList(),
        );
      } else {
        final ownerRole = roles.first;
        writeList(tenantId, 'users', [
          {
            'id': 'user-owner',
            'username': 'owner',
            'fullName': 'مالك المتجر',
            'status': 'ACTIVE',
            'roleId': ownerRole['id'],
            'role': {'id': ownerRole['id'], 'code': ownerRole['code'], 'name': ownerRole['name']},
            'branchId': 'branch-main',
            'createdAt': DateTime.now().toUtc().toIso8601String(),
          },
        ]);
      }
    }
    if (readList(tenantId, 'accounts').isEmpty) {
      writeList(tenantId, 'accounts', [
        {'id': 'acc-cash', 'accountId': 'acc-cash', 'code': '1000', 'name': 'Cash on Hand', 'nameAr': 'الصندوق النقدي', 'type': 'ASSET', 'debit': 0, 'credit': 0},
        {'id': 'acc-ar', 'accountId': 'acc-ar', 'code': '1200', 'name': 'Accounts Receivable', 'nameAr': 'ذمم العملاء المدينة', 'type': 'ASSET', 'debit': 0, 'credit': 0},
        {'id': 'acc-inv', 'accountId': 'acc-inv', 'code': '1300', 'name': 'Merchandise Inventory', 'nameAr': 'المخزون السلعي', 'type': 'ASSET', 'debit': 0, 'credit': 0},
        {'id': 'acc-ap', 'accountId': 'acc-ap', 'code': '2000', 'name': 'Accounts Payable', 'nameAr': 'ذمم الموردين الدائنة', 'type': 'LIABILITY', 'debit': 0, 'credit': 0},
        {'id': 'acc-rev', 'accountId': 'acc-rev', 'code': '4000', 'name': 'Sales Revenue', 'nameAr': 'إيرادات المبيعات', 'type': 'REVENUE', 'debit': 0, 'credit': 0},
        {'id': 'acc-cogs', 'accountId': 'acc-cogs', 'code': '5000', 'name': 'Cost of Goods Sold', 'nameAr': 'تكلفة البضاعة المباعة', 'type': 'EXPENSE', 'debit': 0, 'credit': 0},
        {'id': 'acc-exp', 'accountId': 'acc-exp', 'code': '5100', 'name': 'Operating Expenses', 'nameAr': 'المصروفات التشغيلية', 'type': 'EXPENSE', 'debit': 0, 'credit': 0},
      ]);
    }
    if (readList(tenantId, 'devices').isEmpty) {
      writeList(tenantId, 'devices', [
        {
          'id': 'dev-local-primary',
          'deviceName': 'الجهاز الرئيسي (المحلي)',
          'platform': 'OFFLINE_TERMINAL',
          'operatingMode': 'HYBRID',
          'branchId': 'branch-main',
          'status': 'ACTIVE',
          'lastSeenAt': DateTime.now().toUtc().toIso8601String(),
        },
      ]);
    }
  }

  void _recordAuditLog(
    String tenantId, {
    required String action,
    required String entityType,
    required String entityId,
    String actorName = 'المسؤول المحلي',
  }) {
    final logs = readList(tenantId, 'audit_logs');
    logs.insert(0, {
      'id': _uuid.v4(),
      'action': action,
      'entityType': entityType,
      'entityId': entityId,
      'user': {'fullName': actorName, 'username': 'owner'},
      'ipAddress': 'local-device',
      'createdAt': DateTime.now().toUtc().toIso8601String(),
    });
    if (logs.length > 200) {
      logs.removeRange(200, logs.length);
    }
    writeList(tenantId, 'audit_logs', logs);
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
          final rawStock = body['stockQty'] ?? body['initialStock'] ?? list[idx]['stockQty'] ?? 0;
          list[idx] = {
            ...list[idx],
            ...body,
            'stockQty': double.tryParse('$rawStock') ?? 0.0,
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
            if (custs[idx]['isBalanceFrozen'] == true || custs[idx]['isFrozen'] == true) {
              throw DioException(
                requestOptions: options,
                type: DioExceptionType.badResponse,
                response: Response(
                  requestOptions: options,
                  statusCode: 400,
                  data: {'message': 'Customer balance is frozen'},
                ),
              );
            }
            final cur = double.tryParse('${custs[idx]['balance'] ?? 0}') ?? 0;
            final isCredit = type == 'PAYMENT' || type == 'CUSTOMER_PAYMENT' || type == 'CREDIT_NOTE' || type == 'SETTLEMENT' || type == 'RETURN_CREDIT' || type == 'CANCELLATION_REVERSAL';
            final delta = isCredit ? -amount : amount;
            final newBal = cur + delta;
            custs[idx]['balance'] = newBal;
            tx['balanceAfter'] = newBal;
            txs[0] = tx;
            writeList(tenantId, 'customer_transactions', txs);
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
      if (parts.length == 3 && parts[2] == 'payments' && method == 'POST') {
        final idx = custs.indexWhere((c) => c['id'] == id);
        if (idx >= 0) {
          if (custs[idx]['isBalanceFrozen'] == true || custs[idx]['isFrozen'] == true) {
            throw DioException(
              requestOptions: options,
              type: DioExceptionType.badResponse,
              response: Response(
                requestOptions: options,
                statusCode: 400,
                data: {'message': 'Customer balance is frozen'},
              ),
            );
          }
          final amount = double.tryParse('${body['amount'] ?? 0}') ?? 0;
          if (amount <= 0) {
            throw DioException(
              requestOptions: options,
              type: DioExceptionType.badResponse,
              response: Response(
                requestOptions: options,
                statusCode: 400,
                data: {'message': 'Payment amount must be greater than zero'},
              ),
            );
          }
          final cur = double.tryParse('${custs[idx]['balance'] ?? 0}') ?? 0;
          final newBal = (cur - amount).clamp(0.0, double.infinity);
          custs[idx]['balance'] = newBal;
          writeList(tenantId, 'customers', custs);
          final tx = {
            'id': _uuid.v4(),
            'customerId': id,
            'type': 'CUSTOMER_PAYMENT',
            'amount': amount,
            'balanceAfter': newBal,
            'referenceType': 'CUSTOMER_PAYMENT',
            'notes': body['notes'] ?? 'تحصيل دفعة',
            'createdAt': DateTime.now().toUtc().toIso8601String(),
          };
          txs.insert(0, tx);
          writeList(tenantId, 'customer_transactions', txs);
          await _enqueueOutbox(db, entityType: 'CUSTOMER_PAYMENT', entityId: tx['id'].toString(), payload: tx);
          return tx;
        }
      }
      if (parts.length == 3 && parts[2] == 'settle' && method == 'POST') {
        final idx = custs.indexWhere((c) => c['id'] == id);
        if (idx >= 0) {
          if (custs[idx]['isBalanceFrozen'] == true || custs[idx]['isFrozen'] == true) {
            throw DioException(
              requestOptions: options,
              type: DioExceptionType.badResponse,
              response: Response(
                requestOptions: options,
                statusCode: 400,
                data: {'message': 'Customer balance is frozen'},
              ),
            );
          }
          final bal = double.tryParse('${custs[idx]['balance'] ?? 0}') ?? 0;
          if (bal <= 0) {
            throw DioException(
              requestOptions: options,
              type: DioExceptionType.badResponse,
              response: Response(
                requestOptions: options,
                statusCode: 400,
                data: {'message': 'No outstanding balance to settle'},
              ),
            );
          }
          custs[idx]['balance'] = 0.0;
          writeList(tenantId, 'customers', custs);
          final tx = {
            'id': _uuid.v4(),
            'customerId': id,
            'type': 'CUSTOMER_PAYMENT',
            'amount': bal,
            'balanceAfter': 0.0,
            'referenceType': 'ACCOUNT_SETTLEMENT',
            'notes': 'تصفية الحساب بالكامل',
            'createdAt': DateTime.now().toUtc().toIso8601String(),
          };
          txs.insert(0, tx);
          writeList(tenantId, 'customer_transactions', txs);
          await _enqueueOutbox(db, entityType: 'CUSTOMER_PAYMENT', entityId: tx['id'].toString(), payload: tx);
          return custs[idx];
        }
      }
      if (parts.length == 4 && parts[2] == 'transactions' && method == 'DELETE') {
        final entryId = parts[3];
        final tIdx = txs.indexWhere((t) => t['id']?.toString() == entryId && t['customerId']?.toString() == id);
        final cIdx = custs.indexWhere((c) => c['id'] == id);
        if (tIdx >= 0 && cIdx >= 0) {
          final orig = txs[tIdx];
          final origType = (orig['type'] ?? '').toString().toUpperCase();
          final origAmt = double.tryParse('${orig['amount'] ?? 0}') ?? 0;
          final wasCredit = origType == 'PAYMENT' || origType == 'CUSTOMER_PAYMENT' || origType == 'CREDIT_NOTE' || origType == 'SETTLEMENT' || origAmt < 0;
          final curBal = double.tryParse('${custs[cIdx]['balance'] ?? 0}') ?? 0;
          // Reverse: if original was credit (reduced debt), reversal adds debt back; if debit, reversal reduces debt.
          final delta = wasCredit ? origAmt.abs() : -origAmt.abs();
          final newBal = curBal + delta;
          custs[cIdx]['balance'] = newBal;
          writeList(tenantId, 'customers', custs);
          final revTx = {
            'id': _uuid.v4(),
            'customerId': id,
            'type': 'CANCELLATION_REVERSAL',
            'amount': delta,
            'balanceAfter': newBal,
            'referenceType': 'MANUAL_ENTRY',
            'referenceId': entryId,
            'notes': 'عكس حركة',
            'createdAt': DateTime.now().toUtc().toIso8601String(),
          };
          txs.insert(0, revTx);
          writeList(tenantId, 'customer_transactions', txs);
          await _enqueueOutbox(db, entityType: 'CUSTOMER_PAYMENT', entityId: revTx['id'].toString(), payload: revTx);
          return revTx;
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
          const lt = 0.0;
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
              final newBal = curBal + creditAmount;
              custs[cIdx]['balance'] = newBal;
              custs[cIdx]['lastPurchaseAt'] = DateTime.now().toUtc().toIso8601String();
              writeList(tenantId, 'customers', custs);
              final txs = readList(tenantId, 'customer_transactions');
              txs.insert(0, {
                'id': _uuid.v4(),
                'customerId': custId,
                'type': 'INVOICE_DEBT',
                'amount': creditAmount,
                'balanceAfter': newBal,
                'referenceType': 'SALES_INVOICE',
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
        final inv = sales[idx];
        if (inv['status'] != 'CANCELLED') {
          final items = (inv['items'] as List<dynamic>? ?? []).whereType<Map>().toList();
          if (items.isNotEmpty) {
            final products = readList(tenantId, 'products');
            for (final line in items) {
              final q = double.tryParse('${line['quantity'] ?? 0}') ?? 0;
              final pIdx = products.indexWhere((p) => p['id'] == line['productId']);
              if (pIdx >= 0) {
                final curStock = double.tryParse('${products[pIdx]['stockQty'] ?? 0}') ?? 0;
                products[pIdx]['stockQty'] = curStock + q;
              }
            }
            writeList(tenantId, 'products', products);
          }
          final creditAmt = double.tryParse('${inv['creditAmount'] ?? 0}') ?? 0;
          final custId = inv['customerId']?.toString();
          if (creditAmt > 0 && custId != null && custId.isNotEmpty) {
            final custs = readList(tenantId, 'customers');
            final cIdx = custs.indexWhere((c) => c['id'] == custId);
            if (cIdx >= 0) {
              final curBal = double.tryParse('${custs[cIdx]['balance'] ?? 0}') ?? 0;
              custs[cIdx]['balance'] = (curBal - creditAmt).clamp(0.0, double.infinity);
              writeList(tenantId, 'customers', custs);
            }
          }
        }
        sales[idx]['status'] = 'CANCELLED';
        sales[idx]['paymentStatus'] = 'CANCELLED';
        writeList(tenantId, 'sales', sales);
        _recordAuditLog(tenantId, action: 'CANCEL_SALE', entityType: 'SALES_INVOICE', entityId: id);
        return sales[idx];
      }
    }
    if (path.startsWith('/sales/') && path.endsWith('/resume') && method == 'POST') {
      final id = path.split('/')[2];
      final sales = readList(tenantId, 'sales');
      final idx = sales.indexWhere((s) => s['id'] == id);
      if (idx >= 0) {
        final inv = sales[idx];
        final items = (inv['items'] as List<dynamic>? ?? []).whereType<Map>().toList();
        if (items.isNotEmpty) {
          final products = readList(tenantId, 'products');
          for (final line in items) {
            final q = double.tryParse('${line['quantity'] ?? 0}') ?? 0;
            final pIdx = products.indexWhere((p) => p['id'] == line['productId']);
            if (pIdx >= 0) {
              final curStock = double.tryParse('${products[pIdx]['stockQty'] ?? 0}') ?? 0;
              products[pIdx]['stockQty'] = (curStock - q).clamp(0.0, double.infinity);
            }
          }
          writeList(tenantId, 'products', products);
        }
        sales[idx]['isHeld'] = false;
        sales[idx]['status'] = 'PAID';
        sales[idx]['paymentStatus'] = 'PAID';
        writeList(tenantId, 'sales', sales);
        _recordAuditLog(tenantId, action: 'RESUME_SALE', entityType: 'SALES_INVOICE', entityId: id);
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
        'accountId': a['accountId'] ?? a['id'],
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

    // 3e. Users, Roles, Purchasing Lifecycle, Inventory Transfers, Devices, Backups, Notifications
    if (path == '/users') {
      final users = readList(tenantId, 'users');
      final roles = readList(tenantId, 'roles');
      if (method == 'GET') return users;
      if (method == 'POST') {
        final username = (body['username'] ?? '').toString().trim();
        final fullName = (body['fullName'] ?? '').toString().trim();
        final password = (body['password'] ?? '').toString();
        if (username.isEmpty || fullName.isEmpty || password.length < 8) {
          throw DioException(
            requestOptions: options,
            type: DioExceptionType.badResponse,
            response: Response(
              requestOptions: options,
              statusCode: 400,
              data: {'message': 'Username, full name, and 8+ char password required'},
            ),
          );
        }
        if (users.any((u) => (u['username'] ?? '').toString().toLowerCase() == username.toLowerCase())) {
          throw DioException(
            requestOptions: options,
            type: DioExceptionType.badResponse,
            response: Response(
              requestOptions: options,
              statusCode: 409,
              data: {'message': 'Username already exists'},
            ),
          );
        }
        final roleId = body['roleId']?.toString();
        final role = roles.firstWhere(
          (r) => r['id'] == roleId,
          orElse: () => roles.isNotEmpty
              ? roles.first
              : {'id': 'role-cashier', 'code': 'CASHIER', 'name': 'كاشير', 'permissions': <dynamic>[]},
        );
        final perms = (role['permissions'] as List<dynamic>? ?? [])
            .map((p) => p is Map ? (p['code'] ?? '').toString() : p.toString())
            .where((s) => s.isNotEmpty)
            .toList();
        OfflineAuthService.instance.upsertLocalUser(
          tenantId: tenantId,
          username: username,
          fullName: fullName,
          password: password,
          roleCode: (role['code'] ?? 'CASHIER').toString(),
          permissions: perms.isEmpty ? const ['pos.checkout'] : perms,
        );
        final id = _uuid.v4();
        final item = {
          'id': id,
          'username': username,
          'fullName': fullName,
          if (body['email'] != null) 'email': body['email'],
          'status': 'ACTIVE',
          'roleId': role['id'],
          'role': {'id': role['id'], 'code': role['code'], 'name': role['name']},
          if (body['branchId'] != null) 'branchId': body['branchId'],
          'createdAt': DateTime.now().toUtc().toIso8601String(),
        };
        users.insert(0, item);
        writeList(tenantId, 'users', users);
        _recordAuditLog(tenantId, action: 'CREATE_USER', entityType: 'USER', entityId: username);
        await _enqueueOutbox(db, entityType: 'USER_UPSERT', entityId: id, payload: item);
        return item;
      }
    }
    if (path.startsWith('/users/')) {
      final parts = path.split('/').where((s) => s.isNotEmpty).toList();
      final id = parts.length >= 2 ? parts[1] : '';
      final users = readList(tenantId, 'users');
      final idx = users.indexWhere((u) => u['id'] == id);
      if (parts.length == 3 && parts[2] == 'reset-password' && method == 'POST') {
        if (idx >= 0) {
          final tempPwd = (body['temporaryPassword'] ?? '').toString();
          if (tempPwd.length < 8) {
            throw DioException(
              requestOptions: options,
              type: DioExceptionType.badResponse,
              response: Response(
                requestOptions: options,
                statusCode: 400,
                data: {'message': 'Password must be at least 8 characters'},
              ),
            );
          }
          final uname = (users[idx]['username'] ?? '').toString();
          OfflineAuthService.instance.resetUserPassword(tenantId, uname, tempPwd);
          users[idx]['mustChangePassword'] = body['mustChangePassword'] ?? true;
          writeList(tenantId, 'users', users);
          _recordAuditLog(tenantId, action: 'RESET_PASSWORD', entityType: 'USER', entityId: uname);
          return {'reset': true};
        }
      }
      if (parts.length == 2 && (method == 'PATCH' || method == 'PUT') && idx >= 0) {
        final nextStatus = (body['status'] ?? users[idx]['status'] ?? 'ACTIVE').toString();
        users[idx] = {...users[idx], ...body, 'status': nextStatus};
        writeList(tenantId, 'users', users);
        final uname = (users[idx]['username'] ?? '').toString();
        OfflineAuthService.instance.setUserActive(tenantId, uname, nextStatus == 'ACTIVE');
        _recordAuditLog(
          tenantId,
          action: nextStatus == 'ACTIVE' ? 'ACTIVATE_USER' : 'SUSPEND_USER',
          entityType: 'USER',
          entityId: uname,
        );
        return users[idx];
      }
    }

    if (path == '/roles') {
      final roles = readList(tenantId, 'roles');
      if (method == 'GET') return roles;
      if (method == 'POST') {
        final name = (body['name'] ?? '').toString().trim();
        final codes = (body['permissionCodes'] as List<dynamic>? ?? []).map((e) => e.toString()).toList();
        if (name.isEmpty || codes.isEmpty) {
          throw DioException(
            requestOptions: options,
            type: DioExceptionType.badResponse,
            response: Response(
              requestOptions: options,
              statusCode: 400,
              data: {'message': 'Role name and permissions required'},
            ),
          );
        }
        final allPerms = readList(tenantId, 'permissions');
        final matchedPerms = allPerms.where((p) => codes.contains(p['code'])).toList();
        final role = {
          'id': _uuid.v4(),
          'code': 'CUSTOM_${DateTime.now().millisecondsSinceEpoch}',
          'name': name,
          'description': body['description'] ?? '',
          'isSystem': false,
          'permissions': matchedPerms.isNotEmpty
              ? matchedPerms
              : codes.map((c) => {'code': c, 'description': c}).toList(),
          'createdAt': DateTime.now().toUtc().toIso8601String(),
        };
        roles.add(role);
        writeList(tenantId, 'roles', roles);
        _recordAuditLog(tenantId, action: 'CREATE_ROLE', entityType: 'ROLE', entityId: name);
        return role;
      }
    }
    if (path.startsWith('/roles/') && method == 'DELETE') {
      final id = path.split('/').last;
      final roles = readList(tenantId, 'roles');
      final target = roles.where((r) => r['id'] == id).firstOrNull;
      if (target != null && target['isSystem'] == true) {
        throw DioException(
          requestOptions: options,
          type: DioExceptionType.badResponse,
          response: Response(
            requestOptions: options,
            statusCode: 400,
            data: {'message': 'System roles cannot be deleted'},
          ),
        );
      }
      roles.removeWhere((r) => r['id'] == id);
      writeList(tenantId, 'roles', roles);
      _recordAuditLog(tenantId, action: 'DELETE_ROLE', entityType: 'ROLE', entityId: id);
      return {'deleted': true};
    }

    if (path.startsWith('/purchases/orders/') && method == 'POST') {
      final parts = path.split('/').where((s) => s.isNotEmpty).toList();
      if (parts.length == 4) {
        final id = parts[2];
        final action = parts[3];
        final orders = readList(tenantId, 'purchase_orders');
        final idx = orders.indexWhere((o) => o['id'] == id);
        if (idx >= 0) {
          final nextStatus = action == 'submit'
              ? 'SUBMITTED'
              : action == 'approve'
                  ? 'APPROVED'
                  : action == 'cancel'
                      ? 'CANCELLED'
                      : orders[idx]['status'];
          orders[idx]['status'] = nextStatus;
          writeList(tenantId, 'purchase_orders', orders);
          _recordAuditLog(tenantId, action: 'PO_${action.toUpperCase()}', entityType: 'PURCHASE_ORDER', entityId: id);
          return orders[idx];
        }
      }
    }

    if (path.startsWith('/inventory/transfers/') && method == 'POST') {
      final parts = path.split('/').where((s) => s.isNotEmpty).toList();
      if (parts.length == 4) {
        final id = parts[2];
        final action = parts[3];
        final transfers = readList(tenantId, 'stock_transfers');
        final idx = transfers.indexWhere((t) => t['id'] == id);
        if (idx >= 0) {
          transfers[idx]['status'] = action == 'receive' ? 'RECEIVED' : 'CANCELLED';
          writeList(tenantId, 'stock_transfers', transfers);
          _recordAuditLog(tenantId, action: 'TRANSFER_${action.toUpperCase()}', entityType: 'STOCK_TRANSFER', entityId: id);
          return transfers[idx];
        }
      }
    }

    if (path == '/devices/register' && method == 'POST') {
      final devices = readList(tenantId, 'devices');
      final dev = {
        'id': _uuid.v4(),
        'deviceName': body['deviceName'] ?? 'Terminal',
        'platform': body['platform'] ?? 'ANDROID',
        'operatingMode': body['operatingMode'] ?? 'HYBRID',
        'branchId': body['branchId'] ?? 'branch-main',
        'status': 'ACTIVE',
        'lastSeenAt': DateTime.now().toUtc().toIso8601String(),
      };
      devices.insert(0, dev);
      writeList(tenantId, 'devices', devices);
      _recordAuditLog(tenantId, action: 'REGISTER_DEVICE', entityType: 'DEVICE', entityId: dev['deviceName'].toString());
      return dev;
    }

    if (path == '/backups/create' && method == 'POST') {
      final backups = readList(tenantId, 'backups');
      final id = _uuid.v4();
      final ts = DateTime.now().toUtc().toIso8601String();
      final snapshot = {
        'products': readList(tenantId, 'products'),
        'categories': readList(tenantId, 'categories'),
        'customers': readList(tenantId, 'customers'),
        'customer_transactions': readList(tenantId, 'customer_transactions'),
        'sales': readList(tenantId, 'sales'),
        'suppliers': readList(tenantId, 'suppliers'),
        'purchases': readList(tenantId, 'purchases'),
        'accounts': readList(tenantId, 'accounts'),
        'expenses_income': readList(tenantId, 'expenses_income'),
        'settings': readMap(tenantId, 'settings'),
      };
      final rawSnapshot = jsonEncode(snapshot);
      writeMap(tenantId, 'backup_snapshot_$id', snapshot);
      final meta = {
        'id': id,
        'fileName': 'tamwinatak_${ts.substring(0, 10)}_${id.substring(0, 6)}.json',
        'sizeBytes': rawSnapshot.length,
        'status': 'COMPLETED',
        'createdAt': ts,
      };
      backups.insert(0, meta);
      writeList(tenantId, 'backups', backups);
      _recordAuditLog(tenantId, action: 'CREATE_BACKUP', entityType: 'BACKUP', entityId: meta['fileName'].toString());
      return meta;
    }
    if (path.startsWith('/backups/') && path.endsWith('/restore') && method == 'POST') {
      final id = path.split('/')[2];
      final snapshot = readMap(tenantId, 'backup_snapshot_$id');
      if (snapshot.isNotEmpty) {
        for (final col in [
          'products', 'categories', 'customers', 'customer_transactions',
          'sales', 'suppliers', 'purchases', 'accounts', 'expenses_income',
        ]) {
          final rawList = snapshot[col];
          if (rawList is List) {
            writeList(
              tenantId,
              col,
              rawList.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList(),
            );
          }
        }
        if (snapshot['settings'] is Map) {
          writeMap(tenantId, 'settings', Map<String, dynamic>.from(snapshot['settings'] as Map));
        }
        _recordAuditLog(tenantId, action: 'RESTORE_BACKUP', entityType: 'BACKUP', entityId: id);
        return {'status': 'RESTORED_VERIFIED', 'id': id};
      }
      return {'status': 'RESTORE_QUEUED', 'id': id};
    }

    if (path == '/notifications/scan' && method == 'POST') {
      final products = readList(tenantId, 'products');
      final existing = readList(tenantId, 'notifications');
      final now = DateTime.now();
      final soon = now.add(const Duration(days: 30));
      int created = 0;
      int skipped = 0;
      for (final p in products) {
        final stock = double.tryParse('${p['stockQty'] ?? 0}') ?? 0;
        if (stock <= 5) {
          final key = 'low_stock_${p['id']}';
          if (existing.any((n) => n['dedupeKey'] == key)) {
            skipped++;
          } else {
            existing.insert(0, {
              'id': _uuid.v4(),
              'dedupeKey': key,
              'type': 'LOW_STOCK',
              'title': 'تنبيه مخزون منخفض: ${p['nameAr'] ?? p['name']}',
              'message': 'الكمية المتبقية: $stock',
              'isRead': false,
              'createdAt': now.toUtc().toIso8601String(),
            });
            created++;
          }
        }
        final exp = DateTime.tryParse('${p['expiryDate'] ?? ''}');
        if (exp != null && exp.isBefore(soon)) {
          final key = 'expiring_${p['id']}';
          if (existing.any((n) => n['dedupeKey'] == key)) {
            skipped++;
          } else {
            existing.insert(0, {
              'id': _uuid.v4(),
              'dedupeKey': key,
              'type': 'EXPIRING',
              'title': 'قرب انتهاء الصلاحية: ${p['nameAr'] ?? p['name']}',
              'message': 'تاريخ الانتهاء: ${p['expiryDate']}',
              'isRead': false,
              'createdAt': now.toUtc().toIso8601String(),
            });
            created++;
          }
        }
      }
      writeList(tenantId, 'notifications', existing);
      return {'createdCount': created, 'skippedDuplicates': skipped};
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
        final effectiveName =
            settings['store_name'] ?? settings['businessName'] ?? 'تمويناتك';
        final merged = <String, dynamic>{
          'store_name': effectiveName,
          'businessName': effectiveName,
          'currency': settings['currency'] ?? 'YER',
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
        if (updated['store_name'] != null &&
            updated['store_name'].toString().trim().isNotEmpty) {
          updated['businessName'] = updated['store_name'].toString().trim();
        } else if (updated['businessName'] != null &&
            updated['businessName'].toString().trim().isNotEmpty) {
          updated['store_name'] = updated['businessName'].toString().trim();
        }
        writeMap(tenantId, 'settings', updated);
        return updated;
      }
    }

    // 5b. Workspace, Tenant, Plans & Notifications
    if (path == '/companies/current' && method == 'GET') {
      final settings = readMap(tenantId, 'settings');
      final branches = readList(tenantId, 'branches');
      final storeName =
          settings['store_name'] ?? settings['businessName'] ?? 'تمويناتك';
      return {
        'id': 'comp-main',
        'name': storeName,
        'nameAr': storeName,
        'currency': settings['currency'] ?? 'YER',
        'branches': branches,
      };
    }
    if (path == '/tenants/current' && method == 'GET') {
      final settings = readMap(tenantId, 'settings');
      final branches = readList(tenantId, 'branches');
      final warehouses = readList(tenantId, 'warehouses');
      final users = readList(tenantId, 'users');
      final storeName =
          settings['store_name'] ?? settings['businessName'] ?? 'تمويناتك';
      return {
        'tenant': {
          'id': tenantId,
          'slug': 'tamwinatak',
          'name': storeName,
          'nameAr': storeName,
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
      return readList(tenantId, 'notifications');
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
        full.contains('/ai-assistant') ||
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
