import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_erp/core/providers/workspace_provider.dart';
import 'package:grocery_erp/core/widgets/erp_shell.dart';
import 'package:grocery_erp/features/auth/data/auth_session_storage.dart';

void main() {
  test('Auth session storage persists and clears cleanly on IO platforms', () {
    clearStoredAuthJson();
    expect(readStoredAuthJson(), isNull);
    saveStoredAuthJson('{"accessToken":"tok_123","tenantId":"t1"}');
    expect(readStoredAuthJson(), '{"accessToken":"tok_123","tenantId":"t1"}');
    clearStoredAuthJson();
    expect(readStoredAuthJson(), isNull);
  });

  testWidgets('Mobile ErpShell (360px) exposes every desktop header control with zero overflow',
      (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    const sampleWorkspace = WorkspaceInfo(
      companyId: 'co-1',
      companyName: 'Tamwinatk Market',
      companyNameAr: 'سوبر ماركت تمويناتك',
      currency: 'YER',
      branches: [
        BranchOption(id: 'br-1', code: 'MAIN', name: 'Main Branch', nameAr: 'الفرع الرئيسي', isMain: true),
        BranchOption(id: 'br-2', code: 'B2', name: 'North Branch', nameAr: 'فرع الشمال'),
      ],
    );

    const sampleTenant = TenantSummary(
      id: 't-1',
      slug: 'tamwinatk',
      name: 'Tamwinatk',
      plan: PlanOption(
        id: 'plan-1',
        code: 'PRO',
        name: 'Pro',
        maxCompanies: 5,
        maxBranches: 10,
        maxWarehouses: 10,
        maxUsers: 50,
        maxPosDevices: 20,
        monthlyPrice: '0',
        annualPrice: '0',
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          workspaceInfoProvider.overrideWith((ref) async => sampleWorkspace),
          tenantInfoProvider.overrideWith((ref) async => sampleTenant),
          notificationsProvider.overrideWith((ref) async => <Map<String, dynamic>>[]),
        ],
        child: const MaterialApp(
          locale: Locale('ar'),
          supportedLocales: [Locale('ar'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: ErpShell(
            currentLocation: '/dashboard',
            child: Center(child: Text('Body')),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Every desktop shell capability must be present on mobile:
    expect(find.byIcon(Icons.menu), findsOneWidget);
    expect(find.byIcon(Icons.search_rounded), findsOneWidget);
    expect(find.byIcon(Icons.bolt_rounded), findsOneWidget);
    expect(find.byIcon(Icons.notifications_none_outlined), findsOneWidget);
    expect(find.byIcon(Icons.palette_outlined), findsOneWidget);
    expect(find.byType(DropdownButton<String?>), findsOneWidget);
    expect(find.text('PRO'), findsOneWidget);

    // Tapping global search opens Command Palette dialog on mobile too.
    await tester.tap(find.byIcon(Icons.search_rounded));
    await tester.pumpAndSettle();
    expect(find.text('لوحة الأوامر والبحث الشامل'), findsOneWidget);
  });
}
