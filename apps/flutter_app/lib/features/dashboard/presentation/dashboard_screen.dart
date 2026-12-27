import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/design_system/erp_tokens.dart';
import '../../../core/widgets/tamwinatak_brand_mark.dart';
import '../../../core/design_system/widgets/erp_badge.dart';
import '../../../core/design_system/widgets/erp_card.dart';
import '../../../core/design_system/widgets/erp_motion.dart';
import '../../../core/design_system/widgets/erp_state_views.dart';
import '../../../core/l10n/erp_strings.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/providers/workspace_provider.dart';
import '../../auth/presentation/auth_provider.dart';
import 'dashboard_provider.dart';

/// Enterprise Business Intelligence Dashboard powered by real PostgreSQL analytics,
/// displaying 10 period-compared KPIs, fl_chart revenue & payment visualizations,
/// P&L breakdown, product/category performance, inventory alerts, and branch comparisons.
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ErpStrings.of(context);
    final auth = ref.watch(authProvider);
    final workspaceAsync = ref.watch(workspaceInfoProvider);
    final selectedBranchId = ref.watch(selectedBranchIdProvider);
    final filter = ref.watch(dashboardFilterProvider);
    final analyticsAsync = ref.watch(dashboardAnalyticsProvider);

    final userName = strings.isArabic
        ? (auth.fullNameAr ?? auth.fullName ?? 'Admin')
        : (auth.fullName ?? 'Admin');

    final companyName = workspaceAsync.valueOrNull != null
        ? (strings.isArabic
            ? (workspaceAsync.valueOrNull!.companyNameAr ??
                workspaceAsync.valueOrNull!.companyName)
            : workspaceAsync.valueOrNull!.companyName)
        : strings.appName;

    final branchName = _resolveBranchName(
      workspaceAsync.valueOrNull,
      selectedBranchId,
      strings,
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.all(ErpSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Dashboard Header
          ErpFadeSlideIn(
            duration: const Duration(milliseconds: 360),
            child: _DashboardHeader(
              userName: userName,
              companyName: companyName,
              branchName: branchName,
              filter: filter,
              strings: strings,
              onSelectRange: (range) async {
                if (range == DashboardDateRange.custom) {
                  final picked = await showDateRangePicker(
                    context: context,
                    firstDate: DateTime(2024),
                    lastDate: DateTime.now().add(const Duration(days: 1)),
                    initialDateRange: filter.customRange,
                  );
                  if (picked != null) {
                    ref.read(dashboardFilterProvider.notifier).setCustomRange(picked);
                  }
                } else {
                  ref.read(dashboardFilterProvider.notifier).setRange(range);
                }
              },
              onRefresh: () => ref.invalidate(dashboardAnalyticsProvider),
              onExportCsv: () => _exportSalesCsv(context, ref, strings),
              onOpenPos: () => context.go('/pos'),
            ),
          ),
          const SizedBox(height: ErpSpacing.md),

          // 2. Real-Data Analytics Body
          analyticsAsync.when(
            loading: () => const ErpLoadingState(message: 'Loading live analytics...'),
            error: (err, _) => ErpErrorState(
              title: strings.t('Unable to load analytics', 'تعذر تحميل التحليلات'),
              message: err.toString(),
              retryLabel: strings.refresh,
              onRetry: () => ref.invalidate(dashboardAnalyticsProvider),
            ),
            data: (data) => _AnalyticsBody(
              data: data,
              currency: strings.currencyLabel(
                workspaceAsync.valueOrNull?.currency ?? 'YER',
              ),
              strings: strings,
            ),
          ),
        ],
      ),
    );
  }

  String _resolveBranchName(WorkspaceInfo? w, String? branchId, ErpStrings strings) {
    if (w == null || branchId == null) return strings.allBranches;
    final match = w.branches.where((b) => b.id == branchId);
    if (match.isEmpty) return strings.allBranches;
    final b = match.first;
    return strings.isArabic ? (b.nameAr ?? b.name) : b.name;
  }

  Future<void> _exportSalesCsv(BuildContext context, WidgetRef ref, ErpStrings strings) async {
    try {
      final dio = ref.read(dioProvider);
      final res = await dio.get('/reports/sales/export');
      final csv = res.data.toString();
      if (!context.mounted) return;
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(strings.exportReport),
          content: SizedBox(
            width: 520,
            height: 260,
            child: SingleChildScrollView(
              child: SelectableText(
                csv,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Close')),
          ],
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Export failed: $e')));
    }
  }
}

class _DashboardHeader extends StatelessWidget {
  final String userName;
  final String companyName;
  final String branchName;
  final DashboardFilterState filter;
  final ErpStrings strings;
  final void Function(DashboardDateRange range) onSelectRange;
  final VoidCallback onRefresh;
  final VoidCallback onExportCsv;
  final VoidCallback onOpenPos;

  const _DashboardHeader({
    required this.userName,
    required this.companyName,
    required this.branchName,
    required this.filter,
    required this.strings,
    required this.onSelectRange,
    required this.onRefresh,
    required this.onExportCsv,
    required this.onOpenPos,
  });

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= 1180;

    final titleBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(ErpRadius.pill),
            border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const TamwinatakBrandMark.symbol(
                size: 16,
                showBadge: false,
                onDarkBackground: true,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  '$companyName  •  $branchName',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Text(
          strings.welcomeBack(userName),
          style: const TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.5,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          strings.dashboardSubtitle,
          style: TextStyle(
            fontSize: 13,
            color: Colors.white.withValues(alpha: 0.82),
          ),
        ),
      ],
    );

    final controlsBlock = Wrap(
      spacing: ErpSpacing.xs,
      runSpacing: ErpSpacing.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(ErpRadius.md),
              border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
            ),
            child: SegmentedButton<DashboardDateRange>(
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(
                visualDensity: VisualDensity.compact,
                backgroundColor: Colors.transparent,
                foregroundColor: Colors.white.withValues(alpha: 0.88),
                selectedBackgroundColor: Colors.white,
                selectedForegroundColor: ErpColors.primaryDark,
                side: BorderSide.none,
                textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
              segments: [
                ButtonSegment(value: DashboardDateRange.today, label: Text(strings.rangeToday)),
                ButtonSegment(value: DashboardDateRange.d7, label: Text(strings.range7d)),
                ButtonSegment(value: DashboardDateRange.d30, label: Text(strings.range30d)),
                ButtonSegment(value: DashboardDateRange.custom, label: Text(strings.rangeCustom)),
              ],
              selected: {filter.range},
              onSelectionChanged: (set) => onSelectRange(set.first),
            ),
          ),
        ),
        OutlinedButton.icon(
          onPressed: onRefresh,
          icon: const Icon(Icons.refresh_rounded, size: 16),
          label: Text(strings.refresh, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
          style: OutlinedButton.styleFrom(
            foregroundColor: Colors.white,
            side: BorderSide(color: Colors.white.withValues(alpha: 0.28)),
            backgroundColor: Colors.white.withValues(alpha: 0.10),
            minimumSize: const Size(0, 38),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(ErpRadius.md)),
          ),
        ),
        OutlinedButton.icon(
          onPressed: onExportCsv,
          icon: const Icon(Icons.download_outlined, size: 16),
          label: Text(strings.exportReport, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
          style: OutlinedButton.styleFrom(
            foregroundColor: Colors.white,
            side: BorderSide(color: Colors.white.withValues(alpha: 0.28)),
            backgroundColor: Colors.white.withValues(alpha: 0.10),
            minimumSize: const Size(0, 38),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(ErpRadius.md)),
          ),
        ),
        FilledButton.icon(
          onPressed: onOpenPos,
          icon: const Icon(Icons.point_of_sale_rounded, size: 17),
          label: Text(strings.openPos, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
          style: FilledButton.styleFrom(
            backgroundColor: Colors.white,
            foregroundColor: ErpColors.primaryDark,
            minimumSize: const Size(0, 38),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(ErpRadius.md)),
          ),
        ),
      ],
    );

    final rt = ErpThemeRuntime.of(context);
    final heroGradient = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        Color.lerp(const Color(0xFF0B1F33), rt.primaryDark, 0.25)!,
        rt.primaryDark,
        rt.primaryColor,
      ],
      stops: const [0.0, 0.52, 1.0],
    );

    return Container(
      decoration: BoxDecoration(
        gradient: heroGradient,
        borderRadius: BorderRadius.circular((rt.cardRadius + 4).clamp(8.0, 26.0)),
        boxShadow: rt.enableShadows
            ? ErpShadows.brandGlow(alpha: 0.22, color: rt.primaryColor)
            : const [],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned(
            right: -40,
            top: -50,
            child: Container(
              width: 190,
              height: 190,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.06),
              ),
            ),
          ),
          Positioned(
            right: 110,
            bottom: -70,
            child: Container(
              width: 150,
              height: 150,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.05),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(22),
            child: isWide
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(child: titleBlock),
                      const SizedBox(width: ErpSpacing.md),
                      controlsBlock,
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      titleBlock,
                      const SizedBox(height: ErpSpacing.md),
                      controlsBlock,
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _AnalyticsBody extends StatelessWidget {
  final Map<String, dynamic> data;
  final String currency;
  final ErpStrings strings;

  const _AnalyticsBody({
    required this.data,
    required this.currency,
    required this.strings,
  });

  @override
  Widget build(BuildContext context) {
    final kpis = data['kpis'] as Map<String, dynamic>? ?? {};
    final revenueSeries = (data['revenueSeries'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
    final paymentMethods =
        (data['salesByPaymentMethod'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
    final cashiers = (data['salesByCashier'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
    final topProducts = (data['topProducts'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
    final leastProducts = (data['leastProducts'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
    final categories =
        (data['categoryPerformance'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
    final inventory = data['inventoryAnalytics'] as Map<String, dynamic>? ?? {};
    final financial = data['financialSummary'] as Map<String, dynamic>? ?? {};
    final branches = (data['branchPerformance'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();

    final width = MediaQuery.sizeOf(context).width;
    const kpiCols = 2;
    final isTwoCol = width >= 760;

    Widget buildTwoColRow(Widget left, Widget right, {double delay = 0.2}) {
      return ErpFadeSlideIn(
        duration: const Duration(milliseconds: 460),
        delayFactor: delay,
        child: isTwoCol
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: left),
                  const SizedBox(width: ErpSpacing.sm),
                  Expanded(child: right),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  left,
                  const SizedBox(height: ErpSpacing.sm),
                  right,
                ],
              ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. 10-Card Enterprise KPI Grid — Clean 2-Column Clickable Layout
        LayoutBuilder(
          builder: (context, constraints) {
            final gap = width < 500 ? ErpSpacing.xs : ErpSpacing.sm;
            final cardWidth = (constraints.maxWidth - gap * (kpiCols - 1)) / kpiCols;
            final isCompact = cardWidth < 220;
            final cards = _buildKpiSpecs(kpis, currency, strings);
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (int i = 0; i < cards.length; i++)
                  SizedBox(
                    width: cardWidth,
                    child: ErpFadeSlideIn(
                      duration: const Duration(milliseconds: 420),
                      delayFactor: (i * 0.045).clamp(0.0, 0.45),
                      child: _KpiTile(
                        spec: cards[i],
                        strings: strings,
                        isCompact: isCompact,
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: ErpSpacing.md),

        // 2. Row 1 (2 Columns): Revenue Trend Chart -> /sales | Payment Methods -> /reports
        buildTwoColRow(
          _DashboardLinkWrapper(
            route: '/sales',
            linkLabel: strings.t('View Sales', 'عرض المبيعات'),
            child: _RevenueChartCard(series: revenueSeries, currency: currency, strings: strings),
          ),
          _DashboardLinkWrapper(
            route: '/reports',
            linkLabel: strings.t('View Reports', 'عرض التقارير'),
            child: _PaymentMethodsCard(methods: paymentMethods, currency: currency, strings: strings),
          ),
          delay: 0.20,
        ),
        const SizedBox(height: ErpSpacing.md),

        // 3. Row 2 (2 Columns): Financial P&L -> /financial-reports | Categories -> /categories
        buildTwoColRow(
          _DashboardLinkWrapper(
            route: '/financial-reports',
            linkLabel: strings.t('Open Finance', 'فتح المالية'),
            child: _FinancialSummaryCard(financial: financial, currency: currency, strings: strings),
          ),
          _DashboardLinkWrapper(
            route: '/categories',
            linkLabel: strings.t('Manage Categories', 'إدارة التصنيفات'),
            child: _CategoryPerformanceCard(categories: categories, currency: currency, strings: strings),
          ),
          delay: 0.28,
        ),
        const SizedBox(height: ErpSpacing.md),

        // 4. Row 3 (2 Columns): Cashier Sales -> /sales | Product Analytics -> /products
        buildTwoColRow(
          _DashboardLinkWrapper(
            route: '/sales',
            linkLabel: strings.t('View Sales', 'عرض المبيعات'),
            child: _CashierSalesCard(cashiers: cashiers, currency: currency, strings: strings),
          ),
          _DashboardLinkWrapper(
            route: '/products',
            linkLabel: strings.t('View Products', 'عرض المنتجات'),
            child: _ProductAnalyticsCard(
              topProducts: topProducts,
              leastProducts: leastProducts,
              currency: currency,
              strings: strings,
            ),
          ),
          delay: 0.34,
        ),
        const SizedBox(height: ErpSpacing.md),

        // 5. Row 4 (2 Columns): Inventory Health -> /inventory | Branch Comparison -> /branches
        buildTwoColRow(
          _DashboardLinkWrapper(
            route: '/inventory',
            linkLabel: strings.t('Open Inventory', 'فتح المخزون'),
            child: _InventoryHealthCard(inventory: inventory, currency: currency, strings: strings),
          ),
          _DashboardLinkWrapper(
            route: '/branches',
            linkLabel: strings.t('Manage Branches', 'إدارة الفروع'),
            child: _BranchComparisonCard(branches: branches, currency: currency, strings: strings),
          ),
          delay: 0.40,
        ),
      ],
    );
  }

  List<_KpiSpec> _buildKpiSpecs(
    Map<String, dynamic> kpis,
    String currency,
    ErpStrings strings,
  ) {
    _KpiSpec fromKey(
      String key,
      String title,
      IconData icon,
      Color accent,
      String route, {
      bool isMoney = false,
      String suffix = '',
      bool invertDelta = false,
    }) {
      final raw = kpis[key] as Map<String, dynamic>? ?? {};
      final val = raw['value']?.toString() ?? '0';
      final prev = raw['previousValue']?.toString() ?? '0';
      final delta = (raw['changePercent'] as num?)?.toDouble() ?? 0.0;
      return _KpiSpec(
        title: title,
        value: isMoney ? '$currency $val' : '$val$suffix',
        previousValue: isMoney ? '$currency $prev' : '$prev$suffix',
        changePercent: delta,
        icon: icon,
        accent: accent,
        route: route,
        invertDelta: invertDelta,
      );
    }

    return [
      fromKey('totalRevenue', strings.kpiTotalRevenue, Icons.payments_outlined, ErpColors.primary, '/sales', isMoney: true),
      fromKey('netProfit', strings.kpiNetProfit, Icons.trending_up_rounded, ErpColors.success, '/financial-reports', isMoney: true),
      fromKey('totalSales', strings.kpiTotalSales, Icons.receipt_long_outlined, ErpColors.info, '/sales'),
      fromKey('averageOrderValue', strings.kpiAov, Icons.shopping_basket_outlined, ErpColors.violet, '/reports', isMoney: true),
      fromKey('grossProfitMargin', strings.kpiGrossMargin, Icons.pie_chart_outline, ErpColors.primaryDark, '/financial-reports', suffix: '%'),
      fromKey('totalProducts', strings.kpiTotalProducts, Icons.inventory_2_outlined, ErpColors.indigo, '/products'),
      fromKey('lowStockProducts', strings.kpiLowStock, Icons.warning_amber_rounded, ErpColors.warning, '/inventory', invertDelta: true),
      fromKey('expiringProducts', strings.kpiExpiring, Icons.event_busy_outlined, ErpColors.rose, '/expiration', invertDelta: true),
      fromKey('outstandingCustomerDebts', strings.kpiCustomerDebts, Icons.account_balance_wallet_outlined, ErpColors.orange, '/customers', isMoney: true, invertDelta: true),
      fromKey('openCashSessions', strings.kpiOpenShifts, Icons.point_of_sale_outlined, ErpColors.primary, '/cash-management'),
    ];
  }
}

class _DashboardLinkWrapper extends StatelessWidget {
  final String route;
  final String linkLabel;
  final Widget child;

  const _DashboardLinkWrapper({
    required this.route,
    required this.linkLabel,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final primary = ErpColors.primaryOf(context);
    return ErpHoverLift(
      liftY: -3.0,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => GoRouter.maybeOf(context)?.go(route),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              child,
              const SizedBox(height: 6),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: primary.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(ErpRadius.pill),
                    border: Border.all(color: primary.withValues(alpha: 0.24)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        linkLabel,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: primary,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(Icons.arrow_forward_rounded, size: 13, color: primary),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _KpiSpec {
  final String title;
  final String value;
  final String previousValue;
  final double changePercent;
  final IconData icon;
  final Color accent;
  final String route;
  final bool invertDelta;

  const _KpiSpec({
    required this.title,
    required this.value,
    required this.previousValue,
    required this.changePercent,
    required this.icon,
    required this.accent,
    required this.route,
    this.invertDelta = false,
  });
}

class _KpiTile extends StatelessWidget {
  final _KpiSpec spec;
  final ErpStrings strings;
  final bool isCompact;

  const _KpiTile({
    required this.spec,
    required this.strings,
    this.isCompact = false,
  });

  @override
  Widget build(BuildContext context) {
    final isPositive = spec.changePercent > 0;
    final isNegative = spec.changePercent < 0;
    final tone = spec.changePercent == 0
        ? ErpBadgeTone.neutral
        : ((isPositive && !spec.invertDelta) || (isNegative && spec.invertDelta))
            ? ErpBadgeTone.success
            : ErpBadgeTone.danger;
    final deltaPrefix = isPositive ? '+' : '';
    final radius = (ErpRadius.cardOf(context) - 1).clamp(2.0, 24.0);
    final pad = isCompact ? 12.0 : 16.0;
    final iconBoxSize = isCompact ? 28.0 : 34.0;
    final iconSize = isCompact ? 14.0 : 17.0;

    return ErpHoverLift(
      liftY: -3.0,
      child: ErpCard(
        onTap: () => GoRouter.maybeOf(context)?.go(spec.route),
        padding: EdgeInsets.zero,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                height: 3,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [spec.accent, spec.accent.withValues(alpha: 0.25)],
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.all(pad),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: iconBoxSize,
                          height: iconBoxSize,
                          decoration: BoxDecoration(
                            color: spec.accent.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(ErpRadius.sm),
                            border: Border.all(color: spec.accent.withValues(alpha: 0.22)),
                          ),
                          child: Icon(spec.icon, size: iconSize, color: spec.accent),
                        ),
                        SizedBox(width: isCompact ? 6 : 10),
                        Expanded(
                          child: Text(
                            spec.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: isCompact
                                ? ErpTypography.h3(context).copyWith(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  )
                                : ErpTypography.h3(context),
                          ),
                        ),
                        Icon(
                          Icons.arrow_forward_ios_rounded,
                          size: isCompact ? 11 : 13,
                          color: ErpColors.textMuted(context),
                        ),
                      ],
                    ),
                    SizedBox(height: isCompact ? 8 : 12),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        spec.value,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: isCompact
                            ? ErpTypography.metricValue(context).copyWith(fontSize: 18)
                            : ErpTypography.metricValue(context),
                      ),
                    ),
                    SizedBox(height: isCompact ? 8 : 10),
                    Row(
                      children: [
                        ErpBadge(
                          label: '$deltaPrefix${spec.changePercent.toStringAsFixed(1)}%',
                          tone: tone,
                        ),
                        SizedBox(width: isCompact ? 4 : 6),
                        Expanded(
                          child: Text(
                            '${strings.vsPrevious} (${spec.previousValue})',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: isCompact
                                ? ErpTypography.micro(context).copyWith(fontSize: 10)
                                : ErpTypography.micro(context),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RevenueChartCard extends StatelessWidget {
  final List<Map<String, dynamic>> series;
  final String currency;
  final ErpStrings strings;

  const _RevenueChartCard({
    required this.series,
    required this.currency,
    required this.strings,
  });

  @override
  Widget build(BuildContext context) {
    final spotsCurrent = <FlSpot>[];
    final spotsPrev = <FlSpot>[];
    double maxVal = 0;

    for (var i = 0; i < series.length; i++) {
      final cur = (series[i]['revenue'] as num?)?.toDouble() ?? 0.0;
      final prev = (series[i]['previousRevenue'] as num?)?.toDouble() ?? 0.0;
      if (cur > maxVal) maxVal = cur;
      if (prev > maxVal) maxVal = prev;
      spotsCurrent.add(FlSpot(i.toDouble(), cur));
      spotsPrev.add(FlSpot(i.toDouble(), prev));
    }

    final safeMaxY = maxVal > 0 ? maxVal * 1.2 : 100.0;

    return ErpCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ErpSectionHeader(
            title: strings.revenueAnalytics,
            subtitle: strings.revenueAnalyticsSub,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ErpBadge(label: strings.t('Current', 'الحالي'), tone: ErpBadgeTone.primary),
                const SizedBox(width: 6),
                ErpBadge(label: strings.t('Previous', 'السابق'), tone: ErpBadgeTone.neutral),
              ],
            ),
          ),
          const SizedBox(height: ErpSpacing.md),
          SizedBox(
            height: 240,
            child: spotsCurrent.isEmpty
                ? ErpEmptyState(
                    icon: Icons.show_chart,
                    title: strings.t('No revenue data in selected range', 'لا توجد بيانات إيرادات في الفترة المحددة'),
                  )
                : LineChart(
                    duration: const Duration(milliseconds: 420),
                    curve: Curves.easeOutCubic,
                    LineChartData(
                      minY: 0,
                      maxY: safeMaxY,
                      gridData: FlGridData(
                        show: true,
                        drawVerticalLine: false,
                        getDrawingHorizontalLine: (_) => FlLine(
                          color: ErpColors.border(context),
                          strokeWidth: 1,
                        ),
                      ),
                      borderData: FlBorderData(show: false),
                      titlesData: FlTitlesData(
                        topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                        rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                        leftTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 48,
                            getTitlesWidget: (val, _) => Text(
                              val.toInt().toString(),
                              style: ErpTypography.micro(context),
                            ),
                          ),
                        ),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            interval: (series.length / 5).ceilToDouble().clamp(1, 30),
                            getTitlesWidget: (val, _) {
                              final idx = val.toInt();
                              if (idx < 0 || idx >= series.length) return const SizedBox.shrink();
                              final date = series[idx]['date']?.toString() ?? '';
                              return Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  date.length >= 10 ? date.substring(5) : date,
                                  style: ErpTypography.micro(context),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      lineBarsData: [
                        LineChartBarData(
                          spots: spotsPrev,
                          isCurved: true,
                          color: ErpColors.textMuted(context).withValues(alpha: 0.45),
                          barWidth: 2,
                          dashArray: [4, 4],
                          dotData: const FlDotData(show: false),
                        ),
                        LineChartBarData(
                          spots: spotsCurrent,
                          isCurved: true,
                          color: ErpColors.primary,
                          barWidth: 3.0,
                          dotData: const FlDotData(show: false),
                          belowBarData: BarAreaData(
                            show: true,
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                ErpColors.primary.withValues(alpha: 0.26),
                                ErpColors.primary.withValues(alpha: 0.0),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _PaymentMethodsCard extends StatelessWidget {
  final List<Map<String, dynamic>> methods;
  final String currency;
  final ErpStrings strings;

  const _PaymentMethodsCard({
    required this.methods,
    required this.currency,
    required this.strings,
  });

  @override
  Widget build(BuildContext context) {
    final total = methods.fold<double>(
      0,
      (sum, m) => sum + ((m['amount'] as num?)?.toDouble() ?? 0),
    );

    return ErpCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ErpSectionHeader(title: strings.paymentMethods),
          const SizedBox(height: ErpSpacing.md),
          SizedBox(
            height: 240,
            child: methods.isEmpty || total <= 0
                ? ErpEmptyState(
                    icon: Icons.pie_chart_outline,
                    title: strings.t('No payment transactions yet', 'لا توجد مدفوعات مسجلة بعد'),
                  )
                : Column(
                    children: [
                      Expanded(
                        child: PieChart(
                          PieChartData(
                            sectionsSpace: 2,
                            centerSpaceRadius: 36,
                            sections: List.generate(methods.length, (i) {
                              final m = methods[i];
                              final amt = (m['amount'] as num?)?.toDouble() ?? 0;
                              final pct = total > 0 ? (amt / total * 100) : 0;
                              return PieChartSectionData(
                                color: ErpColors.chartPalette[i % ErpColors.chartPalette.length],
                                value: amt,
                                title: '${pct.toStringAsFixed(0)}%',
                                radius: 42,
                                titleStyle: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              );
                            }),
                          ),
                        ),
                      ),
                      const SizedBox(height: ErpSpacing.xs),
                      ...List.generate(methods.length, (i) {
                        final m = methods[i];
                        final color = ErpColors.chartPalette[i % ErpColors.chartPalette.length];
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Row(
                            children: [
                              Container(width: 10, height: 10, color: color),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(m['method'].toString(), style: ErpTypography.body(context)),
                              ),
                              Text(
                                '$currency ${m['amount']} (${m['count']})',
                                style: ErpTypography.tabular(context),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _FinancialSummaryCard extends StatelessWidget {
  final Map<String, dynamic> financial;
  final String currency;
  final ErpStrings strings;

  const _FinancialSummaryCard({
    required this.financial,
    required this.currency,
    required this.strings,
  });

  @override
  Widget build(BuildContext context) {
    final rows = [
      (strings.t('Revenue', 'الإيرادات'), financial['revenue']?.toString() ?? '0.00', ErpColors.primary),
      (strings.t('Cost of Goods Sold', 'تكلفة البضاعة'), financial['cogs']?.toString() ?? '0.00', ErpColors.warning),
      (strings.t('Gross Profit', 'مجمل الربح'), financial['grossProfit']?.toString() ?? '0.00', ErpColors.info),
      (strings.t('Operating Expenses', 'المصروفات'), financial['expenses']?.toString() ?? '0.00', ErpColors.danger),
      (strings.t('Net Profit', 'صافي الربح'), financial['netProfit']?.toString() ?? '0.00', ErpColors.success),
    ];

    return ErpCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ErpSectionHeader(title: strings.financialSummary),
          const SizedBox(height: ErpSpacing.sm),
          ...rows.map(
            (r) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(color: r.$3, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: Text(r.$1, style: ErpTypography.body(context))),
                  Text('$currency ${r.$2}', style: ErpTypography.tabular(context, weight: FontWeight.w600)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryPerformanceCard extends StatelessWidget {
  final List<Map<String, dynamic>> categories;
  final String currency;
  final ErpStrings strings;

  const _CategoryPerformanceCard({
    required this.categories,
    required this.currency,
    required this.strings,
  });

  @override
  Widget build(BuildContext context) {
    final maxRev = categories.isEmpty
        ? 1.0
        : categories.map((c) => (c['revenue'] as num?)?.toDouble() ?? 0).reduce((a, b) => a > b ? a : b).clamp(1.0, double.infinity);

    return ErpCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ErpSectionHeader(title: strings.categoryPerformance),
          const SizedBox(height: ErpSpacing.sm),
          if (categories.isEmpty)
            ErpEmptyState(
              icon: Icons.category_outlined,
              title: strings.t('No category sales yet', 'لا توجد مبيعات حسب التصنيف بعد'),
            )
          else
            ...categories.take(5).map((c) {
              final rev = (c['revenue'] as num?)?.toDouble() ?? 0;
              final name = strings.isArabic ? (c['categoryAr'] ?? c['category']) : c['category'];
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(name.toString(), style: ErpTypography.body(context)),
                        Text('$currency ${rev.toStringAsFixed(2)}', style: ErpTypography.tabular(context)),
                      ],
                    ),
                    const SizedBox(height: 4),
                    LinearProgressIndicator(
                      value: (rev / maxRev).clamp(0.0, 1.0),
                      minHeight: 6,
                      borderRadius: BorderRadius.circular(ErpRadius.pill),
                      backgroundColor: ErpColors.surfaceSubtle(context),
                      color: ErpColors.primary,
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }
}

class _CashierSalesCard extends StatelessWidget {
  final List<Map<String, dynamic>> cashiers;
  final String currency;
  final ErpStrings strings;

  const _CashierSalesCard({
    required this.cashiers,
    required this.currency,
    required this.strings,
  });

  @override
  Widget build(BuildContext context) {
    return ErpCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ErpSectionHeader(title: strings.cashierPerformance),
          const SizedBox(height: ErpSpacing.sm),
          if (cashiers.isEmpty)
            ErpEmptyState(
              icon: Icons.person_outline,
              title: strings.t('No cashier activity in range', 'لا يوجد نشاط كاشير في هذه الفترة'),
            )
          else
            ...cashiers.take(5).map((c) {
              final name = strings.isArabic ? (c['nameAr'] ?? c['name']) : c['name'];
              return ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(name.toString(), style: ErpTypography.h3(context)),
                subtitle: Text('${c['orders']} ${strings.t('orders', 'طلب')}', style: ErpTypography.caption(context)),
                trailing: Text('$currency ${c['revenue']}', style: ErpTypography.tabular(context, weight: FontWeight.w600)),
              );
            }),
        ],
      ),
    );
  }
}

class _ProductAnalyticsCard extends StatelessWidget {
  final List<Map<String, dynamic>> topProducts;
  final List<Map<String, dynamic>> leastProducts;
  final String currency;
  final ErpStrings strings;

  const _ProductAnalyticsCard({
    required this.topProducts,
    required this.leastProducts,
    required this.currency,
    required this.strings,
  });

  @override
  Widget build(BuildContext context) {
    return ErpCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ErpSectionHeader(title: strings.topProducts),
          const SizedBox(height: ErpSpacing.sm),
          if (topProducts.isEmpty)
            ErpEmptyState(
              icon: Icons.inventory_2_outlined,
              title: strings.t('No product sales recorded yet', 'لا توجد مبيعات منتجات مسجلة بعد'),
            )
          else
            ...topProducts.map((p) {
              final name = strings.isArabic ? (p['nameAr'] ?? p['name']) : p['name'];
              return ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(name.toString(), style: ErpTypography.h3(context)),
                subtitle: Text(
                  'SKU: ${p['sku']} • ${p['unitsSold']} ${strings.t('sold', 'مباع')}',
                  style: ErpTypography.caption(context),
                ),
                trailing: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('$currency ${p['revenue']}', style: ErpTypography.tabular(context, weight: FontWeight.w600)),
                    Text(
                      '${strings.t('Profit', 'ربح')}: $currency ${p['profit']}',
                      style: ErpTypography.micro(context),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }
}

class _InventoryHealthCard extends StatelessWidget {
  final Map<String, dynamic> inventory;
  final String currency;
  final ErpStrings strings;

  const _InventoryHealthCard({
    required this.inventory,
    required this.currency,
    required this.strings,
  });

  @override
  Widget build(BuildContext context) {
    final valuation = inventory['totalValuation']?.toString() ?? '0.00';
    final lowStock = (inventory['lowStockItems'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
    final expiring = (inventory['expiringBatches'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();

    return ErpCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ErpSectionHeader(
            title: strings.inventoryHealth,
            trailing: ErpBadge(
              label: '${strings.t('Valuation', 'التقييم')}: $currency $valuation',
              tone: ErpBadgeTone.info,
            ),
          ),
          const SizedBox(height: ErpSpacing.sm),
          if (lowStock.isEmpty && expiring.isEmpty)
            ErpEmptyState(
              icon: Icons.check_circle_outline,
              title: strings.t('All inventory levels healthy', 'مستويات المخزون سليمة'),
            )
          else ...[
            ...lowStock.take(4).map((item) {
              final name = strings.isArabic ? (item['nameAr'] ?? item['name']) : item['name'];
              return ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.warning_amber, color: ErpColors.warning, size: 18),
                title: Text(name.toString(), style: ErpTypography.body(context)),
                subtitle: Text('Min: ${item['minStockLevel']}', style: ErpTypography.micro(context)),
                trailing: ErpBadge(label: 'Qty ${item['stockQty']}', tone: ErpBadgeTone.warning),
              );
            }),
            ...expiring.take(4).map((b) {
              final name = strings.isArabic ? (b['productNameAr'] ?? b['productName']) : b['productName'];
              return ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.event_busy, color: ErpColors.danger, size: 18),
                title: Text('$name (${b['batchNumber']})', style: ErpTypography.body(context)),
                subtitle: Text(b['warehouseName']?.toString() ?? '', style: ErpTypography.micro(context)),
                trailing: ErpBadge(
                  label: (b['expiryDate']?.toString() ?? '').split('T').first,
                  tone: ErpBadgeTone.danger,
                ),
              );
            }),
          ],
        ],
      ),
    );
  }
}

class _BranchComparisonCard extends StatelessWidget {
  final List<Map<String, dynamic>> branches;
  final String currency;
  final ErpStrings strings;

  const _BranchComparisonCard({
    required this.branches,
    required this.currency,
    required this.strings,
  });

  @override
  Widget build(BuildContext context) {
    return ErpCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ErpSectionHeader(title: strings.branchComparison),
          const SizedBox(height: ErpSpacing.sm),
          if (branches.isEmpty)
            ErpEmptyState(title: strings.t('No branches configured', 'لا توجد فروع مضافة'))
          else
            LayoutBuilder(
              builder: (context, constraints) {
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minWidth: constraints.maxWidth),
                    child: DataTable(
                      headingRowHeight: 38,
                      dataRowMinHeight: 42,
                      dataRowMaxHeight: 48,
                      columns: [
                        DataColumn(label: Text(strings.navBranches, style: ErpTypography.micro(context))),
                        DataColumn(numeric: true, label: Text(strings.t('Orders', 'الطلبات'), style: ErpTypography.micro(context))),
                        DataColumn(numeric: true, label: Text(strings.t('Revenue', 'الإيرادات'), style: ErpTypography.micro(context))),
                        DataColumn(numeric: true, label: Text(strings.t('Stock Units', 'وحدات المخزون'), style: ErpTypography.micro(context))),
                      ],
                      rows: branches.map((b) {
                        final name = strings.isArabic ? (b['nameAr'] ?? b['name']) : b['name'];
                        return DataRow(
                          cells: [
                            DataCell(Text(name.toString(), style: ErpTypography.h3(context))),
                            DataCell(Text('${b['orders']}', style: ErpTypography.tabular(context))),
                            DataCell(Text('$currency ${b['revenue']}', style: ErpTypography.tabular(context, weight: FontWeight.w600))),
                            DataCell(Text('${b['stockUnits']}', style: ErpTypography.tabular(context))),
                          ],
                        );
                      }).toList(),
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}
