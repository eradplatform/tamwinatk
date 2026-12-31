import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_erp/core/providers/workspace_provider.dart';
import 'package:grocery_erp/core/widgets/erp_shell.dart';
import 'package:grocery_erp/features/auth/presentation/auth_provider.dart';
import 'package:grocery_erp/features/auth/presentation/login_screen.dart';
import 'package:grocery_erp/features/auth/presentation/register_screen.dart';
import 'package:grocery_erp/features/licensing/presentation/pending_approval_screen.dart';

class _TestAuthNotifier extends AuthNotifier {
  @override
  AuthState build() => const AuthState(
        accessToken: 'test-token',
        username: 'owner',
        fullName: 'Store Owner',
        roleCode: 'OWNER',
        role: 'Owner',
        permissions: ['pos.checkout', 'products.read', 'inventory.read'],
      );
}

class _PendingPhoneTestAuth extends AuthNotifier {
  @override
  AuthState build() => const AuthState(
        accessToken: 'pending-tok',
        username: 'newowner@example.com',
        fullName: 'New Owner',
        roleCode: 'PENDING_APPROVAL',
        role: 'PendingOwner',
      );
}

void main() {
  testWidgets('LoginScreen uses unified full-height phone layout on desktop width',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: LoginScreen()),
      ),
    );
    await tester.pump();

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.text('Sign In'), findsOneWidget);
    expect(find.text('Activate Device (Offline License)'), findsOneWidget);
  });

  testWidgets('RegisterScreen renders cleanly on desktop width without overflow',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: RegisterScreen()),
      ),
    );
    await tester.pump();

    expect(find.byType(RegisterScreen), findsOneWidget);
    expect(find.text('Phone Number'), findsOneWidget);
    await tester.tap(find.text('Sign up'));
    await tester.pumpAndSettle();
    expect(find.text('Phone number is required'), findsOneWidget);
  });

  testWidgets('PendingApprovalScreen prompts for phone when missing after Google login',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(_PendingPhoneTestAuth.new),
        ],
        child: const MaterialApp(home: PendingApprovalScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Save Phone Number'), findsOneWidget);
    expect(find.text('Phone Number *'), findsOneWidget);
  });

  testWidgets('ErpShell shows phone drawer and curved AI bottom bar on wide screens',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(_TestAuthNotifier.new),
          workspaceInfoProvider.overrideWith(
            (ref) async => const WorkspaceInfo(
              companyId: 'comp-1',
              companyName: 'Tamwinatak Store',
              companyNameAr: 'تمويناتك',
              branches: [
                BranchOption(
                  id: 'b-1',
                  code: 'MAIN',
                  name: 'Main',
                  nameAr: 'الرئيسي',
                  isMain: true,
                ),
              ],
            ),
          ),
          tenantInfoProvider.overrideWith(
            (ref) async => const TenantSummary(
              id: 'tenant-1',
              slug: 'tamwinatak',
              name: 'Tamwinatak',
            ),
          ),
          notificationsProvider.overrideWith((ref) async => const []),
        ],
        child: const MaterialApp(
          home: ErpShell(
            currentLocation: '/dashboard',
            child: Center(child: Text('Body Content')),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Hamburger menu opens the phone drawer on all screen sizes
    expect(find.byIcon(Icons.menu), findsOneWidget);
    // Floating center AI assistant button from curved bottom bar is visible
    expect(find.byIcon(Icons.auto_awesome), findsOneWidget);
    expect(find.text('Body Content'), findsOneWidget);
  });
}
