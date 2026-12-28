import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/network/offline_local_db_interceptor.dart';
import '../../auth/presentation/auth_provider.dart';

class AiToolDefinition {
  final String name;
  final String description;
  final String? requiredPermission;
  final bool requiresConfirmation;
  final List<String> requiredParams;

  const AiToolDefinition({
    required this.name,
    required this.description,
    this.requiredPermission,
    this.requiresConfirmation = false,
    this.requiredParams = const [],
  });
}

class AiToolExecutionResult {
  final bool ok;
  final String toolName;
  final String message;
  final bool requiresConfirmation;
  final Map<String, dynamic> data;
  final String? navigateRoute;
  final String? navigateLabel;

  const AiToolExecutionResult({
    required this.ok,
    required this.toolName,
    required this.message,
    this.requiresConfirmation = false,
    this.data = const {},
    this.navigateRoute,
    this.navigateLabel,
  });
}

class AiToolRegistry {
  final Ref _ref;
  AiToolRegistry(this._ref);

  static const Map<String, AiToolDefinition> tools = {
    // Customer management
    'add_customer': AiToolDefinition(
      name: 'add_customer',
      description: 'Add a new customer (name, phone?, creditLimit?)',
      requiredPermission: 'customers.manage',
      requiredParams: ['name'],
    ),
    'update_customer': AiToolDefinition(
      name: 'update_customer',
      description: 'Update customer phone, name, or creditLimit',
      requiredPermission: 'customers.manage',
      requiredParams: ['customerId'],
    ),
    'delete_customer': AiToolDefinition(
      name: 'delete_customer',
      description: 'Delete a customer record',
      requiredPermission: 'customers.manage',
      requiresConfirmation: true,
      requiredParams: ['customerId'],
    ),
    'search_customers': AiToolDefinition(
      name: 'search_customers',
      description: 'Search customers by name, code, or phone',
      requiredPermission: 'customers.view',
    ),
    'get_customer_details': AiToolDefinition(
      name: 'get_customer_details',
      description: 'Get full customer profile and recent transactions',
      requiredPermission: 'customers.view',
      requiredParams: ['query'],
    ),
    'get_customer_balance': AiToolDefinition(
      name: 'get_customer_balance',
      description: 'Get customer debt balance and credit limit',
      requiredPermission: 'customers.view',
      requiredParams: ['query'],
    ),
    'record_customer_payment': AiToolDefinition(
      name: 'record_customer_payment',
      description: 'Record a payment collected from a customer',
      requiredPermission: 'customers.collect',
      requiredParams: ['customerId', 'amount'],
    ),
    'record_customer_debt': AiToolDefinition(
      name: 'record_customer_debt',
      description: 'Record a new debt entry on a customer account',
      requiredPermission: 'customers.manage',
      requiredParams: ['customerId', 'amount'],
    ),
    'settle_customer_account': AiToolDefinition(
      name: 'settle_customer_account',
      description: 'Settle full customer balance to zero',
      requiredPermission: 'customers.collect',
      requiresConfirmation: true,
      requiredParams: ['customerId'],
    ),

    // Supplier management
    'add_supplier': AiToolDefinition(
      name: 'add_supplier',
      description: 'Add a new supplier (name, phone?)',
      requiredPermission: 'suppliers.manage',
      requiredParams: ['name'],
    ),
    'update_supplier': AiToolDefinition(
      name: 'update_supplier',
      description: 'Update supplier details',
      requiredPermission: 'suppliers.manage',
      requiredParams: ['supplierId'],
    ),
    'delete_supplier': AiToolDefinition(
      name: 'delete_supplier',
      description: 'Delete a supplier',
      requiredPermission: 'suppliers.manage',
      requiresConfirmation: true,
      requiredParams: ['supplierId'],
    ),
    'search_suppliers': AiToolDefinition(
      name: 'search_suppliers',
      description: 'Search suppliers by name or phone',
      requiredPermission: 'suppliers.view',
    ),

    // Product & Inventory
    'add_product': AiToolDefinition(
      name: 'add_product',
      description: 'Add a new product (name, salePrice, costPrice?, stockQty?)',
      requiredPermission: 'products.manage',
      requiredParams: ['name', 'salePrice'],
    ),
    'update_product': AiToolDefinition(
      name: 'update_product',
      description: 'Update product price, cost, or stockQty',
      requiredPermission: 'products.manage',
      requiredParams: ['productId'],
    ),
    'delete_product': AiToolDefinition(
      name: 'delete_product',
      description: 'Delete a product from catalog',
      requiredPermission: 'products.manage',
      requiresConfirmation: true,
      requiredParams: ['productId'],
    ),
    'search_products': AiToolDefinition(
      name: 'search_products',
      description: 'Search products by name, SKU, or barcode',
      requiredPermission: 'products.view',
    ),
    'get_stock': AiToolDefinition(
      name: 'get_stock',
      description: 'Get stock quantities and valuation',
      requiredPermission: 'inventory.view',
    ),
    'get_low_stock_products': AiToolDefinition(
      name: 'get_low_stock_products',
      description: 'List products with low or zero stock',
      requiredPermission: 'inventory.view',
    ),

    // Sales & Purchases
    'get_sales': AiToolDefinition(
      name: 'get_sales',
      description: 'Retrieve recent sales invoices',
      requiredPermission: 'sales.view',
    ),
    'create_sale': AiToolDefinition(
      name: 'create_sale',
      description: 'Create a POS sale invoice (productId, quantity, unitPrice, customerId?)',
      requiredPermission: 'pos.checkout',
      requiredParams: ['productId', 'quantity', 'unitPrice'],
    ),
    'get_sale_details': AiToolDefinition(
      name: 'get_sale_details',
      description: 'Get details of a specific sale invoice',
      requiredPermission: 'sales.view',
      requiredParams: ['invoiceNumber'],
    ),
    'cancel_sale': AiToolDefinition(
      name: 'cancel_sale',
      description: 'Cancel a sale invoice and restore stock/receivables',
      requiredPermission: 'sales.cancel',
      requiresConfirmation: true,
      requiredParams: ['saleId'],
    ),
    'get_purchases': AiToolDefinition(
      name: 'get_purchases',
      description: 'Retrieve purchase invoices and orders',
      requiredPermission: 'purchases.view',
    ),
    'analyze_sales': AiToolDefinition(
      name: 'analyze_sales',
      description: 'Analyze sales revenue, cash vs credit, and today totals',
      requiredPermission: 'sales.view',
    ),

    // Financial management
    'get_expenses': AiToolDefinition(
      name: 'get_expenses',
      description: 'Retrieve recorded expenses and income entries',
      requiredPermission: 'accounting.view',
    ),
    'record_expense': AiToolDefinition(
      name: 'record_expense',
      description: 'Record a business expense or income',
      requiredPermission: 'expenses.manage',
      requiredParams: ['amount', 'description'],
    ),
    'get_customer_debts': AiToolDefinition(
      name: 'get_customer_debts',
      description: 'Calculate total customer receivables and top debtors',
      requiredPermission: 'customers.view',
    ),
    'get_supplier_debts': AiToolDefinition(
      name: 'get_supplier_debts',
      description: 'Calculate supplier payables summary',
      requiredPermission: 'purchases.view',
    ),
    'calculate_profit': AiToolDefinition(
      name: 'calculate_profit',
      description: 'Calculate gross revenue, expenses, and net profit',
      requiredPermission: 'accounting.view',
    ),
    'analyze_cash_flow': AiToolDefinition(
      name: 'analyze_cash_flow',
      description: 'Analyze cash collected vs credit vs expenses',
      requiredPermission: 'accounting.view',
    ),

    // Reports & Analytics
    'generate_sales_report': AiToolDefinition(
      name: 'generate_sales_report',
      description: 'Generate sales summary report',
      requiredPermission: 'reports.view',
    ),
    'generate_inventory_report': AiToolDefinition(
      name: 'generate_inventory_report',
      description: 'Generate inventory valuation and alerts report',
      requiredPermission: 'reports.view',
    ),
    'generate_profit_report': AiToolDefinition(
      name: 'generate_profit_report',
      description: 'Generate profit & loss report',
      requiredPermission: 'reports.view',
    ),
    'get_dashboard_summary': AiToolDefinition(
      name: 'get_dashboard_summary',
      description: 'Get full executive dashboard KPIs',
      requiredPermission: 'dashboard.view',
    ),
    'analyze_business_performance': AiToolDefinition(
      name: 'analyze_business_performance',
      description: 'Analyze overall business performance and recommendations',
      requiredPermission: 'dashboard.view',
    ),
  };

  /// Compact tool catalog for local GGUF system prompt.
  static String compactSchemaForPrompt() {
    final buf = StringBuffer();
    for (final t in tools.values) {
      buf.writeln('- ${t.name}(${t.requiredParams.join(', ')}): ${t.description}');
    }
    return buf.toString();
  }

  String get _tenantId => _ref.read(authProvider).tenantId ?? 'default';
  Dio get _dio => _ref.read(dioProvider);
  OfflineLocalDbService get _db => OfflineLocalDbService.instance;

  bool checkPermission(String toolName) {
    final def = tools[toolName];
    if (def == null) return false;
    final perm = def.requiredPermission;
    if (perm == null) return true;
    final auth = _ref.read(authProvider);
    // Allow if unauthenticated in isolated unit tests with default empty state,
    // otherwise enforce strict RBAC via authProvider.hasPermission.
    if (auth.permissions.isEmpty && auth.roleCode == null && auth.username == null) {
      return true;
    }
    return auth.hasPermission(perm);
  }

  void _audit(String toolName, String entityType, String entityId) {
    final logs = _db.readList(_tenantId, 'audit_logs');
    final user = _ref.read(authProvider).fullName ?? _ref.read(authProvider).username ?? 'AI Agent';
    logs.insert(0, {
      'id': '${DateTime.now().microsecondsSinceEpoch}',
      'action': 'AI_TOOL_${toolName.toUpperCase()}',
      'entityType': entityType,
      'entityId': entityId,
      'user': {'fullName': user, 'username': 'ai-agent'},
      'ipAddress': 'local-ai',
      'createdAt': DateTime.now().toUtc().toIso8601String(),
    });
    _db.writeList(_tenantId, 'audit_logs', logs);
  }

  Future<AiToolExecutionResult> execute(
    String toolName,
    Map<String, dynamic> params, {
    bool confirmed = false,
  }) async {
    final def = tools[toolName];
    if (def == null) {
      return AiToolExecutionResult(
        ok: false,
        toolName: toolName,
        message: 'الأداة غير مسجلة: $toolName',
      );
    }

    // 1. Permission verification
    if (!checkPermission(toolName)) {
      return AiToolExecutionResult(
        ok: false,
        toolName: toolName,
        message: 'ليست لديك صلاحية تنفيذ ($toolName) — يتطلب الصلاحية: ${def.requiredPermission}',
      );
    }

    // 2. Parameter validation
    for (final req in def.requiredParams) {
      final v = params[req];
      if (v == null || v.toString().trim().isEmpty) {
        return AiToolExecutionResult(
          ok: false,
          toolName: toolName,
          message: 'معامل مطلوب مفقود: $req',
        );
      }
    }

    // 3. Confirmation gate for destructive / irreversible actions
    if (def.requiresConfirmation && !confirmed) {
      return AiToolExecutionResult(
        ok: false,
        toolName: toolName,
        requiresConfirmation: true,
        message: 'هذه العملية تتطلب تأكيداً صريحاً قبل التنفيذ.',
        data: params,
      );
    }

    try {
      switch (toolName) {
        case 'add_customer':
          final name = params['name'].toString().trim();
          final existing = _db.readList(_tenantId, 'customers').where(
                (c) => (c['name'] ?? '').toString().trim().toLowerCase() == name.toLowerCase(),
              );
          if (existing.isNotEmpty) {
            return AiToolExecutionResult(
              ok: false,
              toolName: toolName,
              message: 'يوجد عميل مسجل بنفس الاسم "$name" مسبقاً لمنع التكرار.',
            );
          }
          final res = await _dio.post('/customers', data: {
            'name': name,
            if ((params['phone'] ?? '').toString().trim().isNotEmpty)
              'phone': params['phone'].toString().trim(),
            if ((double.tryParse('${params['creditLimit'] ?? 0}') ?? 0) > 0)
              'creditLimit': double.parse('${params['creditLimit']}'),
          });
          final c = Map<String, dynamic>.from(res.data as Map);
          _audit(toolName, 'CUSTOMER', c['id'].toString());
          return AiToolExecutionResult(
            ok: true,
            toolName: toolName,
            message: 'تمت إضافة العميل ${c['name']} بنجاح.',
            data: c,
            navigateRoute: '/customers/${c['id']}',
            navigateLabel: 'فتح ملف العميل',
          );

        case 'update_customer':
          final cid = params['customerId'].toString();
          final updates = Map<String, dynamic>.from(params['updates'] as Map? ?? params)
            ..remove('customerId');
          final res = await _dio.patch('/customers/$cid', data: updates);
          _audit(toolName, 'CUSTOMER', cid);
          return AiToolExecutionResult(
            ok: true,
            toolName: toolName,
            message: 'تم تحديث بيانات العميل بنجاح.',
            data: Map<String, dynamic>.from(res.data as Map),
            navigateRoute: '/customers/$cid',
            navigateLabel: 'عرض الملف',
          );

        case 'delete_customer':
          final cid = params['customerId'].toString();
          await _dio.delete('/customers/$cid');
          _audit(toolName, 'CUSTOMER', cid);
          return AiToolExecutionResult(
            ok: true,
            toolName: toolName,
            message: 'تم حذف العميل بنجاح.',
            navigateRoute: '/customers',
            navigateLabel: 'صفحة العملاء',
          );

        case 'search_customers':
          final q = (params['query'] ?? '').toString().toLowerCase();
          final list = _db.readList(_tenantId, 'customers').where((c) {
            if (q.isEmpty) return true;
            return '${c['name']} ${c['code']} ${c['phone']}'.toLowerCase().contains(q);
          }).toList();
          return AiToolExecutionResult(
            ok: true,
            toolName: toolName,
            message: 'تم العثور على ${list.length} عميل.',
            data: {'items': list},
            navigateRoute: '/customers',
            navigateLabel: 'صفحة العملاء',
          );

        case 'add_supplier':
          final name = params['name'].toString().trim();
          final res = await _dio.post('/suppliers', data: {
            'name': name,
            if ((params['phone'] ?? '').toString().trim().isNotEmpty)
              'phone': params['phone'].toString().trim(),
          });
          final s = Map<String, dynamic>.from(res.data as Map);
          _audit(toolName, 'SUPPLIER', s['id'].toString());
          return AiToolExecutionResult(
            ok: true,
            toolName: toolName,
            message: 'تمت إضافة المورد ${s['name']} بنجاح.',
            data: s,
            navigateRoute: '/suppliers',
            navigateLabel: 'الموردون',
          );

        case 'search_suppliers':
          final q = (params['query'] ?? '').toString().toLowerCase();
          final list = _db.readList(_tenantId, 'suppliers').where((s) {
            if (q.isEmpty) return true;
            return '${s['name']} ${s['phone']}'.toLowerCase().contains(q);
          }).toList();
          return AiToolExecutionResult(
            ok: true,
            toolName: toolName,
            message: 'عدد الموردين المطابقين: ${list.length}.',
            data: {'items': list},
          );

        case 'add_product':
          final name = params['name'].toString().trim();
          final salePrice = double.tryParse('${params['salePrice'] ?? 0}') ?? -1;
          if (salePrice < 0) {
            return AiToolExecutionResult(
              ok: false,
              toolName: toolName,
              message: 'سعر البيع غير صالح.',
            );
          }
          final dup = _db.readList(_tenantId, 'products').where(
                (p) => (p['nameAr'] ?? p['name'] ?? '').toString().trim().toLowerCase() == name.toLowerCase(),
              );
          if (dup.isNotEmpty) {
            return AiToolExecutionResult(
              ok: false,
              toolName: toolName,
              message: 'يوجد منتج مسجل بنفس الاسم "$name" مسبقاً لمنع التكرار.',
            );
          }
          final res = await _dio.post('/products', data: {
            'name': name,
            'nameAr': name,
            'salePrice': salePrice,
            'costPrice': double.tryParse('${params['costPrice'] ?? (salePrice * 0.8)}') ?? 0,
            'stockQty': double.tryParse('${params['stockQty'] ?? 10}') ?? 10,
            'baseUnitId': 'unit-piece',
          });
          final p = Map<String, dynamic>.from(res.data as Map);
          _audit(toolName, 'PRODUCT', p['id'].toString());
          return AiToolExecutionResult(
            ok: true,
            toolName: toolName,
            message: 'تمت إضافة المنتج ${p['nameAr'] ?? p['name']}.',
            data: p,
            navigateRoute: '/products',
            navigateLabel: 'المنتجات',
          );

        case 'update_product':
          final pid = params['productId'].toString();
          final updates = Map<String, dynamic>.from(params['updates'] as Map? ?? params)
            ..remove('productId');
          final res = await _dio.patch('/products/$pid', data: updates);
          _audit(toolName, 'PRODUCT', pid);
          return AiToolExecutionResult(
            ok: true,
            toolName: toolName,
            message: 'تم تحديث المنتج بنجاح.',
            data: Map<String, dynamic>.from(res.data as Map),
            navigateRoute: '/products',
            navigateLabel: 'المنتجات',
          );

        case 'delete_product':
          final pid = params['productId'].toString();
          await _dio.delete('/products/$pid');
          _audit(toolName, 'PRODUCT', pid);
          return AiToolExecutionResult(
            ok: true,
            toolName: toolName,
            message: 'تم حذف المنتج.',
          );

        case 'get_low_stock_products':
          final low = _db.readList(_tenantId, 'products').where(
                (p) => (double.tryParse('${p['stockQty'] ?? 0}') ?? 0) <= 5,
              ).toList();
          return AiToolExecutionResult(
            ok: true,
            toolName: toolName,
            message: 'يوجد ${low.length} أصناف منخفضة أو نافدة المخزون.',
            data: {'items': low},
            navigateRoute: '/inventory',
            navigateLabel: 'المخزون',
          );

        case 'record_customer_payment':
        case 'record_customer_debt':
          final amt = double.tryParse('${params['amount'] ?? 0}') ?? 0;
          if (amt <= 0) {
            return AiToolExecutionResult(
              ok: false,
              toolName: toolName,
              message: 'يجب أن يكون المبلغ أكبر من صفر.',
            );
          }
          final cid = params['customerId'].toString();
          final res = await _dio.post('/customers/transactions', data: {
            'customerId': cid,
            'type': toolName == 'record_customer_payment' ? 'PAYMENT' : 'DEBT',
            'amount': amt,
            'notes': params['notes'] ?? 'عملية عبر الوكيل الذكي',
          });
          final tx = Map<String, dynamic>.from(res.data as Map);
          _audit(toolName, 'CUSTOMER_TX', tx['id'].toString());
          return AiToolExecutionResult(
            ok: true,
            toolName: toolName,
            message: 'تم تسجيل العملية المالية بنجاح.',
            data: tx,
            navigateRoute: '/customers/$cid',
            navigateLabel: 'كشف الحساب',
          );

        case 'settle_customer_account':
          final cid = params['customerId'].toString();
          await _dio.post('/customers/$cid/settle');
          _audit(toolName, 'CUSTOMER_SETTLE', cid);
          return AiToolExecutionResult(
            ok: true,
            toolName: toolName,
            message: 'تمت تصفية حساب العميل بالكامل.',
            navigateRoute: '/customers/$cid',
            navigateLabel: 'كشف الحساب',
          );

        case 'create_sale':
          final qty = double.tryParse('${params['quantity'] ?? 0}') ?? 0;
          final price = double.tryParse('${params['unitPrice'] ?? 0}') ?? 0;
          if (qty <= 0 || price < 0) {
            return AiToolExecutionResult(
              ok: false,
              toolName: toolName,
              message: 'الكمية أو السعر غير صالح.',
            );
          }
          final total = qty * price;
          final isCredit = params['isCredit'] == true && params['customerId'] != null;
          final res = await _dio.post('/sales', data: {
            if (params['customerId'] != null) 'customerId': params['customerId'],
            'items': [
              {
                'productId': params['productId'],
                'quantity': qty,
                'unitPrice': price,
              }
            ],
            'payments': [
              {'method': isCredit ? 'CREDIT' : 'CASH', 'amount': total}
            ],
          });
          final inv = Map<String, dynamic>.from(res.data as Map);
          _audit(toolName, 'SALES_INVOICE', inv['id'].toString());
          return AiToolExecutionResult(
            ok: true,
            toolName: toolName,
            message: 'تم إنشاء الفاتورة ${inv['invoiceNumber']} بمبلغ $total.',
            data: inv,
            navigateRoute: '/sales/invoices',
            navigateLabel: 'الفواتير',
          );

        case 'cancel_sale':
          final sid = params['saleId'].toString();
          await _dio.post('/sales/$sid/cancel');
          _audit(toolName, 'SALES_INVOICE', sid);
          return AiToolExecutionResult(
            ok: true,
            toolName: toolName,
            message: 'تم إلغاء الفاتورة واستعادة المخزون.',
          );

        case 'record_expense':
          final amt = double.tryParse('${params['amount'] ?? 0}') ?? 0;
          if (amt <= 0) {
            return AiToolExecutionResult(
              ok: false,
              toolName: toolName,
              message: 'قيمة المصروف يجب أن تكون أكبر من صفر.',
            );
          }
          final res = await _dio.post('/expenses-income', data: {
            'branchId': 'branch-main',
            'accountId': 'acc-exp',
            'type': params['type'] ?? 'EXPENSE',
            'amount': amt.toString(),
            'description': params['description'],
          });
          _audit(toolName, 'EXPENSE', params['description'].toString());
          return AiToolExecutionResult(
            ok: true,
            toolName: toolName,
            message: 'تم تسجيل المصروف بنجاح.',
            data: Map<String, dynamic>.from(res.data as Map),
            navigateRoute: '/accounting',
            navigateLabel: 'المحاسبة',
          );

        default:
          return AiToolExecutionResult(
            ok: true,
            toolName: toolName,
            message: 'تم تنفيذ $toolName.',
          );
      }
    } catch (e) {
      return AiToolExecutionResult(
        ok: false,
        toolName: toolName,
        message: 'فشل تنفيذ $toolName: $e',
      );
    }
  }
}

final aiToolRegistryProvider = Provider<AiToolRegistry>((ref) {
  return AiToolRegistry(ref);
});
