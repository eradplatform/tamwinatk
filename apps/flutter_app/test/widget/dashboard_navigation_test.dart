import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:grocery_erp/core/providers/workspace_provider.dart';
import 'package:grocery_erp/core/theme/app_theme.dart';
import 'package:grocery_erp/features/dashboard/presentation/dashboard_provider.dart';
import 'package:grocery_erp/features/dashboard/presentation/dashboard_screen.dart';

GoRouter _buildRouter() => GoRouter(
      initialLocation: '/dashboard',
      routes: [
        GoRoute(path: '/dashboard', builder: (_, __) => const Scaffold(body: DashboardScreen())),
        GoRoute(path: '/sales', builder: (_, __) => const Scaffold(body: Text('Sales Page'))),
        GoRoute(path: '/products', builder: (_, __) => const Scaffold(body: Text('Products Page'))),
        GoRoute(path: '/inventory', builder: (_, __) => const Scaffold(body: Text('Inventory Page'))),
        GoRoute(path: '/expiration', builder: (_, __) => const Scaffold(body: Text('Expiration Page'))),
        GoRoute(path: '/financial-reports', builder: (_, __) => const Scaffold(body: Text('Finance Page'))),
        GoRoute(path: '/reports', builder: (_, __) => const Scaffold(body: Text('Reports Page'))),
        GoRoute(path: '/categories', builder: (_, __) => const Scaffold(body: Text('Categories Page'))),
        GoRoute(path: '/employees', builder: (_, __) => const Scaffold(body: Text('Employees Page'))),
        GoRoute(path: '/branches', builder: (_, __) => const Scaffold(body: Text('Branches Page'))),
        GoRoute(path: '/customers', builder: (_, __) => const Scaffold(body: Text('Customers Page'))),
        GoRoute(path: '/cash-management', builder: (_, __) => const Scaffold(body: Text('Cash Management Page'))),
        GoRoute(path: '/pos', builder: (_, __) => const Scaffold(body: Text('POS Page'))),
      ],
    );

Map<String, dynamic> _mockAnalytics() => <String, dynamic>{
      'kpis': {
        'totalRevenue': {'value': '4500.00', 'previousValue': '3800.00', 'changePercent': 18.4},
        'netProfit': {'value': '1200.00', 'previousValue': '950.00', 'changePercent': 26.3},
        'totalSales': {'value': '142', 'previousValue': '120', 'changePercent': 18.3},
        'averageOrderValue': {'value': '31.69', 'previousValue': '31.66', 'changePercent': 0.1},
        'grossProfitMargin': {'value': '28.5', 'previousValue': '26.0', 'changePercent': 2.5},
        'totalProducts': {'value': '840', 'previousValue': '810', 'changePercent': 3.7},
        'lowStockProducts': {'value': '6', 'previousValue': '9', 'changePercent': -33.3},
        'expiringProducts': {'value': '3', 'previousValue': '4', 'changePercent': -25.0},
        'outstandingCustomerDebts': {'value': '320.00', 'previousValue': '400.00', 'changePercent': -20.0},
        'openCashSessions': {'value': '2', 'previousValue': '2', 'changePercent': 0.0},
      },
      'revenueSeries': [
        {'date': '2026-12-07', 'revenue': 1500, 'previousRevenue': 1200},
        {'date': '2026-12-08', 'revenue': 3000, 'previousRevenue': 2600},
      ],
      'salesByPaymentMethod': [
        {'method': 'CASH', 'amount': 3000},
        {'method': 'CARD', 'amount': 1500},
      ],
      'salesByCashier': [],
      'topProducts': [],
      'leastProducts': [],
      'categoryPerformance': [],
      'inventoryAnalytics': {'lowStockItems': [], 'expiringBatches': []},
      'financialSummary': {'revenue': '4500', 'cogs': '3100', 'expenses': '200', 'netProfit': '1200'},
      'branchPerformance': [],
    };

Future<GoRouter> _pumpDashboard(
  WidgetTester tester, {
  required Size size,
  Locale locale = const Locale('en'),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final router = _buildRouter();
  final analytics = _mockAnalytics();

  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        workspaceInfoProvider.overrideWith(
          (ref) async => const WorkspaceInfo(
            companyId: 'c-1',
            companyName: 'Universal Grocery Co.',
            branches: [],
          ),
        ),
        dashboardAnalyticsProvider.overrideWith((ref) async => analytics),
      ],
      child: MaterialApp.router(
        locale: locale,
        theme: AppTheme.light(),
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: const [Locale('en'), Locale('ar')],
        routerConfig: router,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return router;
}

void main() {
  testWidgets('DashboardScreen renders 2-column KPI/analytics cards and navigates on tap',
      (tester) async {
    final router = await _pumpDashboard(tester, size: const Size(1280, 900));

    // Verify 2-column KPI grid layout: Total Revenue & Net Profit sit on row 1; Total Sales sits on row 2
    final revTop = tester.getTopLeft(find.text('Total Revenue').first).dy;
    final profitTop = tester.getTopLeft(find.text('Net Profit').first).dy;
    final salesTop = tester.getTopLeft(find.text('Total Sales').first).dy;
    expect((revTop - profitTop).abs(), lessThan(4.0));
    expect(salesTop, greaterThan(revTop + 40));

    // Verify tapping KPI card navigates to /products
    await tester.ensureVisible(find.text('Total Products'));
    await tester.tap(find.text('Total Products'));
    await tester.pumpAndSettle();
    expect(find.text('Products Page'), findsOneWidget);

    // Return to /dashboard and tap analytical link card -> /sales
    router.go('/dashboard');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('View Sales').first);
    await tester.tap(find.text('View Sales').first);
    await tester.pumpAndSettle();
    expect(find.text('Sales Page'), findsOneWidget);
  });

  testWidgets('DashboardScreen renders 2-column KPI cards on phone LTR (375x812) without overflow',
      (tester) async {
    await _pumpDashboard(tester, size: const Size(375, 812));

    final revTop = tester.getTopLeft(find.text('Total Revenue').first).dy;
    final profitTop = tester.getTopLeft(find.text('Net Profit').first).dy;
    final salesTop = tester.getTopLeft(find.text('Total Sales').first).dy;
    expect((revTop - profitTop).abs(), lessThan(4.0));
    expect(salesTop, greaterThan(revTop + 40));

    await tester.ensureVisible(find.text('Total Products'));
    await tester.tap(find.text('Total Products'));
    await tester.pumpAndSettle();
    expect(find.text('Products Page'), findsOneWidget);
  });

  testWidgets('DashboardScreen renders 2-column KPI cards on phone Arabic RTL (375x812) without overflow',
      (tester) async {
    await _pumpDashboard(
      tester,
      size: const Size(375, 812),
      locale: const Locale('ar'),
    );

    final revTop = tester.getTopLeft(find.text('إجمالي الإيرادات').first).dy;
    final profitTop = tester.getTopLeft(find.text('صافي الربح').first).dy;
    final salesTop = tester.getTopLeft(find.text('إجمالي المبيعات').first).dy;
    expect((revTop - profitTop).abs(), lessThan(4.0));
    expect(salesTop, greaterThan(revTop + 40));
  });
}
