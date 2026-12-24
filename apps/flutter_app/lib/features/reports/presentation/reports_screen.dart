import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/hardware/pdf/report_pdf_saver.dart';
import '../../../core/hardware/pdf/report_print_service.dart';
import '../../../core/l10n/erp_strings.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/providers/workspace_provider.dart';
import '../data/report_csv_generator.dart';
import '../data/report_pdf_generator.dart';
import '../data/report_xlsx_generator.dart';
import 'widgets/report_actions.dart';
import 'widgets/report_date_filter_bar.dart';

/// Report families exposed by the reports workspace, in sidebar order.
const List<String> kReportTypes = [
  'sales',
  'purchases',
  'profit',
  'inventory',
  'customers',
  'suppliers',
  'expenses',
  'summary',
];

/// Immutable query key for one report of one type over one date range.
class ReportsQuery {
  final String type;
  final String from;
  final String to;
  final String? branchId;

  const ReportsQuery({
    required this.type,
    required this.from,
    required this.to,
    this.branchId,
  });

  @override
  bool operator ==(Object other) =>
      other is ReportsQuery &&
      other.type == type &&
      other.from == from &&
      other.to == to &&
      other.branchId == branchId;

  @override
  int get hashCode => Object.hash(type, from, to, branchId);
}

/// Fetches one live report from GET /reports/:type.
final reportProvider =
    FutureProvider.autoDispose.family<Map<String, dynamic>, ReportsQuery>((ref, query) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get(
    '/reports/${query.type}',
    queryParameters: {
      'from': query.from,
      'to': query.to,
      if (query.branchId != null) 'branchId': query.branchId,
    },
  );
  return (res.data as Map).cast<String, dynamic>();
});

/// Eight-tab reports workspace covering sales, purchases, profit, inventory,
/// customers, suppliers, expenses, and the financial summary.
class ReportsScreen extends ConsumerStatefulWidget {
  final int initialIndex;

  const ReportsScreen({super.key, this.initialIndex = 0});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  late DateTime _start;
  late DateTime _end;
  ReportDatePreset _preset = ReportDatePreset.thisMonth;
  bool _busyPdf = false;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(
      length: kReportTypes.length,
      vsync: this,
      initialIndex: widget.initialIndex.clamp(0, kReportTypes.length - 1),
    );
    final range = resolveReportPresetRange(_preset);
    _start = range.start;
    _end = range.end;
  }

  @override
  void didUpdateWidget(covariant ReportsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialIndex != widget.initialIndex) {
      final target = widget.initialIndex.clamp(0, kReportTypes.length - 1);
      if (_tabs.index != target) _tabs.animateTo(target);
    }
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  void _applyPreset(ReportDatePreset preset) {
    final range = resolveReportPresetRange(preset);
    setState(() {
      _preset = preset;
      _start = range.start;
      _end = range.end;
    });
  }

  void _applyCustomRange(DateTime start, DateTime end) {
    setState(() {
      _preset = ReportDatePreset.custom;
      _start = start;
      _end = end;
    });
  }

  String _errMsg(Object error) {
    if (error is DioException) {
      final data = error.response?.data;
      if (data is Map && data['message'] != null) {
        final msg = data['message'];
        return msg is List ? msg.join(', ') : msg.toString();
      }
      return error.message ?? error.toString();
    }
    return error.toString();
  }

  Future<void> _exportXlsx(String type) async {
    if (_busyPdf) return;
    final strings = ErpStrings.of(context);
    final activeLocale = resolveActivePdfLocale(context: context);
    setState(() => _busyPdf = true);
    try {
      final branchId = ref.read(selectedBranchIdProvider);
      final query = ReportsQuery(
        type: type,
        from: _start.toUtc().toIso8601String(),
        to: _end.toUtc().toIso8601String(),
        branchId: branchId,
      );
      final data = await ref.read(reportProvider(query).future);
      final company = await _loadCompanyProfile(strings);
      final spec = _specs[kReportTypes.indexOf(type)];
      final bytes = ReportXlsxGenerator.generateBytes(
        reportType: type,
        reportTitle: strings.t(spec.titleEn, spec.titleAr),
        company: company,
        start: _start,
        end: _end,
        data: data,
        locale: activeLocale,
      );
      final filename = ReportXlsxGenerator.buildFilename(type, _start, _end);
      final savedPath = await saveReportFileBytes(
        bytes,
        filename,
        mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      );
      if (!mounted) return;
      ErpToast.show(
        context,
        savedPath != null
            ? strings.t('Excel exported: $filename', 'تم تصدير ملف Excel: $filename')
            : strings.t('Excel generated: $filename', 'تم إنشاء ملف Excel: $filename'),
        tone: ErpBadgeTone.success,
      );
    } catch (e) {
      if (!mounted) return;
      ErpToast.show(context, _errMsg(e), tone: ErpBadgeTone.danger);
    } finally {
      if (mounted) setState(() => _busyPdf = false);
    }
  }

  Future<void> _exportCsv(String type) async {
    if (_busyPdf) return;
    final strings = ErpStrings.of(context);
    final activeLocale = resolveActivePdfLocale(context: context);
    setState(() => _busyPdf = true);
    try {
      final branchId = ref.read(selectedBranchIdProvider);
      final query = ReportsQuery(
        type: type,
        from: _start.toUtc().toIso8601String(),
        to: _end.toUtc().toIso8601String(),
        branchId: branchId,
      );
      final data = await ref.read(reportProvider(query).future);
      final company = await _loadCompanyProfile(strings);
      final spec = _specs[kReportTypes.indexOf(type)];
      final bytes = ReportCsvGenerator.generateBytes(
        reportType: type,
        reportTitle: strings.t(spec.titleEn, spec.titleAr),
        company: company,
        start: _start,
        end: _end,
        data: data,
        locale: activeLocale,
      );
      final filename = ReportCsvGenerator.buildFilename(type, _start, _end);
      final savedPath = await saveReportFileBytes(
        bytes,
        filename,
        mimeType: 'text/csv;charset=utf-8',
      );
      if (!mounted) return;
      ErpToast.show(
        context,
        savedPath != null
            ? strings.t('CSV exported: $filename', 'تم تصدير ملف CSV: $filename')
            : strings.t('CSV generated: $filename', 'تم إنشاء ملف CSV: $filename'),
        tone: ErpBadgeTone.success,
      );
    } catch (e) {
      if (!mounted) return;
      ErpToast.show(context, _errMsg(e), tone: ErpBadgeTone.danger);
    } finally {
      if (mounted) setState(() => _busyPdf = false);
    }
  }

  Future<ReportCompanyProfile> _loadCompanyProfile(ErpStrings strings) async {
    final fallback = strings.t('Universal Grocery ERP', 'تمويناتك');
    try {
      final res = await ref.read(dioProvider).get('/settings');
      final list = res.data is List ? res.data as List : const [];
      return ReportCompanyProfile.fromSettingsList(list, fallbackName: fallback);
    } catch (_) {
      return ReportCompanyProfile(name: fallback);
    }
  }

  Future<(Uint8List, String)> _buildPdfBytes(
    String type,
    ErpStrings strings,
    Locale activeLocale,
  ) async {
    final branchId = ref.read(selectedBranchIdProvider);
    final query = ReportsQuery(
      type: type,
      from: _start.toUtc().toIso8601String(),
      to: _end.toUtc().toIso8601String(),
      branchId: branchId,
    );
    final data = await ref.read(reportProvider(query).future);
    final company = await _loadCompanyProfile(strings);
    final spec = _specs[kReportTypes.indexOf(type)];
    final bytes = await ReportPdfGenerator.generate(
      reportType: type,
      reportTitle: strings.t(spec.titleEn, spec.titleAr),
      storeName: company.name,
      company: company,
      start: _start,
      end: _end,
      data: data,
      locale: activeLocale,
    );
    final filename = ReportPdfGenerator.buildFilename(type, _start, _end);
    return (bytes, filename);
  }

  Future<void> _downloadPdf(String type) async {
    if (_busyPdf) return;
    final strings = ErpStrings.of(context);
    final activeLocale = resolveActivePdfLocale(context: context);
    setState(() => _busyPdf = true);
    try {
      final (bytes, filename) = await _buildPdfBytes(type, strings, activeLocale);
      final savedPath = await saveReportPdfBytes(bytes, filename);
      if (!mounted) return;
      ErpToast.show(
        context,
        savedPath != null
            ? strings.t('PDF saved: $filename', 'تم حفظ ملف PDF: $filename')
            : strings.t('PDF generated: $filename', 'تم إنشاء ملف PDF: $filename'),
        tone: ErpBadgeTone.success,
      );
    } catch (e) {
      if (!mounted) return;
      ErpToast.show(context, _errMsg(e), tone: ErpBadgeTone.danger);
    } finally {
      if (mounted) setState(() => _busyPdf = false);
    }
  }

  Future<void> _printReport(String type) async {
    if (_busyPdf) return;
    final strings = ErpStrings.of(context);
    final activeLocale = resolveActivePdfLocale(context: context);
    setState(() => _busyPdf = true);
    try {
      final (bytes, filename) = await _buildPdfBytes(type, strings, activeLocale);
      final printed = await printReportPdfBytes(bytes, filename);
      if (!mounted) return;
      if (printed) {
        ErpToast.show(
          context,
          strings.t('Report sent to printer.', 'تم إرسال التقرير إلى الطباعة.'),
          tone: ErpBadgeTone.success,
        );
      } else {
        ErpToast.show(
          context,
          strings.t('Printing was cancelled.', 'تم إلغاء الطباعة.'),
          tone: ErpBadgeTone.info,
        );
      }
    } catch (e) {
      if (!mounted) return;
      ErpToast.show(
        context,
        strings.t(
          'Printing unavailable: ${_errMsg(e)}',
          'تعذرت الطباعة: ${_errMsg(e)}',
        ),
        tone: ErpBadgeTone.danger,
      );
    } finally {
      if (mounted) setState(() => _busyPdf = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ErpStrings.of(context);
    final branchId = ref.watch(selectedBranchIdProvider);
    final from = _start.toUtc().toIso8601String();
    final to = _end.toUtc().toIso8601String();
    final activeType = kReportTypes[_tabs.index.clamp(0, kReportTypes.length - 1)];

    return Padding(
      padding: const EdgeInsets.all(ErpSpacing.md),
      child: NestedScrollView(
        headerSliverBuilder: (context, _) => [
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
          ErpSectionHeader(
            title: strings.t('Reports Center', 'مركز التقارير'),
            subtitle: strings.t(
              'Live operational and financial reports for the selected period',
              'تقارير تشغيلية ومالية مباشرة للفترة المحددة',
            ),
            trailing: ErpButton(
              label: strings.t('Refresh', 'تحديث'),
              icon: Icons.refresh,
              variant: ErpButtonVariant.secondary,
              onPressed: () => ref.invalidate(reportProvider),
            ),
          ),
          const SizedBox(height: ErpSpacing.sm),
          Wrap(
            spacing: ErpSpacing.md,
            runSpacing: ErpSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ReportDateFilterBar(
                activePreset: _preset,
                start: _start,
                end: _end,
                onPresetSelected: _applyPreset,
                onCustomRangeApplied: _applyCustomRange,
                onReset: () => _applyPreset(ReportDatePreset.thisMonth),
              ),
              ReportActions(
                isBusy: _busyPdf,
                onDownloadPdf: () => _downloadPdf(activeType),
                onExportExcel: () => _exportXlsx(activeType),
                onExportCsv: () => _exportCsv(activeType),
                onPrintReport: () => _printReport(activeType),
              ),
            ],
          ),
          const SizedBox(height: ErpSpacing.sm),
          ErpCard(
            padding: const EdgeInsets.symmetric(horizontal: ErpSpacing.sm),
            child: TabBar(
              controller: _tabs,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              onTap: (_) => setState(() {}),
              tabs: [
                for (var i = 0; i < kReportTypes.length; i++)
                  Tab(
                    icon: Icon(_specs[i].icon, size: 18),
                    text: strings.t(_specs[i].titleEn, _specs[i].titleAr),
                  ),
              ],
            ),
          ),
          const SizedBox(height: ErpSpacing.sm),
              ],
            ),
          ),
        ],
        body: TabBarView(
          controller: _tabs,
          children: [
            for (final type in kReportTypes)
              _ReportTabView(
                key: ValueKey('report-tab-$type'),
                query: ReportsQuery(type: type, from: from, to: to, branchId: branchId),
                spec: _specs[kReportTypes.indexOf(type)],
              ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Report specifications
// ---------------------------------------------------------------------------

enum _ColKind { text, date, money, number, percent, status, summaryKey }

class _ColumnSpec {
  final String en;
  final String ar;
  final String key;
  final _ColKind kind;
  final String? altKey;

  const _ColumnSpec(this.en, this.ar, this.key,
      {this.kind = _ColKind.text, this.altKey});
}

class _CardSpec {
  final String field;
  final String en;
  final String ar;
  final IconData icon;
  final Color color;
  final _ColKind kind;

  const _CardSpec(this.field, this.en, this.ar, this.icon, this.color,
      {this.kind = _ColKind.money});
}

class _ReportSpec {
  final String type;
  final String titleEn;
  final String titleAr;
  final IconData icon;
  final List<_CardSpec> cards;
  final List<_ColumnSpec> columns;
  final String chartTitleEn;
  final String chartTitleAr;
  final bool chartUsesSecondary;
  final String breakdownTitleEn;
  final String breakdownTitleAr;

  const _ReportSpec({
    required this.type,
    required this.titleEn,
    required this.titleAr,
    required this.icon,
    required this.cards,
    required this.columns,
    required this.chartTitleEn,
    required this.chartTitleAr,
    this.chartUsesSecondary = false,
    required this.breakdownTitleEn,
    required this.breakdownTitleAr,
  });
}

const List<_ReportSpec> _specs = [
  _ReportSpec(
    type: 'sales',
    titleEn: 'Sales Report',
    titleAr: 'تقرير المبيعات',
    icon: Icons.receipt_long_outlined,
    cards: [
      _CardSpec('netSales', 'Net Sales', 'صافي المبيعات', Icons.payments_outlined, ErpColors.success),
      _CardSpec('collected', 'Collected', 'المحصّل', Icons.account_balance_wallet_outlined, ErpColors.info),
      _CardSpec('outstanding', 'Outstanding', 'المتبقي', Icons.schedule_outlined, ErpColors.warning),
      _CardSpec('returns', 'Returns', 'المرتجعات', Icons.assignment_return_outlined, ErpColors.danger),
      _CardSpec('invoices', 'Invoices', 'عدد الفواتير', Icons.receipt_outlined, ErpColors.violet, kind: _ColKind.number),
      _CardSpec('averageInvoice', 'Avg Invoice', 'متوسط الفاتورة', Icons.calculate_outlined, ErpColors.indigo),
    ],
    columns: [
      _ColumnSpec('INVOICE', 'الفاتورة', 'reference'),
      _ColumnSpec('DATE', 'التاريخ', 'date', kind: _ColKind.date),
      _ColumnSpec('CUSTOMER', 'العميل', 'party', altKey: 'partyAr'),
      _ColumnSpec('TYPE', 'النوع', 'kind', kind: _ColKind.status),
      _ColumnSpec('STATUS', 'الحالة', 'status', kind: _ColKind.status),
      _ColumnSpec('TOTAL', 'الإجمالي', 'total', kind: _ColKind.money),
      _ColumnSpec('PAID', 'المدفوع', 'paid', kind: _ColKind.money),
      _ColumnSpec('REMAINING', 'المتبقي', 'remaining', kind: _ColKind.money),
    ],
    chartTitleEn: 'Daily Net Sales',
    chartTitleAr: 'صافي المبيعات اليومية',
    breakdownTitleEn: 'Sales by Payment Method',
    breakdownTitleAr: 'المبيعات حسب طريقة الدفع',
  ),
  _ReportSpec(
    type: 'purchases',
    titleEn: 'Purchases Report',
    titleAr: 'تقرير المشتريات',
    icon: Icons.shopping_bag_outlined,
    cards: [
      _CardSpec('netPurchases', 'Net Purchases', 'صافي المشتريات', Icons.shopping_cart_outlined, ErpColors.info),
      _CardSpec('paid', 'Paid', 'المدفوع', Icons.account_balance_wallet_outlined, ErpColors.success),
      _CardSpec('payables', 'Payables', 'المستحقات', Icons.schedule_outlined, ErpColors.warning),
      _CardSpec('returns', 'Returns', 'المرتجعات', Icons.undo_outlined, ErpColors.danger),
      _CardSpec('invoices', 'Invoices', 'عدد الفواتير', Icons.description_outlined, ErpColors.violet, kind: _ColKind.number),
      _CardSpec('averageInvoice', 'Avg Invoice', 'متوسط الفاتورة', Icons.calculate_outlined, ErpColors.indigo),
    ],
    columns: [
      _ColumnSpec('INVOICE', 'الفاتورة', 'reference'),
      _ColumnSpec('DATE', 'التاريخ', 'date', kind: _ColKind.date),
      _ColumnSpec('SUPPLIER', 'المورد', 'party', altKey: 'partyAr'),
      _ColumnSpec('TYPE', 'النوع', 'kind', kind: _ColKind.status),
      _ColumnSpec('STATUS', 'الحالة', 'status', kind: _ColKind.status),
      _ColumnSpec('TOTAL', 'الإجمالي', 'total', kind: _ColKind.money),
      _ColumnSpec('PAID', 'المدفوع', 'paid', kind: _ColKind.money),
      _ColumnSpec('REMAINING', 'المتبقي', 'remaining', kind: _ColKind.money),
    ],
    chartTitleEn: 'Daily Net Purchases',
    chartTitleAr: 'صافي المشتريات اليومية',
    breakdownTitleEn: 'Purchases by Supplier',
    breakdownTitleAr: 'المشتريات حسب المورد',
  ),
  _ReportSpec(
    type: 'profit',
    titleEn: 'Profit Report',
    titleAr: 'تقرير الأرباح',
    icon: Icons.trending_up_outlined,
    cards: [
      _CardSpec('revenue', 'Revenue', 'الإيرادات', Icons.payments_outlined, ErpColors.success),
      _CardSpec('cogs', 'Cost of Goods', 'تكلفة البضاعة', Icons.inventory_2_outlined, ErpColors.orange),
      _CardSpec('grossProfit', 'Gross Profit', 'الربح الإجمالي', Icons.trending_up_outlined, ErpColors.info),
      _CardSpec('expenses', 'Expenses', 'المصروفات', Icons.receipt_long_outlined, ErpColors.danger),
      _CardSpec('netProfit', 'Net Profit', 'صافي الربح', Icons.savings_outlined, ErpColors.primary),
      _CardSpec('margin', 'Margin', 'الهامش', Icons.percent_outlined, ErpColors.violet, kind: _ColKind.percent),
    ],
    columns: [
      _ColumnSpec('PRODUCT', 'المنتج', 'product', altKey: 'productAr'),
      _ColumnSpec('SKU', 'الرمز', 'sku'),
      _ColumnSpec('QTY', 'الكمية', 'qty', kind: _ColKind.number),
      _ColumnSpec('REVENUE', 'الإيراد', 'revenue', kind: _ColKind.money),
      _ColumnSpec('COGS', 'التكلفة', 'cogs', kind: _ColKind.money),
      _ColumnSpec('PROFIT', 'الربح', 'profit', kind: _ColKind.money),
      _ColumnSpec('MARGIN', 'الهامش', 'margin', kind: _ColKind.percent),
    ],
    chartTitleEn: 'Daily Revenue vs Profit',
    chartTitleAr: 'الإيرادات مقابل الأرباح اليومية',
    chartUsesSecondary: true,
    breakdownTitleEn: 'Top Products by Profit',
    breakdownTitleAr: 'أعلى المنتجات ربحاً',
  ),
  _ReportSpec(
    type: 'inventory',
    titleEn: 'Inventory Report',
    titleAr: 'تقرير المخزون',
    icon: Icons.warehouse_outlined,
    cards: [
      _CardSpec('costValue', 'Stock Value (Cost)', 'قيمة المخزون (التكلفة)', Icons.inventory_2_outlined, ErpColors.info),
      _CardSpec('retailValue', 'Stock Value (Retail)', 'قيمة المخزون (البيع)', Icons.storefront_outlined, ErpColors.success),
      _CardSpec('potentialProfit', 'Potential Profit', 'الربح المتوقع', Icons.trending_up_outlined, ErpColors.violet),
      _CardSpec('totalUnits', 'Total Units', 'إجمالي الوحدات', Icons.numbers_outlined, ErpColors.indigo, kind: _ColKind.number),
      _CardSpec('products', 'Products', 'عدد المنتجات', Icons.category_outlined, ErpColors.primary, kind: _ColKind.number),
      _CardSpec('lowStock', 'Low Stock', 'مخزون منخفض', Icons.warning_amber_outlined, ErpColors.warning, kind: _ColKind.number),
    ],
    columns: [
      _ColumnSpec('PRODUCT', 'المنتج', 'product', altKey: 'productAr'),
      _ColumnSpec('SKU', 'الرمز', 'sku'),
      _ColumnSpec('WAREHOUSE', 'المستودع', 'warehouse', altKey: 'warehouseAr'),
      _ColumnSpec('QTY', 'الكمية', 'qty', kind: _ColKind.number),
      _ColumnSpec('COST', 'التكلفة', 'cost', kind: _ColKind.money),
      _ColumnSpec('COST VALUE', 'قيمة التكلفة', 'costValue', kind: _ColKind.money),
      _ColumnSpec('RETAIL VALUE', 'قيمة البيع', 'retailValue', kind: _ColKind.money),
      _ColumnSpec('STATUS', 'الحالة', 'status', kind: _ColKind.status),
    ],
    chartTitleEn: 'Stock Value by Warehouse',
    chartTitleAr: 'قيمة المخزون حسب المستودع',
    breakdownTitleEn: 'Stock Value by Warehouse',
    breakdownTitleAr: 'قيمة المخزون حسب المستودع',
  ),
  _ReportSpec(
    type: 'customers',
    titleEn: 'Customers Report',
    titleAr: 'تقرير العملاء',
    icon: Icons.people_outline,
    cards: [
      _CardSpec('customers', 'Customers', 'عدد العملاء', Icons.people_outline, ErpColors.primary, kind: _ColKind.number),
      _CardSpec('receivables', 'Receivables', 'ذمم العملاء', Icons.schedule_outlined, ErpColors.warning),
      _CardSpec('creditLimits', 'Credit Limits', 'حدود الائتمان', Icons.credit_card_outlined, ErpColors.info),
      _CardSpec('loyaltyPoints', 'Loyalty Points', 'نقاط الولاء', Icons.stars_outlined, ErpColors.violet, kind: _ColKind.number),
      _CardSpec('paymentsCollected', 'Payments Collected', 'المدفوعات المحصلة', Icons.account_balance_wallet_outlined, ErpColors.success),
      _CardSpec('frozenAccounts', 'Frozen Accounts', 'حسابات مجمّدة', Icons.lock_outline, ErpColors.danger, kind: _ColKind.number),
    ],
    columns: [
      _ColumnSpec('CODE', 'الرمز', 'code'),
      _ColumnSpec('CUSTOMER', 'العميل', 'customer', altKey: 'customerAr'),
      _ColumnSpec('PHONE', 'الهاتف', 'phone'),
      _ColumnSpec('GROUP', 'المجموعة', 'group', altKey: 'groupAr'),
      _ColumnSpec('BALANCE', 'الرصيد', 'balance', kind: _ColKind.money),
      _ColumnSpec('CREDIT LIMIT', 'حد الائتمان', 'creditLimit', kind: _ColKind.money),
      _ColumnSpec('LOYALTY', 'نقاط الولاء', 'loyalty', kind: _ColKind.number),
      _ColumnSpec('STATUS', 'الحالة', 'status', kind: _ColKind.status),
    ],
    chartTitleEn: 'Top Customer Balances',
    chartTitleAr: 'أعلى أرصدة العملاء',
    breakdownTitleEn: 'Top Outstanding Customers',
    breakdownTitleAr: 'أعلى العملاء مديونية',
  ),
  _ReportSpec(
    type: 'suppliers',
    titleEn: 'Suppliers Report',
    titleAr: 'تقرير الموردين',
    icon: Icons.local_shipping_outlined,
    cards: [
      _CardSpec('suppliers', 'Suppliers', 'عدد الموردين', Icons.local_shipping_outlined, ErpColors.primary, kind: _ColKind.number),
      _CardSpec('payables', 'Payables', 'المستحقات', Icons.schedule_outlined, ErpColors.warning),
      _CardSpec('purchases', 'Purchases', 'المشتريات', Icons.shopping_bag_outlined, ErpColors.info),
      _CardSpec('payments', 'Payments', 'المدفوعات', Icons.account_balance_wallet_outlined, ErpColors.success),
      _CardSpec('activeSuppliers', 'Active', 'نشط', Icons.check_circle_outline, ErpColors.violet, kind: _ColKind.number),
    ],
    columns: [
      _ColumnSpec('CODE', 'الرمز', 'code'),
      _ColumnSpec('SUPPLIER', 'المورد', 'supplier', altKey: 'supplierAr'),
      _ColumnSpec('PHONE', 'الهاتف', 'phone'),
      _ColumnSpec('BALANCE', 'الرصيد', 'balance', kind: _ColKind.money),
      _ColumnSpec('PURCHASES', 'المشتريات', 'purchases', kind: _ColKind.money),
      _ColumnSpec('PAYMENTS', 'المدفوعات', 'payments', kind: _ColKind.money),
      _ColumnSpec('INVOICES', 'الفواتير', 'invoiceCount', kind: _ColKind.number),
      _ColumnSpec('STATUS', 'الحالة', 'status', kind: _ColKind.status),
    ],
    chartTitleEn: 'Supplier Payables',
    chartTitleAr: 'مستحقات الموردين',
    breakdownTitleEn: 'Top Supplier Balances',
    breakdownTitleAr: 'أعلى أرصدة الموردين',
  ),
  _ReportSpec(
    type: 'expenses',
    titleEn: 'Expenses Report',
    titleAr: 'تقرير المصروفات',
    icon: Icons.payments_outlined,
    cards: [
      _CardSpec('expenses', 'Expenses', 'المصروفات', Icons.payments_outlined, ErpColors.danger),
      _CardSpec('income', 'Other Income', 'إيرادات أخرى', Icons.savings_outlined, ErpColors.success),
      _CardSpec('net', 'Net', 'الصافي', Icons.balance_outlined, ErpColors.info),
      _CardSpec('entries', 'Entries', 'عدد الحركات', Icons.list_alt_outlined, ErpColors.violet, kind: _ColKind.number),
      _CardSpec('average', 'Avg Entry', 'متوسط الحركة', Icons.calculate_outlined, ErpColors.warning),
    ],
    columns: [
      _ColumnSpec('DATE', 'التاريخ', 'date', kind: _ColKind.date),
      _ColumnSpec('TYPE', 'النوع', 'type', kind: _ColKind.status),
      _ColumnSpec('ACCOUNT', 'الحساب', 'account', altKey: 'accountAr'),
      _ColumnSpec('DESCRIPTION', 'الوصف', 'description'),
      _ColumnSpec('AMOUNT', 'المبلغ', 'amount', kind: _ColKind.money),
    ],
    chartTitleEn: 'Daily Expenses',
    chartTitleAr: 'المصروفات اليومية',
    breakdownTitleEn: 'Expenses by Account',
    breakdownTitleAr: 'المصروفات حسب الحساب',
  ),
  _ReportSpec(
    type: 'summary',
    titleEn: 'Financial Summary',
    titleAr: 'الملخص المالي',
    icon: Icons.summarize_outlined,
    cards: [
      _CardSpec('revenue', 'Revenue', 'الإيرادات', Icons.payments_outlined, ErpColors.success),
      _CardSpec('grossProfit', 'Gross Profit', 'الربح الإجمالي', Icons.trending_up_outlined, ErpColors.info),
      _CardSpec('netProfit', 'Net Profit', 'صافي الربح', Icons.savings_outlined, ErpColors.primary),
      _CardSpec('expenses', 'Expenses', 'المصروفات', Icons.receipt_long_outlined, ErpColors.danger),
      _CardSpec('receivables', 'Receivables', 'ذمم العملاء', Icons.people_outline, ErpColors.warning),
      _CardSpec('payables', 'Payables', 'ذمم الموردين', Icons.local_shipping_outlined, ErpColors.orange),
      _CardSpec('stockValue', 'Stock Value', 'قيمة المخزون', Icons.inventory_2_outlined, ErpColors.violet),
      _CardSpec('cashPosition', 'Cash Position', 'المركز النقدي', Icons.account_balance_wallet_outlined, ErpColors.indigo),
    ],
    columns: [
      _ColumnSpec('ITEM', 'البند', 'key', kind: _ColKind.summaryKey),
      _ColumnSpec('AMOUNT', 'المبلغ', 'amount', kind: _ColKind.money),
    ],
    chartTitleEn: 'Daily Revenue vs Expenses',
    chartTitleAr: 'الإيرادات مقابل المصروفات اليومية',
    chartUsesSecondary: true,
    breakdownTitleEn: 'Income Statement',
    breakdownTitleAr: 'قائمة الدخل',
  ),
];

/// One tab body: KPI cards, trend chart, breakdown bars, and the data table.
class _ReportTabView extends ConsumerWidget {
  final ReportsQuery query;
  final _ReportSpec spec;

  const _ReportTabView({super.key, required this.query, required this.spec});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ErpStrings.of(context);
    final currencyCode = ref.watch(workspaceInfoProvider).valueOrNull?.currency ?? 'YER';
    final currency = strings.currencyLabel(currencyCode);
    final async = ref.watch(reportProvider(query));

    return async.when(
      loading: () => const ErpLoadingState(),
      error: (e, _) => ErpErrorState(
        title: strings.t(spec.titleEn, spec.titleAr),
        message: e.toString(),
        onRetry: () => ref.invalidate(reportProvider(query)),
      ),
      data: (data) {
        final summary = (data['summary'] as Map?)?.cast<String, dynamic>() ?? {};
        final series = ((data['series'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => e.cast<String, dynamic>())
            .toList();
        final breakdown = ((data['breakdown'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => e.cast<String, dynamic>())
            .toList();
        final rows = ((data['rows'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => e.cast<String, dynamic>())
            .toList();

        return SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: ErpSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LayoutBuilder(
                builder: (ctx, c) {
                  final cols = c.maxWidth >= 1280
                      ? 4
                      : c.maxWidth >= 760
                          ? 3
                          : c.maxWidth >= 520
                              ? 2
                              : 1;
                  final w = (c.maxWidth - (cols - 1) * ErpSpacing.sm) / cols;
                  return Wrap(
                    spacing: ErpSpacing.sm,
                    runSpacing: ErpSpacing.sm,
                    children: [
                      for (final card in spec.cards)
                        SizedBox(
                          width: w,
                          child: ErpKpiCard(
                            key: Key('report-${spec.type}-${card.field}'),
                            label: strings.t(card.en, card.ar),
                            value: _formatValue(summary[card.field], card.kind, currency),
                            icon: card.icon,
                            iconColor: card.color,
                          ),
                        ),
                    ],
                  );
                },
              ),
              const SizedBox(height: ErpSpacing.md),
              if (series.isNotEmpty)
                _TrendCard(
                  title: strings.t(spec.chartTitleEn, spec.chartTitleAr),
                  series: series,
                  useSecondary: spec.chartUsesSecondary,
                  currency: currency,
                ),
              if (breakdown.isNotEmpty) ...[
                const SizedBox(height: ErpSpacing.md),
                _BreakdownCard(
                  title: strings.t(spec.breakdownTitleEn, spec.breakdownTitleAr),
                  items: breakdown,
                  currency: currency,
                ),
              ],
              const SizedBox(height: ErpSpacing.md),
              ErpDataTable<Map<String, dynamic>>(
                rows: rows,
                rowsPerPage: 12,
                emptyTitle: strings.t(
                  'No records in the selected period',
                  'لا توجد سجلات في الفترة المحددة',
                ),
                columns: [
                  for (final col in spec.columns)
                    ErpColumn(
                      label: strings.t(col.en, col.ar),
                      numeric: col.kind == _ColKind.money || col.kind == _ColKind.number || col.kind == _ColKind.percent,
                      cellBuilder: (row) => _cell(context, row, col, strings),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Formats a summary value for a KPI card.
String _formatValue(dynamic value, _ColKind kind, String currency) {
  final n = double.tryParse((value ?? '0').toString()) ?? 0;
  switch (kind) {
    case _ColKind.money:
      return '${NumberFormat('#,##0.00', 'en').format(n)} $currency';
    case _ColKind.percent:
      return '${n.toStringAsFixed(1)}%';
    case _ColKind.number:
      return NumberFormat('#,##0.##', 'en').format(n);
    default:
      return NumberFormat('#,##0.00', 'en').format(n);
  }
}

/// Renders one table cell with locale-aware alt text.
Widget _cell(
  BuildContext context,
  Map<String, dynamic> row,
  _ColumnSpec col,
  ErpStrings strings,
) {
  final raw = row[col.key];

  switch (col.kind) {
    case _ColKind.date:
      final dt = DateTime.tryParse((raw ?? '').toString());
      return Text(
        dt == null ? '-' : DateFormat('yyyy-MM-dd').format(dt.toLocal()),
        style: ErpTypography.caption(context),
      );
    case _ColKind.money:
      final n = double.tryParse((raw ?? '0').toString()) ?? 0;
      return Text(
        NumberFormat('#,##0.00', 'en').format(n),
        style: ErpTypography.tabular(context, weight: FontWeight.w600),
      );
    case _ColKind.number:
      final n = double.tryParse((raw ?? '0').toString()) ?? 0;
      return Text(
        NumberFormat('#,##0.##', 'en').format(n),
        style: ErpTypography.tabular(context),
      );
    case _ColKind.percent:
      final n = double.tryParse((raw ?? '0').toString()) ?? 0;
      return Text('${n.toStringAsFixed(1)}%', style: ErpTypography.tabular(context));
    case _ColKind.status:
      return ErpBadge(
        label: _statusLabel((raw ?? '').toString(), strings),
        tone: _statusTone((raw ?? '').toString()),
      );
    case _ColKind.summaryKey:
      return Text(_summaryLabel((raw ?? '').toString(), strings));
    case _ColKind.text:
      if (col.altKey != null && strings.isArabic) {
        final alt = (row[col.altKey!] ?? '').toString();
        if (alt.isNotEmpty) return Text(alt, overflow: TextOverflow.ellipsis);
      }
      return Text((raw ?? '-').toString(), overflow: TextOverflow.ellipsis);
  }
}

String _statusLabel(String status, ErpStrings strings) {
  switch (status) {
    case 'ACTIVE':
      return strings.t('Active', 'نشط');
    case 'INACTIVE':
      return strings.t('Inactive', 'غير نشط');
    case 'LOW':
      return strings.t('Low', 'منخفض');
    case 'OK':
      return strings.t('OK', 'جيد');
    case 'OUT':
      return strings.t('Out of Stock', 'نافد');
    case 'SALE':
      return strings.t('Sale', 'بيع');
    case 'RETURN':
      return strings.t('Return', 'مرتجع');
    case 'PURCHASE':
      return strings.t('Purchase', 'شراء');
    case 'EXPENSE':
      return strings.t('Expense', 'مصروف');
    case 'INCOME':
      return strings.t('Income', 'إيراد');
    case 'PAID':
      return strings.t('Paid', 'مدفوعة');
    case 'PARTIAL':
      return strings.t('Partial', 'جزئية');
    case 'POSTED':
      return strings.t('Posted', 'مرحّلة');
    case 'RETURNED':
      return strings.t('Returned', 'مرتجعة');
    case 'CANCELLED':
      return strings.t('Cancelled', 'ملغاة');
    case 'DRAFT':
      return strings.t('Draft', 'مسودة');
    default:
      return status;
  }
}

ErpBadgeTone _statusTone(String status) {
  switch (status) {
    case 'ACTIVE':
    case 'OK':
    case 'PAID':
    case 'POSTED':
    case 'SALE':
    case 'INCOME':
      return ErpBadgeTone.success;
    case 'LOW':
    case 'PARTIAL':
    case 'RETURN':
    case 'RETURNED':
    case 'EXPENSE':
      return ErpBadgeTone.warning;
    case 'OUT':
    case 'INACTIVE':
    case 'CANCELLED':
      return ErpBadgeTone.danger;
    default:
      return ErpBadgeTone.neutral;
  }
}

String _summaryLabel(String key, ErpStrings strings) {
  switch (key) {
    case 'Revenue':
      return strings.t('Revenue', 'الإيرادات');
    case 'Cogs':
      return strings.t('Cost of Goods Sold', 'تكلفة البضاعة المباعة');
    case 'GrossProfit':
      return strings.t('Gross Profit', 'الربح الإجمالي');
    case 'Expenses':
      return strings.t('Expenses', 'المصروفات');
    case 'OtherIncome':
      return strings.t('Other Income', 'إيرادات أخرى');
    case 'NetProfit':
      return strings.t('Net Profit', 'صافي الربح');
    case 'Purchases':
      return strings.t('Purchases', 'المشتريات');
    case 'Receivables':
      return strings.t('Receivables', 'ذمم العملاء');
    case 'Payables':
      return strings.t('Payables', 'ذمم الموردين');
    case 'StockValue':
      return strings.t('Stock Value', 'قيمة المخزون');
    default:
      return key;
  }
}

/// Revenue / expense / profit trend line chart.
class _TrendCard extends StatelessWidget {
  final String title;
  final List<Map<String, dynamic>> series;
  final bool useSecondary;
  final String currency;

  const _TrendCard({
    required this.title,
    required this.series,
    required this.useSecondary,
    required this.currency,
  });

  @override
  Widget build(BuildContext context) {
    final strings = ErpStrings.of(context);
    final spots = <FlSpot>[];
    double maxVal = 0;
    for (var i = 0; i < series.length; i++) {
      final v = useSecondary
          ? (series[i]['secondary'] as num?)?.toDouble() ?? 0
          : (series[i]['value'] as num?)?.toDouble() ?? 0;
      if (v > maxVal) maxVal = v;
      spots.add(FlSpot(i.toDouble(), v));
    }
    final safeMax = maxVal > 0 ? maxVal * 1.2 : 100.0;

    return ErpCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ErpSectionHeader(
            title: title,
            subtitle: strings.t('Values in $currency', 'القيم بـ $currency'),
          ),
          const SizedBox(height: ErpSpacing.sm),
          SizedBox(
            height: 220,
            child: LineChart(
              duration: const Duration(milliseconds: 380),
              LineChartData(
                minY: 0,
                maxY: safeMax,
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
                      reservedSize: 52,
                      getTitlesWidget: (val, _) => Text(
                        NumberFormat.compact().format(val),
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
                    spots: spots,
                    isCurved: true,
                    color: ErpColors.primary,
                    barWidth: 3,
                    dotData: const FlDotData(show: false),
                    belowBarData: BarAreaData(
                      show: true,
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          ErpColors.primary.withValues(alpha: 0.24),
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

/// Horizontal value bars for payment mix, suppliers, accounts, etc.
class _BreakdownCard extends StatelessWidget {
  final String title;
  final List<Map<String, dynamic>> items;
  final String currency;

  const _BreakdownCard({
    required this.title,
    required this.items,
    required this.currency,
  });

  @override
  Widget build(BuildContext context) {
    final strings = ErpStrings.of(context);
    final values = items
        .map((e) => double.tryParse((e['value'] ?? '0').toString()) ?? 0)
        .toList();
    final maxVal = values.fold<double>(0, (m, v) => v.abs() > m ? v.abs() : m);

    return ErpCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ErpSectionHeader(title: title),
          const SizedBox(height: ErpSpacing.sm),
          for (var i = 0; i < items.length && i < 8; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: ErpSpacing.sm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          strings.isArabic
                              ? (items[i]['labelAr'] ?? items[i]['label'] ?? '-').toString()
                              : (items[i]['label'] ?? '-').toString(),
                          overflow: TextOverflow.ellipsis,
                          style: ErpTypography.body(context),
                        ),
                      ),
                      Text(
                        '${NumberFormat('#,##0.00', 'en').format(values[i])} $currency',
                        style: ErpTypography.tabular(context, weight: FontWeight.w600),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      minHeight: 6,
                      value: maxVal > 0 ? (values[i].abs() / maxVal).clamp(0.0, 1.0) : 0,
                      backgroundColor: ErpColors.surfaceSubtle(context),
                      color: ErpColors.chartPalette[i % ErpColors.chartPalette.length],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
