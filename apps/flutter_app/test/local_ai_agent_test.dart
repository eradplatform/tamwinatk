import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_erp/core/network/dio_client.dart';
import 'package:grocery_erp/core/network/offline_local_db_interceptor.dart';
import 'package:grocery_erp/features/ai_agent/data/ai_model_manager.dart';
import 'package:grocery_erp/features/ai_agent/data/ai_tool_registry.dart';
import 'package:grocery_erp/features/ai_agent/data/local_ai_agent_service.dart';
import 'package:grocery_erp/features/auth/presentation/auth_provider.dart';

void main() {
  Dio buildOfflineDio(String tenantId) {
    final db = OfflineLocalDbService.instance;
    final dio = Dio(BaseOptions(baseUrl: 'https://example.supabase.co/functions/v1'));
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final res = await db.handleRequest(options, tenantId: tenantId);
          handler.resolve(
            Response(
              requestOptions: options,
              statusCode: options.method.toUpperCase() == 'POST' ? 201 : 200,
              data: res,
            ),
          );
        },
      ),
    );
    return dio;
  }

  void resetCollections(String tenantId) {
    final db = OfflineLocalDbService.instance;
    for (final col in [
      'customers',
      'customer_transactions',
      'products',
      'sales',
      'branches',
      'users',
      'backups',
      'expenses_income',
      'audit_logs',
    ]) {
      db.writeList(tenantId, col, []);
    }
  }

  test('LocalAiAgentService executes Arabic/English tools, BI, memory, and fuzzy matching offline', () async {
    const tenantId = 'default';
    resetCollections(tenantId);

    final container = ProviderContainer(
      overrides: [dioProvider.overrideWithValue(buildOfflineDio(tenantId))],
    );
    addTearDown(container.dispose);

    final agent = container.read(localAiAgentServiceProvider);

    // Greetings, math, and How-To guide
    final hello = await agent.processQuery('هلا');
    expect(hello.text, contains('أهلاً'));
    expect((await agent.processQuery('15% من 20000')).text, contains('3000'));
    final howTo = await agent.processQuery('كيف اضيف عميل');
    expect(howTo.navigateRoute, '/customers');

    // Compound Arabic customer creation + debt + total calculation
    final compound = await agent.processQuery(
      'أضف عميل خالد هاتف 777111222 ثم سجل له دين 4000 ثم احسب إجمالي العملاء',
    );
    expect(compound.text, contains('3 أوامر'));
    expect(compound.metrics.any((m) => m.label == 'إجمالي العملاء' && m.value == '1'), isTrue);

    // Pronoun payment & fuzzy search
    final pay = await agent.processQuery('سجل له دفعة 1500');
    expect(pay.isSuccess, isTrue);
    expect(pay.text, contains('2500'));
    expect((await agent.processQuery('كشف حساب خاد')).text, contains('خالد'));

    // Product, sale, BI & profit
    await agent.processQuery('أضف منتج سكر بسعر 2500 تكلفة 2000 كمية 3 ثم بع 2 سكر');
    expect((await agent.processQuery('ملخص اليوم')).metrics.any((m) => m.label.contains('مبيعات اليوم')), isTrue);
    expect((await agent.processQuery('أكثر المنتجات مبيعاً')).rows.isNotEmpty, isTrue);
    expect((await agent.processQuery('تحليل المخزون')).metrics.any((m) => m.label.contains('نواقص')), isTrue);
    expect((await agent.processQuery('صافي الربح')).metrics.any((m) => m.label == 'صافي الربح'), isTrue);
  });

  test('AiToolRegistry enforces RBAC permissions, duplicate prevention, confirmation gate, and audit logs', () async {
    const tenantId = 'default';
    resetCollections(tenantId);

    final container = ProviderContainer(
      overrides: [dioProvider.overrideWithValue(buildOfflineDio(tenantId))],
    );
    addTearDown(container.dispose);

    final registry = container.read(aiToolRegistryProvider);

    // 1. Add customer + duplicate prevention
    final add1 = await registry.execute('add_customer', {'name': 'أحمد', 'phone': '777000000'});
    expect(add1.ok, isTrue);
    final dup = await registry.execute('add_customer', {'name': 'أحمد'});
    expect(dup.ok, isFalse);
    expect(dup.message, contains('التكرار'));

    // 2. Confirmation gate before delete
    final cid = add1.data['id'].toString();
    final delUnconfirmed = await registry.execute('delete_customer', {'customerId': cid});
    expect(delUnconfirmed.ok, isFalse);
    expect(delUnconfirmed.requiresConfirmation, isTrue);

    final delConfirmed = await registry.execute('delete_customer', {'customerId': cid}, confirmed: true);
    expect(delConfirmed.ok, isTrue);

    // 3. Audit log recorded
    final logs = OfflineLocalDbService.instance.readList(tenantId, 'audit_logs');
    expect(logs.any((l) => l['action'] == 'AI_TOOL_ADD_CUSTOMER'), isTrue);
    expect(logs.any((l) => l['action'] == 'AI_TOOL_DELETE_CUSTOMER'), isTrue);

    // 4. RBAC denial when user only has cashier permissions
    container.read(authProvider.notifier).state = const AuthState(
      username: 'cashier1',
      roleCode: 'CASHIER',
      permissions: ['pos.checkout', 'customers.view'],
    );
    final denied = await registry.execute('delete_customer', {'customerId': cid}, confirmed: true);
    expect(denied.ok, isFalse);
    expect(denied.message, contains('صلاحية'));
  });

  test('AiModelManager initializes on-demand, validates catalog, and toggles AI disabled state', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final mgr = container.read(aiModelManagerProvider.notifier);
    expect(container.read(aiModelManagerProvider).status, AiModelStatus.notDownloaded);
    expect(kSupportedLocalAiModels.length, greaterThanOrEqualTo(3));

    await mgr.initializeOnDemand();
    expect(container.read(aiModelManagerProvider).status, AiModelStatus.downloadAvailable);

    await mgr.selectModel(kSupportedLocalAiModels[1].id);
    expect(container.read(aiModelManagerProvider).selectedModelId, kSupportedLocalAiModels[1].id);

    await mgr.setAiDisabled(true);
    expect(container.read(aiModelManagerProvider).aiDisabled, isTrue);
    await mgr.setAiDisabled(false);
  });
}
