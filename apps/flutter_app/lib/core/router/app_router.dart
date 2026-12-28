import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../features/accounting/presentation/accounting_screen.dart';
import '../../features/admin/presentation/users_roles_screen.dart';
import '../../features/ai_agent/presentation/ai_agent_screen.dart';
import '../../features/auth/presentation/auth_provider.dart';
import '../../features/auth/presentation/change_password_screen.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/auth/presentation/register_screen.dart';
import '../../features/customers/presentation/customer_profile_screen.dart';
import '../../features/customers/presentation/customer_transactions_screen.dart';
import '../../features/customers/presentation/customers_screen.dart';
import '../../features/dashboard/presentation/dashboard_screen.dart';
import '../../features/inventory/presentation/inventory_screen.dart';
import '../../features/inventory/presentation/stock_movements_screen.dart';
import '../../features/inventory/presentation/warehouses_screen.dart';
import '../../features/licensing/presentation/device_activation_screen.dart';
import '../../features/licensing/presentation/license_expired_screen.dart';
import '../../features/licensing/presentation/offline_account_setup_screen.dart';
import '../../features/licensing/presentation/pending_approval_screen.dart';
import '../../features/organization/presentation/branches_screen.dart';
import '../../features/platform_admin/presentation/platform_admins_screen.dart';
import '../../features/platform_admin/presentation/platform_customers_screen.dart';
import '../../features/platform_admin/presentation/platform_dashboard_screen.dart';
import '../../features/platform_admin/presentation/platform_devices_licenses_screen.dart';
import '../../features/platform_admin/presentation/platform_payments_screen.dart';
import '../../features/platform_admin/presentation/platform_plans_screen.dart';
import '../../features/platform_admin/presentation/platform_registrations_screen.dart';
import '../../features/platform_admin/presentation/platform_settings_logs_screen.dart';
import '../../features/platform_admin/presentation/platform_subscriptions_screen.dart';
import '../../features/pos/presentation/pos_screen.dart';
import '../../features/products/presentation/categories_screen.dart';
import '../../features/products/presentation/products_screen.dart';
import '../../features/purchasing/presentation/purchasing_screen.dart';
import '../../features/reports/presentation/reports_screen.dart';
import '../../features/sales/presentation/sales_invoices_screen.dart';
import '../../features/sales/presentation/sales_screen.dart';
import '../../features/settings/presentation/settings_screen.dart';
import '../../features/settings/presentation/subscription_screen.dart';
import '../../features/sync_monitor/presentation/sync_monitor_screen.dart';
import '../design_system/design_system.dart';
import '../l10n/erp_strings.dart';
import '../network/dio_client.dart';
import '../widgets/erp_shell.dart';

/// Riverpod provider defining declarative GoRouter navigation routes with auth + forced
/// password change redirects and full coverage of all 8 ERP navigation sections.
final appRouterProvider = Provider<GoRouter>((ref) {
  final isAuthenticated = ref.watch(authProvider.select((s) => s.accessToken != null));
  final mustChangePassword = ref.watch(authProvider.select((s) => s.mustChangePassword));
  final needsOfflineSetup = ref.watch(authProvider.select((s) => s.needsOfflineSetup));
  final isPlatformAdmin = ref.watch(authProvider.select((s) => s.isPlatformAdmin));
  final roleCode = ref.watch(authProvider.select((s) => s.roleCode));

  return GoRouter(
    initialLocation: '/login',
    redirect: (context, state) {
      final path = state.uri.path;
      final onLogin = path == '/login';
      final onRegister = path == '/register';
      final onActivate = path == '/activate';
      final onLicenseExpired = path == '/license-expired';
      final onPendingApproval = path == '/pending-approval';
      final onChangePassword = path == '/change-password';
      final onOfflineSetup = path == '/offline-setup';

      if (!isAuthenticated && !onLogin && !onRegister && !onActivate && !onLicenseExpired && !onPendingApproval) {
        return '/login';
      }
      if (isAuthenticated && mustChangePassword && !onChangePassword) {
        return '/change-password';
      }
      if (isAuthenticated && roleCode == 'PENDING_APPROVAL' && !onPendingApproval && !onActivate) {
        return '/pending-approval';
      }
      if (isAuthenticated && roleCode == 'NEEDS_ACTIVATION' && !onActivate) {
        return '/activate';
      }
      if (isAuthenticated && needsOfflineSetup && !onOfflineSetup) {
        return '/offline-setup';
      }
      if (isAuthenticated && !needsOfflineSetup && onOfflineSetup) {
        return '/dashboard';
      }
      if (isAuthenticated && !mustChangePassword && (onLogin || onRegister)) {
        return isPlatformAdmin ? '/platform-admin/dashboard' : '/dashboard';
      }
      if (isAuthenticated && roleCode != 'PENDING_APPROVAL' && onPendingApproval) {
        if (isPlatformAdmin) return '/platform-admin/dashboard';
        if (roleCode == 'NEEDS_ACTIVATION') return '/activate';
        return '/dashboard';
      }
      if (path.startsWith('/platform-admin') && !isPlatformAdmin) {
        return '/dashboard';
      }
      if (isAuthenticated && !mustChangePassword && isPlatformAdmin && !path.startsWith('/platform-admin') && !onChangePassword) {
        return '/platform-admin/dashboard';
      }
      return null;
    },
    routes: [
      _smoothRoute('/login', () => const LoginScreen()),
      _smoothRoute('/register', () => const RegisterScreen()),
      _smoothRoute('/pending-approval', () => const PendingApprovalScreen()),
      _smoothRoute('/activate', () => const DeviceActivationScreen()),
      _smoothRoute('/offline-setup', () => const OfflineAccountSetupScreen()),
      _smoothRoute('/license-expired', () => const LicenseExpiredScreen()),
      _smoothRoute('/change-password', () => const ChangePasswordScreen()),
      ShellRoute(
        builder: (context, state, child) {
          return ErpShell(
            currentLocation: state.uri.path,
            child: child,
          );
        },
        routes: [
          // OVERVIEW
          _smoothRoute('/dashboard', () => const DashboardScreen()),
          _smoothRoute('/ai-agent', () => const AiAgentScreen()),

          // SALES
          _smoothRoute('/pos', () => const PosScreen()),
          _smoothRoute('/sales', () => const SalesScreen(initialIndex: 0)),
          _smoothRoute('/sales/invoices', () => const SalesInvoicesScreen()),
          _smoothRoute('/sales-returns', () => const SalesScreen(initialIndex: 1)),
          _smoothRoute('/customers', () => const CustomersScreen(initialIndex: 0)),
          _smoothRoute('/frozen-accounts', () => const CustomersScreen(frozenOnly: true)),
          _smoothRoute('/customer-transactions', () => const CustomerTransactionsScreen()),
          _smoothRoute('/customers/transactions', () => const CustomerTransactionsScreen()),
          _smoothParamRoute(
            '/customers/:id',
            (id) => CustomerProfileScreen(customerId: id),
          ),

          // INVENTORY
          _smoothRoute('/products', () => const ProductsScreen()),
          _smoothRoute('/categories', () => const CategoriesScreen()),
          _smoothRoute('/inventory', () => const InventoryScreen()),
          _smoothRoute('/stock-movements', () => const StockMovementsScreen()),
          _smoothRoute('/stock-transfers', () => const InventoryScreen(initialIndex: 2)),
          _smoothRoute('/stocktaking', () => const InventoryScreen(initialIndex: 3)),
          _smoothRoute('/expiration', () => const InventoryScreen(initialIndex: 4)),

          // PROCUREMENT
          _smoothRoute('/purchasing', () => const PurchasingScreen()),
          _smoothRoute('/purchase-orders', () => const PurchasingScreen()),
          _smoothRoute('/goods-receiving', () => const PurchasingScreen()),
          _smoothRoute('/purchase-returns', () => const PurchasingScreen(initialIndex: 1)),
          _smoothRoute('/suppliers', () => const PurchasingScreen(initialIndex: 2)),

          // FINANCE
          _smoothRoute('/accounting', () => const AccountingScreen(initialIndex: 0)),
          _smoothRoute('/chart-of-accounts', () => const AccountingScreen(initialIndex: 0)),
          _smoothRoute('/journal-entries', () => const AccountingScreen(initialIndex: 1)),
          _smoothRoute('/expenses', () => const AccountingScreen(initialIndex: 4)),
          _smoothRoute('/cash-management', () => const _ApiListScreen(title: 'Cash Registers', titleAr: 'الصناديق النقدية', endpoint: '/cash-registers')),
          _smoothRoute('/financial-reports', () => const AccountingScreen(initialIndex: 2)),

          // MANAGEMENT
          _smoothRoute('/branches', () => const BranchesScreen()),
          _smoothRoute('/warehouses', () => const WarehousesScreen()),
          _smoothRoute('/users', () => const UsersRolesScreen(initialIndex: 0)),
          _smoothRoute('/roles', () => const UsersRolesScreen(initialIndex: 1)),
          _smoothRoute('/reports', () => const ReportsScreen(initialIndex: 0)),
          _smoothRoute('/reports/sales', () => const ReportsScreen(initialIndex: 0)),
          _smoothRoute('/reports/purchases', () => const ReportsScreen(initialIndex: 1)),
          _smoothRoute('/reports/profit', () => const ReportsScreen(initialIndex: 2)),
          _smoothRoute('/reports/inventory', () => const ReportsScreen(initialIndex: 3)),
          _smoothRoute('/reports/customers', () => const ReportsScreen(initialIndex: 4)),
          _smoothRoute('/reports/suppliers', () => const ReportsScreen(initialIndex: 5)),
          _smoothRoute('/reports/expenses', () => const ReportsScreen(initialIndex: 6)),
          _smoothRoute('/reports/summary', () => const ReportsScreen(initialIndex: 7)),

          // SYSTEM
          _smoothRoute('/sync', () => const SyncMonitorScreen(initialIndex: 0)),
          _smoothRoute('/devices', () => const SyncMonitorScreen(initialIndex: 2)),
          _smoothRoute('/subscription', () => const SubscriptionScreen()),
          _smoothRoute('/settings', () => const SettingsScreen()),
          _smoothRoute('/audit-logs', () => const UsersRolesScreen(initialIndex: 2)),

          // PLATFORM ADMIN (Private SaaS Administration)
          _smoothRoute('/platform-admin/dashboard', () => const PlatformDashboardScreen()),
          _smoothRoute('/platform-admin/registrations', () => const PlatformRegistrationsScreen()),
          _smoothRoute('/platform-admin/customers', () => const PlatformCustomersScreen()),
          _smoothRoute('/platform-admin/plans', () => const PlatformPlansScreen()),
          _smoothRoute('/platform-admin/subscriptions', () => const PlatformSubscriptionsScreen()),
          _smoothRoute('/platform-admin/payments', () => const PlatformPaymentsScreen()),
          _smoothRoute('/platform-admin/devices', () => const PlatformDevicesScreen()),
          _smoothRoute('/platform-admin/licenses', () => const PlatformLicensesScreen()),
          _smoothRoute('/platform-admin/settings', () => const PlatformSettingsScreen()),
          _smoothRoute('/platform-admin/audit-logs', () => const PlatformAuditLogsScreen()),
          _smoothRoute('/platform-admin/admins', () => const PlatformAdminsScreen()),
        ],
      ),
    ],
  );
});

/// Builds a [GoRoute] with a smooth fade + subtle vertical slide page transition.
GoRoute _smoothRoute(String path, Widget Function() builder) {
  return GoRoute(
    path: path,
    pageBuilder: (context, state) => CustomTransitionPage<void>(
      key: state.pageKey,
      transitionDuration: const Duration(milliseconds: 80),
      reverseTransitionDuration: const Duration(milliseconds: 60),
      child: builder(),
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.018),
              end: Offset.zero,
            ).animate(curved),
            child: child,
          ),
        );
      },
    ),
  );
}

/// Builds a [GoRoute] with the shared fade + slide transition for a path that
/// carries an `:id` parameter.
GoRoute _smoothParamRoute(String path, Widget Function(String id) builder) {
  return GoRoute(
    path: path,
    pageBuilder: (context, state) {
      final child = builder(state.pathParameters['id'] ?? '');
      return CustomTransitionPage<void>(
        key: state.pageKey,
        transitionDuration: const Duration(milliseconds: 80),
        reverseTransitionDuration: const Duration(milliseconds: 60),
        child: child,
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
          return FadeTransition(
            opacity: curved,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.018),
                end: Offset.zero,
              ).animate(curved),
              child: child,
            ),
          );
        },
      );
    },
  );
}

final _apiListProvider = FutureProvider.autoDispose.family<List<dynamic>, String>((ref, endpoint) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get(endpoint);
  if (res.data is Map && (res.data as Map).containsKey('items')) {
    return (res.data['items'] as List<dynamic>? ?? []);
  }
  if (res.data is List) return res.data as List<dynamic>;
  return [];
});

/// Real-API backed operational list screen used for secondary modules so every
/// sidebar route renders live database records with shared design-system components.
class _ApiListScreen extends ConsumerWidget {
  final String title;
  final String titleAr;
  final String endpoint;

  const _ApiListScreen({
    required this.title,
    required this.titleAr,
    required this.endpoint,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ErpStrings.of(context);
    final localizedTitle = strings.t(title, titleAr);
    final asyncRows = ref.watch(_apiListProvider(endpoint));

    return Padding(
      padding: const EdgeInsets.all(ErpSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ErpSectionHeader(title: localizedTitle, subtitle: endpoint),
          const SizedBox(height: ErpSpacing.md),
          Expanded(
            child: asyncRows.when(
              loading: () => const ErpLoadingState(),
              error: (err, _) => ErpErrorState(
                title: localizedTitle,
                message: err.toString(),
                onRetry: () => ref.invalidate(_apiListProvider(endpoint)),
              ),
              data: (rows) {
                if (rows.isEmpty) {
                  return ErpEmptyState(
                    title: strings.t('No records in $title', 'لا توجد سجلات في $titleAr'),
                  );
                }
                return ErpCard(
                  padding: EdgeInsets.zero,
                  child: ListView.separated(
                    itemCount: rows.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, idx) {
                      final row = rows[idx] as Map<String, dynamic>;
                      final label = row['name'] ??
                          row['invoiceNumber'] ??
                          row['fullName'] ??
                          row['description'] ??
                          row['action'] ??
                          row['code'] ??
                          row['id'];
                      final sub = row['code'] ??
                          row['type'] ??
                          row['status'] ??
                          row['createdAt'] ??
                          '';
                      return ListTile(
                        dense: true,
                        title: Text(label.toString(), style: ErpTypography.h3(context)),
                        subtitle: Text(sub.toString(), style: ErpTypography.caption(context)),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
