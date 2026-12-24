import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:grocery_erp/core/network/dio_client.dart';
import 'package:grocery_erp/core/theme/app_theme.dart';
import 'package:grocery_erp/features/customers/presentation/customer_profile_screen.dart';
import 'package:grocery_erp/features/customers/presentation/customer_transactions_screen.dart';
import 'package:grocery_erp/features/customers/presentation/customers_screen.dart';

/// Records requests and returns a successful JSON response without any network.
class _FakeHttpAdapter implements HttpClientAdapter {
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return ResponseBody.fromString(
      '{"ok":true}',
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  testWidgets('CustomersScreen Add dialog matches requested Arabic layout without manual code input',
      (tester) async {
    tester.view.physicalSize = const Size(420, 860);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          customersDirectoryProvider.overrideWith((ref) async => const []),
        ],
        child: MaterialApp(
          locale: const Locale('ar'),
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [Locale('en'), Locale('ar')],
          theme: AppTheme.light(),
          home: const Scaffold(body: CustomersScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('رصيد نقاط الولاء'), findsNothing);
    expect(find.text('النقاط'), findsNothing);
    expect(find.text('مجموعات العملاء'), findsNothing);
    expect(find.text('مجموعة جديدة'), findsNothing);

    await tester.tap(find.text('إضافة عميل'));
    await tester.pumpAndSettle();

    expect(find.text('إضافة'), findsOneWidget);
    expect(find.text('الاسم'), findsWidgets);
    expect(find.text('الهاتف'), findsWidgets);
    expect(find.text('حد الائتمان'), findsWidgets);
    expect(find.text('ملاحظات'), findsOneWidget);
    expect(find.text('إلغاء'), findsOneWidget);
    expect(find.text('حفظ'), findsOneWidget);
    expect(find.text('الرمز'), findsNothing);
  });

  testWidgets('CustomerTransactionsScreen shows one row per customer and opens the profile',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var calls = 0;
    final router = GoRouter(
      initialLocation: '/customer-transactions',
      routes: [
        GoRoute(
          path: '/customer-transactions',
          builder: (_, __) => const Scaffold(body: CustomerTransactionsScreen()),
        ),
        GoRoute(
          path: '/customers/:id',
          builder: (_, state) => Scaffold(
            body: Text('profile:${state.pathParameters['id']}'),
          ),
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          customerTransactionSummaryProvider.overrideWith((ref, search) async {
            calls++;
            return [
              {
                'id': 'cust-1',
                'code': 'CUST-0001',
                'name': 'أحمد',
                'phone': '777000111',
                'balance': '150.0000',
                'creditLimit': '500.0000',
                'isBalanceFrozen': false,
                'transactionCount': 3,
                'totalDebit': '200.0000',
                'totalCredit': '50.0000',
                'lastTransactionAt': '2026-01-01T10:00:00.000Z',
              },
            ];
          }),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          locale: const Locale('ar'),
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [Locale('en'), Locale('ar')],
          theme: AppTheme.light(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Exactly one aggregated row per customer, not one per ledger movement.
    expect(find.text('أحمد'), findsOneWidget);
    expect(find.text('CUST-0001'), findsOneWidget);
    expect(find.text('777000111'), findsOneWidget);
    expect(find.text('200.00'), findsOneWidget);
    expect(find.text('50.00'), findsOneWidget);
    expect(find.text('150.00'), findsOneWidget);
    // Portfolio-level KPI cards aggregate the loaded rows.
    expect(find.text('إجمالي الديون'), findsOneWidget);
    expect(find.text('إجمالي المدفوعات'), findsOneWidget);
    expect(find.text('صافي الحركة'), findsOneWidget);
    expect(find.text('إجمالي الحركات'), findsOneWidget);
    expect(find.text('200.00 ر.ي'), findsOneWidget);
    expect(find.text('50.00 ر.ي'), findsOneWidget);
    expect(find.text('150.00 ر.ي'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('kpi-total-movements')),
        matching: find.text('3'),
      ),
      findsOneWidget,
    );
    // A value-equal search key must not recreate the provider on every rebuild.
    expect(calls, 1);

    // Tapping the row navigates to the customer profile.
    await tester.tap(find.text('أحمد'));
    await tester.pumpAndSettle();
    expect(find.text('profile:cust-1'), findsOneWidget);
  });

  testWidgets('CustomerTransactionsScreen filters live as the user types and updates KPIs',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          customerTransactionSummaryProvider.overrideWith((ref, search) async => [
                {
                  'id': 'cust-1',
                  'code': 'CUST-0001',
                  'name': 'أحمد',
                  'phone': '777000111',
                  'balance': '150.0000',
                  'creditLimit': '500.0000',
                  'isBalanceFrozen': false,
                  'transactionCount': 3,
                  'totalDebit': '200.0000',
                  'totalCredit': '50.0000',
                  'lastTransactionAt': '2026-01-01T10:00:00.000Z',
                },
                {
                  'id': 'cust-2',
                  'code': 'CUST-0002',
                  'name': 'سالم',
                  'phone': '777000222',
                  'balance': '100.0000',
                  'creditLimit': '500.0000',
                  'isBalanceFrozen': false,
                  'transactionCount': 1,
                  'totalDebit': '100.0000',
                  'totalCredit': '0',
                  'lastTransactionAt': '2026-01-02T10:00:00.000Z',
                },
              ]),
        ],
        child: MaterialApp(
          locale: const Locale('ar'),
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [Locale('en'), Locale('ar')],
          theme: AppTheme.light(),
          home: const Scaffold(body: CustomerTransactionsScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Both customers and the grand totals are shown initially.
    expect(find.text('أحمد'), findsOneWidget);
    expect(find.text('سالم'), findsOneWidget);
    expect(find.text('300.00 ر.ي'), findsOneWidget); // total debts
    expect(find.text('50.00 ر.ي'), findsOneWidget); // total payments
    expect(find.text('250.00 ر.ي'), findsOneWidget); // net movement

    // Typing filters immediately — no Enter or Search button required.
    await tester.enterText(find.byKey(const Key('customer-summary-search')), 'سالم');
    await tester.pumpAndSettle();

    expect(find.text('سالم'), findsNWidgets(2)); // search field + table cell
    expect(find.text('أحمد'), findsNothing);
    expect(find.text('CUST-0001'), findsNothing);
    expect(find.text('CUST-0002'), findsOneWidget);
    expect(find.text('100.00 ر.ي'), findsNWidgets(2)); // debt + net for سالم
    expect(find.text('0.00 ر.ي'), findsOneWidget); // payments
    expect(
      find.descendant(
        of: find.byKey(const Key('kpi-total-movements')),
        matching: find.text('1'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('CustomerTransactionsScreen exposes row procedures menu', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final router = GoRouter(
      initialLocation: '/customer-transactions',
      routes: [
        GoRoute(
          path: '/customer-transactions',
          builder: (_, __) => const Scaffold(body: CustomerTransactionsScreen()),
        ),
        GoRoute(
          path: '/customers/:id',
          builder: (_, state) => Scaffold(
            body: Text('profile:${state.pathParameters['id']}'),
          ),
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          customerTransactionSummaryProvider.overrideWith((ref, search) async => [
                {
                  'id': 'cust-1',
                  'code': 'CUST-0001',
                  'name': 'أحمد',
                  'phone': '777000111',
                  'balance': '150.0000',
                  'creditLimit': '500.0000',
                  'isBalanceFrozen': false,
                  'transactionCount': 3,
                  'totalDebit': '200.0000',
                  'totalCredit': '50.0000',
                  'lastTransactionAt': '2026-01-01T10:00:00.000Z',
                },
              ]),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          locale: const Locale('ar'),
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [Locale('en'), Locale('ar')],
          theme: AppTheme.light(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Each row exposes the full customer procedures menu.
    await tester.tap(find.byKey(const Key('tx-actions-cust-1')));
    await tester.pumpAndSettle();
    expect(find.text('عرض الملف'), findsOneWidget);
    expect(find.text('تعديل'), findsOneWidget);
    expect(find.text('تجميد الرصيد'), findsOneWidget);
    expect(find.text('تصفية الحساب'), findsOneWidget);
    expect(find.text('حذف'), findsOneWidget);

    // Choosing "عرض الملف" opens the customer profile.
    await tester.tap(find.text('عرض الملف'));
    await tester.pumpAndSettle();
    expect(find.text('profile:cust-1'), findsOneWidget);
  });

  testWidgets('CustomerProfileScreen renders identity, KPIs, and ledger rows', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          customerLedgerProvider.overrideWith((ref, id) async => {
                'id': id,
                'name': 'هيثم',
                'code': 'CUST-0001',
                'phone': '777296855',
                'balance': '3200.0000',
                'creditLimit': '10000.0000',
                'loyaltyPoints': '0',
                'isBalanceFrozen': false,
                'transactions': [
                  {
                    'id': 'tx-1',
                    'createdAt': '2026-12-10T16:14:36.699Z',
                    'type': 'SALE_CREDIT',
                    'amount': '3500.0000',
                    'balanceAfter': '3500.0000',
                    'referenceType': 'MANUAL_ENTRY',
                    'referenceId': 'abcdef12-3456',
                    'notes': 'دين افتتاحي',
                  },
                ],
              }),
        ],
        child: MaterialApp(
          locale: const Locale('ar'),
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [Locale('en'), Locale('ar')],
          theme: AppTheme.light(),
          home: const Scaffold(body: CustomerProfileScreen(customerId: 'cust-1')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('هيثم'), findsOneWidget);
    expect(find.text('CUST-0001 · 777296855'), findsOneWidget);
    expect(find.text('3200.00'), findsOneWidget);
    expect(find.text('الرصيد المستحق'), findsOneWidget);
    expect(find.text('حد الائتمان'), findsOneWidget);
    expect(find.text('دين افتتاحي'), findsOneWidget);
    expect(find.text('170.00'), findsNothing);

    // The header exposes customer edit and delete actions.
    await tester.tap(find.byKey(const Key('profile-actions')));
    await tester.pumpAndSettle();
    expect(find.text('تعديل'), findsOneWidget);
    expect(find.text('حذف'), findsOneWidget);

    // Dismiss the header menu, then open the per-ledger-row procedures.
    await tester.tapAt(const Offset(8, 8));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ledger-actions-tx-1')));
    await tester.pumpAndSettle();
    expect(find.text('التفاصيل'), findsOneWidget);
    expect(find.text('عكس الحركة'), findsOneWidget);

    // The details action opens the audit modal for that movement.
    await tester.tap(find.text('التفاصيل'));
    await tester.pumpAndSettle();
    expect(find.text('تفاصيل الحركة'), findsOneWidget);
    expect(find.text('دين افتتاحي'), findsWidgets);
  });

  testWidgets('CustomerProfileScreen ledger action reverses a manual entry', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final adapter = _FakeHttpAdapter();
    final dio = Dio(BaseOptions(baseUrl: 'http://test/api/v1'))
      ..httpClientAdapter = adapter;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(dio),
          customerLedgerProvider.overrideWith((ref, id) async => {
                'id': id,
                'name': 'هيثم',
                'code': 'CUST-0001',
                'phone': '777296855',
                'balance': '3200.0000',
                'creditLimit': '10000.0000',
                'loyaltyPoints': '0',
                'isBalanceFrozen': false,
                'transactions': [
                  {
                    'id': 'tx-1',
                    'createdAt': '2026-12-10T16:14:36.699Z',
                    'type': 'SALE_CREDIT',
                    'amount': '3500.0000',
                    'balanceAfter': '3500.0000',
                    'referenceType': 'MANUAL_ENTRY',
                    'notes': 'دين افتتاحي',
                  },
                  {
                    'id': 'tx-2',
                    'createdAt': '2026-12-10T17:14:36.699Z',
                    'type': 'CUSTOMER_PAYMENT',
                    'amount': '-300.0000',
                    'balanceAfter': '3200.0000',
                    'referenceType': 'CUSTOMER_PAYMENT',
                    'notes': 'سداد',
                  },
                ],
              }),
          customerTransactionSummaryProvider.overrideWith((ref, search) async {
            return <Map<String, dynamic>>[];
          }),
          customersDirectoryProvider.overrideWith((ref) async => const []),
        ],
        child: MaterialApp(
          locale: const Locale('ar'),
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [Locale('en'), Locale('ar')],
          theme: AppTheme.light(),
          home: const Scaffold(body: CustomerProfileScreen(customerId: 'cust-1')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Manual entries expose the reverse action.
    await tester.tap(find.byKey(const Key('ledger-actions-tx-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('عكس الحركة'));
    await tester.pumpAndSettle();
    expect(find.text('عكس الحركة'), findsWidgets);

    // Confirm the reversal.
    await tester.tap(find.text('عكس').last);
    await tester.pumpAndSettle();

    expect(adapter.requests, hasLength(1));
    final request = adapter.requests.single;
    expect(request.method, 'DELETE');
    expect(request.path, '/customers/cust-1/transactions/tx-1');

    // System-generated rows are not reversible: only "التفاصيل" appears.
    await tester.tap(find.byKey(const Key('ledger-actions-tx-2')));
    await tester.pumpAndSettle();
    expect(find.text('التفاصيل'), findsOneWidget);
    expect(find.text('عكس الحركة'), findsNothing);
  });

  testWidgets('CustomerProfileScreen edit action submits PATCH', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final adapter = _FakeHttpAdapter();
    final dio = Dio(BaseOptions(baseUrl: 'http://test/api/v1'))
      ..httpClientAdapter = adapter;

    final router = GoRouter(
      initialLocation: '/customers/cust-1',
      routes: [
        GoRoute(
          path: '/customers/:id',
          builder: (_, state) =>
              Scaffold(body: CustomerProfileScreen(customerId: state.pathParameters['id']!)),
        ),
        GoRoute(
          path: '/customer-transactions',
          builder: (_, __) => const Scaffold(body: Text('transactions-page')),
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(dio),
          customerLedgerProvider.overrideWith((ref, id) async => {
                'id': id,
                'name': 'هيثم',
                'code': 'CUST-0001',
                'phone': '777296855',
                'balance': '3200.0000',
                'creditLimit': '10000.0000',
                'loyaltyPoints': '0',
                'isBalanceFrozen': false,
                'transactions': const <Map<String, dynamic>>[],
              }),
          customersDirectoryProvider.overrideWith((ref) async => [
                {'id': 'cust-1', 'name': 'هيثم', 'code': 'CUST-0001'},
              ]),
          customerTransactionSummaryProvider.overrideWith((ref, search) async {
            return <Map<String, dynamic>>[];
          }),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          locale: const Locale('ar'),
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [Locale('en'), Locale('ar')],
          theme: AppTheme.light(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('profile-actions')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تعديل'));
    await tester.pumpAndSettle();
    expect(find.text('تعديل العميل'), findsOneWidget);

    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('edit-name')),
        matching: find.byType(EditableText),
      ),
      'هيثم المحدث',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('edit-save')));
    await tester.pumpAndSettle();

    expect(adapter.requests, hasLength(1));
    final request = adapter.requests.single;
    expect(request.method, 'PATCH');
    expect(request.path, '/customers/cust-1');
    expect((request.data as Map<String, dynamic>)['name'], 'هيثم المحدث');
    expect(find.text('تعديل العميل'), findsNothing);
  });

  testWidgets('CustomerProfileScreen delete action submits DELETE and returns to list',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final adapter = _FakeHttpAdapter();
    final dio = Dio(BaseOptions(baseUrl: 'http://test/api/v1'))
      ..httpClientAdapter = adapter;

    final router = GoRouter(
      initialLocation: '/customers/cust-1',
      routes: [
        GoRoute(
          path: '/customers/:id',
          builder: (_, state) =>
              Scaffold(body: CustomerProfileScreen(customerId: state.pathParameters['id']!)),
        ),
        GoRoute(
          path: '/customer-transactions',
          builder: (_, __) => const Scaffold(body: Text('transactions-page')),
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(dio),
          customerLedgerProvider.overrideWith((ref, id) async => {
                'id': id,
                'name': 'هيثم',
                'code': 'CUST-0001',
                'phone': '777296855',
                'balance': '3200.0000',
                'creditLimit': '10000.0000',
                'loyaltyPoints': '0',
                'isBalanceFrozen': false,
                'transactions': const <Map<String, dynamic>>[],
              }),
          customersDirectoryProvider.overrideWith((ref) async => [
                {'id': 'cust-1', 'name': 'هيثم', 'code': 'CUST-0001'},
              ]),
          customerTransactionSummaryProvider.overrideWith((ref, search) async {
            return <Map<String, dynamic>>[];
          }),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          locale: const Locale('ar'),
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [Locale('en'), Locale('ar')],
          theme: AppTheme.light(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('profile-actions')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حذف'));
    await tester.pumpAndSettle();

    // Confirmation dialog, then the danger confirm button.
    expect(find.text('حذف العميل'), findsOneWidget);
    await tester.tap(find.text('حذف').last);
    await tester.pumpAndSettle();

    expect(adapter.requests, hasLength(1));
    final request = adapter.requests.single;
    expect(request.method, 'DELETE');
    expect(request.path, '/customers/cust-1');
    expect(find.text('transactions-page'), findsOneWidget);
  });

  testWidgets('Add Transaction dialog posts a manual ledger entry', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final adapter = _FakeHttpAdapter();
    final dio = Dio(BaseOptions(baseUrl: 'http://test/api/v1'))
      ..httpClientAdapter = adapter;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(dio),
          customerTransactionSummaryProvider.overrideWith((ref, search) async {
            return <Map<String, dynamic>>[];
          }),
          customersDirectoryProvider.overrideWith((ref) async => [
                {
                  'id': 'cust-1',
                  'name': 'أحمد',
                  'code': 'CUST-0001',
                  'balance': '100.0000',
                  'isBalanceFrozen': false,
                },
              ]),
        ],
        child: MaterialApp(
          locale: const Locale('ar'),
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [Locale('en'), Locale('ar')],
          theme: AppTheme.light(),
          home: const Scaffold(body: CustomerTransactionsScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Open the dialog from the page header
    await tester.tap(find.text('إضافة حركة'));
    await tester.pumpAndSettle();
    expect(find.text('حركة جديدة'), findsOneWidget);

    // Pick the customer from the directory-backed dropdown
    await tester.tap(find.descendant(
      of: find.byKey(const Key('tx-customer')),
      matching: find.byType(DropdownButton<String>),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('أحمد · CUST-0001').last);
    await tester.pumpAndSettle();

    // The payment/debt toggle sits side by side under the customer picker
    expect(find.text('تسجيل دفعة'), findsOneWidget);
    expect(find.text('تسجيل دين'), findsOneWidget);
    expect(find.byKey(const Key('tx-reference')), findsNothing);

    // Switch to a debt entry, then enter the amount and save
    await tester.tap(find.text('تسجيل دين'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(of: find.byKey(const Key('tx-amount')), matching: find.byType(EditableText)),
      '25',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();

    expect(adapter.requests, hasLength(1));
    final request = adapter.requests.single;
    expect(request.method, 'POST');
    expect(request.path, '/customers/transactions');
    final posted = request.data as Map<String, dynamic>;
    expect(posted['customerId'], 'cust-1');
    expect(posted['type'], 'SALE_CREDIT');
    expect(posted['amount'], '25.0000');
    expect(posted.containsKey('referenceNo'), isFalse);
    // Dialog closes on success
    expect(find.text('حركة جديدة'), findsNothing);
  });
}
