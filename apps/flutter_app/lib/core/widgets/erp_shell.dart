import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../features/auth/presentation/auth_provider.dart';
import '../design_system/design_system.dart';
import '../l10n/erp_strings.dart';
import '../network/dio_client.dart';
import '../providers/workspace_provider.dart';
import '../sync/sync_engine.dart';
import '../theme/theme_provider.dart';
import 'customize_panel.dart';
import 'tamwinatak_brand_mark.dart';

/// Descriptor for a single sidebar navigation entry.
class ErpNavItem {
  final String route;
  final IconData icon;
  final String Function(ErpStrings s) label;
  final String? permission;
  final String? entitlement;

  const ErpNavItem({
    required this.route,
    required this.icon,
    required this.label,
    this.permission,
    this.entitlement,
  });
}

/// Descriptor for a grouped Main Menu section with Sub-Menu items in the ERP sidebar.
class ErpNavSection {
  final IconData icon;
  final String Function(ErpStrings s) title;
  final List<ErpNavItem> items;
  final bool platformAdminOnly;

  const ErpNavSection({
    required this.icon,
    required this.title,
    required this.items,
    this.platformAdminOnly = false,
  });
}

/// Complete enterprise navigation taxonomy organized into Main Menus & Sub-Menus.
List<ErpNavSection> buildErpNavSections() => [
      ErpNavSection(
        icon: Icons.space_dashboard_outlined,
        title: (s) => s.secOverview,
        items: [
          ErpNavItem(route: '/dashboard', icon: Icons.space_dashboard_outlined, label: (s) => s.navDashboard),
          ErpNavItem(route: '/ai-agent', icon: Icons.auto_awesome_outlined, label: (s) => s.t('AI Assistant', 'الوكيل الذكي')),
        ],
      ),
      ErpNavSection(
        icon: Icons.point_of_sale_outlined,
        title: (s) => s.secSales,
        items: [
          ErpNavItem(route: '/pos', icon: Icons.point_of_sale_outlined, label: (s) => s.navPos, permission: 'pos.checkout'),
          ErpNavItem(route: '/sales', icon: Icons.receipt_long_outlined, label: (s) => s.navSales, permission: 'pos.checkout'),
          ErpNavItem(route: '/sales/invoices', icon: Icons.list_alt_outlined, label: (s) => s.navSalesInvoices, permission: 'pos.checkout'),
          ErpNavItem(route: '/sales-returns', icon: Icons.assignment_return_outlined, label: (s) => s.navSalesReturns, permission: 'pos.return'),
        ],
      ),
      ErpNavSection(
        icon: Icons.people_outline,
        title: (s) => s.secCustomers,
        items: [
          ErpNavItem(route: '/customers', icon: Icons.people_outline, label: (s) => s.navCustomers, permission: 'pos.checkout'),
          ErpNavItem(route: '/frozen-accounts', icon: Icons.lock_outline, label: (s) => s.navFrozenAccounts, permission: 'pos.checkout'),
          ErpNavItem(route: '/customer-transactions', icon: Icons.swap_horiz_outlined, label: (s) => s.navCustomerTransactions, permission: 'pos.checkout'),
        ],
      ),
      ErpNavSection(
        icon: Icons.inventory_2_outlined,
        title: (s) => s.secInventory,
        items: [
          ErpNavItem(route: '/products', icon: Icons.inventory_2_outlined, label: (s) => s.navProducts, permission: 'products.read'),
          ErpNavItem(route: '/categories', icon: Icons.category_outlined, label: (s) => s.navCategories, permission: 'products.read'),
          ErpNavItem(route: '/inventory', icon: Icons.warehouse_outlined, label: (s) => s.navInventory, permission: 'inventory.read'),
          ErpNavItem(route: '/stock-movements', icon: Icons.swap_vert_outlined, label: (s) => s.navStockMovements, permission: 'inventory.read'),
          ErpNavItem(
            route: '/stock-transfers',
            icon: Icons.compare_arrows_outlined,
            label: (s) => s.navStockTransfers,
            permission: 'inventory.adjust',
            entitlement: 'multiWarehouse',
          ),
          ErpNavItem(
            route: '/stocktaking',
            icon: Icons.fact_check_outlined,
            label: (s) => s.navStocktaking,
            permission: 'inventory.adjust',
            entitlement: 'stocktaking',
          ),
          ErpNavItem(route: '/expiration', icon: Icons.event_busy_outlined, label: (s) => s.navExpiration, permission: 'inventory.read'),
        ],
      ),
      ErpNavSection(
        icon: Icons.shopping_bag_outlined,
        title: (s) => s.secProcurement,
        items: [
          ErpNavItem(route: '/purchasing', icon: Icons.shopping_bag_outlined, label: (s) => s.navPurchases, permission: 'purchasing.write'),
          ErpNavItem(route: '/purchase-orders', icon: Icons.description_outlined, label: (s) => s.navPurchaseOrders, permission: 'purchasing.write'),
          ErpNavItem(route: '/goods-receiving', icon: Icons.move_to_inbox_outlined, label: (s) => s.navGoodsReceiving, permission: 'purchasing.write'),
          ErpNavItem(route: '/purchase-returns', icon: Icons.undo_outlined, label: (s) => s.navPurchaseReturns, permission: 'purchasing.write'),
          ErpNavItem(route: '/suppliers', icon: Icons.local_shipping_outlined, label: (s) => s.navSuppliers, permission: 'purchasing.write'),
        ],
      ),
      ErpNavSection(
        icon: Icons.account_balance_outlined,
        title: (s) => s.secFinance,
        items: [
          ErpNavItem(route: '/accounting', icon: Icons.account_balance_outlined, label: (s) => s.navAccounting, permission: 'accounting.read'),
          ErpNavItem(route: '/chart-of-accounts', icon: Icons.account_tree_outlined, label: (s) => s.navChartOfAccounts, permission: 'accounting.read'),
          ErpNavItem(
            route: '/journal-entries',
            icon: Icons.menu_book_outlined,
            label: (s) => s.navJournalEntries,
            permission: 'accounting.read',
            entitlement: 'doubleEntryGl',
          ),
          ErpNavItem(route: '/expenses', icon: Icons.payments_outlined, label: (s) => s.navExpenses, permission: 'accounting.read'),
          ErpNavItem(route: '/cash-management', icon: Icons.point_of_sale, label: (s) => s.navCashMgmt, permission: 'pos.checkout'),
          ErpNavItem(
            route: '/financial-reports',
            icon: Icons.summarize_outlined,
            label: (s) => s.navFinancialReports,
            permission: 'accounting.read',
            entitlement: 'doubleEntryGl',
          ),
        ],
      ),
      ErpNavSection(
        icon: Icons.bar_chart_outlined,
        title: (s) => s.secReports,
        items: [
          ErpNavItem(route: '/reports/sales', icon: Icons.receipt_long_outlined, label: (s) => s.navReportSales),
          ErpNavItem(route: '/reports/purchases', icon: Icons.shopping_bag_outlined, label: (s) => s.navReportPurchases),
          ErpNavItem(route: '/reports/profit', icon: Icons.trending_up_outlined, label: (s) => s.navReportProfit),
          ErpNavItem(route: '/reports/inventory', icon: Icons.warehouse_outlined, label: (s) => s.navReportInventory),
          ErpNavItem(route: '/reports/customers', icon: Icons.people_outline, label: (s) => s.navReportCustomers),
          ErpNavItem(route: '/reports/suppliers', icon: Icons.local_shipping_outlined, label: (s) => s.navReportSuppliers),
          ErpNavItem(route: '/reports/expenses', icon: Icons.payments_outlined, label: (s) => s.navReportExpenses),
          ErpNavItem(route: '/reports/summary', icon: Icons.summarize_outlined, label: (s) => s.navReportSummary),
        ],
      ),
      ErpNavSection(
        icon: Icons.business_outlined,
        title: (s) => s.secManagement,
        items: [
          ErpNavItem(route: '/branches', icon: Icons.store_mall_directory_outlined, label: (s) => s.navBranches),
          ErpNavItem(route: '/warehouses', icon: Icons.domain_outlined, label: (s) => s.navWarehouses),
          ErpNavItem(route: '/users', icon: Icons.manage_accounts_outlined, label: (s) => s.navUsers, permission: 'users.view'),
          ErpNavItem(route: '/roles', icon: Icons.admin_panel_settings_outlined, label: (s) => s.navRoles, permission: 'roles.view'),
        ],
      ),
      ErpNavSection(
        icon: Icons.settings_outlined,
        title: (s) => s.secSystem,
        items: [
          ErpNavItem(route: '/sync', icon: Icons.sync_outlined, label: (s) => s.navSync),
          ErpNavItem(route: '/devices', icon: Icons.devices_outlined, label: (s) => s.navDevices),
          ErpNavItem(route: '/subscription', icon: Icons.workspace_premium_outlined, label: (s) => s.navSubscription),
          ErpNavItem(route: '/settings', icon: Icons.settings_outlined, label: (s) => s.navSettings),
          ErpNavItem(route: '/audit-logs', icon: Icons.history_edu_outlined, label: (s) => s.navAuditLogs, permission: 'audit.view'),
        ],
      ),
      ErpNavSection(
        icon: Icons.admin_panel_settings_rounded,
        title: (s) => s.t('SaaS Platform Admin', 'إدارة منصة SaaS'),
        platformAdminOnly: true,
        items: [
          ErpNavItem(route: '/platform-admin/dashboard', icon: Icons.dashboard_customize_outlined, label: (s) => s.t('Platform Dashboard', 'لوحة المنصة'), permission: 'platform.dashboard'),
          ErpNavItem(route: '/platform-admin/registrations', icon: Icons.how_to_reg_outlined, label: (s) => s.t('Registrations', 'طلبات التسجيل'), permission: 'platform.registrations.view'),
          ErpNavItem(route: '/platform-admin/customers', icon: Icons.storefront_outlined, label: (s) => s.t('SaaS Customers', 'عملاء المنصة'), permission: 'platform.customers.view'),
          ErpNavItem(route: '/platform-admin/plans', icon: Icons.layers_outlined, label: (s) => s.t('Plans & Pricing', 'الباقات والأسعار'), permission: 'platform.plans.view'),
          ErpNavItem(route: '/platform-admin/subscriptions', icon: Icons.card_membership_outlined, label: (s) => s.t('Subscriptions', 'الاشتراكات'), permission: 'platform.subscriptions.view'),
          ErpNavItem(route: '/platform-admin/payments', icon: Icons.payments_outlined, label: (s) => s.t('SaaS Payments', 'مدفوعات المنصة'), permission: 'platform.payments.view'),
          ErpNavItem(route: '/platform-admin/devices', icon: Icons.devices_other_outlined, label: (s) => s.t('Registered Devices', 'الأجهزة المسجلة'), permission: 'platform.devices.view'),
          ErpNavItem(route: '/platform-admin/licenses', icon: Icons.verified_user_outlined, label: (s) => s.t('Issued Licenses', 'التراخيص الصادرة'), permission: 'platform.devices.view'),
          ErpNavItem(route: '/platform-admin/admins', icon: Icons.admin_panel_settings_outlined, label: (s) => s.t('Platform Admins', 'مستخدمو لوحة التحكم'), permission: 'platform.admins.manage'),
          ErpNavItem(route: '/platform-admin/settings', icon: Icons.tune_rounded, label: (s) => s.t('Platform Settings', 'إعدادات المنصة')),
          ErpNavItem(route: '/platform-admin/audit-logs', icon: Icons.policy_outlined, label: (s) => s.t('Platform Audit Logs', 'سجل تدقيق المنصة'), permission: 'platform.audit_logs.view'),
        ],
      ),
    ];

/// Commercial enterprise application shell featuring a 56px top navigation bar,
/// collapsible sectioned sidebar, company/branch selectors, Ctrl+K command palette,
/// side-drawer notification center, RBAC + subscription entitlement filtering, and RTL/LTR support.
class ErpShell extends ConsumerWidget {
  final String currentLocation;
  final Widget child;

  const ErpShell({
    super.key,
    required this.currentLocation,
    required this.child,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final width = MediaQuery.sizeOf(context).width;
    final isDesktop = width >= 1080;
    final isTablet = width >= 640 && width < 1080;
    final isMobile = width < 640;

    final collapsed = ref.watch(sidebarCollapsedProvider);
    final auth = ref.watch(authProvider);
    final strings = ErpStrings.of(context);
    final allSections = buildErpNavSections();

    // Filter sidebar items: platform admins see only SaaS Platform Admin sections;
    // tenant users see only business sections filtered by RBAC & entitlements.
    final visibleSections = allSections
        .where((sec) => auth.isPlatformAdmin ? sec.platformAdminOnly : !sec.platformAdminOnly)
        .map((sec) => ErpNavSection(
              icon: sec.icon,
              title: sec.title,
              platformAdminOnly: sec.platformAdminOnly,
              items: sec.items
                  .where(
                    (item) =>
                        auth.hasPermission(item.permission) &&
                        auth.hasEntitlement(item.entitlement),
                  )
                  .toList(),
            ))
        .where((sec) => sec.items.isNotEmpty)
        .toList();

    // Read the system bar insets above the Scaffold, where no slot strips them.
    final topInset = MediaQuery.viewPaddingOf(context).top;
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;

    final sidebarWidth = collapsed ? 68.0 : 244.0;
    final rt = ErpThemeRuntime.of(context);
    final sidebarDecoration = _resolveSidebarDecoration(context, rt);
    final isLightSidebar = rt.sidebarStyle == ErpSidebarStyle.lightClean &&
        Theme.of(context).brightness == Brightness.light;

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.keyK, control: true): () =>
            _openCommandPalette(context, ref, visibleSections, strings),
        const SingleActivator(LogicalKeyboardKey.keyK, meta: true): () =>
            _openCommandPalette(context, ref, visibleSections, strings),
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          drawer: !isDesktop
              ? Drawer(
                  width: 264,
                  backgroundColor: isLightSidebar ? ErpColors.surfaceLight : ErpColors.sidebarBgTop,
                  child: Container(
                    decoration: sidebarDecoration,
                    child: SafeArea(
                      child: Column(
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                            child: TamwinatakBrandMark(
                              size: 38,
                              showWordmark: true,
                              showTagline: true,
                              onDarkBackground: !isLightSidebar,
                            ),
                          ),
                          Divider(
                            height: 1,
                            color: isLightSidebar
                                ? ErpColors.borderLight
                                : Colors.white.withValues(alpha: 0.10),
                          ),
                          Expanded(
                            child: _SidebarContent(
                              sections: visibleSections,
                              currentLocation: currentLocation,
                              collapsed: false,
                              strings: strings,
                              isLightSidebar: isLightSidebar,
                              onNavigate: (route) {
                                Navigator.of(context).pop();
                                context.go(route);
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              : null,
          body: Column(
            children: [
              _TopNavBar(
                isDesktop: isDesktop,
                isMobile: isMobile,
                collapsed: collapsed,
                topInset: topInset,
                sections: visibleSections,
                strings: strings,
              ),
              Expanded(
                child: Row(
                  children: [
                    if (isDesktop || isTablet)
                      AnimatedContainer(
                        duration: rt.enableAnimations
                            ? const Duration(milliseconds: 220)
                            : Duration.zero,
                        curve: Curves.easeOutCubic,
                        width: isTablet ? 70.0 : sidebarWidth,
                        decoration: sidebarDecoration,
                        child: _SidebarContent(
                          sections: visibleSections,
                          currentLocation: currentLocation,
                          collapsed: isTablet || collapsed,
                          strings: strings,
                          isLightSidebar: isLightSidebar,
                          onNavigate: (route) => context.go(route),
                        ),
                      ),
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(
                          color: ErpColors.canvas(context),
                          gradient: rt.showAmbientGlow
                              ? RadialGradient(
                                  center: Alignment.topRight,
                                  radius: 1.4,
                                  colors: [
                                    rt.primaryColor.withValues(
                                      alpha: Theme.of(context).brightness == Brightness.dark
                                          ? 0.08
                                          : 0.05,
                                    ),
                                    ErpColors.canvas(context),
                                  ],
                                )
                              : null,
                        ),
                        child: child,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          // Curved notched bottom bar with floating purple AI Assistant button
          bottomNavigationBar: isMobile
              ? _CurvedAiBottomBar(
                  bottomInset: bottomInset,
                  currentLocation: currentLocation,
                  isPlatformAdmin: auth.isPlatformAdmin,
                  strings: strings,
                  onNavigate: (route) => context.go(route),
                )
              : null,
        ),
      ),
    );
  }
}

class _CurvedAiBottomBar extends StatelessWidget {
  final double bottomInset;
  final String currentLocation;
  final bool isPlatformAdmin;
  final ErpStrings strings;
  final void Function(String route) onNavigate;

  const _CurvedAiBottomBar({
    required this.bottomInset,
    required this.currentLocation,
    required this.isPlatformAdmin,
    required this.strings,
    required this.onNavigate,
  });

  @override
  Widget build(BuildContext context) {
    final routes = isPlatformAdmin
        ? const [
            '/platform-admin/dashboard',
            '/platform-admin/registrations',
            '/platform-admin/customers',
            '/platform-admin/subscriptions',
          ]
        : const ['/dashboard', '/pos', '/products', '/settings'];

    final icons = isPlatformAdmin
        ? const [
            Icons.dashboard_customize_outlined,
            Icons.how_to_reg_outlined,
            Icons.storefront_outlined,
            Icons.card_membership_outlined,
          ]
        : const [
            Icons.space_dashboard_outlined,
            Icons.point_of_sale_outlined,
            Icons.inventory_2_outlined,
            Icons.settings_outlined,
          ];

    final labels = isPlatformAdmin
        ? [
            strings.t('Platform', 'المنصة'),
            strings.t('Requests', 'الطلبات'),
            strings.t('Customers', 'العملاء'),
            strings.t('Plans', 'الاشتراكات'),
          ]
        : [
            strings.navDashboard,
            strings.navPos,
            strings.navProducts,
            strings.navSettings,
          ];

    final rt = ErpThemeRuntime.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isAiActive = currentLocation.startsWith('/ai-agent');
    final barColor = isDark
        ? ErpColors.surface(context)
        : ErpColors.surfaceLight;
    final borderColor = ErpColors.border(context);
    final activeColor = ErpColors.primaryOf(context);
    final inactiveColor = ErpColors.textMuted(context);

    Widget navBtn(int idx) {
      final active = !isAiActive && currentLocation.startsWith(routes[idx]);
      return Expanded(
        child: InkWell(
          onTap: () => onNavigate(routes[idx]),
          borderRadius: BorderRadius.circular(ErpRadius.controlOf(context)),
          child: Tooltip(
            message: labels[idx],
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icons[idx],
                  size: 22,
                  color: active ? activeColor : inactiveColor,
                ),
                const SizedBox(height: 4),
                AnimatedContainer(
                  duration: rt.enableAnimations
                      ? const Duration(milliseconds: 180)
                      : Duration.zero,
                  width: active ? 16 : 0,
                  height: 3,
                  decoration: BoxDecoration(
                    color: activeColor,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(12, 0, 12, bottomInset + 8),
      child: SizedBox(
        height: 76,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.bottomCenter,
          children: [
            CustomPaint(
              size: const Size(double.infinity, 60),
              painter: _NotchedPillPainter(
                color: barColor,
                borderColor: borderColor,
                enableShadows: rt.enableShadows,
              ),
              child: SizedBox(
                height: 60,
                child: Row(
                  children: [
                    navBtn(0),
                    navBtn(1),
                    const SizedBox(width: 72),
                    navBtn(2),
                    navBtn(3),
                  ],
                ),
              ),
            ),
            Positioned(
              top: 0,
              child: GestureDetector(
                onTap: () => onNavigate('/ai-agent'),
                child: AnimatedContainer(
                  duration: rt.enableAnimations
                      ? const Duration(milliseconds: 180)
                      : Duration.zero,
                  width: 54,
                  height: 54,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        ErpColors.primaryLightOf(context),
                        ErpColors.primaryOf(context),
                        ErpColors.primaryDarkOf(context),
                      ],
                    ),
                    boxShadow: rt.enableShadows
                        ? [
                            BoxShadow(
                              color: activeColor.withValues(
                                  alpha: isAiActive ? 0.55 : 0.35),
                              blurRadius: isAiActive ? 18 : 12,
                              offset: const Offset(0, 4),
                            ),
                          ]
                        : const [],
                    border: Border.all(
                      color: isAiActive
                          ? Colors.white.withValues(alpha: 0.85)
                          : Colors.white.withValues(alpha: 0.22),
                      width: 1.5,
                    ),
                  ),
                  child: const Icon(
                    Icons.auto_awesome,
                    color: Colors.white,
                    size: 26,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NotchedPillPainter extends CustomPainter {
  final Color color;
  final Color borderColor;
  final bool enableShadows;

  const _NotchedPillPainter({
    required this.color,
    required this.borderColor,
    required this.enableShadows,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    final stroke = Paint()
      ..color = borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    const r = 24.0;
    final w = size.width;
    final h = size.height;
    final cx = w / 2;

    final path = Path()
      ..moveTo(r, 0)
      ..lineTo(cx - 46, 0)
      ..cubicTo(cx - 26, 0, cx - 26, 28, cx, 28)
      ..cubicTo(cx + 26, 28, cx + 26, 0, cx + 46, 0)
      ..lineTo(w - r, 0)
      ..quadraticBezierTo(w, 0, w, r)
      ..lineTo(w, h - r)
      ..quadraticBezierTo(w, h, w - r, h)
      ..lineTo(r, h)
      ..quadraticBezierTo(0, h, 0, h - r)
      ..lineTo(0, r)
      ..quadraticBezierTo(0, 0, r, 0)
      ..close();

    if (enableShadows) {
      canvas.drawShadow(path, Colors.black.withValues(alpha: 0.28), 8, true);
    }
    canvas.drawPath(path, paint);
    canvas.drawPath(path, stroke);
  }

  @override
  bool shouldRepaint(covariant _NotchedPillPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.borderColor != borderColor ||
      oldDelegate.enableShadows != enableShadows;
}

void _openCommandPalette(
  BuildContext context,
  WidgetRef ref,
  List<ErpNavSection> sections,
  ErpStrings strings,
) {
  final flatItems = sections.expand((s) => s.items).toList();
  final currency = strings.currencyLabel(
    ref.read(workspaceInfoProvider).valueOrNull?.currency ?? 'YER',
  );
  showErpDialog<void>(
    context: context,
    title: strings.t('Command Palette & Global Search', 'لوحة الأوامر والبحث الشامل'),
    maxWidth: 540,
    builder: (ctx) {
      String query = '';
      bool searching = false;
      int searchSeq = 0;
      Map<String, dynamic>? liveResults;

      Future<void> runRemoteSearch(
        String raw,
        void Function(VoidCallback) setState,
      ) async {
        final trimmed = raw.trim();
        final seq = ++searchSeq;
        if (trimmed.length < 2) {
          setState(() {
            searching = false;
            liveResults = null;
          });
          return;
        }
        setState(() => searching = true);
        try {
          final res = await ref
              .read(dioProvider)
              .get('/search', queryParameters: {'q': trimmed});
          if (seq == searchSeq && ctx.mounted && res.data is Map<String, dynamic>) {
            setState(() {
              searching = false;
              liveResults = res.data as Map<String, dynamic>;
            });
          }
        } catch (_) {
          if (seq == searchSeq && ctx.mounted) {
            setState(() => searching = false);
          }
        }
      }

      return StatefulBuilder(
        builder: (ctx, setState) {
          final matches = flatItems
              .where((i) => i.label(strings).toLowerCase().contains(query.toLowerCase()))
              .toList();

          final products = (liveResults?['products'] as List<dynamic>? ?? []);
          final customers = (liveResults?['customers'] as List<dynamic>? ?? []);
          final suppliers = (liveResults?['suppliers'] as List<dynamic>? ?? []);
          final sales = (liveResults?['sales'] as List<dynamic>? ?? []);
          final purchaseOrders = (liveResults?['purchaseOrders'] as List<dynamic>? ?? []);

          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ErpTextField(
                autofocus: true,
                prefixIcon: Icons.search,
                hintText: strings.globalSearchHint,
                onChanged: (v) {
                  setState(() => query = v);
                  runRemoteSearch(v, setState);
                },
              ),
              if (searching) ...[
                const SizedBox(height: ErpSpacing.xs),
                const LinearProgressIndicator(minHeight: 2),
              ],
              const SizedBox(height: ErpSpacing.sm),
              SizedBox(
                height: 320,
                child: ListView(
                  children: [
                    if (products.isNotEmpty) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Text(strings.t('PRODUCTS', 'المنتجات'),
                            style: ErpTypography.micro(ctx)),
                      ),
                      for (final p in products)
                        ListTile(
                          dense: true,
                          leading: const Icon(Icons.inventory_2_outlined, size: 18),
                          title: Text(p['name']?.toString() ?? '', style: ErpTypography.body(ctx)),
                          subtitle: Text('SKU ${p['sku'] ?? ''} • $currency ${p['salePrice'] ?? ''}',
                              style: ErpTypography.micro(ctx)),
                          onTap: () {
                            Navigator.of(ctx).pop();
                            context.go('/products');
                          },
                        ),
                    ],
                    if (customers.isNotEmpty) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Text(strings.t('CUSTOMERS', 'العملاء'),
                            style: ErpTypography.micro(ctx)),
                      ),
                      for (final c in customers)
                        ListTile(
                          dense: true,
                          leading: const Icon(Icons.people_outline, size: 18),
                          title: Text(c['name']?.toString() ?? '', style: ErpTypography.body(ctx)),
                          subtitle: Text('${c['code'] ?? ''} ${c['phone'] ?? ''}',
                              style: ErpTypography.micro(ctx)),
                          onTap: () {
                            Navigator.of(ctx).pop();
                            context.go('/customers');
                          },
                        ),
                    ],
                    if (suppliers.isNotEmpty) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Text(strings.t('SUPPLIERS', 'الموردين'),
                            style: ErpTypography.micro(ctx)),
                      ),
                      for (final s in suppliers)
                        ListTile(
                          dense: true,
                          leading: const Icon(Icons.local_shipping_outlined, size: 18),
                          title: Text(s['name']?.toString() ?? '', style: ErpTypography.body(ctx)),
                          subtitle: Text(s['code']?.toString() ?? '',
                              style: ErpTypography.micro(ctx)),
                          onTap: () {
                            Navigator.of(ctx).pop();
                            context.go('/suppliers');
                          },
                        ),
                    ],
                    if (sales.isNotEmpty) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Text(strings.t('SALES INVOICES', 'فواتير المبيعات'),
                            style: ErpTypography.micro(ctx)),
                      ),
                      for (final inv in sales)
                        ListTile(
                          dense: true,
                          leading: const Icon(Icons.receipt_long_outlined, size: 18),
                          title: Text(inv['invoiceNumber']?.toString() ?? '',
                              style: ErpTypography.body(ctx)),
                          subtitle: Text('${inv['status'] ?? ''} • $currency ${inv['totalAmount'] ?? ''}',
                              style: ErpTypography.micro(ctx)),
                          onTap: () {
                            Navigator.of(ctx).pop();
                            context.go('/sales');
                          },
                        ),
                    ],
                    if (purchaseOrders.isNotEmpty) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Text(strings.t('PURCHASE ORDERS', 'أوامر الشراء'),
                            style: ErpTypography.micro(ctx)),
                      ),
                      for (final po in purchaseOrders)
                        ListTile(
                          dense: true,
                          leading: const Icon(Icons.description_outlined, size: 18),
                          title: Text(po['orderNumber']?.toString() ?? '',
                              style: ErpTypography.body(ctx)),
                          subtitle: Text(po['status']?.toString() ?? '',
                              style: ErpTypography.micro(ctx)),
                          onTap: () {
                            Navigator.of(ctx).pop();
                            context.go('/purchase-orders');
                          },
                        ),
                    ],
                    if (matches.isNotEmpty) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Text(strings.t('MODULES', 'الشاشات'),
                            style: ErpTypography.micro(ctx)),
                      ),
                      for (final item in matches)
                        ListTile(
                          dense: true,
                          leading: Icon(item.icon, size: 18),
                          title: Text(item.label(strings), style: ErpTypography.body(ctx)),
                          subtitle: Text(item.route, style: ErpTypography.micro(ctx)),
                          onTap: () {
                            Navigator.of(ctx).pop();
                            context.go(item.route);
                          },
                        ),
                    ],
                  ],
                ),
              ),
            ],
          );
        },
      );
    },
  );
}

class _TopNavBar extends ConsumerWidget {
  final bool isDesktop;
  final bool isMobile;
  final bool collapsed;
  final double topInset;
  final List<ErpNavSection> sections;
  final ErpStrings strings;

  const _TopNavBar({
    required this.isDesktop,
    required this.isMobile,
    required this.collapsed,
    required this.topInset,
    required this.sections,
    required this.strings,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workspaceAsync = ref.watch(workspaceInfoProvider);
    final tenantAsync = ref.watch(tenantInfoProvider);
    final selectedBranchId = ref.watch(selectedBranchIdProvider);
    final sync = ref.watch(syncStatusProvider);
    final locale = ref.watch(localeProvider);
    final themeMode = ref.watch(themeModeProvider);
    final auth = ref.watch(authProvider);
    final notificationsAsync = ref.watch(notificationsProvider);
    final unreadCount = notificationsAsync.valueOrNull
            ?.where((n) => n['isRead'] == false)
            .length ??
        0;

    // Keep the bar colour behind the status bar, and its content below it.
    return Container(
      height: 60 + topInset,
      padding: EdgeInsets.only(
        top: topInset,
        left: ErpSpacing.md,
        right: ErpSpacing.md,
      ),
      decoration: BoxDecoration(
        color: ErpColors.surface(context),
        border: Border(bottom: BorderSide(color: ErpColors.border(context))),
        boxShadow: ErpShadows.subtle(context),
      ),
      child: Row(
        children: [
          if (isDesktop)
            IconButton(
              icon: Icon(collapsed ? Icons.menu_open : Icons.menu, size: 20),
              tooltip: 'Toggle Sidebar',
              onPressed: () => ref.read(sidebarCollapsedProvider.notifier).state = !collapsed,
            )
          else
            Builder(
              builder: (ctx) => IconButton(
                icon: const Icon(Icons.menu, size: 20),
                onPressed: () => Scaffold.of(ctx).openDrawer(),
              ),
            ),
          const TamwinatakBrandMark.symbol(size: 34),
          const SizedBox(width: ErpSpacing.xs),
          if (!isMobile) ...[
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(strings.appName, style: ErpTypography.h3(context)),
                workspaceAsync.when(
                  data: (w) => Text(
                    strings.isArabic ? (w.companyNameAr ?? w.companyName) : w.companyName,
                    style: ErpTypography.micro(context),
                  ),
                  loading: () => const SizedBox.shrink(),
                  error: (_, __) => const SizedBox.shrink(),
                ),
              ],
            ),
            const SizedBox(width: ErpSpacing.md),
          ],
          if (isDesktop)
            tenantAsync.when(
              data: (t) => t.plan != null
                  ? Padding(
                      padding: const EdgeInsetsDirectional.only(end: ErpSpacing.xs),
                      child: InkWell(
                        onTap: () => context.go('/subscription'),
                        borderRadius: BorderRadius.circular(ErpRadius.pill),
                        child: ErpBadge(label: t.plan!.code, tone: ErpBadgeTone.primary),
                      ),
                    )
                  : const SizedBox.shrink(),
              loading: () => const SizedBox.shrink(),
              error: (_, __) => const SizedBox.shrink(),
            ),
          // Live Branch Selector
          if (!isMobile)
            workspaceAsync.when(
              data: (w) => Container(
                height: 34,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: ErpColors.surfaceSubtle(context),
                  borderRadius: BorderRadius.circular(ErpRadius.md),
                  border: Border.all(color: ErpColors.border(context)),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String?>(
                    value: selectedBranchId,
                    isDense: true,
                    style: ErpTypography.body(context),
                    icon: const Icon(Icons.keyboard_arrow_down, size: 16),
                    items: [
                      DropdownMenuItem<String?>(
                        value: null,
                        child: Text(strings.allBranches),
                      ),
                      ...w.branches.map(
                        (b) => DropdownMenuItem<String?>(
                          value: b.id,
                          child: Text(strings.isArabic ? (b.nameAr ?? b.name) : b.name),
                        ),
                      ),
                    ],
                    onChanged: (val) => ref.read(selectedBranchIdProvider.notifier).state = val,
                  ),
                ),
              ),
              loading: () => const SizedBox.shrink(),
              error: (_, __) => const SizedBox.shrink(),
            ),
          const SizedBox(width: ErpSpacing.sm),
          // Global Search / Command Palette Trigger
          if (isDesktop)
            Expanded(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 340),
                child: InkWell(
                  onTap: () => _openCommandPalette(
                    context,
                    ref,
                    sections
                        .where((s) => auth.isPlatformAdmin
                            ? s.platformAdminOnly
                            : !s.platformAdminOnly)
                        .toList(),
                    strings,
                  ),
                  borderRadius: BorderRadius.circular(ErpRadius.md),
                  child: Container(
                    height: 34,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: ErpColors.surfaceSubtle(context),
                      borderRadius: BorderRadius.circular(ErpRadius.md),
                      border: Border.all(color: ErpColors.border(context)),
                    ),
                    child: LayoutBuilder(
                      builder: (ctx, box) {
                        if (box.maxWidth < 28) return const SizedBox.shrink();
                        return Row(
                          children: [
                            Icon(Icons.search, size: 16, color: ErpColors.textMuted(context)),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                strings.globalSearchHint,
                                overflow: TextOverflow.ellipsis,
                                style: ErpTypography.caption(context),
                              ),
                            ),
                            if (box.maxWidth >= 140) ...[
                              const SizedBox(width: 6),
                              const ErpBadge(label: 'Ctrl+K', tone: ErpBadgeTone.neutral),
                            ],
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
            )
          else
            const Spacer(),
          const SizedBox(width: ErpSpacing.xs),
          if (!auth.isPlatformAdmin && !isMobile)
            Tooltip(
              message: strings.t('Local AI Assistant', 'الوكيل الذكي المحلي'),
              child: InkWell(
                onTap: () => context.go('/ai-agent'),
                borderRadius: BorderRadius.circular(ErpRadius.controlOf(context)),
                child: Container(
                  height: 36,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: ErpColors.surface(context),
                    borderRadius: BorderRadius.circular(ErpRadius.controlOf(context)),
                    border: Border.all(color: ErpColors.primaryOf(context).withValues(alpha: 0.45)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.auto_awesome, size: 17, color: ErpColors.primaryOf(context)),
                      if (!isMobile) ...[
                        const SizedBox(width: 5),
                        Text(
                          strings.t('AI Agent', 'الوكيل الذكي'),
                          style: TextStyle(
                            color: ErpColors.primaryOf(context),
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          if (!auth.isPlatformAdmin && !isMobile) const SizedBox(width: ErpSpacing.xs),
          // Quick Actions Menu
          PopupMenuButton<String>(
            tooltip: strings.quickActions,
            onSelected: (route) => context.go(route),
            itemBuilder: (context) => auth.isPlatformAdmin
                ? [
                    if (auth.hasPermission('platform.registrations.view'))
                      PopupMenuItem(
                        value: '/platform-admin/registrations',
                        child: Text('+ ${strings.t('Registration Requests', 'طلبات التسجيل')}'),
                      ),
                    if (auth.hasPermission('platform.customers.view'))
                      PopupMenuItem(
                        value: '/platform-admin/customers',
                        child: Text('+ ${strings.t('Platform Customers', 'عملاء المنصة')}'),
                      ),
                    if (auth.hasPermission('platform.subscriptions.view'))
                      PopupMenuItem(
                        value: '/platform-admin/subscriptions',
                        child: Text('+ ${strings.t('Subscriptions', 'الاشتراكات')}'),
                      ),
                    if (auth.hasPermission('platform.plans.view'))
                      PopupMenuItem(
                        value: '/platform-admin/plans',
                        child: Text('+ ${strings.t('Plans & Pricing', 'الباقات والأسعار')}'),
                      ),
                    if (auth.hasPermission('platform.devices.view'))
                      PopupMenuItem(
                        value: '/platform-admin/devices',
                        child: Text('+ ${strings.t('Devices & Licenses', 'الأجهزة والتراخيص')}'),
                      ),
                    if (auth.hasPermission('platform.payments.view'))
                      PopupMenuItem(
                        value: '/platform-admin/payments',
                        child: Text('+ ${strings.t('Payments', 'المدفوعات')}'),
                      ),
                    if (auth.hasPermission('platform.admins.manage'))
                      PopupMenuItem(
                        value: '/platform-admin/admins',
                        child: Text('+ ${strings.t('Platform Admins', 'مستخدمو لوحة التحكم')}'),
                      ),
                  ]
                : [
                    PopupMenuItem(value: '/pos', child: Text('+ ${strings.openPos}')),
                    PopupMenuItem(value: '/products', child: Text('+ ${strings.addProduct}')),
                    PopupMenuItem(value: '/purchasing', child: Text('+ ${strings.newPurchase}')),
                    PopupMenuItem(value: '/expenses', child: Text('+ ${strings.recordExpense}')),
                  ],
            child: Container(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [ErpColors.primaryOf(context), ErpColors.primaryDarkOf(context)],
                ),
                borderRadius: BorderRadius.circular(ErpRadius.controlOf(context)),
                boxShadow: ErpThemeRuntime.of(context).enableShadows
                    ? ErpShadows.brandGlow(alpha: 0.22, color: ErpColors.primaryOf(context))
                    : const [],
              ),
              child: Row(
                children: [
                  const Icon(Icons.bolt_rounded, size: 16, color: Colors.white),
                  if (!isMobile) ...[
                    const SizedBox(width: 5),
                    Text(
                      strings.quickActions,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(width: ErpSpacing.xs),
          // Live Online/Offline & Sync Badge
          if (!isMobile)
            InkWell(
              onTap: () => context.go('/sync'),
              borderRadius: BorderRadius.circular(ErpRadius.pill),
              child: ErpBadge(
                icon: Icons.circle,
                label: switch (sync.connectionState) {
                  SyncConnectionState.online => strings.online,
                  SyncConnectionState.offline => '${strings.offline} (${sync.pendingCount})',
                  SyncConnectionState.syncing => strings.syncing,
                },
                tone: switch (sync.connectionState) {
                  SyncConnectionState.online => ErpBadgeTone.success,
                  SyncConnectionState.offline => ErpBadgeTone.danger,
                  SyncConnectionState.syncing => ErpBadgeTone.warning,
                },
              ),
            ),
          // Notification Center Drawer Trigger
          IconButton(
            tooltip: strings.notifications,
            icon: Badge(
              isLabelVisible: unreadCount > 0,
              label: Text('$unreadCount'),
              child: const Icon(Icons.notifications_none_outlined, size: 20),
            ),
            onPressed: () => _openNotificationsDrawer(context, ref, strings),
          ),
          // Language Switcher (EN / AR)
          TextButton(
            style: TextButton.styleFrom(
              minimumSize: const Size(36, 32),
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            onPressed: () {
              ref.read(localeProvider.notifier).state =
                  locale.languageCode == 'en' ? const Locale('ar') : const Locale('en');
            },
            child: Text(
              locale.languageCode == 'en' ? 'عربي' : 'EN',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
          // Live Theme & UI Customize Panel Trigger
          IconButton(
            tooltip: strings.t('Customize UI', 'تخصيص الواجهة'),
            visualDensity: VisualDensity.compact,
            icon: Icon(
              Icons.palette_outlined,
              size: 19,
              color: ErpColors.primaryOf(context),
            ),
            onPressed: () => showCustomizePanel(context),
          ),
          // Theme Switcher (Light / Dark) with animated icon transition
          IconButton(
            tooltip: 'Toggle Theme',
            visualDensity: VisualDensity.compact,
            icon: AnimatedSwitcher(
              duration: const Duration(milliseconds: 240),
              transitionBuilder: (child, anim) => RotationTransition(
                turns: Tween<double>(begin: 0.75, end: 1.0).animate(anim),
                child: FadeTransition(opacity: anim, child: child),
              ),
              child: Icon(
                themeMode == ThemeMode.dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
                key: ValueKey(themeMode),
                size: 19,
              ),
            ),
            onPressed: () {
              ref.read(themeModeProvider.notifier).state =
                  themeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
            },
          ),
          // User Profile Menu
          PopupMenuButton<String>(
            tooltip: auth.fullName ?? 'Account',
            onSelected: (val) {
              if (val == 'settings') context.go('/settings');
              if (val == 'subscription') context.go('/subscription');
              if (val == 'password') context.go('/change-password');
              if (val == 'logout') ref.read(authProvider.notifier).logout();
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                enabled: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      strings.isArabic
                          ? (auth.fullNameAr ?? auth.fullName ?? 'Admin')
                          : (auth.fullName ?? 'Admin'),
                      style: ErpTypography.h3(context),
                    ),
                    Text(auth.role ?? 'User', style: ErpTypography.caption(context)),
                  ],
                ),
              ),
              const PopupMenuDivider(),
              PopupMenuItem(value: 'subscription', child: Text(strings.navSubscription)),
              PopupMenuItem(value: 'password', child: Text(strings.changePassword)),
              PopupMenuItem(value: 'settings', child: Text(strings.navSettings)),
              PopupMenuItem(value: 'logout', child: Text(strings.signOut)),
            ],
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [ErpColors.primaryOf(context), ErpColors.primaryDarkOf(context)],
                  ),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: ErpColors.primaryLightOf(context).withValues(alpha: 0.55),
                    width: 1.5,
                  ),
                ),
                alignment: Alignment.center,
                child: Text(
                  (auth.fullName ?? 'A').substring(0, 1).toUpperCase(),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _openNotificationsDrawer(BuildContext context, WidgetRef ref, ErpStrings strings) {
    final items = ref.read(notificationsProvider).valueOrNull ?? [];
    showErpSideDrawer<void>(
      context: context,
      title: strings.notifications,
      subtitle: strings.t('${items.length} alert(s)', '${items.length} إشعار'),
      builder: (ctx) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: ErpSpacing.xs,
              runSpacing: ErpSpacing.xs,
              children: [
                ErpButton(
                  label: strings.t('Scan Alerts', 'فحص التنبيهات'),
                  icon: Icons.radar_outlined,
                  variant: ErpButtonVariant.secondary,
                  onPressed: () async {
                    try {
                      await ref.read(dioProvider).post('/notifications/scan');
                      ref.invalidate(notificationsProvider);
                      if (ctx.mounted) Navigator.of(ctx).pop();
                    } catch (_) {}
                  },
                ),
                if (items.any((n) => n['isRead'] == false))
                  ErpButton(
                    label: strings.t('Mark All Read', 'تحديد الكل كمقروء'),
                    icon: Icons.done_all_outlined,
                    variant: ErpButtonVariant.ghost,
                    onPressed: () async {
                      try {
                        await ref.read(dioProvider).patch('/notifications/read-all');
                        ref.invalidate(notificationsProvider);
                        if (ctx.mounted) Navigator.of(ctx).pop();
                      } catch (_) {}
                    },
                  ),
              ],
            ),
            const SizedBox(height: ErpSpacing.sm),
            if (items.isEmpty)
              ErpEmptyState(
                icon: Icons.notifications_none_outlined,
                title: strings.t('All caught up!', 'لا توجد إشعارات جديدة.'),
              )
            else
              for (final n in items)
                Padding(
                  padding: const EdgeInsets.only(bottom: ErpSpacing.xs),
                  child: ErpCard(
                    padding: const EdgeInsets.all(ErpSpacing.sm),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(n['title']?.toString() ?? '', style: ErpTypography.h3(ctx)),
                            ),
                            if (n['isRead'] == false)
                              ErpBadge(label: strings.t('Unread', 'جديد'), tone: ErpBadgeTone.primary),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(n['body']?.toString() ?? '', style: ErpTypography.caption(ctx)),
                        if (n['isRead'] == false && n['id'] != null) ...[
                          const SizedBox(height: ErpSpacing.xs),
                          Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: ErpButton(
                              label: strings.markRead,
                              variant: ErpButtonVariant.ghost,
                              onPressed: () async {
                                try {
                                  await ref
                                      .read(dioProvider)
                                      .patch('/notifications/${n['id']}/read');
                                  ref.invalidate(notificationsProvider);
                                  if (ctx.mounted) Navigator.of(ctx).pop();
                                } catch (_) {}
                              },
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
          ],
        );
      },
    );
  }
}

BoxDecoration _resolveSidebarDecoration(BuildContext context, ErpThemeRuntime rt) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return switch (rt.sidebarStyle) {
    ErpSidebarStyle.darkExecutive => const BoxDecoration(
        gradient: ErpGradients.sidebarSurface,
        border: BorderDirectional(end: BorderSide(color: ErpColors.sidebarBorder)),
      ),
    ErpSidebarStyle.brandTinted => BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color.lerp(const Color(0xFF0A1420), rt.primaryDark, 0.55)!,
            Color.lerp(const Color(0xFF0A1420), rt.primaryColor, 0.38)!,
          ],
        ),
        border: BorderDirectional(
          end: BorderSide(color: rt.primaryColor.withValues(alpha: 0.35)),
        ),
      ),
    ErpSidebarStyle.midnightBlack => const BoxDecoration(
        color: Color(0xFF09090B),
        border: BorderDirectional(end: BorderSide(color: Color(0xFF27272A))),
      ),
    ErpSidebarStyle.lightClean => BoxDecoration(
        color: isDark ? ErpColors.surfaceDark : ErpColors.surfaceLight,
        border: BorderDirectional(end: BorderSide(color: ErpColors.border(context))),
      ),
  };
}

class _SidebarContent extends StatefulWidget {
  final List<ErpNavSection> sections;
  final String currentLocation;
  final bool collapsed;
  final ErpStrings strings;
  final bool isLightSidebar;
  final void Function(String route) onNavigate;

  const _SidebarContent({
    required this.sections,
    required this.currentLocation,
    required this.collapsed,
    required this.strings,
    this.isLightSidebar = false,
    required this.onNavigate,
  });

  @override
  State<_SidebarContent> createState() => _SidebarContentState();
}

class _SidebarContentState extends State<_SidebarContent> {
  final Set<int> _expandedIndices = {};

  @override
  void initState() {
    super.initState();
    _ensureActiveExpanded();
  }

  @override
  void didUpdateWidget(covariant _SidebarContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentLocation != widget.currentLocation) {
      _ensureActiveExpanded();
    }
  }

  void _ensureActiveExpanded() {
    for (int i = 0; i < widget.sections.length; i++) {
      if (widget.sections[i].items.any((item) => item.route == widget.currentLocation)) {
        _expandedIndices.add(i);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final rt = ErpThemeRuntime.of(context);
    final sectionColor =
        widget.isLightSidebar ? ErpColors.textMutedLight : ErpColors.sidebarTextMuted;
    final inactiveTextColor =
        widget.isLightSidebar ? ErpColors.textPrimaryLight : ErpColors.sidebarText;
    final inactiveIconColor =
        widget.isLightSidebar ? ErpColors.textSecondaryLight : ErpColors.sidebarTextMuted;
    final activeTextColor = widget.isLightSidebar ? rt.primaryDark : Colors.white;
    final activeIconColor = widget.isLightSidebar ? rt.primaryColor : rt.primaryLight;

    Widget buildNavTile(ErpNavItem item, {bool isSubItem = false}) {
      final isSelected = widget.currentLocation == item.route;
      final tile = InkWell(
        onTap: () => widget.onNavigate(item.route),
        borderRadius: BorderRadius.circular(ErpRadius.controlOf(context)),
        hoverColor: widget.isLightSidebar
            ? rt.primaryColor.withValues(alpha: 0.06)
            : Colors.white.withValues(alpha: 0.06),
        child: AnimatedContainer(
          duration: rt.enableAnimations ? const Duration(milliseconds: 150) : Duration.zero,
          height: isSubItem ? 35 : 38,
          margin: EdgeInsetsDirectional.only(
            start: (!widget.collapsed && isSubItem) ? 14 : 0,
            top: 1.5,
            bottom: 1.5,
          ),
          padding: EdgeInsets.symmetric(horizontal: widget.collapsed ? 0 : 11),
          decoration: BoxDecoration(
            gradient: isSelected
                ? LinearGradient(
                    colors: [
                      rt.primaryColor.withValues(alpha: widget.isLightSidebar ? 0.14 : 0.28),
                      rt.primaryColor.withValues(alpha: widget.isLightSidebar ? 0.06 : 0.10),
                    ],
                  )
                : null,
            borderRadius: BorderRadius.circular(ErpRadius.controlOf(context)),
            border: isSelected
                ? Border.all(color: rt.primaryColor.withValues(alpha: 0.42))
                : null,
          ),
          child: Row(
            mainAxisAlignment:
                widget.collapsed ? MainAxisAlignment.center : MainAxisAlignment.start,
            children: [
              if (isSelected && !widget.collapsed) ...[
                Container(
                  width: 3,
                  height: 16,
                  decoration: BoxDecoration(
                    color: activeIconColor,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Icon(
                item.icon,
                size: isSubItem ? 16 : 18,
                color: isSelected ? activeIconColor : inactiveIconColor,
              ),
              if (!widget.collapsed) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    item.label(widget.strings),
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: isSubItem ? 12.5 : 13,
                      fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                      color: isSelected ? activeTextColor : inactiveTextColor,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
      return widget.collapsed
          ? Tooltip(message: item.label(widget.strings), child: tile)
          : tile;
    }

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
      padding: const EdgeInsets.symmetric(vertical: ErpSpacing.sm, horizontal: 10),
      itemCount: widget.sections.length,
      itemBuilder: (context, secIdx) {
        final section = widget.sections[secIdx];
        final isSingleItem = section.items.length == 1;
        final hasActiveChild =
            section.items.any((item) => item.route == widget.currentLocation);
        final isExpanded = _expandedIndices.contains(secIdx);

        if (isSingleItem) {
          return buildNavTile(section.items.first, isSubItem: false);
        }

        if (widget.collapsed) {
          return Column(
            children: [
              if (secIdx > 0)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Divider(
                    height: 1,
                    color: widget.isLightSidebar
                        ? ErpColors.borderLight
                        : Colors.white.withValues(alpha: 0.08),
                  ),
                ),
              for (final item in section.items) buildNavTile(item, isSubItem: false),
            ],
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: () {
                setState(() {
                  if (isExpanded) {
                    _expandedIndices.remove(secIdx);
                  } else {
                    _expandedIndices.add(secIdx);
                  }
                });
              },
              borderRadius: BorderRadius.circular(ErpRadius.controlOf(context)),
              hoverColor: widget.isLightSidebar
                  ? rt.primaryColor.withValues(alpha: 0.06)
                  : Colors.white.withValues(alpha: 0.05),
              child: Container(
                height: 38,
                margin: const EdgeInsets.only(top: 4, bottom: 2),
                padding: const EdgeInsets.symmetric(horizontal: 11),
                decoration: BoxDecoration(
                  color: hasActiveChild && !isExpanded
                      ? rt.primaryColor.withValues(alpha: widget.isLightSidebar ? 0.08 : 0.14)
                      : null,
                  borderRadius: BorderRadius.circular(ErpRadius.controlOf(context)),
                ),
                child: Row(
                  children: [
                    Icon(
                      section.icon,
                      size: 18,
                      color: hasActiveChild ? activeIconColor : sectionColor,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        section.title(widget.strings),
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: hasActiveChild ? activeTextColor : inactiveTextColor,
                        ),
                      ),
                    ),
                    AnimatedRotation(
                      turns: isExpanded ? 0.5 : 0.0,
                      duration: rt.enableAnimations
                          ? const Duration(milliseconds: 180)
                          : Duration.zero,
                      child: Icon(
                        Icons.expand_more_rounded,
                        size: 18,
                        color: sectionColor,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            AnimatedSize(
              duration: rt.enableAnimations
                  ? const Duration(milliseconds: 180)
                  : Duration.zero,
              curve: Curves.easeOutCubic,
              child: isExpanded
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final item in section.items) buildNavTile(item, isSubItem: true),
                      ],
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        );
      },
    );
  }
}
