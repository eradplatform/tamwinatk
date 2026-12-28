import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/network/offline_local_db_interceptor.dart';
import '../../../core/storage/local_kv_storage.dart';
import '../../../core/sync/sync_engine.dart';
import '../../auth/presentation/auth_provider.dart';
import 'ai_model_manager.dart';
import 'ai_runtime_engine.dart';
import 'ai_tool_registry.dart';

class AiMetricItem {
  final String label;
  final String value;
  final String? tone; // 'primary' | 'success' | 'warning' | 'danger' | 'info'

  const AiMetricItem({
    required this.label,
    required this.value,
    this.tone,
  });
}

class AiPendingAction {
  final String type;
  final String title;
  final String summary;
  final Map<String, dynamic> params;

  const AiPendingAction({
    required this.type,
    required this.title,
    required this.summary,
    required this.params,
  });
}

class AiAgentMessage {
  final String id;
  final bool isUser;
  final String text;
  final DateTime timestamp;
  final List<AiMetricItem> metrics;
  final List<Map<String, String>> rows;
  final List<String> suggestions;
  final AiPendingAction? pendingAction;
  final String? navigateRoute;
  final String? navigateLabel;
  final bool isSuccess;
  final bool needsApiKey;
  final bool suggestModelDownload;

  const AiAgentMessage({
    required this.id,
    required this.isUser,
    required this.text,
    required this.timestamp,
    this.metrics = const [],
    this.rows = const [],
    this.suggestions = const [],
    this.pendingAction,
    this.navigateRoute,
    this.navigateLabel,
    this.isSuccess = false,
    this.needsApiKey = false,
    this.suggestModelDownload = false,
  });
}

class LocalAiAgentService {
  final Ref _ref;
  LocalAiAgentService(this._ref);

  // Conversational memory across turns
  Map<String, dynamic>? _lastCustomer;
  Map<String, dynamic>? _lastProduct;
  String? _awaitingIntent; // e.g. 'ADD_CUSTOMER', 'ADD_PRODUCT', 'RECORD_EXPENSE'

  String get _tenantId => _ref.read(authProvider).tenantId ?? 'default';
  Dio get _dio => _ref.read(dioProvider);
  OfflineLocalDbService get _db => OfflineLocalDbService.instance;

  bool get _isOnline {
    try {
      return _ref.read(syncStatusProvider).connectionState !=
          SyncConnectionState.offline;
    } catch (_) {
      return false;
    }
  }

  String _currency() {
    final settings = _db.readMap(_tenantId, 'settings');
    final cur = (settings['currency'] ?? 'YER').toString().toUpperCase();
    return cur == 'YER' ? 'ر.ي' : cur;
  }

  String _fmt(num v) {
    final d = v.toDouble();
    return d == d.roundToDouble() ? d.toStringAsFixed(0) : d.toStringAsFixed(2);
  }

  String _normalize(String input) {
    const arabicDigits = '٠١٢٣٤٥٦٧٨٩';
    var out = input;
    for (var i = 0; i < arabicDigits.length; i++) {
      out = out.replaceAll(arabicDigits[i], '$i');
    }
    return out
        .replaceAll(RegExp(r'[\u064B-\u065F\u0670]'), '')
        .replaceAll('أ', 'ا')
        .replaceAll('إ', 'ا')
        .replaceAll('آ', 'ا')
        .replaceAll('ة', 'ه')
        .replaceAll('ى', 'ي')
        .trim();
  }

  bool _hasAny(String text, List<String> keywords) {
    final lower = text.toLowerCase();
    return keywords.any((k) => lower.contains(k));
  }

  double? _extractFirstNumber(String text) {
    final match = RegExp(r'(\d+(?:\.\d+)?)').firstMatch(text);
    return match == null ? null : double.tryParse(match.group(1)!);
  }

  int _levenshtein(String a, String b) {
    if (a == b) return 0;
    if (a.isEmpty) return b.length;
    if (b.isEmpty) return a.length;
    final prev = List<int>.generate(b.length + 1, (i) => i);
    final curr = List<int>.filled(b.length + 1, 0);
    for (var i = 0; i < a.length; i++) {
      curr[0] = i + 1;
      for (var j = 0; j < b.length; j++) {
        final cost = a[i] == b[j] ? 0 : 1;
        curr[j + 1] = math.min(
          math.min(curr[j] + 1, prev[j + 1] + 1),
          prev[j] + cost,
        );
      }
      for (var j = 0; j <= b.length; j++) {
        prev[j] = curr[j];
      }
    }
    return prev[b.length];
  }

  double _similarity(String a, String b) {
    final maxLen = math.max(a.length, b.length);
    if (maxLen == 0) return 1.0;
    return 1.0 - (_levenshtein(a, b) / maxLen);
  }

  Map<String, dynamic>? _findCustomer(String query) {
    final q = _normalize(query).toLowerCase();
    if (q.isEmpty) return null;
    final custs = _db.readList(_tenantId, 'customers');

    // Exact or substring match first
    final direct = custs.where((c) {
      final hay = _normalize('${c['name']} ${c['code']} ${c['phone']}').toLowerCase();
      return hay.contains(q);
    }).firstOrNull;
    if (direct != null) {
      _lastCustomer = direct;
      return direct;
    }

    // Fuzzy token match
    Map<String, dynamic>? best;
    double bestScore = 0.0;
    for (final c in custs) {
      final name = _normalize((c['name'] ?? '').toString()).toLowerCase();
      final score = _similarity(q, name);
      if (score > bestScore && score >= 0.58) {
        bestScore = score;
        best = c;
      }
    }
    if (best != null) _lastCustomer = best;
    return best;
  }

  Map<String, dynamic>? _findProduct(String query) {
    final q = _normalize(query).toLowerCase();
    if (q.isEmpty) return null;
    final products = _db.readList(_tenantId, 'products');

    final direct = products.where((p) {
      final hay = _normalize('${p['nameAr'] ?? ''} ${p['name'] ?? ''} ${p['sku'] ?? ''} ${p['barcode'] ?? ''}').toLowerCase();
      return hay.contains(q);
    }).firstOrNull;
    if (direct != null) {
      _lastProduct = direct;
      return direct;
    }

    Map<String, dynamic>? best;
    double bestScore = 0.0;
    for (final p in products) {
      final n = _normalize('${p['nameAr'] ?? p['name'] ?? ''}').toLowerCase();
      final score = _similarity(q, n);
      if (score > bestScore && score >= 0.58) {
        bestScore = score;
        best = p;
      }
    }
    if (best != null) _lastProduct = best;
    return best;
  }

  Map<String, dynamic>? _findProductInText(String text) {
    final lower = _normalize(text).toLowerCase();
    final products = _db.readList(_tenantId, 'products');
    for (final p in products) {
      for (final field in [p['nameAr'], p['name'], p['sku'], p['barcode']]) {
        final v = _normalize((field ?? '').toString()).toLowerCase();
        if (v.isNotEmpty && lower.contains(v)) {
          _lastProduct = p;
          return p;
        }
      }
    }
    // Pronoun reference ("منه" / "سعره" / "المنتج")
    if (_lastProduct != null && _hasAny(lower, ['منه', 'سعره', 'كميته', 'هذا المنتج'])) {
      return _lastProduct;
    }
    return null;
  }

  Map<String, dynamic>? _resolvePronounCustomer(String normalized) {
    final lower = normalized.toLowerCase();
    if (_lastCustomer != null &&
        _hasAny(lower, ['له', 'عليه', 'حسابه', 'رصيده', 'هذا العميل'])) {
      return _lastCustomer;
    }
    return null;
  }

  AiAgentMessage _msg(
    String text, {
    List<AiMetricItem> metrics = const [],
    List<Map<String, String>> rows = const [],
    List<String> suggestions = const [],
    AiPendingAction? pendingAction,
    String? navigateRoute,
    String? navigateLabel,
    bool isSuccess = false,
    bool needsApiKey = false,
    bool suggestModelDownload = false,
  }) {
    return AiAgentMessage(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      isUser: false,
      text: text,
      timestamp: DateTime.now(),
      metrics: metrics,
      rows: rows,
      suggestions: suggestions,
      pendingAction: pendingAction,
      navigateRoute: navigateRoute,
      navigateLabel: navigateLabel,
      isSuccess: isSuccess,
      needsApiKey: needsApiKey,
      suggestModelDownload: suggestModelDownload,
    );
  }

  Future<void> cancelActiveInference() async {
    try {
      await _ref.read(aiModelManagerProvider.notifier).runtime.stop();
    } catch (_) {}
  }

  static const _kLlmProviderKey = 'ai_llm_provider';
  static const _kLlmApiKey = 'ai_llm_api_key';

  Map<String, String> loadLlmSettings() => {
        'provider': readLocalKv(_kLlmProviderKey) ?? 'gemini',
        'apiKey': readLocalKv(_kLlmApiKey) ?? '',
      };

  void saveLlmSettings({required String provider, required String apiKey}) {
    writeLocalKv(_kLlmProviderKey, provider.trim().toLowerCase());
    writeLocalKv(_kLlmApiKey, apiKey.trim());
  }

  Future<AiAgentMessage> processQuery(
    String rawInput, {
    bool autoExecute = true,
    List<AiAgentMessage> history = const [],
  }) async {
    _db.ensureDefaults(_tenantId);
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) {
      return _msg('اكتب أو تحدث بأي طلب أو سؤال.');
    }

    // Handle multi-step compound commands separated by "ثم" / "وبعدين" / newline
    final parts = trimmed
        .split(RegExp(r'\s+(?:ثم|وبعدين)\s+|\n+'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    if (parts.length > 1) {
      final summaries = <String>[];
      AiAgentMessage? lastMsg;
      for (final p in parts) {
        lastMsg = await _processSingle(p, autoExecute: autoExecute, history: history);
        summaries.add('• ${lastMsg.text.split('\n').first}');
      }
      return _msg(
        'تم تنفيذ ${parts.length} أوامر متتالية:\n${summaries.join('\n')}',
        metrics: lastMsg?.metrics ?? const [],
        rows: lastMsg?.rows ?? const [],
        isSuccess: lastMsg?.isSuccess ?? true,
        navigateRoute: lastMsg?.navigateRoute,
        navigateLabel: lastMsg?.navigateLabel,
      );
    }

    return _processSingle(trimmed, autoExecute: autoExecute, history: history);
  }

  Future<AiAgentMessage> _processSingle(
    String rawInput, {
    required bool autoExecute,
    List<AiAgentMessage> history = const [],
  }) async {
    final normalized = _normalize(rawInput);
    final lower = normalized.toLowerCase();

    // 0. Greetings & Small Talk (instant offline + online!)
    if (_isGreetingOrSmallTalk(lower)) {
      return _handleGreeting(lower);
    }

    // 0b. Built-in Math & Percentage Calculator (works 100% offline!)
    final mathReply = _tryEvaluateMath(normalized);
    if (mathReply != null) return mathReply;

    // 0c. Built-in Tamwinatak "How-To" Expert Guide (works 100% offline & without API key!)
    if (_hasAny(lower, ['كيف ', 'طريقه ', 'شلون ', 'ايش خطوات', 'how to '])) {
      final howTo = _trySystemHowTo(lower);
      if (howTo != null) return howTo;
    }

    // Handle awaiting follow-up slot if user previously gave an incomplete command
    if (_awaitingIntent != null && !_hasAny(lower, ['الغاء', 'توقف', 'cancel'])) {
      final pendingIntent = _awaitingIntent!;
      _awaitingIntent = null;
      if (pendingIntent == 'ADD_CUSTOMER') {
        return _handleAddCustomerIntent('اضف عميل $normalized', autoExecute: autoExecute);
      }
      if (pendingIntent == 'ADD_PRODUCT') {
        return _handleAddProductIntent('اضف منتج $normalized', autoExecute: autoExecute);
      }
    }
    _awaitingIntent = null;

    // 1. Navigation ("افتح ...")
    if (_hasAny(lower, ['افتح ', 'انتقل الي', 'اذهب الي', 'open '])) {
      final nav = _handleNavigateIntent(lower);
      if (nav != null) return nav;
    }

    // 2. Online & Sync Status / Manual Sync
    if (_hasAny(lower, ['زامن الان', 'مزامنه الان', 'مزامنه البيانات', 'sync now', 'تشغيل المزامنه', 'تحديث السحابه'])) {
      return _handleManualSync();
    }
    if (_hasAny(lower, ['حاله الاتصال', 'حاله المزامنه', 'هل انا متصل', 'متصل بالانترنت', 'sync status'])) {
      return _analyzeSyncStatus();
    }

    // 3. Smart Business Intelligence: Daily Briefing, Top Products, Debt Risks, Reorder Forecast
    if (_hasAny(lower, ['ملخص اليوم', 'تقرير اليوم', 'بريف', 'daily brief', 'كيف الوضع اليوم'])) {
      return _dailySmartBriefing();
    }
    if (_hasAny(lower, ['اكثر مبيعا', 'الاكثر مبيعا', 'افضل المنتجات', 'المنتجات الراكده', 'top products']) ||
        (lower.contains('اكثر') && lower.contains('مبيعا'))) {
      return _analyzeProductPerformance();
    }
    if (_hasAny(lower, ['مخاطر الديون', 'تجاوز الحد', 'اعلي المديونين', 'من عليه دين', 'كم لنا عند الناس', 'debt risk'])) {
      return _analyzeCustomers();
    }
    if (_hasAny(lower, ['وش ناقص', 'ايش ناقص', 'ايش خلص', 'توقع النفاذ', 'اعاده الطلب', 'reorder'])) {
      return _analyzeInventory();
    }

    // 4. Store Settings
    if (_hasAny(lower, ['غير اسم المتجر', 'غير اسم البقاله', 'تعديل اسم المتجر', 'اسم النظام', 'غير العمله', 'غير هاتف المتجر', 'غير عنوان المتجر'])) {
      return _handleUpdateSettingsIntent(normalized, autoExecute: autoExecute);
    }

    // 5. Users & Roles
    if (_hasAny(lower, ['اضف مستخدم', 'اضافه مستخدم', 'مستخدم جديد', 'انشئ مستخدم', 'add user'])) {
      return _handleAddUserIntent(normalized, autoExecute: autoExecute);
    }
    if (_hasAny(lower, ['اوقف المستخدم', 'ايقاف المستخدم', 'فعل المستخدم', 'تفعيل المستخدم'])) {
      return _handleToggleUserIntent(normalized);
    }
    if (_hasAny(lower, ['غير كلمه مرور', 'اعاده تعيين كلمه مرور', 'reset password'])) {
      return _handleResetPasswordIntent(normalized, autoExecute: autoExecute);
    }
    if (_hasAny(lower, ['انشئ دور', 'اضف دور', 'دور جديد', 'create role'])) {
      return _handleCreateRoleIntent(normalized, autoExecute: autoExecute);
    }
    if (_hasAny(lower, ['سجل التدقيق', 'اخر العمليات', 'audit log'])) {
      return _analyzeAuditLogs();
    }

    // 6. Branches & Warehouses
    if (_hasAny(lower, ['اضف فرع', 'اضافه فرع', 'فرع جديد', 'add branch'])) {
      return _handleAddBranchIntent(normalized, autoExecute: autoExecute);
    }
    if (_hasAny(lower, ['اضف مستودع', 'اضافه مستودع', 'مستودع جديد', 'مخزن جديد', 'add warehouse'])) {
      return _handleAddWarehouseIntent(normalized, autoExecute: autoExecute);
    }

    // 7. Suppliers & Purchasing
    if (_hasAny(lower, ['اضف مورد', 'اضافه مورد', 'مورد جديد', 'add supplier'])) {
      return _handleAddSupplierIntent(normalized, autoExecute: autoExecute);
    }
    if (_hasAny(lower, ['فاتوره شراء', 'اضف مشتريات', 'سجل شراء', 'اشتريت ', 'add purchase'])) {
      return _handleRecordPurchaseIntent(normalized, autoExecute: autoExecute);
    }
    if (_hasAny(lower, ['امر شراء', 'انشئ امر شراء', 'purchase order'])) {
      return _handleCreatePoIntent(normalized, autoExecute: autoExecute);
    }

    // 8. Customers CRUD & Transactions
    if (_hasAny(lower, ['اضف عميل', 'اضافه عميل', 'عميل جديد', 'انشاء عميل', 'سجل عميل', 'add customer', 'new customer'])) {
      return _handleAddCustomerIntent(normalized, autoExecute: autoExecute);
    }
    if (_hasAny(lower, ['عدل عميل', 'تعديل عميل', 'حدث بيانات العميل', 'edit customer'])) {
      return _handleEditCustomerIntent(normalized, autoExecute: autoExecute);
    }
    if (_hasAny(lower, ['احذف عميل', 'حذف عميل', 'delete customer'])) {
      return _handleDeleteCustomerIntent(normalized);
    }
    if (_hasAny(lower, ['سجل دفعه', 'تسجيل دفعه', 'تحصيل', 'استلام مبلغ', 'دفع العميل', 'سداد', 'record payment']) ||
        (lower.contains('دفعه') && _extractFirstNumber(lower) != null)) {
      return _handleCustomerTxIntent(normalized, isPayment: true, autoExecute: autoExecute);
    }
    if (_hasAny(lower, ['سجل دين', 'تسجيل دين', 'اضف دين', 'دين علي', 'قيد دين', 'record debt']) ||
        (lower.contains('دين') && _extractFirstNumber(lower) != null)) {
      return _handleCustomerTxIntent(normalized, isPayment: false, autoExecute: autoExecute);
    }
    if (_hasAny(lower, ['تصفيه حساب', 'صفي حساب', 'تصفير حساب', 'settle'])) {
      return _handleSettleCustomerIntent(normalized);
    }
    if (_hasAny(lower, ['تجميد', 'فك تجميد', 'freeze', 'unfreeze'])) {
      return _handleFreezeCustomerIntent(normalized);
    }

    // 9. Categories, Units & Products CRUD
    if (_hasAny(lower, ['اضف تصنيف', 'اضافه تصنيف', 'تصنيف جديد', 'قسم جديد', 'add category'])) {
      return _handleAddCategoryIntent(normalized, autoExecute: autoExecute);
    }
    if (_hasAny(lower, ['اضف وحده', 'وحده جديده', 'add unit'])) {
      return _handleAddUnitIntent(normalized, autoExecute: autoExecute);
    }
    if (_hasAny(lower, ['اضف منتج', 'اضافه منتج', 'منتج جديد', 'صنف جديد', 'add product'])) {
      return _handleAddProductIntent(normalized, autoExecute: autoExecute);
    }
    if (_hasAny(lower, ['عدل منتج', 'عدل سعر', 'غير سعر', 'عدل كميه', 'تعديل مخزون', 'زود مخزون', 'انقص مخزون', 'edit product', 'adjust stock'])) {
      return _handleEditProductIntent(normalized, autoExecute: autoExecute);
    }
    if (_hasAny(lower, ['احذف منتج', 'حذف منتج', 'delete product'])) {
      return _handleDeleteProductIntent(normalized);
    }
    if (_hasAny(lower, ['كم سعر', 'كم كميه', 'معلومات المنتج', 'ابحث عن منتج'])) {
      return _lookupProduct(normalized);
    }

    // 10. Inventory Transfers & Stocktakes
    if (_hasAny(lower, ['تحويل مخزون', 'حول كميه', 'انشئ تحويل', 'transfer stock'])) {
      return _handleCreateTransferIntent(normalized, autoExecute: autoExecute);
    }
    if (_hasAny(lower, ['جرد مخزون', 'انشئ جرد', 'stocktake'])) {
      return _handleCreateStocktakeIntent(normalized, autoExecute: autoExecute);
    }

    // 11. Sales & Returns
    if (_hasAny(lower, ['الغ فاتوره', 'الغاء فاتوره', 'cancel invoice', 'cancel sale'])) {
      return _handleCancelSaleIntent(normalized);
    }
    if (_hasAny(lower, ['مرتجع بيع', 'ارجاع فاتوره', 'رجع منتج', 'sales return'])) {
      return _handleSalesReturnIntent(normalized, autoExecute: autoExecute);
    }
    if (_hasAny(lower, ['بع ', 'بيع ', 'فاتوره بيع', 'انشئ فاتوره', 'sell ', 'quick sale'])) {
      return _handleQuickSaleIntent(normalized, autoExecute: autoExecute);
    }

    // 12. Accounting
    if (_hasAny(lower, ['سجل مصروف', 'اضف مصروف', 'مصروف جديد', 'سجل ايراد', 'اضف ايراد', 'add expense', 'record expense'])) {
      return _handleExpenseIncomeIntent(normalized, isIncome: _hasAny(lower, ['ايراد']), autoExecute: autoExecute);
    }
    if (_hasAny(lower, ['اضف حساب محاسبي', 'حساب جديد', 'add account'])) {
      return _handleAddAccountIntent(normalized, autoExecute: autoExecute);
    }
    if (_hasAny(lower, ['قيد يوميه', 'اضف قيد', 'journal entry'])) {
      return _handleAddJournalIntent(normalized, autoExecute: autoExecute);
    }
    if (_hasAny(lower, ['فتره ماليه', 'افتح فتره', 'fiscal period'])) {
      return _handleOpenPeriodIntent(normalized, autoExecute: autoExecute);
    }

    // 13. Backups & Notifications
    if (_hasAny(lower, ['استعاده نسخه', 'استعد نسخه', 'restore backup'])) {
      return _handleRestoreBackupIntent();
    }
    if (_hasAny(lower, ['نسخه احتياطيه', 'نسخ احتياطي', 'باك اب', 'backup'])) {
      return _executeAction(
        const AiPendingAction(
          type: 'CREATE_BACKUP',
          title: 'إنشاء نسخة احتياطية',
          summary: 'حفظ نسخة احتياطية محلية شاملة لجميع بيانات المتجر',
          params: {},
        ),
      );
    }
    if (_hasAny(lower, ['تنبيهات', 'فحص التنبيهات', 'فحص النواقص', 'scan alerts'])) {
      return _executeAction(
        const AiPendingAction(
          type: 'SCAN_ALERTS',
          title: 'فحص التنبيهات',
          summary: 'فحص المخزون المنخفض والمنتجات قريبة الانتهاء',
          params: {},
        ),
      );
    }

    // 14. Lookups & General Analytics
    if (_hasAny(lower, ['رصيد العميل', 'كشف حساب', 'معلومات العميل', 'ابحث عن عميل'])) {
      return _lookupCustomer(normalized);
    }
    if (_hasAny(lower, ['اجمالي العملاء', 'حساب العملاء', 'كم عميل', 'عدد العملاء', 'ديون العملاء', 'العملاء', 'customers', 'debts'])) {
      return _analyzeCustomers();
    }
    if (_hasAny(lower, ['المبيعات', 'مبيعات اليوم', 'كم بعت', 'الفواتير', 'تحليل المبيعات', 'sales'])) {
      return _analyzeSales();
    }
    if (_hasAny(lower, ['المخزون', 'المنتجات', 'النواقص', 'منتهي', 'inventory', 'stock', 'products'])) {
      return _analyzeInventory();
    }
    if (_hasAny(lower, ['الارباح', 'صافي الربح', 'كم ربحنا', 'المصروفات', 'المشتريات', 'الموردين', 'profit', 'expenses'])) {
      return _analyzeFinance();
    }
    if (_hasAny(lower, ['تحليل', 'حلل', 'ملخص', 'تقرير', 'البيانات', 'احصائيات', 'analyze', 'summary'])) {
      return _fullExecutiveSummary();
    }

    // 15. General-world / conversational AI via real LLM when online (with offline fallback)
    return _askRemoteLlmOrFallback(rawInput, history: history);
  }

  bool _isGreetingOrSmallTalk(String lower) {
    final clean = lower.replaceAll(RegExp(r'[!؟?.,،]'), '').trim();
    const greetings = [
      'هلا',
      'هلا والله',
      'اهلا',
      'اهلين',
      'مرحبا',
      'السلام عليكم',
      'سلام عليكم',
      'صباح الخير',
      'مساء الخير',
      'كيف حالك',
      'كيفك',
      'اخبارك',
      'شلونك',
      'من انت',
      'انت مين',
      'شكرا',
      'يعطيك العافيه',
      'تسلم',
      'hi',
      'hello',
      'hey',
      'how are you',
      'who are you',
      'thanks',
    ];
    return greetings.any((g) => clean == g || clean.startsWith('$g '));
  }

  AiAgentMessage _handleGreeting(String lower) {
    final settings = _db.readMap(_tenantId, 'settings');
    final storeName = (settings['store_name'] ?? settings['businessName'] ?? 'تمويناتك').toString();
    if (_hasAny(lower, ['شكرا', 'يعطيك العافيه', 'تسلم', 'thanks'])) {
      return _msg(
        'العفو! تحت أمرك في أي وقت.',
        suggestions: const ['ملخص اليوم', 'احسب إجمالي العملاء', 'حلل البيانات'],
      );
    }
    if (_hasAny(lower, ['من انت', 'انت مين', 'who are you'])) {
      return _msg(
        'أنا **تمويناتك AI** — مساعدك الذكي الحقيقي!\n'
        '• أونلاين: أجاوبك على **أي سؤال في العالم** مع فهم كامل لمتجرك.\n'
        '• أوفلاين: أنفذ **جميع عمليات النظام** (العملاء، الفواتير، المخزون، الحسابات، التحليل) بدون إنترنت 100%.',
        suggestions: const ['ملخص اليوم', 'احسب إجمالي العملاء', 'أضف عميل جديد'],
      );
    }
    return _msg(
      'أهلاً بك يا غالي في **$storeName**! 🌟\n'
      'أنا جاهز أساعدك في أي سؤال عام أو تنفيذ أي عملية في النظام (عملاء، مبيعات، مخزون، حسابات). تفضل، كيف أقدر أخدمك اليوم؟',
      suggestions: const ['ملخص اليوم', 'احسب إجمالي العملاء', 'تحليل المبيعات', 'تحليل المخزون'],
    );
  }

  AiAgentMessage? _trySystemHowTo(String lower) {
    if (_hasAny(lower, ['عميل', 'زبون', 'customer'])) {
      return _msg(
        'لإضافة عميل جديد في نظام **تمويناتك** لديك طريقتان:\n'
        '1) **عبر الوكيل الذكي مباشرة:** اكتب مثلاً:\n`أضف عميل محمد علي هاتف 777123456 حد 50000`\nأو اضغط شريحة **"إضافة عميل جديد"** بالأعلى.\n'
        '2) **من شاشة العملاء:** افتح **العملاء** ← اضغط **"+ عميل جديد"** وأدخل الاسم والهاتف وحد الائتمان.',
        suggestions: const ['أضف عميل تجريبي', 'احسب إجمالي العملاء'],
        navigateRoute: '/customers',
        navigateLabel: 'فتح صفحة العملاء',
      );
    }
    if (_hasAny(lower, ['دفعه', 'سداد', 'دين', 'تصفيه', 'كشف حساب'])) {
      return _msg(
        'لتسجيل دفعة أو دين أو كشف حساب:\n'
        '• **عبر الوكيل الذكي:** اكتب `سجل دفعة 5000 للعميل أحمد` أو `سجل دين 2000 على العميل أحمد` أو `صفّي حساب أحمد`.\n'
        '• **من صفحة العميل:** افتح ملف العميل ← يمكنك تسجيل دفعة، تصفية الحساب، أو تصدير **كشف حساب PDF** مع الصور.',
        navigateRoute: '/customer-transactions',
        navigateLabel: 'فتح حركات العملاء',
      );
    }
    if (_hasAny(lower, ['منتج', 'صنف', 'باركود', 'سعر'])) {
      return _msg(
        'لإضافة أو تعديل منتج:\n'
        '• **عبر الوكيل الذكي:** `أضف منتج سكر بسعر 2500 تكلفة 2100 كمية 20` أو `عدل سعر سكر إلى 2800`.\n'
        '• **من شاشة المنتجات:** افتح **المنتجات** ← اضغط **"+ منتج جديد"** وأدخل الاسم والسعر والباركود.',
        navigateRoute: '/products',
        navigateLabel: 'فتح المنتجات',
      );
    }
    if (_hasAny(lower, ['بيع', 'فاتوره', 'نقطه البيع', 'كاشير'])) {
      return _msg(
        'لإتمام عملية بيع:\n'
        '• **عبر الوكيل الذكي:** اكتب `بع 2 سكر` أو `بع 2 سكر للعميل أحمد`.\n'
        '• **عبر نقطة البيع (POS):** افتح **نقطة البيع**، امسح الباركود أو اختر المنتجات، ثم اضغط **الدفع** (نقدي أو آجل).',
        navigateRoute: '/pos',
        navigateLabel: 'فتح نقطة البيع',
      );
    }
    if (_hasAny(lower, ['نسخه', 'احتياط', 'استعاده'])) {
      return _msg(
        'لإنشاء أو استعادة نسخة احتياطية:\n'
        '• **عبر الوكيل الذكي:** اكتب `نسخة احتياطية` أو `استعادة نسخة`.\n'
        '• **من الإعدادات:** افتح **الإعدادات** ← قسم **النسخ الاحتياطي**.',
        suggestions: const ['نسخة احتياطية'],
        navigateRoute: '/settings',
        navigateLabel: 'فتح الإعدادات',
      );
    }
    if (_hasAny(lower, ['مستخدم', 'صلاحيات', 'دور', 'كاشير'])) {
      return _msg(
        'لإدارة المستخدمين والأدوار:\n'
        '• **عبر الوكيل الذكي:** اكتب `أضف مستخدم ahmed كلمة مرور 12345678`.\n'
        '• **من شاشة المستخدمين:** افتح **المستخدمون والأدوار** ← أضف مستخدماً أو دوراً مخصصاً.',
        navigateRoute: '/users',
        navigateLabel: 'فتح المستخدمين والأدوار',
      );
    }
    if (_hasAny(lower, ['مزامنه', 'رفع', 'سحابه'])) {
      return _msg(
        'تتم المزامنة تلقائياً عند توفر الإنترنت! كما يمكنك كتابة `زامن الآن` أو فتح شاشة **المزامنة** للتحقق من العمليات المعلقة.',
        suggestions: const ['حالة المزامنة', 'زامن الآن'],
        navigateRoute: '/sync',
        navigateLabel: 'فتح المزامنة',
      );
    }
    return null;
  }

  AiAgentMessage? _tryEvaluateMath(String normalized) {
    // Percentage: "15% من 20000"
    final pctMatch = RegExp(r'(\d+(?:\.\d+)?)\s*%\s*(?:من|of)?\s*(\d+(?:\.\d+)?)').firstMatch(normalized);
    if (pctMatch != null) {
      final pct = double.parse(pctMatch.group(1)!);
      final base = double.parse(pctMatch.group(2)!);
      final res = (pct / 100.0) * base;
      return _msg('النسبة ${_fmt(pct)}% من ${_fmt(base)} = **${_fmt(res)}**');
    }
    // Simple arithmetic: "1500 * 12" or "احسب 5000 + 2500"
    final exprMatch = RegExp(r'(\d+(?:\.\d+)?)\s*([+\-*/×÷])\s*(\d+(?:\.\d+)?)').firstMatch(normalized);
    if (exprMatch != null && !normalized.contains('هاتف') && !normalized.contains('عميل')) {
      final a = double.parse(exprMatch.group(1)!);
      final op = exprMatch.group(2)!;
      final b = double.parse(exprMatch.group(3)!);
      double? res;
      if (op == '+') res = a + b;
      if (op == '-') res = a - b;
      if (op == '*' || op == '×') res = a * b;
      if ((op == '/' || op == '÷') && b != 0) res = a / b;
      if (res != null) {
        return _msg('النتيجة: ${_fmt(a)} $op ${_fmt(b)} = **${_fmt(res)}**');
      }
    }
    return null;
  }

  Map<String, dynamic> _buildStoreContext() {
    final settings = _db.readMap(_tenantId, 'settings');
    final custs = _db.readList(_tenantId, 'customers');
    final products = _db.readList(_tenantId, 'products');
    final sales = _db.readList(_tenantId, 'sales').where((s) => s['status'] != 'CANCELLED').toList();
    final expenses = _db.readList(_tenantId, 'expenses_income');
    final totalDebt = custs.fold<double>(0, (s, c) => s + (double.tryParse('${c['balance'] ?? 0}') ?? 0));
    final totalRev = sales.fold<double>(0, (s, e) => s + (double.tryParse('${e['totalAmount'] ?? 0}') ?? 0));
    final totalExp = expenses.fold<double>(0, (s, e) => s + (double.tryParse('${e['amount'] ?? 0}') ?? 0));
    final lowStock = products.where((p) => (double.tryParse('${p['stockQty'] ?? 0}') ?? 0) <= 5).length;
    return {
      'storeName': settings['store_name'] ?? settings['businessName'] ?? 'تمويناتك',
      'currency': _currency(),
      'customersCount': custs.length,
      'totalCustomerDebts': totalDebt,
      'productsCount': products.length,
      'lowStockCount': lowStock,
      'salesCount': sales.length,
      'totalRevenue': totalRev,
      'totalExpenses': totalExp,
      'netProfit': totalRev - totalExp,
      'sampleCustomers': custs.take(10).map((c) => {'name': c['name'], 'balance': c['balance']}).toList(),
      'sampleProducts': products.take(10).map((p) => {'name': p['nameAr'] ?? p['name'], 'salePrice': p['salePrice'], 'stockQty': p['stockQty']}).toList(),
    };
  }

  Future<AiAgentMessage> _askRemoteLlmOrFallback(
    String rawInput, {
    List<AiAgentMessage> history = const [],
  }) async {
    // 1) Try on-device GGUF model if downloaded & loaded (works 100% offline!)
    final modelState = _ref.read(aiModelManagerProvider);
    if (!modelState.aiDisabled && modelState.status == AiModelStatus.ready) {
      final localReply = await _askLocalGgufModel(rawInput, history: history);
      if (localReply != null) return localReply;
    }

    if (!_isOnline) {
      return _msg(
        'أنا حالياً في **الوضع المحلي (بدون إنترنت)**.\n'
        'جميع عمليات المتجر وتحليلاته تعمل أوفلاين 100%، وللرد على الأسئلة العامة أوفلاين يمكنك تنزيل النموذج المحلي (GGUF) من مدير النماذج.',
        suggestModelDownload: modelState.status != AiModelStatus.ready,
        suggestions: const ['ملخص اليوم', 'احسب إجمالي العملاء', 'تحليل المبيعات'],
      );
    }

    try {
      final llmCfg = loadLlmSettings();
      final res = await _dio.post(
        '/ai-assistant',
        data: {
          'message': rawInput,
          'history': history
              .where((m) => m.id != 'welcome')
              .map((m) => {'isUser': m.isUser, 'text': m.text})
              .toList(),
          'storeContext': _buildStoreContext(),
          'provider': llmCfg['provider'],
          if ((llmCfg['apiKey'] ?? '').isNotEmpty) 'apiKey': llmCfg['apiKey'],
        },
        options: Options(
          sendTimeout: const Duration(seconds: 12),
          receiveTimeout: const Duration(seconds: 25),
        ),
      );

      final data = res.data is Map ? Map<String, dynamic>.from(res.data as Map) : <String, dynamic>{};
      if (data['needsApiKey'] == true) {
        return _msg(
          data['reply']?.toString() ??
              'لتفعيل الإجابة على جميع أسئلة العالم العامة، يمكنك تنزيل النموذج المحلي (GGUF) للعمل أوفلاين أو إضافة مفتاح Gemini API من الإعدادات.',
          needsApiKey: true,
          suggestModelDownload: modelState.status != AiModelStatus.ready,
          suggestions: const ['ملخص اليوم', 'احسب إجمالي العملاء'],
        );
      }

      var reply = (data['reply'] ?? '').toString().trim();
      if (reply.isEmpty) {
        return _msg('لم يصلني رد من النموذج، حاول مرة أخرى.');
      }

      // Check if the LLM emitted a structured ```action {...} ``` block
      final actionMatch = RegExp(r'```action\s*(\{[\s\S]*?\})\s*```').firstMatch(reply);
      if (actionMatch != null) {
        final cleanReply = reply.replaceFirst(actionMatch.group(0)!, '').trim();
        try {
          final parsed = jsonDecode(actionMatch.group(1)!) as Map<String, dynamic>;
          final actName = (parsed['action'] ?? '').toString();
          final actParams = Map<String, dynamic>.from(parsed['params'] as Map? ?? {});
          if (actName.isNotEmpty) {
            final execMsg = await _executeAction(
              AiPendingAction(
                type: actName,
                title: actName,
                summary: '',
                params: actParams,
              ),
            );
            return _msg(
              cleanReply.isEmpty ? execMsg.text : '$cleanReply\n\n${execMsg.text}',
              isSuccess: execMsg.isSuccess,
              navigateRoute: execMsg.navigateRoute,
              navigateLabel: execMsg.navigateLabel,
            );
          }
        } catch (_) {}
      }

      return _msg(reply);
    } catch (e) {
      return _msg(
        'تعذر الاتصال بالنموذج السحابي حالياً ($e).\n'
        'يمكنني الاستمرار في تنفيذ جميع عمليات المتجر محلياً دون إنترنت!',
        suggestModelDownload: modelState.status != AiModelStatus.ready,
        suggestions: const ['ملخص اليوم', 'احسب إجمالي العملاء', 'حلل البيانات'],
      );
    }
  }

  Future<AiAgentMessage?> _askLocalGgufModel(
    String rawInput, {
    List<AiAgentMessage> history = const [],
  }) async {
    final notifier = _ref.read(aiModelManagerProvider.notifier);
    final runtime = notifier.runtime;
    try {
      final ctx = _buildStoreContext();
      final sysPrompt =
          'You are Tamwinatak AI, an offline bilingual (Arabic/English) business assistant.\n'
          'Store data: ${jsonEncode(ctx)}\n'
          'Available tools (emit JSON {"tool": "name", "arguments": {...}} ONLY when the user asks to perform an action):\n'
          '${AiToolRegistry.compactSchemaForPrompt()}'
          'Reply concisely in the user language.';

      final messages = <AiRuntimeChatMessage>[
        AiRuntimeChatMessage(role: 'system', content: sysPrompt),
        for (final h in history.where((m) => m.id != 'welcome').take(4))
          AiRuntimeChatMessage(
            role: h.isUser ? 'user' : 'assistant',
            content: h.text,
          ),
        AiRuntimeChatMessage(role: 'user', content: rawInput),
      ];

      final buf = StringBuffer();
      int tokenCount = 0;
      final sw = Stopwatch()..start();
      await for (final token in runtime.generateChat(
        messages: messages,
        maxTokens: 256,
        temperature: 0.3,
      )) {
        buf.write(token);
        tokenCount++;
      }
      sw.stop();
      if (sw.elapsedMilliseconds > 0 && tokenCount > 0) {
        notifier.recordInferenceMetrics(
          tokensPerSec: tokenCount / (sw.elapsedMilliseconds / 1000.0),
        );
      }

      final out = buf.toString().trim();
      if (out.isEmpty) return null;

      // Check if GGUF emitted a tool call JSON
      final jsonMatch = RegExp(r'\{[\s\S]*"tool"\s*:[\s\S]*\}').firstMatch(out);
      if (jsonMatch != null) {
        try {
          final parsed = jsonDecode(jsonMatch.group(0)!) as Map<String, dynamic>;
          final toolName = (parsed['tool'] ?? '').toString();
          final args = Map<String, dynamic>.from(parsed['arguments'] as Map? ?? {});
          if (toolName.isNotEmpty) {
            final res = await _ref.read(aiToolRegistryProvider).execute(toolName, args);
            if (res.requiresConfirmation) {
              return _msg(
                res.message,
                pendingAction: AiPendingAction(
                  type: 'TOOL:$toolName',
                  title: 'تأكيد تنفيذ ($toolName)',
                  summary: jsonEncode(args),
                  params: args,
                ),
              );
            }
            return _msg(
              res.message,
              isSuccess: res.ok,
              navigateRoute: res.navigateRoute,
              navigateLabel: res.navigateLabel,
            );
          }
        } catch (_) {}
      }

      return _msg(out);
    } catch (_) {
      return null;
    }
  }

  Future<AiAgentMessage> _handleManualSync() async {
    if (!_isOnline) {
      final pending = _ref.read(syncStatusProvider).pendingCount;
      return _msg(
        'التطبيق حالياً **غير متصل بالإنترنت**. جميع عملياتك محفوظة محلياً بأمان ($pending عملية في انتظار المزامنة) وستُرفع تلقائياً فور عودة الاتصال.',
        navigateRoute: '/sync',
        navigateLabel: 'فتح شاشة المزامنة',
      );
    }
    try {
      await _ref.read(syncStatusProvider.notifier).triggerManualSync();
      return _msg(
        'تمت المزامنة مع السحابة بنجاح!',
        isSuccess: true,
        navigateRoute: '/sync',
        navigateLabel: 'فتح شاشة المزامنة',
      );
    } catch (e) {
      return _msg('حدث خطأ أثناء المزامنة: $e');
    }
  }

  AiAgentMessage _analyzeSyncStatus() {
    final sync = _ref.read(syncStatusProvider);
    final mode = sync.connectionState == SyncConnectionState.offline
        ? 'غير متصل (يعمل محلياً 100%)'
        : sync.connectionState == SyncConnectionState.syncing
            ? 'جاري المزامنة...'
            : 'متصل بالسحابة';
    return _msg(
      'حالة الاتصال والمزامنة الحالية:',
      metrics: [
        AiMetricItem(label: 'الحالة', value: mode, tone: _isOnline ? 'success' : 'warning'),
        AiMetricItem(label: 'عمليات بانتظار الرفع', value: '${sync.pendingCount}', tone: sync.pendingCount > 0 ? 'warning' : 'success'),
        AiMetricItem(label: 'التعارضات', value: '${sync.conflictCount}', tone: sync.conflictCount > 0 ? 'danger' : 'success'),
      ],
      suggestions: _isOnline ? const ['زامن الآن'] : const ['نسخة احتياطية'],
      navigateRoute: '/sync',
      navigateLabel: 'مراقب المزامنة',
    );
  }

  AiAgentMessage? _handleNavigateIntent(String lower) {
    final map = <String, List<String>>{
      '/pos': ['نقطه البيع', 'الكاشير', 'pos'],
      '/customers': ['العملاء', 'صفحه العملاء', 'customers'],
      '/customer-transactions': ['حركات العملاء', 'الديون'],
      '/products': ['المنتجات', 'الاصناف', 'products'],
      '/categories': ['التصنيفات', 'الاقسام'],
      '/inventory': ['المخزون', 'inventory'],
      '/sales/invoices': ['فواتير المبيعات', 'الفواتير'],
      '/purchasing': ['المشتريات', 'اوامر الشراء'],
      '/suppliers': ['الموردين'],
      '/accounting': ['المحاسبه', 'الحسابات'],
      '/reports': ['التقارير'],
      '/branches': ['الفروع'],
      '/warehouses': ['المستودعات'],
      '/users': ['المستخدمين', 'الادوار', 'الصلاحيات'],
      '/settings': ['الاعدادات', 'النسخ الاحتياطي'],
      '/sync': ['المزامنه', 'الاجهزه'],
      '/dashboard': ['لوحه التحكم', 'الرئيسيه'],
    };
    for (final entry in map.entries) {
      if (entry.value.any((k) => lower.contains(k))) {
        return _msg(
          'يمكنك الانتقال مباشرة عبر الزر أدناه:',
          navigateRoute: entry.key,
          navigateLabel: 'فتح ${entry.value.first}',
        );
      }
    }
    return null;
  }

  // ==================== SMART ANALYTICS ====================

  AiAgentMessage _dailySmartBriefing() {
    final sales = _db.readList(_tenantId, 'sales').where((s) => s['status'] != 'CANCELLED').toList();
    final custs = _db.readList(_tenantId, 'customers');
    final products = _db.readList(_tenantId, 'products');
    final cur = _currency();

    final today = DateTime.now().toUtc().toIso8601String().substring(0, 10);
    final yesterday = DateTime.now().toUtc().subtract(const Duration(days: 1)).toIso8601String().substring(0, 10);
    double todayRev = 0, yesterdayRev = 0, todayCash = 0;
    int todayCount = 0;
    for (final s in sales) {
      final dt = (s['createdAt'] ?? '').toString();
      final tot = double.tryParse('${s['totalAmount'] ?? 0}') ?? 0;
      if (dt.startsWith(today)) {
        todayRev += tot;
        todayCash += double.tryParse('${s['paidAmount'] ?? 0}') ?? 0;
        todayCount++;
      } else if (dt.startsWith(yesterday)) {
        yesterdayRev += tot;
      }
    }

    final highRiskCusts = custs.where((c) {
      final bal = double.tryParse('${c['balance'] ?? 0}') ?? 0;
      final lim = double.tryParse('${c['creditLimit'] ?? 0}') ?? 0;
      return lim > 0 && bal >= lim * 0.8;
    }).length;
    final lowStock = products.where((p) => (double.tryParse('${p['stockQty'] ?? 0}') ?? 0) <= 5).length;

    final trend = yesterdayRev <= 0
        ? '—'
        : '${todayRev >= yesterdayRev ? '+' : ''}${(((todayRev - yesterdayRev) / yesterdayRev) * 100).toStringAsFixed(1)}%';

    return _msg(
      '**الملخص الذكي لليوم** (${_isOnline ? 'متصل' : 'وضع محلي'}):',
      metrics: [
        AiMetricItem(label: 'مبيعات اليوم ($todayCount)', value: '${_fmt(todayRev)} $cur', tone: 'success'),
        AiMetricItem(label: 'التحصيل النقدي اليوم', value: '${_fmt(todayCash)} $cur', tone: 'primary'),
        AiMetricItem(label: 'مقارنة بالأمس', value: trend, tone: todayRev >= yesterdayRev ? 'success' : 'warning'),
        AiMetricItem(label: 'نواقص المخزون', value: '$lowStock', tone: lowStock > 0 ? 'warning' : 'success'),
        AiMetricItem(label: 'عملاء قريبون من حد الائتمان', value: '$highRiskCusts', tone: highRiskCusts > 0 ? 'danger' : 'success'),
      ],
      suggestions: const ['أكثر المنتجات مبيعاً', 'احسب إجمالي العملاء', 'تحليل المخزون'],
      navigateRoute: '/dashboard',
      navigateLabel: 'فتح لوحة التحكم',
    );
  }

  AiAgentMessage _analyzeProductPerformance() {
    final sales = _db.readList(_tenantId, 'sales').where((s) => s['status'] != 'CANCELLED').toList();
    final products = _db.readList(_tenantId, 'products');
    final cur = _currency();
    final soldQty = <String, double>{};
    final soldRev = <String, double>{};

    for (final s in sales) {
      final items = (s['items'] as List<dynamic>? ?? []).whereType<Map>();
      for (final it in items) {
        final pid = (it['productId'] ?? '').toString();
        final q = double.tryParse('${it['quantity'] ?? 0}') ?? 0;
        final up = double.tryParse('${it['unitPrice'] ?? 0}') ?? 0;
        soldQty[pid] = (soldQty[pid] ?? 0) + q;
        soldRev[pid] = (soldRev[pid] ?? 0) + (q * up);
      }
    }

    final ranked = List<Map<String, dynamic>>.from(products)
      ..sort((a, b) => (soldQty[b['id']] ?? 0).compareTo(soldQty[a['id']] ?? 0));
    final deadStock = products.where((p) {
      final q = double.tryParse('${p['stockQty'] ?? 0}') ?? 0;
      return q > 0 && (soldQty[p['id']] ?? 0) == 0;
    }).length;

    return _msg(
      'تحليل أداء المنتجات (الأكثر مبيعاً والأصناف الراكدة):',
      metrics: [
        AiMetricItem(label: 'إجمالي المنتجات', value: '${products.length}', tone: 'primary'),
        AiMetricItem(label: 'أصناف راكدة (لم تُبع)', value: '$deadStock', tone: deadStock > 0 ? 'warning' : 'success'),
      ],
      rows: ranked.take(5).map((p) {
        final pid = p['id'].toString();
        return {
          'title': '${p['nameAr'] ?? p['name']}',
          'subtitle': 'الكمية المباعة: ${_fmt(soldQty[pid] ?? 0)} • المتبقي: ${_fmt(double.tryParse('${p['stockQty'] ?? 0}') ?? 0)}',
          'trailing': '${_fmt(soldRev[pid] ?? 0)} $cur',
        };
      }).toList(),
      navigateRoute: '/reports/inventory',
      navigateLabel: 'تقرير المخزون',
    );
  }

  AiAgentMessage _analyzeCustomers() {
    final custs = _db.readList(_tenantId, 'customers');
    final txs = _db.readList(_tenantId, 'customer_transactions');
    final cur = _currency();
    double totalDebt = 0, totalLimit = 0, totalPaidInTxs = 0;
    int frozenCount = 0, debtorsCount = 0, overLimitRisk = 0;
    final sortedDebtors = <Map<String, dynamic>>[];

    for (final c in custs) {
      final bal = double.tryParse('${c['balance'] ?? 0}') ?? 0;
      final lim = double.tryParse('${c['creditLimit'] ?? 0}') ?? 0;
      final frozen = c['isBalanceFrozen'] == true || c['isFrozen'] == true;
      totalDebt += bal;
      totalLimit += lim;
      if (frozen) frozenCount++;
      if (lim > 0 && bal >= lim * 0.85) overLimitRisk++;
      if (bal > 0) {
        debtorsCount++;
        sortedDebtors.add(c);
      }
    }
    sortedDebtors.sort((a, b) =>
        (double.tryParse('${b['balance'] ?? 0}') ?? 0)
            .compareTo(double.tryParse('${a['balance'] ?? 0}') ?? 0));

    for (final t in txs) {
      final type = (t['type'] ?? '').toString().toUpperCase();
      final amt = double.tryParse('${t['amount'] ?? 0}') ?? 0;
      if (type == 'PAYMENT' || type == 'CUSTOMER_PAYMENT' || type == 'SETTLEMENT') {
        totalPaidInTxs += amt;
      }
    }

    return _msg(
      'إليك التحليل الذكي لحسابات وإجمالي العملاء:',
      metrics: [
        AiMetricItem(label: 'إجمالي العملاء', value: '${custs.length}', tone: 'primary'),
        AiMetricItem(label: 'إجمالي الديون المستحقة', value: '${_fmt(totalDebt)} $cur', tone: totalDebt > 0 ? 'warning' : 'success'),
        AiMetricItem(label: 'عملاء عليهم مديونية', value: '$debtorsCount', tone: 'info'),
        AiMetricItem(label: 'إجمالي التحصيلات', value: '${_fmt(totalPaidInTxs)} $cur', tone: 'success'),
        AiMetricItem(label: 'مخاطر تجاوز الحد', value: '$overLimitRisk', tone: overLimitRisk > 0 ? 'danger' : 'success'),
        AiMetricItem(label: 'حسابات مجمدة', value: '$frozenCount', tone: frozenCount > 0 ? 'danger' : 'success'),
        AiMetricItem(label: 'إجمالي حدود الائتمان', value: '${_fmt(totalLimit)} $cur'),
      ],
      rows: sortedDebtors.take(5).map((c) => {
        'title': '${c['name'] ?? ''} (${c['code'] ?? ''})',
        'subtitle': (c['phone'] ?? '').toString().isNotEmpty ? 'هاتف: ${c['phone']}' : 'بدون هاتف',
        'trailing': '${_fmt(double.tryParse('${c['balance'] ?? 0}') ?? 0)} $cur',
      }).toList(),
      suggestions: const ['ملخص اليوم', 'حلل البيانات'],
      navigateRoute: '/customers',
      navigateLabel: 'فتح صفحة العملاء',
    );
  }

  AiAgentMessage _lookupCustomer(String normalized) {
    final cur = _currency();
    final cleaned = normalized
        .replaceAll(RegExp(r'رصيد العميل|كشف حساب|معلومات العميل|ابحث عن عميل|العميل'), '')
        .trim();
    final match = _resolvePronounCustomer(normalized) ?? _findCustomer(cleaned);
    if (match == null) {
      return _msg('لم أجد عميلاً مطابقاً للاسم "$cleaned". يمكنك إضافته بكتابة: "أضف عميل $cleaned".');
    }
    final cid = match['id'].toString();
    final txs = _db.readList(_tenantId, 'customer_transactions');
    final cTxs = txs.where((t) => t['customerId'] == cid).take(5).map((t) => {
      'title': '${t['type']} • ${t['notes'] ?? ''}',
      'subtitle': (t['createdAt'] ?? '').toString().split('T').first,
      'trailing': '${_fmt(double.tryParse('${t['amount'] ?? 0}') ?? 0)} $cur',
    }).toList();
    final bal = double.tryParse('${match['balance'] ?? 0}') ?? 0;
    final lim = double.tryParse('${match['creditLimit'] ?? 0}') ?? 0;

    return _msg(
      'ملف العميل: **${match['name']}** (${match['code'] ?? ''})',
      metrics: [
        AiMetricItem(label: 'الرصيد الحالي', value: '${_fmt(bal)} $cur', tone: bal > 0 ? 'warning' : 'success'),
        AiMetricItem(label: 'حد الائتمان', value: '${_fmt(lim)} $cur'),
        AiMetricItem(label: 'الهاتف', value: (match['phone'] ?? '—').toString()),
        AiMetricItem(
          label: 'الحالة',
          value: (match['isBalanceFrozen'] == true || match['isFrozen'] == true) ? 'مجمد' : 'نشط',
          tone: (match['isBalanceFrozen'] == true || match['isFrozen'] == true) ? 'danger' : 'success',
        ),
      ],
      rows: cTxs,
      suggestions: const ['سجل له دفعة 1000', 'صفّي حسابه'],
      navigateRoute: '/customers/$cid',
      navigateLabel: 'فتح كشف حساب العميل',
    );
  }

  AiAgentMessage _lookupProduct(String normalized) {
    final cur = _currency();
    final cleaned = normalized
        .replaceAll(RegExp(r'كم سعر|كم كميه|معلومات المنتج|ابحث عن منتج|المنتج'), '')
        .trim();
    final p = _findProductInText(normalized) ?? _findProduct(cleaned);
    if (p == null) {
      return _msg('لم أجد منتجاً مطابقاً للاسم "$cleaned".');
    }
    return _msg(
      'بيانات المنتج: **${p['nameAr'] ?? p['name']}** (${p['sku'] ?? ''})',
      metrics: [
        AiMetricItem(label: 'سعر البيع', value: '${_fmt(double.tryParse('${p['salePrice'] ?? 0}') ?? 0)} $cur', tone: 'success'),
        AiMetricItem(label: 'التكلفة', value: '${_fmt(double.tryParse('${p['costPrice'] ?? 0}') ?? 0)} $cur'),
        AiMetricItem(label: 'الكمية المتوفرة', value: _fmt(double.tryParse('${p['stockQty'] ?? 0}') ?? 0), tone: 'primary'),
        AiMetricItem(label: 'الباركود', value: (p['barcode'] ?? '—').toString()),
      ],
      suggestions: const ['بع 1 منه', 'عدّل سعره'],
      navigateRoute: '/products',
      navigateLabel: 'فتح المنتجات',
    );
  }

  AiAgentMessage _analyzeSales() {
    final sales = _db.readList(_tenantId, 'sales');
    final cur = _currency();
    final todayPrefix = DateTime.now().toUtc().toIso8601String().substring(0, 10);
    final activeSales = sales.where((s) => s['status'] != 'CANCELLED').toList();
    double totalRev = 0, totalPaid = 0, totalCredit = 0, todayRev = 0;
    int todayCount = 0;

    for (final s in activeSales) {
      final tot = double.tryParse('${s['totalAmount'] ?? 0}') ?? 0;
      totalRev += tot;
      totalPaid += double.tryParse('${s['paidAmount'] ?? 0}') ?? 0;
      totalCredit += double.tryParse('${s['creditAmount'] ?? 0}') ?? 0;
      if ((s['createdAt'] ?? '').toString().startsWith(todayPrefix)) {
        todayRev += tot;
        todayCount++;
      }
    }
    return _msg(
      'تحليل المبيعات والفواتير:',
      metrics: [
        AiMetricItem(label: 'الفواتير النشطة', value: '${activeSales.length}', tone: 'primary'),
        AiMetricItem(label: 'إجمالي المبيعات', value: '${_fmt(totalRev)} $cur', tone: 'success'),
        AiMetricItem(label: 'مبيعات اليوم ($todayCount)', value: '${_fmt(todayRev)} $cur', tone: 'primary'),
        AiMetricItem(label: 'المحصل نقداً', value: '${_fmt(totalPaid)} $cur', tone: 'success'),
        AiMetricItem(label: 'مبيعات آجلة', value: '${_fmt(totalCredit)} $cur', tone: totalCredit > 0 ? 'warning' : 'success'),
        AiMetricItem(label: 'متوسط الفاتورة', value: '${_fmt(activeSales.isEmpty ? 0 : totalRev / activeSales.length)} $cur'),
      ],
      suggestions: const ['أكثر المنتجات مبيعاً', 'ملخص اليوم'],
      navigateRoute: '/sales/invoices',
      navigateLabel: 'عرض الفواتير',
    );
  }

  AiAgentMessage _analyzeInventory() {
    final products = _db.readList(_tenantId, 'products');
    final cur = _currency();
    final soon = DateTime.now().add(const Duration(days: 30));
    double totalCostVal = 0, totalSaleVal = 0;
    int lowStock = 0, outOfStock = 0, expiringSoon = 0;
    final alertRows = <Map<String, String>>[];

    for (final p in products) {
      final qty = double.tryParse('${p['stockQty'] ?? 0}') ?? 0;
      totalCostVal += qty * (double.tryParse('${p['costPrice'] ?? 0}') ?? 0);
      totalSaleVal += qty * (double.tryParse('${p['salePrice'] ?? 0}') ?? 0);
      if (qty <= 0) {
        outOfStock++;
        if (alertRows.length < 5) alertRows.add({'title': '${p['nameAr'] ?? p['name']}', 'subtitle': 'نافد — يُنصح بالطلب فوراً', 'trailing': '0'});
      } else if (qty <= 5) {
        lowStock++;
        if (alertRows.length < 5) alertRows.add({'title': '${p['nameAr'] ?? p['name']}', 'subtitle': 'مخزون منخفض', 'trailing': _fmt(qty)});
      }
      final exp = DateTime.tryParse('${p['expiryDate'] ?? ''}');
      if (exp != null && exp.isBefore(soon)) expiringSoon++;
    }

    return _msg(
      'تحليل المخزون والمنتجات:',
      metrics: [
        AiMetricItem(label: 'إجمالي الأصناف', value: '${products.length}', tone: 'primary'),
        AiMetricItem(label: 'قيمة المخزون (تكلفة)', value: '${_fmt(totalCostVal)} $cur'),
        AiMetricItem(label: 'قيمة المخزون (بيع)', value: '${_fmt(totalSaleVal)} $cur', tone: 'success'),
        AiMetricItem(label: 'نواقص (<= 5)', value: '$lowStock', tone: lowStock > 0 ? 'warning' : 'success'),
        AiMetricItem(label: 'نافد (0)', value: '$outOfStock', tone: outOfStock > 0 ? 'danger' : 'success'),
        AiMetricItem(label: 'قرب الانتهاء', value: '$expiringSoon', tone: expiringSoon > 0 ? 'warning' : 'success'),
      ],
      rows: alertRows,
      suggestions: const ['افحص التنبيهات', 'أكثر المنتجات مبيعاً'],
      navigateRoute: '/inventory',
      navigateLabel: 'فتح شاشة المخزون',
    );
  }

  AiAgentMessage _analyzeFinance() {
    final sales = _db.readList(_tenantId, 'sales').where((s) => s['status'] != 'CANCELLED');
    final expenses = _db.readList(_tenantId, 'expenses_income');
    final purchases = _db.readList(_tenantId, 'purchases');
    final suppliers = _db.readList(_tenantId, 'suppliers');
    final cur = _currency();
    final rev = sales.fold<double>(0, (s, e) => s + (double.tryParse('${e['totalAmount'] ?? 0}') ?? 0));
    final exp = expenses.fold<double>(0, (s, e) => s + (double.tryParse('${e['amount'] ?? 0}') ?? 0));
    final pur = purchases.fold<double>(0, (s, e) => s + (double.tryParse('${e['totalAmount'] ?? 0}') ?? 0));
    final net = rev - exp;

    return _msg(
      'الملخص المالي والأرباح والمصروفات:',
      metrics: [
        AiMetricItem(label: 'إجمالي الإيرادات', value: '${_fmt(rev)} $cur', tone: 'success'),
        AiMetricItem(label: 'إجمالي المصروفات', value: '${_fmt(exp)} $cur', tone: exp > 0 ? 'warning' : 'primary'),
        AiMetricItem(label: 'صافي الربح', value: '${_fmt(net)} $cur', tone: net >= 0 ? 'success' : 'danger'),
        AiMetricItem(label: 'المشتريات (${purchases.length})', value: '${_fmt(pur)} $cur'),
        AiMetricItem(label: 'الموردون', value: '${suppliers.length}'),
      ],
      navigateRoute: '/accounting',
      navigateLabel: 'فتح المحاسبة',
    );
  }

  AiAgentMessage _analyzeAuditLogs() {
    final logs = _db.readList(_tenantId, 'audit_logs');
    return _msg(
      'آخر العمليات المسجلة في سجل التدقيق (${logs.length}):',
      rows: logs.take(8).map((l) => {
        'title': '${l['action']} • ${l['entityType']}',
        'subtitle': '${l['entityId'] ?? ''}',
        'trailing': (l['createdAt'] ?? '').toString().replaceFirst('T', ' ').split('.').first,
      }).toList(),
      navigateRoute: '/audit-logs',
      navigateLabel: 'فتح سجل التدقيق',
    );
  }

  AiAgentMessage _fullExecutiveSummary() {
    final custs = _db.readList(_tenantId, 'customers');
    final products = _db.readList(_tenantId, 'products');
    final sales = _db.readList(_tenantId, 'sales').where((s) => s['status'] != 'CANCELLED').toList();
    final expenses = _db.readList(_tenantId, 'expenses_income');
    final cur = _currency();
    final totalDebt = custs.fold<double>(0, (s, c) => s + (double.tryParse('${c['balance'] ?? 0}') ?? 0));
    final totalRev = sales.fold<double>(0, (s, e) => s + (double.tryParse('${e['totalAmount'] ?? 0}') ?? 0));
    final totalExp = expenses.fold<double>(0, (s, e) => s + (double.tryParse('${e['amount'] ?? 0}') ?? 0));
    final lowStock = products.where((p) => (double.tryParse('${p['stockQty'] ?? 0}') ?? 0) <= 5).length;

    final recs = <String>[
      if (totalDebt > 0) '• يوجد ديون عملاء بقيمة ${_fmt(totalDebt)} $cur — يُنصح بمتابعة التحصيل.',
      if (lowStock > 0) '• يوجد $lowStock أصناف منخفضة المخزون — يُنصح بإعادة الطلب.',
    ];
    if (recs.isEmpty) recs.add('• مؤشرات المتجر مستقرة ولا توجد تنبيهات حرجة حالياً.');

    return _msg(
      '**التحليل التنفيذي الشامل للمتجر:**\n${recs.join('\n')}',
      metrics: [
        AiMetricItem(label: 'إجمالي العملاء', value: '${custs.length}', tone: 'primary'),
        AiMetricItem(label: 'ديون العملاء', value: '${_fmt(totalDebt)} $cur', tone: totalDebt > 0 ? 'warning' : 'success'),
        AiMetricItem(label: 'المبيعات (${sales.length})', value: '${_fmt(totalRev)} $cur', tone: 'success'),
        AiMetricItem(label: 'صافي الربح', value: '${_fmt(totalRev - totalExp)} $cur', tone: (totalRev - totalExp) >= 0 ? 'success' : 'danger'),
        AiMetricItem(label: 'المنتجات', value: '${products.length}'),
        AiMetricItem(label: 'نواقص المخزون', value: '$lowStock', tone: lowStock > 0 ? 'danger' : 'success'),
      ],
      suggestions: const ['ملخص اليوم', 'أكثر المنتجات مبيعاً', 'حالة المزامنة'],
      navigateRoute: '/dashboard',
      navigateLabel: 'فتح لوحة التحكم',
    );
  }

  // ==================== INTENT PARSERS ====================

  Future<AiAgentMessage> _handleAddCustomerIntent(String normalized, {required bool autoExecute}) async {
    final phoneMatch = RegExp(r'(?:هاتف|جوال|رقم|تلفون|phone)?\s*[:：]?\s*(\+?\d{7,15})').firstMatch(normalized);
    final phone = phoneMatch?.group(1) ?? '';
    final limitMatch = RegExp(r'(?:حد|ائتمان|limit)\s*[:：]?\s*(\d+(?:\.\d+)?)').firstMatch(normalized);
    final creditLimit = limitMatch != null ? double.tryParse(limitMatch.group(1)!) ?? 0 : 0.0;
    var name = normalized
        .replaceAll(RegExp(r'اضف عميل|اضافه عميل|عميل جديد|انشاء عميل|سجل عميل|add customer|new customer', caseSensitive: false), '')
        .replaceAll(RegExp(r'(?:هاتف|جوال|رقم|تلفون|phone)\s*[:：]?\s*\+?\d{7,15}', caseSensitive: false), '')
        .replaceAll(RegExp(r'(?:حد|ائتمان|limit)\s*[:：]?\s*\d+(?:\.\d+)?', caseSensitive: false), '')
        .replaceAll(phone, '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (name.isEmpty) {
      _awaitingIntent = 'ADD_CUSTOMER';
      return _msg('ما اسم العميل الجديد؟ (يمكنك كتابة الاسم والهاتف مباشرة، مثل: `محمد علي 777123456`)');
    }
    final action = AiPendingAction(
      type: 'ADD_CUSTOMER',
      title: 'إضافة عميل جديد',
      summary: 'الاسم: $name${phone.isNotEmpty ? ' • الهاتف: $phone' : ''}${creditLimit > 0 ? ' • حد الائتمان: ${_fmt(creditLimit)}' : ''}',
      params: {'name': name, 'phone': phone, 'creditLimit': creditLimit},
    );
    return autoExecute ? _executeAction(action) : _msg('تأكيد إضافة العميل:', pendingAction: action);
  }

  Future<AiAgentMessage> _handleEditCustomerIntent(String normalized, {required bool autoExecute}) async {
    final phoneMatch = RegExp(r'(?:هاتف|جوال|رقم|تلفون|phone)\s*[:：]?\s*(\+?\d{7,15})').firstMatch(normalized);
    final limitMatch = RegExp(r'(?:حد|ائتمان|limit)\s*[:：]?\s*(\d+(?:\.\d+)?)').firstMatch(normalized);
    var q = normalized
        .replaceAll(RegExp(r'عدل عميل|تعديل عميل|حدث بيانات العميل|العميل|edit customer', caseSensitive: false), '')
        .replaceAll(RegExp(r'(?:هاتف|جوال|رقم|تلفون|phone)\s*[:：]?\s*\+?\d{7,15}', caseSensitive: false), '')
        .replaceAll(RegExp(r'(?:حد|ائتمان|limit)\s*[:：]?\s*\d+(?:\.\d+)?', caseSensitive: false), '')
        .trim();
    final match = _resolvePronounCustomer(normalized) ?? _findCustomer(q);
    if (match == null) {
      return _msg('لم أجد عميلاً باسم "$q". مثال: `عدل عميل محمد علي هاتف 777000111 حد 80000`');
    }
    final updates = <String, dynamic>{
      if (phoneMatch != null) 'phone': phoneMatch.group(1),
      if (limitMatch != null) 'creditLimit': double.tryParse(limitMatch.group(1)!) ?? 0,
    };
    if (updates.isEmpty) {
      return _msg('حدد الحقل المراد تعديله (مثل `هاتف 777...` أو `حد 50000`).');
    }
    final action = AiPendingAction(
      type: 'EDIT_CUSTOMER',
      title: 'تعديل بيانات عميل',
      summary: '${match['name']} • $updates',
      params: {'customerId': match['id'], 'customerName': match['name'], 'updates': updates},
    );
    return autoExecute ? _executeAction(action) : _msg('تأكيد تعديل العميل:', pendingAction: action);
  }

  AiAgentMessage _handleDeleteCustomerIntent(String normalized) {
    final q = normalized.replaceAll(RegExp(r'احذف عميل|حذف عميل|العميل|delete customer', caseSensitive: false), '').trim();
    final match = _resolvePronounCustomer(normalized) ?? _findCustomer(q);
    if (match == null) return _msg('لم أجد العميل "$q" لحذفه.');
    return _msg(
      'هل تريد تأكيد حذف العميل **${match['name']}**؟',
      pendingAction: AiPendingAction(
        type: 'DELETE_CUSTOMER',
        title: 'تأكيد حذف عميل',
        summary: '${match['name']} (${match['code'] ?? ''})',
        params: {'customerId': match['id'], 'customerName': match['name']},
      ),
    );
  }

  Future<AiAgentMessage> _handleCustomerTxIntent(String normalized, {required bool isPayment, required bool autoExecute}) async {
    final amount = _extractFirstNumber(normalized);
    if (amount == null || amount <= 0) {
      return _msg(isPayment
          ? 'يرجى تحديد المبلغ واسم العميل، مثال: `سجل دفعة 5000 للعميل أحمد`'
          : 'يرجى تحديد المبلغ واسم العميل، مثال: `سجل دين 2000 على العميل أحمد`');
    }
    final cleanedName = normalized
        .replaceAll(RegExp(r'سجل دفعه|تسجيل دفعه|تحصيل|استلام مبلغ|دفع العميل|سداد|سجل دين|تسجيل دين|اضف دين|دين علي|قيد دين|للعميل|من العميل|علي العميل|العميل|له|عليه'), '')
        .replaceAll(RegExp(r'\d+(?:\.\d+)?'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final match = _resolvePronounCustomer(normalized) ?? _findCustomer(cleanedName);
    if (match == null) return _msg('لم أجد عميلاً باسم "$cleanedName".');
    final action = AiPendingAction(
      type: isPayment ? 'RECORD_PAYMENT' : 'RECORD_DEBT',
      title: isPayment ? 'تسجيل دفعة عميل' : 'تسجيل دين على عميل',
      summary: '${match['name']} • المبلغ: ${_fmt(amount)} ${_currency()}',
      params: {
        'customerId': match['id'],
        'customerName': match['name'],
        'amount': amount,
        'type': isPayment ? 'PAYMENT' : 'DEBT',
        'notes': isPayment ? 'دفعة مسجلة عبر الوكيل الذكي' : 'دين مسجل عبر الوكيل الذكي',
      },
    );
    return autoExecute ? _executeAction(action) : _msg('تأكيد العملية:', pendingAction: action);
  }

  AiAgentMessage _handleSettleCustomerIntent(String normalized) {
    final cleaned = normalized.replaceAll(RegExp(r'تصفيه حساب|صفي حساب|تصفير حساب|العميل|حسابه|حساب|settle'), '').trim();
    final match = _resolvePronounCustomer(normalized) ?? _findCustomer(cleaned);
    if (match == null) return _msg('لم أجد العميل "$cleaned" لتصفية حسابه.');
    final bal = double.tryParse('${match['balance'] ?? 0}') ?? 0;
    return _msg(
      'هل تريد تأكيد تصفية حساب العميل **${match['name']}** بالكامل (الرصيد الحالي: ${_fmt(bal)} ${_currency()})؟',
      pendingAction: AiPendingAction(
        type: 'SETTLE_CUSTOMER',
        title: 'تأكيد تصفية الحساب',
        summary: 'تحصيل وتصفير رصيد ${match['name']} (${_fmt(bal)} ${_currency()})',
        params: {'customerId': match['id'], 'customerName': match['name']},
      ),
    );
  }

  Future<AiAgentMessage> _handleFreezeCustomerIntent(String normalized) async {
    final unfreeze = normalized.contains('فك') || normalized.contains('unfreeze');
    final cleaned = normalized.replaceAll(RegExp(r'فك تجميد|تجميد|حسابه|حساب|العميل|freeze|unfreeze'), '').trim();
    final match = _resolvePronounCustomer(normalized) ?? _findCustomer(cleaned);
    if (match == null) return _msg('لم أجد العميل "$cleaned".');
    return _executeAction(
      AiPendingAction(
        type: 'FREEZE_CUSTOMER',
        title: unfreeze ? 'فك تجميد العميل' : 'تجميد حساب العميل',
        summary: '${match['name']}',
        params: {'customerId': match['id'], 'customerName': match['name'], 'frozen': !unfreeze},
      ),
    );
  }

  Future<AiAgentMessage> _handleAddCategoryIntent(String normalized, {required bool autoExecute}) async {
    final name = normalized.replaceAll(RegExp(r'اضف تصنيف|اضافه تصنيف|تصنيف جديد|قسم جديد|add category', caseSensitive: false), '').trim();
    if (name.isEmpty) return _msg('اكتب اسم التصنيف، مثال: `أضف تصنيف مشروبات غازية`');
    final action = AiPendingAction(type: 'ADD_CATEGORY', title: 'إضافة تصنيف', summary: name, params: {'name': name, 'nameAr': name});
    return autoExecute ? _executeAction(action) : _msg('تأكيد إضافة التصنيف:', pendingAction: action);
  }

  Future<AiAgentMessage> _handleAddUnitIntent(String normalized, {required bool autoExecute}) async {
    final name = normalized.replaceAll(RegExp(r'اضف وحده|وحده جديده|add unit', caseSensitive: false), '').trim();
    if (name.isEmpty) return _msg('اكتب اسم الوحدة، مثال: `أضف وحدة ربطة`');
    final action = AiPendingAction(type: 'ADD_UNIT', title: 'إضافة وحدة قياس', summary: name, params: {'name': name, 'nameAr': name, 'code': name.toUpperCase()});
    return autoExecute ? _executeAction(action) : _msg('تأكيد إضافة الوحدة:', pendingAction: action);
  }

  Future<AiAgentMessage> _handleAddProductIntent(String normalized, {required bool autoExecute}) async {
    final priceMatch = RegExp(r'(?:بسعر|سعر|price)\s*[:：]?\s*(\d+(?:\.\d+)?)').firstMatch(normalized);
    final costMatch = RegExp(r'(?:تكلفه|بتكلفه|cost)\s*[:：]?\s*(\d+(?:\.\d+)?)').firstMatch(normalized);
    final qtyMatch = RegExp(r'(?:كميه|بكميه|عدد|qty)\s*[:：]?\s*(\d+(?:\.\d+)?)').firstMatch(normalized);
    final salePrice = priceMatch != null ? double.tryParse(priceMatch.group(1)!) ?? 0 : (_extractFirstNumber(normalized) ?? 0);
    final costPrice = costMatch != null ? double.tryParse(costMatch.group(1)!) ?? 0 : (salePrice * 0.8);
    final stockQty = qtyMatch != null ? double.tryParse(qtyMatch.group(1)!) ?? 0 : 10.0;
    final name = normalized
        .replaceAll(RegExp(r'اضف منتج|اضافه منتج|منتج جديد|صنف جديد|add product', caseSensitive: false), '')
        .replaceAll(RegExp(r'(?:بسعر|سعر|تكلفه|بتكلفه|كميه|بكميه|عدد|price|cost|qty)\s*[:：]?\s*\d+(?:\.\d+)?', caseSensitive: false), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (name.isEmpty) {
      _awaitingIntent = 'ADD_PRODUCT';
      return _msg('ما اسم المنتج وسعره؟ مثال: `سكر الأسرة بسعر 2500 كمية 30`');
    }
    final action = AiPendingAction(
      type: 'ADD_PRODUCT',
      title: 'إضافة منتج جديد',
      summary: '$name • سعر البيع: ${_fmt(salePrice)} • الكمية: ${_fmt(stockQty)}',
      params: {'name': name, 'nameAr': name, 'salePrice': salePrice, 'costPrice': costPrice, 'stockQty': stockQty},
    );
    return autoExecute ? _executeAction(action) : _msg('تأكيد إضافة المنتج:', pendingAction: action);
  }

  Future<AiAgentMessage> _handleEditProductIntent(String normalized, {required bool autoExecute}) async {
    final product = _findProductInText(normalized);
    if (product == null) return _msg('لم أجد المنتج في القائمة. مثال: `عدل سعر سكر إلى 3000`');

    final numVal = _extractFirstNumber(normalized);
    if (numVal == null) return _msg('حدد القيمة الجديدة، مثال: `عدل سعر سكر إلى 3000` أو `عدل كمية سكر إلى 50`');

    final updates = <String, dynamic>{};
    if (_hasAny(normalized, ['سعر', 'price'])) {
      updates['salePrice'] = numVal;
    } else if (_hasAny(normalized, ['تكلفه', 'cost'])) {
      updates['costPrice'] = numVal;
    } else if (_hasAny(normalized, ['زود مخزون', 'اضف كميه'])) {
      updates['stockQty'] = (double.tryParse('${product['stockQty'] ?? 0}') ?? 0) + numVal;
    } else if (_hasAny(normalized, ['انقص مخزون', 'خصم كميه'])) {
      updates['stockQty'] = ((double.tryParse('${product['stockQty'] ?? 0}') ?? 0) - numVal).clamp(0, double.infinity);
    } else {
      updates['stockQty'] = numVal;
    }

    final action = AiPendingAction(
      type: 'EDIT_PRODUCT',
      title: 'تعديل منتج / مخزون',
      summary: '${product['nameAr'] ?? product['name']} • $updates',
      params: {'productId': product['id'], 'productName': product['nameAr'] ?? product['name'], 'updates': updates},
    );
    return autoExecute ? _executeAction(action) : _msg('تأكيد تعديل المنتج:', pendingAction: action);
  }

  AiAgentMessage _handleDeleteProductIntent(String normalized) {
    final q = normalized.replaceAll(RegExp(r'احذف منتج|حذف منتج|المنتج|delete product', caseSensitive: false), '').trim();
    final p = _findProductInText(normalized) ?? _findProduct(q);
    if (p == null) return _msg('لم أجد المنتج "$q" لحذفه.');
    return _msg(
      'هل تريد تأكيد حذف المنتج **${p['nameAr'] ?? p['name']}**؟',
      pendingAction: AiPendingAction(
        type: 'DELETE_PRODUCT',
        title: 'تأكيد حذف منتج',
        summary: '${p['nameAr'] ?? p['name']}',
        params: {'productId': p['id'], 'productName': p['nameAr'] ?? p['name']},
      ),
    );
  }

  Future<AiAgentMessage> _handleQuickSaleIntent(String normalized, {required bool autoExecute}) async {
    final custs = _db.readList(_tenantId, 'customers');
    final qty = _extractFirstNumber(normalized) ?? 1.0;
    final product = _findProductInText(normalized);
    if (product == null) return _msg('لم أجد منتجاً مطابقاً في المخزون. مثال: `بع 2 سكر`');

    final customer = _resolvePronounCustomer(normalized) ??
        custs.where((c) {
          final n = _normalize((c['name'] ?? '').toString()).toLowerCase();
          return n.isNotEmpty && normalized.toLowerCase().contains(n);
        }).firstOrNull;
    if (customer != null) _lastCustomer = customer;
    final isCredit = normalized.contains('اجل') || normalized.contains('دين') || customer != null;
    final unitPrice = double.tryParse('${product['salePrice'] ?? 0}') ?? 0;
    final total = qty * unitPrice;

    final action = AiPendingAction(
      type: 'QUICK_SALE',
      title: 'إصدار فاتورة بيع',
      summary: '${_fmt(qty)} × ${product['nameAr'] ?? product['name']} = ${_fmt(total)} ${_currency()}${customer != null ? ' (${customer['name']})' : ' (نقدي)'}',
      params: {
        'productId': product['id'],
        'productName': product['nameAr'] ?? product['name'],
        'quantity': qty,
        'unitPrice': unitPrice,
        'total': total,
        if (customer != null) 'customerId': customer['id'],
        'isCredit': isCredit && customer != null,
      },
    );
    return autoExecute ? _executeAction(action) : _msg('تأكيد فاتورة البيع:', pendingAction: action);
  }

  AiAgentMessage _handleCancelSaleIntent(String normalized) {
    final sales = _db.readList(_tenantId, 'sales').where((s) => s['status'] != 'CANCELLED').toList();
    if (sales.isEmpty) return _msg('لا توجد فواتير نشطة لإلغائها.');
    final q = normalized.replaceAll(RegExp(r'الغ فاتوره|الغاء فاتوره|cancel invoice|cancel sale'), '').trim();
    final target = q.isEmpty
        ? sales.first
        : sales.where((s) => '${s['invoiceNumber']} ${s['id']}'.toLowerCase().contains(q.toLowerCase())).firstOrNull;
    if (target == null) return _msg('لم أجد فاتورة برقم "$q".');
    return _msg(
      'هل تريد تأكيد إلغاء الفاتورة **${target['invoiceNumber']}** واستعادة المخزون؟',
      pendingAction: AiPendingAction(
        type: 'CANCEL_SALE',
        title: 'تأكيد إلغاء فاتورة',
        summary: '${target['invoiceNumber']} • ${_fmt(double.tryParse('${target['totalAmount'] ?? 0}') ?? 0)} ${_currency()}',
        params: {'saleId': target['id'], 'invoiceNumber': target['invoiceNumber']},
      ),
    );
  }

  Future<AiAgentMessage> _handleSalesReturnIntent(String normalized, {required bool autoExecute}) async {
    final sales = _db.readList(_tenantId, 'sales').where((s) => s['status'] != 'CANCELLED').toList();
    if (sales.isEmpty) return _msg('لا توجد فواتير لإنشاء مرتجع.');
    final inv = sales.first;
    final action = AiPendingAction(
      type: 'SALES_RETURN',
      title: 'إنشاء مرتجع مبيعات',
      summary: 'مرتجع على الفاتورة ${inv['invoiceNumber']}',
      params: {'invoiceId': inv['id'], 'invoiceNumber': inv['invoiceNumber'], 'amount': inv['totalAmount'] ?? 0},
    );
    return autoExecute ? _executeAction(action) : _msg('تأكيد المرتجع:', pendingAction: action);
  }

  Future<AiAgentMessage> _handleAddSupplierIntent(String normalized, {required bool autoExecute}) async {
    final phoneMatch = RegExp(r'(\+?\d{7,15})').firstMatch(normalized);
    final phone = phoneMatch?.group(1) ?? '';
    final name = normalized
        .replaceAll(RegExp(r'اضف مورد|اضافه مورد|مورد جديد|add supplier', caseSensitive: false), '')
        .replaceAll(phone, '')
        .replaceAll(RegExp(r'هاتف|جوال|رقم'), '')
        .trim();
    if (name.isEmpty) return _msg('اكتب اسم المورد، مثال: `أضف مورد شركة الأغذية هاتف 777999888`');
    final action = AiPendingAction(
      type: 'ADD_SUPPLIER',
      title: 'إضافة مورد جديد',
      summary: '$name${phone.isNotEmpty ? ' • $phone' : ''}',
      params: {'name': name, 'phone': phone},
    );
    return autoExecute ? _executeAction(action) : _msg('تأكيد إضافة المورد:', pendingAction: action);
  }

  Future<AiAgentMessage> _handleRecordPurchaseIntent(String normalized, {required bool autoExecute}) async {
    final qty = _extractFirstNumber(normalized) ?? 1.0;
    final priceMatch = RegExp(r'(?:بسعر|سعر|بمبلغ|تكلفه)\s*[:：]?\s*(\d+(?:\.\d+)?)').firstMatch(normalized);
    final total = priceMatch != null ? double.tryParse(priceMatch.group(1)!) ?? 0 : qty;
    final product = _findProductInText(normalized);
    final action = AiPendingAction(
      type: 'ADD_PURCHASE',
      title: 'تسجيل فاتورة شراء',
      summary: '${product != null ? '${product['nameAr'] ?? product['name']} × ${_fmt(qty)} • ' : ''}الإجمالي: ${_fmt(total)} ${_currency()}',
      params: {
        'totalAmount': total,
        'quantity': qty,
        if (product != null) 'productId': product['id'],
        'notes': normalized,
      },
    );
    return autoExecute ? _executeAction(action) : _msg('تأكيد فاتورة الشراء:', pendingAction: action);
  }

  Future<AiAgentMessage> _handleCreatePoIntent(String normalized, {required bool autoExecute}) async {
    final suppliers = _db.readList(_tenantId, 'suppliers');
    final total = _extractFirstNumber(normalized) ?? 0.0;
    final sup = suppliers.isNotEmpty ? suppliers.first : null;
    final action = AiPendingAction(
      type: 'CREATE_PO',
      title: 'إنشاء أمر شراء',
      summary: '${sup != null ? 'المورد: ${sup['name']} • ' : ''}القيمة: ${_fmt(total)} ${_currency()}',
      params: {if (sup != null) 'supplierId': sup['id'], 'supplierName': sup?['name'] ?? 'مورد عام', 'totalAmount': total},
    );
    return autoExecute ? _executeAction(action) : _msg('تأكيد أمر الشراء:', pendingAction: action);
  }

  Future<AiAgentMessage> _handleCreateTransferIntent(String normalized, {required bool autoExecute}) async {
    final qty = _extractFirstNumber(normalized) ?? 1.0;
    final p = _findProductInText(normalized);
    final action = AiPendingAction(
      type: 'CREATE_TRANSFER',
      title: 'تحويل مخزون',
      summary: '${p != null ? '${p['nameAr'] ?? p['name']} • ' : ''}الكمية: ${_fmt(qty)}',
      params: {'productId': p?['id'], 'quantity': qty, 'notes': normalized},
    );
    return autoExecute ? _executeAction(action) : _msg('تأكيد التحويل:', pendingAction: action);
  }

  Future<AiAgentMessage> _handleCreateStocktakeIntent(String normalized, {required bool autoExecute}) async {
    final action = AiPendingAction(
      type: 'CREATE_STOCKTAKE',
      title: 'إنشاء جلسة جرد مخزون',
      summary: 'جرد فعلي للمستودع الرئيسي',
      params: {'warehouseId': 'wh-main', 'notes': normalized},
    );
    return autoExecute ? _executeAction(action) : _msg('تأكيد الجرد:', pendingAction: action);
  }

  Future<AiAgentMessage> _handleExpenseIncomeIntent(String normalized, {required bool isIncome, required bool autoExecute}) async {
    final amount = _extractFirstNumber(normalized);
    if (amount == null || amount <= 0) {
      return _msg('يرجى تحديد المبلغ والبيان، مثال: `سجل مصروف 3000 فاتورة كهرباء`');
    }
    final desc = normalized
        .replaceAll(RegExp(r'سجل مصروف|اضف مصروف|مصروف جديد|سجل ايراد|اضف ايراد|add expense|record expense'), '')
        .replaceAll(RegExp(r'\d+(?:\.\d+)?'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final action = AiPendingAction(
      type: 'RECORD_EXPENSE',
      title: isIncome ? 'تسجيل إيراد' : 'تسجيل مصروف',
      summary: '${desc.isEmpty ? (isIncome ? 'إيراد متنوع' : 'مصروف عام') : desc} • ${_fmt(amount)} ${_currency()}',
      params: {
        'type': isIncome ? 'INCOME' : 'EXPENSE',
        'amount': amount.toString(),
        'description': desc.isEmpty ? (isIncome ? 'إيراد عبر الوكيل الذكي' : 'مصروف عبر الوكيل الذكي') : desc,
      },
    );
    return autoExecute ? _executeAction(action) : _msg('تأكيد العملية:', pendingAction: action);
  }

  Future<AiAgentMessage> _handleAddAccountIntent(String normalized, {required bool autoExecute}) async {
    final codeMatch = RegExp(r'(\d{3,6})').firstMatch(normalized);
    final code = codeMatch?.group(1) ?? '${1000 + DateTime.now().second}';
    final name = normalized.replaceAll(RegExp(r'اضف حساب محاسبي|حساب جديد|add account'), '').replaceAll(code, '').trim();
    if (name.isEmpty) return _msg('اكتب اسم الحساب، مثال: `أضف حساب محاسبي 5200 إيجارات`');
    final action = AiPendingAction(type: 'ADD_ACCOUNT', title: 'إضافة حساب محاسبي', summary: '$code • $name', params: {'code': code, 'name': name, 'nameAr': name, 'type': 'EXPENSE'});
    return autoExecute ? _executeAction(action) : _msg('تأكيد إضافة الحساب:', pendingAction: action);
  }

  Future<AiAgentMessage> _handleAddJournalIntent(String normalized, {required bool autoExecute}) async {
    final amt = _extractFirstNumber(normalized) ?? 0.0;
    final desc = normalized.replaceAll(RegExp(r'قيد يوميه|اضف قيد|journal entry'), '').trim();
    final action = AiPendingAction(type: 'ADD_JOURNAL', title: 'إضافة قيد يومية', summary: '${desc.isEmpty ? 'قيد يدوي' : desc} • ${_fmt(amt)} ${_currency()}', params: {'description': desc.isEmpty ? 'قيد عبر الوكيل الذكي' : desc, 'amount': amt});
    return autoExecute ? _executeAction(action) : _msg('تأكيد القيد:', pendingAction: action);
  }

  Future<AiAgentMessage> _handleOpenPeriodIntent(String normalized, {required bool autoExecute}) async {
    final now = DateTime.now();
    final name = '${now.year}-${now.month.toString().padLeft(2, '0')}';
    final action = AiPendingAction(
      type: 'OPEN_PERIOD',
      title: 'فتح فترة مالية',
      summary: name,
      params: {'name': name, 'startDate': DateTime(now.year, now.month, 1).toUtc().toIso8601String(), 'endDate': DateTime(now.year, now.month + 1, 0, 23, 59, 59).toUtc().toIso8601String()},
    );
    return autoExecute ? _executeAction(action) : _msg('تأكيد فتح الفترة:', pendingAction: action);
  }

  Future<AiAgentMessage> _handleAddBranchIntent(String normalized, {required bool autoExecute}) async {
    final name = normalized.replaceAll(RegExp(r'اضف فرع|اضافه فرع|فرع جديد|add branch'), '').trim();
    if (name.isEmpty) return _msg('اكتب اسم الفرع، مثال: `أضف فرع فرع السبعين`');
    final action = AiPendingAction(type: 'ADD_BRANCH', title: 'إضافة فرع جديد', summary: name, params: {'name': name, 'nameAr': name, 'code': 'BR-${DateTime.now().millisecondsSinceEpoch % 1000}'});
    return autoExecute ? _executeAction(action) : _msg('تأكيد إضافة الفرع:', pendingAction: action);
  }

  Future<AiAgentMessage> _handleAddWarehouseIntent(String normalized, {required bool autoExecute}) async {
    final name = normalized.replaceAll(RegExp(r'اضف مستودع|اضافه مستودع|مستودع جديد|مخزن جديد|add warehouse'), '').trim();
    if (name.isEmpty) return _msg('اكتب اسم المستودع، مثال: `أضف مستودع المستودع الشمالي`');
    final action = AiPendingAction(type: 'ADD_WAREHOUSE', title: 'إضافة مستودع جديد', summary: name, params: {'name': name, 'nameAr': name, 'code': 'WH-${DateTime.now().millisecondsSinceEpoch % 1000}', 'branchId': 'branch-main'});
    return autoExecute ? _executeAction(action) : _msg('تأكيد إضافة المستودع:', pendingAction: action);
  }

  Future<AiAgentMessage> _handleAddUserIntent(String normalized, {required bool autoExecute}) async {
    final pwdMatch = RegExp(r'(?:كلمه مرور|باسورد|password)\s*[:：]?\s*(\S+)').firstMatch(normalized);
    final password = pwdMatch?.group(1) ?? 'Welcome@123';
    final name = normalized.replaceAll(RegExp(r'اضف مستخدم|اضافه مستخدم|مستخدم جديد|انشئ مستخدم|add user'), '').replaceAll(RegExp(r'(?:كلمه مرور|باسورد|password)\s*[:：]?\s*\S+'), '').trim();
    if (name.isEmpty) return _msg('مثال: `أضف مستخدم ahmed كلمة مرور 12345678`');
    final roles = _db.readList(_tenantId, 'roles');
    final cashierRole = roles.where((r) => r['code'] == 'CASHIER').firstOrNull ?? (roles.isNotEmpty ? roles.first : null);
    final action = AiPendingAction(
      type: 'ADD_USER',
      title: 'إنشاء مستخدم محلي',
      summary: '$name • الدور: ${cashierRole?['name'] ?? 'كاشير'}',
      params: {'username': name.split(' ').first.toLowerCase(), 'fullName': name, 'password': password.length >= 8 ? password : '${password}12345678'.substring(0, 8), 'roleId': cashierRole?['id'] ?? 'role-cashier'},
    );
    return autoExecute ? _executeAction(action) : _msg('تأكيد إنشاء المستخدم:', pendingAction: action);
  }

  Future<AiAgentMessage> _handleToggleUserIntent(String normalized) async {
    final suspend = _hasAny(normalized, ['اوقف', 'ايقاف']);
    final q = normalized.replaceAll(RegExp(r'اوقف المستخدم|ايقاف المستخدم|فعل المستخدم|تفعيل المستخدم'), '').trim().toLowerCase();
    final users = _db.readList(_tenantId, 'users');
    final u = users.where((e) => q.isNotEmpty && '${e['username']} ${e['fullName']}'.toLowerCase().contains(q)).firstOrNull;
    if (u == null) return _msg('لم أجد المستخدم "$q".');
    return _executeAction(
      AiPendingAction(
        type: 'TOGGLE_USER',
        title: suspend ? 'إيقاف مستخدم' : 'تفعيل مستخدم',
        summary: '${u['fullName']}',
        params: {'userId': u['id'], 'fullName': u['fullName'], 'status': suspend ? 'SUSPENDED' : 'ACTIVE'},
      ),
    );
  }

  Future<AiAgentMessage> _handleResetPasswordIntent(String normalized, {required bool autoExecute}) async {
    final pwdMatch = RegExp(r'(?:الي|الى|password)\s*[:：]?\s*(\S+)$').firstMatch(normalized);
    final newPwd = pwdMatch?.group(1) ?? 'TempReset@123';
    final q = normalized.replaceAll(RegExp(r'غير كلمه مرور|اعاده تعيين كلمه مرور|المستخدم|reset password'), '').replaceAll(pwdMatch?.group(0) ?? '', '').trim().toLowerCase();
    final users = _db.readList(_tenantId, 'users');
    final u = users.where((e) => q.isNotEmpty && '${e['username']} ${e['fullName']}'.toLowerCase().contains(q)).firstOrNull;
    if (u == null) return _msg('لم أجد المستخدم "$q".');
    final action = AiPendingAction(type: 'RESET_PASSWORD', title: 'إعادة تعيين كلمة المرور', summary: '${u['fullName']} (@${u['username']})', params: {'userId': u['id'], 'username': u['username'], 'password': newPwd.length >= 8 ? newPwd : 'TempReset@123'});
    return autoExecute ? _executeAction(action) : _msg('تأكيد إعادة تعيين كلمة المرور:', pendingAction: action);
  }

  Future<AiAgentMessage> _handleCreateRoleIntent(String normalized, {required bool autoExecute}) async {
    final name = normalized.replaceAll(RegExp(r'انشئ دور|اضف دور|دور جديد|create role'), '').trim();
    if (name.isEmpty) return _msg('اكتب اسم الدور، مثال: `أنشئ دور مشرف مبيعات`');
    final action = AiPendingAction(type: 'CREATE_ROLE', title: 'إنشاء دور صلاحيات', summary: name, params: {'name': name, 'permissionCodes': ['dashboard.view', 'pos.checkout', 'sales.view', 'customers.view']});
    return autoExecute ? _executeAction(action) : _msg('تأكيد إنشاء الدور:', pendingAction: action);
  }

  Future<AiAgentMessage> _handleUpdateSettingsIntent(String normalized, {required bool autoExecute}) async {
    String key = 'store_name';
    if (normalized.contains('عمله')) key = 'currency';
    if (normalized.contains('هاتف')) key = 'store_phone';
    if (normalized.contains('عنوان')) key = 'store_address';
    final val = normalized.replaceAll(RegExp(r'غير اسم المتجر|غير اسم البقاله|تعديل اسم المتجر|اسم النظام|غير العمله|غير هاتف المتجر|غير عنوان المتجر|الي|الى'), '').trim();
    if (val.isEmpty) return _msg('حدد القيمة الجديدة، مثال: `غيّر اسم المتجر إلى بقالة النور`');
    final action = AiPendingAction(type: 'UPDATE_SETTING', title: 'تحديث إعدادات المتجر', summary: '$key = $val', params: {'key': key, 'value': val});
    return autoExecute ? _executeAction(action) : _msg('تأكيد تحديث الإعداد:', pendingAction: action);
  }

  AiAgentMessage _handleRestoreBackupIntent() {
    final backups = _db.readList(_tenantId, 'backups');
    if (backups.isEmpty) return _msg('لا توجد نسخ احتياطية محفوظة حالياً. اكتب `نسخة احتياطية` لإنشاء واحدة أولاً.');
    final latest = backups.first;
    return _msg(
      'هل تريد استعادة أحدث نسخة احتياطية **${latest['fileName']}**؟',
      pendingAction: AiPendingAction(type: 'RESTORE_BACKUP', title: 'تأكيد استعادة النسخة الاحتياطية', summary: '${latest['fileName']}', params: {'backupId': latest['id'], 'fileName': latest['fileName']}),
    );
  }

  // ==================== ACTION EXECUTOR ====================

  Future<AiAgentMessage> confirmAction(AiPendingAction action) => _executeAction(action);

  Future<AiAgentMessage> _executeAction(AiPendingAction action) async {
    try {
      if (action.type.startsWith('TOOL:')) {
        final toolName = action.type.substring(5);
        final res = await _ref
            .read(aiToolRegistryProvider)
            .execute(toolName, action.params, confirmed: true);
        return _msg(
          res.message,
          isSuccess: res.ok,
          navigateRoute: res.navigateRoute,
          navigateLabel: res.navigateLabel,
        );
      }

      // Enforce RBAC permission check for core mapped tools before execution
      const permMap = <String, String>{
        'ADD_CUSTOMER': 'add_customer',
        'EDIT_CUSTOMER': 'update_customer',
        'DELETE_CUSTOMER': 'delete_customer',
        'RECORD_PAYMENT': 'record_customer_payment',
        'RECORD_DEBT': 'record_customer_debt',
        'SETTLE_CUSTOMER': 'settle_customer_account',
        'ADD_SUPPLIER': 'add_supplier',
        'ADD_PRODUCT': 'add_product',
        'EDIT_PRODUCT': 'update_product',
        'DELETE_PRODUCT': 'delete_product',
        'QUICK_SALE': 'create_sale',
        'CANCEL_SALE': 'cancel_sale',
        'RECORD_EXPENSE': 'record_expense',
      };
      final mappedTool = permMap[action.type];
      if (mappedTool != null &&
          !_ref.read(aiToolRegistryProvider).checkPermission(mappedTool)) {
        return _msg(
          'ليست لديك صلاحية تنفيذ هذه العملية (${AiToolRegistry.tools[mappedTool]?.requiredPermission ?? mappedTool}).',
        );
      }

      final cur = _currency();
      final syncNote = _isOnline ? ' (ومجدول للمزامنة السحابية)' : ' (محفوظ محلياً للعمل بدون إنترنت)';
      switch (action.type) {
        case 'ADD_CUSTOMER':
          final res = await _dio.post('/customers', data: {
            'name': action.params['name'],
            if ((action.params['phone'] ?? '').toString().isNotEmpty) 'phone': action.params['phone'],
            if ((action.params['creditLimit'] ?? 0) > 0) 'creditLimit': action.params['creditLimit'],
          });
          final c = Map<String, dynamic>.from(res.data as Map);
          _lastCustomer = c;
          return _msg(
            'تمت إضافة العميل **${c['name']}** (${c['code'] ?? ''}) بنجاح$syncNote.',
            isSuccess: true,
            suggestions: const ['سجل له دين 1000', 'كشف حسابه'],
            navigateRoute: '/customers/${c['id']}',
            navigateLabel: 'فتح ملف العميل',
          );

        case 'EDIT_CUSTOMER':
          await _dio.patch('/customers/${action.params['customerId']}', data: action.params['updates']);
          return _msg('تم تحديث بيانات العميل **${action.params['customerName']}** بنجاح$syncNote.', isSuccess: true, navigateRoute: '/customers/${action.params['customerId']}', navigateLabel: 'عرض الملف');

        case 'DELETE_CUSTOMER':
          await _dio.delete('/customers/${action.params['customerId']}');
          return _msg('تم حذف العميل **${action.params['customerName']}**$syncNote.', isSuccess: true, navigateRoute: '/customers', navigateLabel: 'صفحة العملاء');

        case 'RECORD_PAYMENT':
        case 'RECORD_DEBT':
          var custId = action.params['customerId']?.toString();
          var custName = action.params['customerName']?.toString() ?? '';
          if ((custId == null || custId.isEmpty) && custName.isNotEmpty) {
            final found = _findCustomer(custName);
            if (found != null) {
              custId = found['id']?.toString();
              custName = found['name']?.toString() ?? custName;
            }
          }
          if (custId == null || custId.isEmpty) {
            return _msg('لم أجد العميل "$custName" لتنفيذ العملية.');
          }
          final txType = action.params['type'] ?? (action.type == 'RECORD_PAYMENT' ? 'PAYMENT' : 'DEBT');
          final res = await _dio.post('/customers/transactions', data: {
            'customerId': custId,
            'type': txType,
            'amount': action.params['amount'],
            'notes': action.params['notes'] ?? 'عبر المساعد الذكي',
          });
          final tx = Map<String, dynamic>.from(res.data as Map);
          final newBal = double.tryParse('${tx['balanceAfter'] ?? 0}') ?? 0;
          return _msg('تم تنفيذ العملية للعميل **$custName**$syncNote.\nالرصيد الجديد: **${_fmt(newBal)} $cur**', isSuccess: true, navigateRoute: '/customers/$custId', navigateLabel: 'كشف الحساب');

        case 'SETTLE_CUSTOMER':
          await _dio.post('/customers/${action.params['customerId']}/settle');
          return _msg('تمت تصفية حساب العميل **${action.params['customerName']}** بالكامل (الرصيد 0 $cur)$syncNote.', isSuccess: true, navigateRoute: '/customers/${action.params['customerId']}', navigateLabel: 'كشف الحساب');

        case 'FREEZE_CUSTOMER':
          await _dio.patch('/customers/${action.params['customerId']}/freeze', data: {'frozen': action.params['frozen']});
          return _msg(action.params['frozen'] == true ? 'تم تجميد حساب **${action.params['customerName']}**.' : 'تم فك تجميد حساب **${action.params['customerName']}**.', isSuccess: true);

        case 'ADD_CATEGORY':
          await _dio.post('/products/categories', data: action.params);
          return _msg('تمت إضافة التصنيف **${action.params['name']}** بنجاح$syncNote.', isSuccess: true, navigateRoute: '/categories', navigateLabel: 'التصنيفات');

        case 'ADD_UNIT':
          await _dio.post('/products/units', data: action.params);
          return _msg('تمت إضافة الوحدة **${action.params['name']}** بنجاح$syncNote.', isSuccess: true);

        case 'ADD_PRODUCT':
          final res = await _dio.post('/products', data: {...action.params, 'baseUnitId': 'unit-piece'});
          final p = Map<String, dynamic>.from(res.data as Map);
          _lastProduct = p;
          return _msg('تمت إضافة المنتج **${p['nameAr'] ?? p['name']}** بسعر ${_fmt(double.tryParse('${p['salePrice'] ?? 0}') ?? 0)} $cur$syncNote.', isSuccess: true, suggestions: const ['بع 1 منه', 'عدل سعره'], navigateRoute: '/products', navigateLabel: 'عرض المنتجات');

        case 'EDIT_PRODUCT':
          await _dio.patch('/products/${action.params['productId']}', data: action.params['updates']);
          return _msg('تم تحديث المنتج **${action.params['productName']}** بنجاح$syncNote.', isSuccess: true, navigateRoute: '/products', navigateLabel: 'عرض المنتجات');

        case 'DELETE_PRODUCT':
          await _dio.delete('/products/${action.params['productId']}');
          return _msg('تم حذف المنتج **${action.params['productName']}**.', isSuccess: true);

        case 'QUICK_SALE':
          final total = (action.params['total'] as num).toDouble();
          final isCredit = action.params['isCredit'] == true;
          final res = await _dio.post('/sales', data: {
            if (action.params['customerId'] != null) 'customerId': action.params['customerId'],
            'items': [{'productId': action.params['productId'], 'quantity': action.params['quantity'], 'unitPrice': action.params['unitPrice']}],
            'payments': [{'method': isCredit ? 'CREDIT' : 'CASH', 'amount': total}],
          });
          final inv = Map<String, dynamic>.from(res.data as Map);
          return _msg('تم إصدار الفاتورة **${inv['invoiceNumber']}** بمبلغ **${_fmt(total)} $cur** وخصم المخزون$syncNote.', isSuccess: true, suggestions: const ['ملخص اليوم', 'تحليل المبيعات'], navigateRoute: '/sales/invoices', navigateLabel: 'عرض الفواتير');

        case 'CANCEL_SALE':
          await _dio.post('/sales/${action.params['saleId']}/cancel');
          return _msg('تم إلغاء الفاتورة **${action.params['invoiceNumber']}** واستعادة المخزون$syncNote.', isSuccess: true);

        case 'SALES_RETURN':
          await _dio.post('/sales/returns', data: action.params);
          return _msg('تم تسجيل مرتجع مبيعات للفاتورة **${action.params['invoiceNumber']}**$syncNote.', isSuccess: true, navigateRoute: '/sales-returns', navigateLabel: 'المرتجعات');

        case 'ADD_SUPPLIER':
          final res = await _dio.post('/suppliers', data: action.params);
          final s = Map<String, dynamic>.from(res.data as Map);
          return _msg('تمت إضافة المورد **${s['name']}** بنجاح$syncNote.', isSuccess: true, navigateRoute: '/suppliers', navigateLabel: 'الموردون');

        case 'ADD_PURCHASE':
          await _dio.post('/purchases', data: action.params);
          if (action.params['productId'] != null) {
            final prods = _db.readList(_tenantId, 'products');
            final p = prods.where((e) => e['id'] == action.params['productId']).firstOrNull;
            if (p != null) {
              final curQty = double.tryParse('${p['stockQty'] ?? 0}') ?? 0;
              final addQty = double.tryParse('${action.params['quantity'] ?? 0}') ?? 0;
              await _dio.patch('/products/${p['id']}', data: {'stockQty': curQty + addQty});
            }
          }
          return _msg('تم تسجيل فاتورة الشراء بمبلغ **${action.params['totalAmount']} $cur** وتحديث المخزون$syncNote.', isSuccess: true, navigateRoute: '/purchasing', navigateLabel: 'المشتريات');

        case 'CREATE_PO':
          await _dio.post('/purchases/orders', data: {...action.params, 'orderNumber': 'PO-${DateTime.now().millisecondsSinceEpoch % 100000}', 'status': 'DRAFT'});
          return _msg('تم إنشاء أمر الشراء بنجاح$syncNote.', isSuccess: true, navigateRoute: '/purchase-orders', navigateLabel: 'أوامر الشراء');

        case 'CREATE_TRANSFER':
          await _dio.post('/inventory/transfers', data: {...action.params, 'transferNumber': 'TR-${DateTime.now().millisecondsSinceEpoch % 100000}', 'status': 'PENDING'});
          return _msg('تم إنشاء التحويل المخزني بنجاح$syncNote.', isSuccess: true, navigateRoute: '/stock-transfers', navigateLabel: 'التحويلات');

        case 'CREATE_STOCKTAKE':
          await _dio.post('/inventory/stocktakes', data: {...action.params, 'stocktakeNumber': 'ST-${DateTime.now().millisecondsSinceEpoch % 100000}', 'status': 'OPEN'});
          return _msg('تم فتح جلسة جرد المخزون بنجاح$syncNote.', isSuccess: true, navigateRoute: '/stocktaking', navigateLabel: 'الجرد');

        case 'RECORD_EXPENSE':
          await _dio.post('/expenses-income', data: {'branchId': 'branch-main', 'accountId': 'acc-exp', ...action.params});
          return _msg('تم تسجيل العملية المالية (${action.params['description']}) بمبلغ **${action.params['amount']} $cur**$syncNote.', isSuccess: true, navigateRoute: '/accounting', navigateLabel: 'المحاسبة');

        case 'ADD_ACCOUNT':
          await _dio.post('/accounts', data: action.params);
          return _msg('تمت إضافة الحساب المحاسبي **${action.params['code']} · ${action.params['name']}**$syncNote.', isSuccess: true, navigateRoute: '/chart-of-accounts', navigateLabel: 'شجرة الحسابات');

        case 'ADD_JOURNAL':
          await _dio.post('/journal-entries', data: action.params);
          return _msg('تم تسجيل قيد اليومية بنجاح$syncNote.', isSuccess: true, navigateRoute: '/journal-entries', navigateLabel: 'القيود اليومية');

        case 'OPEN_PERIOD':
          await _dio.post('/accounting/periods', data: action.params);
          return _msg('تم فتح الفترة المالية **${action.params['name']}**$syncNote.', isSuccess: true, navigateRoute: '/accounting', navigateLabel: 'المحاسبة');

        case 'ADD_BRANCH':
          await _dio.post('/branches', data: action.params);
          return _msg('تمت إضافة الفرع **${action.params['name']}**$syncNote.', isSuccess: true, navigateRoute: '/branches', navigateLabel: 'الفروع');

        case 'ADD_WAREHOUSE':
          await _dio.post('/warehouses', data: action.params);
          return _msg('تمت إضافة المستودع **${action.params['name']}**$syncNote.', isSuccess: true, navigateRoute: '/warehouses', navigateLabel: 'المستودعات');

        case 'ADD_USER':
          await _dio.post('/users', data: action.params);
          return _msg('تم إنشاء المستخدم **${action.params['fullName']}** (@${action.params['username']}) ويمكنه تسجيل الدخول دون إنترنت$syncNote.', isSuccess: true, navigateRoute: '/users', navigateLabel: 'المستخدمون');

        case 'TOGGLE_USER':
          await _dio.patch('/users/${action.params['userId']}', data: {'status': action.params['status']});
          return _msg('تم تحديث حالة المستخدم **${action.params['fullName']}** إلى ${action.params['status']}.', isSuccess: true, navigateRoute: '/users', navigateLabel: 'المستخدمون');

        case 'RESET_PASSWORD':
          await _dio.post('/users/${action.params['userId']}/reset-password', data: {'temporaryPassword': action.params['password'], 'mustChangePassword': true});
          return _msg('تمت إعادة تعيين كلمة مرور **${action.params['username']}** بنجاح.', isSuccess: true);

        case 'CREATE_ROLE':
          await _dio.post('/roles', data: action.params);
          return _msg('تم إنشاء الدور **${action.params['name']}** بنجاح.', isSuccess: true, navigateRoute: '/roles', navigateLabel: 'الأدوار والصلاحيات');

        case 'UPDATE_SETTING':
          await _dio.patch('/settings', data: action.params);
          return _msg('تم تحديث الإعداد (${action.params['key']}) إلى **${action.params['value']}**$syncNote.', isSuccess: true, navigateRoute: '/settings', navigateLabel: 'الإعدادات');

        case 'CREATE_BACKUP':
          final res = await _dio.post('/backups/create');
          final b = Map<String, dynamic>.from(res.data as Map);
          return _msg('تم إنشاء النسخة الاحتياطية **${b['fileName']}** بنجاح.', isSuccess: true, navigateRoute: '/settings', navigateLabel: 'الإعدادات');

        case 'RESTORE_BACKUP':
          await _dio.post('/backups/${action.params['backupId']}/restore');
          return _msg('تمت استعادة النسخة الاحتياطية **${action.params['fileName']}** بنجاح.', isSuccess: true);

        case 'SCAN_ALERTS':
          final res = await _dio.post('/notifications/scan');
          final data = Map<String, dynamic>.from(res.data as Map);
          return _msg('اكتمل فحص التنبيهات: **${data['createdCount'] ?? 0}** تنبيه جديد، **${data['skippedDuplicates'] ?? 0}** نشط مسبقاً.', isSuccess: true);
      }
    } catch (e) {
      return _msg('تعذر تنفيذ العملية: $e');
    }
    return _msg('عملية غير معروفة.');
  }
}

final localAiAgentServiceProvider = Provider<LocalAiAgentService>((ref) {
  return LocalAiAgentService(ref);
});
