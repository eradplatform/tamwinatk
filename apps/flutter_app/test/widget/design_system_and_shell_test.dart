import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_erp/core/design_system/design_system.dart';
import 'package:grocery_erp/core/providers/workspace_provider.dart';
import 'package:grocery_erp/core/theme/app_theme.dart';
import 'package:grocery_erp/core/theme/theme_provider.dart';
import 'package:grocery_erp/core/widgets/erp_shell.dart';
import 'package:grocery_erp/features/auth/presentation/auth_provider.dart';
import 'package:grocery_erp/features/auth/presentation/change_password_screen.dart';
import 'package:grocery_erp/features/auth/presentation/login_screen.dart';

class _TestAuthNotifier extends AuthNotifier {
  final AuthState initial;
  _TestAuthNotifier(this.initial);

  @override
  AuthState build() => initial;
}

Widget _wrapApp(
  Widget child, {
  AuthState authState = const AuthState(
    accessToken: 'test-token',
    tenantId: 'tenant-1',
    username: 'admin',
    fullName: 'System Admin',
    role: 'SuperAdmin',
    roleCode: 'SUPER_ADMIN',
    permissions: ['*'],
    entitlements: {
      'multiWarehouse': true,
      'doubleEntryGl': true,
      'stocktaking': true,
    },
  ),
  String planCode = 'ENTERPRISE',
}) {
  return ProviderScope(
    key: UniqueKey(),
    overrides: [
      authProvider.overrideWith(() => _TestAuthNotifier(authState)),
      workspaceInfoProvider.overrideWith(
        (ref) async => const WorkspaceInfo(
          companyId: 'comp-1',
          companyName: 'Universal Grocery Co.',
          companyNameAr: 'شركة البقالة العالمية',
          branches: [
            BranchOption(id: 'b-1', code: 'MAIN', name: 'Main Branch', nameAr: 'الفرع الرئيسي', isMain: true),
          ],
        ),
      ),
      tenantInfoProvider.overrideWith(
        (ref) async => TenantSummary(
          id: 'tenant-1',
          slug: 'universal',
          name: 'Universal Grocery Platform',
          plan: PlanOption(
            id: 'p-1',
            code: planCode,
            name: planCode,
            maxCompanies: 1,
            maxBranches: 5,
            maxWarehouses: 10,
            maxUsers: 25,
            maxPosDevices: 10,
            monthlyPrice: '149.00',
            annualPrice: '1490.00',
          ),
        ),
      ),
      notificationsProvider.overrideWith((ref) async => const []),
      localeProvider.overrideWith((ref) => const Locale('en')),
    ],
    child: Consumer(
      builder: (context, ref, _) {
        final locale = ref.watch(localeProvider);
        final themeMode = ref.watch(themeModeProvider);
        return MaterialApp(
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: themeMode,
          locale: locale,
          supportedLocales: const [Locale('en'), Locale('ar')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: child,
        );
      },
    ),
  );
}

void main() {
  testWidgets('Design system primitives render, filter data tables, and open dialogs/drawers/toasts',
      (tester) async {
    int clicks = 0;
    String? dropdownVal = 'PCS';

    await tester.pumpWidget(
      _wrapApp(
        Scaffold(
          body: Builder(
            builder: (context) => SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ErpButton(
                    label: 'Save Item',
                    icon: Icons.save,
                    onPressed: () => clicks++,
                  ),
                  const SizedBox(height: 8),
                  const ErpButton(
                    label: 'LoadingBtn',
                    isLoading: true,
                    onPressed: null,
                  ),
                  const SizedBox(height: 8),
                  const ErpTextField(label: 'SKU', hintText: 'SKU-001'),
                  const SizedBox(height: 8),
                  ErpDropdown<String>(
                    label: 'Unit',
                    value: dropdownVal,
                    items: const [
                      DropdownMenuItem(value: 'PCS', child: Text('Piece')),
                      DropdownMenuItem(value: 'BOX', child: Text('Box')),
                    ],
                    onChanged: (v) => dropdownVal = v,
                  ),
                  const SizedBox(height: 8),
                  const ErpKpiCard(
                    label: 'Revenue',
                    value: '\$1,250.00',
                    icon: Icons.attach_money,
                    deltaText: '+12%',
                    deltaTone: ErpBadgeTone.success,
                  ),
                  const SizedBox(height: 8),
                  ErpDataTable<String>(
                    rows: const ['Apple', 'Banana', 'Carrot'],
                    searchHint: 'Filter produce...',
                    searchFilter: (row, q) => row.toLowerCase().contains(q),
                    columns: [
                      ErpColumn(label: 'Product', cellBuilder: (r) => Text(r)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const ErpEmptyState(title: 'Nothing here'),
                  ErpErrorState(title: 'Oops', message: 'Network failed', onRetry: () {}),
                  const SizedBox(height: 8),
                  ErpButton(
                    label: 'Open Dialog',
                    onPressed: () => showErpDialog<void>(
                      context: context,
                      title: 'Inspect Item',
                      builder: (_) => const Text('Dialog Body'),
                    ),
                  ),
                  ErpButton(
                    label: 'Open Drawer',
                    onPressed: () => showErpSideDrawer<void>(
                      context: context,
                      title: 'Side Inspector',
                      builder: (_) => const Text('Drawer Body'),
                    ),
                  ),
                  ErpButton(
                    label: 'Show Toast',
                    onPressed: () => ErpToast.show(context, 'Saved!', tone: ErpBadgeTone.success),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text('Save Item'), findsOneWidget);
    expect(find.text('\$1,250.00'), findsOneWidget);
    expect(find.text('Apple'), findsOneWidget);
    expect(find.text('Banana'), findsOneWidget);

    await tester.tap(find.text('Save Item'));
    expect(clicks, 1);

    // Search filter inside ErpDataTable
    await tester.enterText(find.widgetWithText(TextField, 'Filter produce...'), 'ban');
    await tester.pump();
    expect(find.text('Banana'), findsOneWidget);
    expect(find.text('Apple'), findsNothing);

    // Dialog open & close (pump fixed durations since LoadingBtn renders an active CircularProgressIndicator)
    await tester.ensureVisible(find.text('Open Dialog'));
    await tester.tap(find.text('Open Dialog'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Dialog Body'), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Side Drawer open & close
    await tester.ensureVisible(find.text('Open Drawer'));
    await tester.tap(find.text('Open Drawer'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Drawer Body'), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Toast notification
    await tester.ensureVisible(find.text('Show Toast'));
    await tester.tap(find.text('Show Toast'));
    await tester.pump();
    expect(find.text('Saved!'), findsOneWidget);
  });

  testWidgets('ErpDataTable stretches to fill the full available width', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _wrapApp(
        Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: ErpDataTable<String>(
              rows: const ['CUST-0001', 'CUST-0002'],
              columns: [
                ErpColumn(label: 'Code', cellBuilder: (r) => Text(r)),
                ErpColumn(label: 'Customer', cellBuilder: (r) => Text('Customer $r')),
                ErpColumn(label: 'Phone', cellBuilder: (r) => const Text('777000111')),
                ErpColumn(label: 'Credit Limit', numeric: true, cellBuilder: (r) => const Text('10000.00')),
                ErpColumn(label: 'Balance', numeric: true, cellBuilder: (r) => const Text('0.00')),
                ErpColumn(label: 'Actions', cellBuilder: (r) => const Icon(Icons.more_vert)),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final cardWidth = tester.getSize(find.byType(ErpCard)).width;
    final tableWidth = tester.getSize(find.byType(DataTable)).width;
    // The card draws a 1px border on each side, so allow a small delta.
    expect(tableWidth, moreOrLessEquals(cardWidth, epsilon: 4.0));
  });

  testWidgets('ErpShell enforces RBAC + plan entitlements, toggles sidebar, and switches EN/AR + Dark mode',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    // 1. Cashier should see POS but NOT Roles or Audit Logs
    await tester.pumpWidget(
      _wrapApp(
        const ErpShell(currentLocation: '/pos', child: Center(child: Text('POS View'))),
        authState: const AuthState(
          accessToken: 'tok',
          tenantId: 'tenant-1',
          username: 'cashier1',
          fullName: 'Omar Cashier',
          role: 'Cashier',
          roleCode: 'CASHIER',
          permissions: ['pos.checkout', 'products.read'],
          entitlements: {'multiWarehouse': true, 'doubleEntryGl': true, 'stocktaking': true},
        ),
      ),
    );
    await tester.pumpAndSettle();
    // Open the unified phone-style slide-out drawer
    await tester.tap(find.byTooltip('Menu'));
    await tester.pumpAndSettle();
    expect(find.text('POS'), findsOneWidget);
    expect(find.text('Roles & Permissions'), findsNothing);
    expect(find.text('Audit Logs'), findsNothing);

    // 2. SuperAdmin on STARTER hides entitlement-gated items (Journal Entries, Stocktaking, Stock Transfers)
    await tester.pumpWidget(
      _wrapApp(
        const ErpShell(currentLocation: '/dashboard', child: Center(child: Text('Dashboard'))),
        authState: const AuthState(
          accessToken: 'tok',
          tenantId: 'tenant-1',
          username: 'admin',
          fullName: 'Starter Owner',
          role: 'SuperAdmin',
          roleCode: 'SUPER_ADMIN',
          permissions: ['*'],
          entitlements: {
            'multiWarehouse': false,
            'doubleEntryGl': false,
            'stocktaking': false,
          },
        ),
        planCode: 'STARTER',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('STARTER'), findsOneWidget);
    await tester.tap(find.byTooltip('Menu'));
    await tester.pumpAndSettle();
    expect(find.text('Journal Entries'), findsNothing);
    expect(find.text('Stocktaking'), findsNothing);
    expect(find.text('Stock Transfers'), findsNothing);

    // Main menu & sub-menu accordion: tapping Customers expands Frozen Accounts
    expect(find.text('Frozen Accounts'), findsNothing);
    await tester.tap(find.text('Customers').first);
    await tester.pumpAndSettle();
    expect(find.text('Frozen Accounts'), findsOneWidget);

    // Close drawer cleanly before tapping top bar controls
    await tester.tapAt(const Offset(1200, 300));
    await tester.pumpAndSettle();

    // Switch EN -> AR (RTL)
    await tester.tap(find.text('عربي'));
    await tester.pumpAndSettle();
    expect(find.text('تمويناتك'), findsOneWidget);

    // Switch Light -> Dark
    await tester.tap(find.byTooltip('Toggle Theme'));
    await tester.pumpAndSettle();
  });

  testWidgets('LoginScreen & ChangePasswordScreen validate inputs cleanly', (tester) async {
    await tester.pumpWidget(
      _wrapApp(
        const LoginScreen(),
        authState: const AuthState(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Sign In'), findsOneWidget);
    expect(find.text('Forgot Password?'), findsOneWidget);
    expect(find.text('Remember me'), findsOneWidget);
    expect(find.text('Sign up'), findsOneWidget);

    // ChangePasswordScreen mismatch validation
    await tester.pumpWidget(
      _wrapApp(
        const ChangePasswordScreen(),
        authState: const AuthState(
          accessToken: 'tok',
          mustChangePassword: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'OldPass@123');
    await tester.enterText(fields.at(1), 'NewPass@1234');
    await tester.enterText(fields.at(2), 'DifferentPass@999');
    await tester.tap(find.widgetWithText(FilledButton, 'Change Password'));
    await tester.pump();
    expect(find.text('New passwords do not match.'), findsOneWidget);
  });
}
