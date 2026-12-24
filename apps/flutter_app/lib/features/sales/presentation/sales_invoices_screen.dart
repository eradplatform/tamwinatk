import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/hardware/printer/receipt_printer.dart';
import '../../../core/l10n/erp_strings.dart';
import '../../../core/network/dio_client.dart';
import 'sales_providers.dart';

/// Full POS invoice archive with reprint and held-order management.
///
/// Aggregates every posted/returned invoice for the company (up to the latest
/// 500) and exposes the same 80mm receipt printing path used by the POS.
class SalesInvoicesScreen extends ConsumerStatefulWidget {
  const SalesInvoicesScreen({super.key});

  @override
  ConsumerState<SalesInvoicesScreen> createState() => _SalesInvoicesScreenState();
}

class _SalesInvoicesScreenState extends ConsumerState<SalesInvoicesScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);
  final _searchCtrl = TextEditingController();
  String _search = '';
  String _status = 'ALL';

  @override
  void dispose() {
    _tabs.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  String _errMsg(Object e) {
    if (e is DioException) {
      final data = e.response?.data;
      if (data is Map && data['message'] != null) {
        final m = data['message'];
        return m is List ? m.join(', ') : m.toString();
      }
      return e.message ?? e.toString();
    }
    return e.toString();
  }

  double _num(dynamic value) =>
      double.tryParse((value ?? '0').toString()) ?? 0;

  String _fmt(dynamic value) => _num(value).toStringAsFixed(2);

  String _fmtMoney(dynamic value) =>
      NumberFormat('#,##0.00', 'en').format(_num(value));

  String _fmtQty(dynamic value) {
    final n = _num(value);
    if (n == n.roundToDouble()) return n.toStringAsFixed(0);
    return n.toStringAsFixed(2);
  }

  String _fmtDate(String? raw) {
    final dt = DateTime.tryParse(raw ?? '');
    if (dt == null) return '-';
    return DateFormat('yyyy-MM-dd  hh:mm a').format(dt.toLocal());
  }

  String _statusLabel(String status, ErpStrings strings) {
    switch (status) {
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
      case 'PAID':
      case 'POSTED':
        return ErpBadgeTone.success;
      case 'PARTIAL':
        return ErpBadgeTone.info;
      case 'RETURNED':
        return ErpBadgeTone.warning;
      case 'CANCELLED':
        return ErpBadgeTone.danger;
      default:
        return ErpBadgeTone.neutral;
    }
  }

  String _paymentLabel(String method, ErpStrings strings) {
    switch (method) {
      case 'CASH':
        return strings.t('Cash', 'نقداً');
      case 'CARD':
        return strings.t('Card', 'بطاقة');
      case 'WALLET':
        return strings.t('Wallet', 'محفظة');
      case 'CREDIT':
        return strings.t('Credit', 'آجل');
      default:
        return method;
    }
  }

  /// Locale-aware product name for an invoice line.
  String _itemName(Map<String, dynamic> item, ErpStrings strings) {
    final product = (item['product'] as Map?) ?? const {};
    final nameEn = (product['name'] ?? '').toString();
    final nameAr = (product['nameAr'] ?? '').toString();
    final name = strings.isArabic
        ? (nameAr.isNotEmpty ? nameAr : nameEn)
        : (nameEn.isNotEmpty ? nameEn : nameAr);
    return name.isEmpty ? (item['productId'] ?? '').toString() : name;
  }

  String _paymentSummary(Map<String, dynamic> inv, ErpStrings strings) {
    final payments =
        (inv['payments'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
    if (payments.isEmpty) {
      return _num(inv['paidAmount']) > 0
          ? strings.t('Paid', 'مدفوعة')
          : strings.t('Unpaid', 'غير مدفوعة');
    }
    final methods = <String>{};
    for (final p in payments) {
      final method = (p['method'] ?? '').toString();
      if (method.isNotEmpty) methods.add(_paymentLabel(method, strings));
    }
    return methods.isEmpty ? '-' : methods.join(' + ');
  }

  List<Map<String, dynamic>> _filterByQuery(
    List<Map<String, dynamic>> rows,
  ) {
    final query = _search.trim().toLowerCase();
    if (query.isEmpty) return rows;
    return rows.where((r) {
      final customer = (r['customer'] as Map?)?['name'] ?? '';
      final customerAr = (r['customer'] as Map?)?['nameAr'] ?? '';
      final phone = (r['customer'] as Map?)?['phone'] ?? '';
      final payments =
          (r['payments'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
      final methods = payments.map((p) => p['method'] ?? '').join(' ');
      return (r['invoiceNumber'] ?? '')
              .toString()
              .toLowerCase()
              .contains(query) ||
          customer.toString().toLowerCase().contains(query) ||
          customerAr.toString().toLowerCase().contains(query) ||
          phone.toString().toLowerCase().contains(query) ||
          (r['status'] ?? '').toString().toLowerCase().contains(query) ||
          methods.toString().toLowerCase().contains(query);
    }).toList();
  }

  List<Map<String, dynamic>> _filterRows(List<Map<String, dynamic>> rows) {
    final byStatus = rows.where((r) {
      final status = (r['status'] ?? '').toString();
      final isReturn = r['isReturn'] == true;
      if (_status == 'RETURNS') return isReturn;
      if (_status == 'ALL') return true;
      return status == _status;
    }).toList();
    return _filterByQuery(byStatus);
  }

  void _refresh() {
    ref.invalidate(salesInvoiceArchiveProvider);
    ref.invalidate(salesInvoicesProvider);
    ref.invalidate(heldSalesProvider);
  }

  /// Reprints the invoice through the shared 80mm receipt printer adapter.
  Future<void> _reprint(Map<String, dynamic> inv) async {
    final strings = ErpStrings.of(context);
    final items =
        (inv['items'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
    final total = _num(inv['totalAmount']);
    final paid = _num(inv['paidAmount']);
    final change = paid > total ? paid - total : 0.0;
    final timestamp =
        DateTime.tryParse((inv['createdAt'] ?? '').toString())?.toLocal() ??
            DateTime.now();

    try {
      await createReceiptPrinter().printReceipt(
        invoiceNumber: (inv['invoiceNumber'] ?? '').toString(),
        timestamp: timestamp,
        lines: items.map((item) {
          return {
            'name': _itemName(item, strings),
            'qty': _fmtQty(item['quantity']),
            'price': _fmt(item['unitPrice']),
            'total': _fmt(item['totalAmount']),
          };
        }).toList(),
        subtotal: _fmt(inv['subtotal']),
        discount: _fmt(inv['discountAmount']),
        tax: _fmt(inv['taxAmount']),
        total: _fmt(inv['totalAmount']),
        paid: _fmt(inv['paidAmount']),
        change: _fmt(change),
        storeName: strings.appName,
        isArabic: strings.isArabic,
      );
      if (!mounted) return;
      ErpToast.show(
        context,
        strings.t(
          'Invoice ${inv['invoiceNumber']} sent to printer',
          'تم إرسال الفاتورة ${inv['invoiceNumber']} إلى الطباعة',
        ),
        tone: ErpBadgeTone.success,
      );
    } catch (e) {
      if (mounted) {
        ErpToast.show(context, _errMsg(e), tone: ErpBadgeTone.danger);
      }
    }
  }

  /// Full invoice breakdown with line items, totals, and payments.
  Future<void> _showDetails(Map<String, dynamic> inv) async {
    final strings = ErpStrings.of(context);
    final items =
        (inv['items'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
    final payments =
        (inv['payments'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
    final customer = (inv['customer'] as Map<String, dynamic>?) ?? const {};
    final status = (inv['status'] ?? '').toString();
    final total = _num(inv['totalAmount']);
    final paid = _num(inv['paidAmount']);
    final remaining = total - paid; // positive = owed, negative = change
    final change = paid > total ? paid - total : 0.0;

    Widget totalRow(String label, String value, {bool bold = false}) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: [
            Expanded(child: Text(label, style: ErpTypography.caption(context))),
            Text(
              value,
              style: bold
                  ? ErpTypography.tabular(context, weight: FontWeight.w700)
                  : ErpTypography.tabular(context),
            ),
          ],
        ),
      );
    }

    await showErpDialog<void>(
      context: context,
      title: strings.t('Invoice Details', 'تفاصيل الفاتورة'),
      subtitle: (inv['invoiceNumber'] ?? '').toString(),
      maxWidth: 620,
      builder: (ctx) => SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Wrap(
              spacing: ErpSpacing.sm,
              runSpacing: 4,
              children: [
                ErpBadge(
                  label: _statusLabel(status, strings),
                  tone: _statusTone(status),
                ),
                if (inv['isReturn'] == true)
                  ErpBadge(
                    label: strings.t('RETURN DOC', 'مستند مرتجع'),
                    tone: ErpBadgeTone.warning,
                  ),
                ErpBadge(
                  label: _fmtDate((inv['createdAt'] ?? '').toString()),
                  tone: ErpBadgeTone.neutral,
                ),
              ],
            ),
            const SizedBox(height: ErpSpacing.sm),
            Text(
              strings.t(
                'Customer: ${customer['name'] ?? 'Walk-in'}',
                'العميل: ${customer['name'] ?? 'عميل نقدي'}',
              ),
              style: ErpTypography.body(ctx),
            ),
            const Divider(height: 20),
            for (final item in items)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _itemName(item, strings),
                            style: ErpTypography.body(ctx),
                          ),
                          Text(
                            '${_fmtQty(item['quantity'])} × ${_fmt(item['unitPrice'])}',
                            style: ErpTypography.caption(ctx),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      _fmt(item['totalAmount']),
                      style: ErpTypography.tabular(ctx),
                    ),
                  ],
                ),
              ),
            const Divider(height: 18),
            totalRow(strings.t('Subtotal', 'المجموع الفرعي'), _fmt(inv['subtotal'])),
            if (_num(inv['discountAmount']) > 0)
              totalRow(
                strings.t('Discount', 'الخصم'),
                '-${_fmt(inv['discountAmount'])}',
              ),
            totalRow(strings.t('Tax', 'الضريبة'), _fmt(inv['taxAmount'])),
            totalRow(strings.t('Total', 'الإجمالي'), _fmt(inv['totalAmount']), bold: true),
            totalRow(strings.t('Paid', 'المدفوع'), _fmt(inv['paidAmount'])),
            if (remaining > 0)
              totalRow(strings.t('Remaining', 'المتبقي'), _fmt(remaining), bold: true),
            if (change > 0)
              totalRow(strings.t('Change', 'الباقي'), _fmt(change), bold: true),
            if (payments.isNotEmpty) ...[
              const Divider(height: 18),
              Text(strings.t('Payments', 'المدفوعات'), style: ErpTypography.h3(ctx)),
              for (final p in payments)
                totalRow(
                  _paymentLabel((p['method'] ?? '').toString(), strings),
                  _fmt(p['amount']),
                ),
            ],
            const SizedBox(height: ErpSpacing.md),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                ErpButton(
                  label: strings.t('Close', 'إغلاق'),
                  variant: ErpButtonVariant.secondary,
                  onPressed: () => Navigator.of(ctx).pop(),
                ),
                const SizedBox(width: ErpSpacing.xs),
                ErpButton(
                  label: strings.t('Print Receipt', 'طباعة الفاتورة'),
                  icon: Icons.print_rounded,
                  onPressed: () => _reprint(inv),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _cancelInvoice(Map<String, dynamic> inv) async {
    final strings = ErpStrings.of(context);
    final confirmed = await showErpConfirmDialog(
      context: context,
      title: strings.t('Cancel Invoice', 'إلغاء الفاتورة'),
      message: strings.t(
        'Cancel ${inv['invoiceNumber']} and restore inventory & receivable?',
        'إلغاء ${inv['invoiceNumber']} واستعادة المخزون والذمم المدينة؟',
      ),
      confirmLabel: strings.t('Cancel Sale', 'إلغاء البيع'),
      cancelLabel: strings.t('Back', 'رجوع'),
      isDanger: true,
    );
    if (!confirmed || !mounted) return;
    try {
      await ref.read(dioProvider).post('/sales/${inv['id']}/cancel');
      _refresh();
      if (mounted) {
        ErpToast.show(
          context,
          strings.t(
            'Invoice ${inv['invoiceNumber']} cancelled',
            'تم إلغاء الفاتورة ${inv['invoiceNumber']}',
          ),
          tone: ErpBadgeTone.warning,
        );
      }
    } catch (e) {
      if (mounted) ErpToast.show(context, _errMsg(e), tone: ErpBadgeTone.danger);
    }
  }

  Future<void> _resumeHeld(Map<String, dynamic> inv) async {
    final strings = ErpStrings.of(context);
    final confirmed = await showErpConfirmDialog(
      context: context,
      title: strings.t('Resume Held Order', 'استئناف الطلب المعلق'),
      message: strings.t(
        'Post ${inv['invoiceNumber']} as a completed sale and deduct warehouse stock?',
        'ترحيل ${inv['invoiceNumber']} كعملية بيع مكتملة وخصم المخزون؟',
      ),
      confirmLabel: strings.t('Post Sale', 'ترحيل البيع'),
    );
    if (!confirmed || !mounted) return;
    try {
      await ref.read(dioProvider).post('/sales/${inv['id']}/resume', data: {});
      _refresh();
      if (mounted) {
        ErpToast.show(
          context,
          strings.t(
            'Held order ${inv['invoiceNumber']} posted',
            'تم ترحيل الطلب المعلق ${inv['invoiceNumber']}',
          ),
          tone: ErpBadgeTone.success,
        );
        _tabs.animateTo(0);
      }
    } catch (e) {
      if (mounted) ErpToast.show(context, _errMsg(e), tone: ErpBadgeTone.danger);
    }
  }

  Widget _actionItem(
    BuildContext context,
    IconData icon,
    String label, {
    Color? color,
  }) {
    return Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: ErpSpacing.xs),
        Text(label, style: ErpTypography.body(context).copyWith(color: color)),
      ],
    );
  }

  Widget _invoiceActions(Map<String, dynamic> inv, ErpStrings strings) {
    final status = (inv['status'] ?? '').toString();
    final cancellable = status != 'CANCELLED' && inv['isReturn'] != true;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          key: Key('reprint-${inv['id']}'),
          tooltip: strings.t('Reprint Receipt', 'إعادة طباعة الفاتورة'),
          icon: const Icon(Icons.print_outlined, size: 18),
          onPressed: () => _reprint(inv),
        ),
        PopupMenuButton<String>(
          key: Key('invoice-actions-${inv['id']}'),
          tooltip: strings.t('Actions', 'إجراءات'),
          icon: const Icon(Icons.more_vert, size: 18),
          onSelected: (action) {
            switch (action) {
              case 'details':
                _showDetails(inv);
              case 'print':
                _reprint(inv);
              case 'cancel':
                _cancelInvoice(inv);
            }
          },
          itemBuilder: (menuCtx) => [
            PopupMenuItem(
              value: 'details',
              child: _actionItem(
                menuCtx,
                Icons.info_outline,
                strings.t('Details', 'التفاصيل'),
              ),
            ),
            PopupMenuItem(
              value: 'print',
              child: _actionItem(
                menuCtx,
                Icons.print_outlined,
                strings.t('Print Receipt', 'طباعة الفاتورة'),
              ),
            ),
            if (cancellable)
              PopupMenuItem(
                value: 'cancel',
                child: _actionItem(
                  menuCtx,
                  Icons.cancel_outlined,
                  strings.t('Cancel Sale', 'إلغاء البيع'),
                  color: ErpColors.danger,
                ),
              ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = ErpStrings.of(context);
    final async = ref.watch(salesInvoiceArchiveProvider);
    final heldAsync = ref.watch(heldSalesProvider);
    final allRows = async.valueOrNull ?? const <Map<String, dynamic>>[];
    final rows = _filterRows(allRows);
    final heldRows = _filterByQuery(heldAsync.valueOrNull ?? const []);

    var salesVolume = 0.0;
    var collected = 0.0;
    var creditVolume = 0.0;
    var returnsCount = 0;
    for (final row in rows) {
      if (row['isReturn'] == true || row['status'] == 'RETURNED') {
        returnsCount++;
        continue;
      }
      if (row['status'] == 'CANCELLED') continue;
      final total = _num(row['totalAmount']);
      // Cash tendered can exceed the total when change is given; only count
      // what was actually owed as collected and clamp credit at zero.
      final paid = _num(row['paidAmount']);
      salesVolume += total;
      collected += paid > total ? total : paid;
      if (total > paid) creditVolume += total - paid;
    }

    return Padding(
      padding: const EdgeInsets.all(ErpSpacing.md),
      child: NestedScrollView(
        headerSliverBuilder: (context, _) => [
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
          ErpSectionHeader(
            title: strings.t('Invoices & Orders', 'الفواتير والطلبات'),
            subtitle: strings.t(
              'Every POS invoice, reprintable at any time, plus the held order queue',
              'كل فواتير نقطة البيع قابلة لإعادة الطباعة في أي وقت، مع طلبات البيع المعلقة',
            ),
            trailing: ErpButton(
              label: strings.t('Refresh', 'تحديث'),
              variant: ErpButtonVariant.secondary,
              icon: Icons.refresh,
              onPressed: _refresh,
            ),
          ),
          const SizedBox(height: ErpSpacing.md),
          LayoutBuilder(
            builder: (ctx, c) {
              final cols = c.maxWidth >= 1200 ? 4 : 2;
              final w = (c.maxWidth - (cols - 1) * ErpSpacing.sm) / cols;
              return Wrap(
                spacing: ErpSpacing.sm,
                runSpacing: ErpSpacing.sm,
                children: [
                  SizedBox(
                    width: w,
                    child: ErpKpiCard(
                      key: const Key('invoices-kpi-count'),
                      label: strings.t('Total Invoices', 'إجمالي الفواتير'),
                      value: '${rows.length}',
                      icon: Icons.receipt_long_outlined,
                      subtitle: strings.t(
                        '$returnsCount returns',
                        'منها $returnsCount مرتجع',
                      ),
                    ),
                  ),
                  SizedBox(
                    width: w,
                    child: ErpKpiCard(
                      key: const Key('invoices-kpi-sales'),
                      label: strings.t('Sales Volume', 'حجم المبيعات'),
                      value: strings.t('${_fmtMoney(salesVolume)} YER', '${_fmtMoney(salesVolume)} ر.ي'),
                      icon: Icons.payments_outlined,
                      iconColor: ErpColors.success,
                    ),
                  ),
                  SizedBox(
                    width: w,
                    child: ErpKpiCard(
                      key: const Key('invoices-kpi-collected'),
                      label: strings.t('Collected', 'إجمالي المحصّل'),
                      value: strings.t('${_fmtMoney(collected)} YER', '${_fmtMoney(collected)} ر.ي'),
                      icon: Icons.account_balance_wallet_outlined,
                      iconColor: ErpColors.info,
                    ),
                  ),
                  SizedBox(
                    width: w,
                    child: ErpKpiCard(
                      key: const Key('invoices-kpi-credit'),
                      label: strings.t('On Credit', 'الآجل / المتبقي'),
                      value: strings.t('${_fmtMoney(creditVolume)} YER', '${_fmtMoney(creditVolume)} ر.ي'),
                      icon: Icons.schedule_outlined,
                      iconColor: ErpColors.warning,
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: ErpSpacing.md),
          Wrap(
            spacing: ErpSpacing.sm,
            runSpacing: ErpSpacing.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 360,
                child: TextField(
                  key: const Key('invoices-search'),
                  controller: _searchCtrl,
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search, size: 18),
                    hintText: strings.t(
                      'Search invoice number, customer, phone, payment...',
                      'ابحث برقم الفاتورة أو العميل أو الهاتف أو طريقة الدفع...',
                    ),
                    isDense: true,
                    suffixIcon: VoiceMicButton(
                      controller: _searchCtrl,
                      onTextRecognized: (v) => setState(() => _search = v),
                    ),
                  ),
                  onChanged: (v) => setState(() => _search = v),
                ),
              ),
              for (final entry in <String, String>{
                'ALL': strings.t('All', 'الكل'),
                'PAID': strings.t('Paid', 'مدفوعة'),
                'PARTIAL': strings.t('Partial', 'جزئية'),
                'POSTED': strings.t('Posted', 'مرحّلة'),
                'RETURNS': strings.t('Returns', 'مرتجعات'),
                'CANCELLED': strings.t('Cancelled', 'ملغاة'),
              }.entries)
                ChoiceChip(
                  label: Text(entry.value),
                  selected: _status == entry.key,
                  onSelected: (_) => setState(() => _status = entry.key),
                ),
              ErpButton(
                label: strings.t('Reset', 'إعادة تعيين'),
                variant: ErpButtonVariant.secondary,
                onPressed: () {
                  _searchCtrl.clear();
                  setState(() {
                    _search = '';
                    _status = 'ALL';
                  });
                },
              ),
            ],
          ),
          const SizedBox(height: ErpSpacing.md),
          ErpCard(
            padding: const EdgeInsets.symmetric(horizontal: ErpSpacing.sm),
            child: TabBar(
              controller: _tabs,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              tabs: [
                Tab(
                  icon: const Icon(Icons.receipt_long_outlined, size: 18),
                  text: strings.t('Invoices', 'الفواتير'),
                ),
                Tab(
                  icon: const Icon(Icons.pending_actions_outlined, size: 18),
                  text: strings.t('Held Orders', 'الطلبات المعلقة'),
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
                async.when(
                  loading: () => const ErpLoadingState(),
                  error: (e, _) => ErpErrorState(
                    title: strings.t('Invoices & Orders', 'الفواتير والطلبات'),
                    message: _errMsg(e),
                    onRetry: () => ref.invalidate(salesInvoiceArchiveProvider),
                  ),
                  data: (_) => SingleChildScrollView(
                    child: ErpDataTable<Map<String, dynamic>>(
                      rows: rows,
                      emptyTitle: strings.t(
                        'No invoices match the current filters',
                        'لا توجد فواتير مطابقة للفلاتر الحالية',
                      ),
                      onRowTap: _showDetails,
                      columns: [
                        ErpColumn(
                          label: strings.t('INVOICE', 'الفاتورة'),
                          cellBuilder: (r) => Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                (r['invoiceNumber'] ?? '').toString(),
                                style: ErpTypography.tabular(context,
                                    weight: FontWeight.w700),
                              ),
                              if (r['isReturn'] == true) ...[
                                const SizedBox(width: 4),
                                const Icon(
                                  Icons.assignment_return_outlined,
                                  size: 14,
                                  color: ErpColors.warning,
                                ),
                              ],
                            ],
                          ),
                        ),
                        ErpColumn(
                          label: strings.t('DATE', 'التاريخ'),
                          cellBuilder: (r) => Text(
                            _fmtDate((r['createdAt'] ?? '').toString()),
                            style: ErpTypography.caption(context),
                          ),
                        ),
                        ErpColumn(
                          label: strings.t('CUSTOMER', 'العميل'),
                          cellBuilder: (r) => Text(
                            (r['customer'] as Map?)?['name']?.toString() ??
                                strings.t('Walk-in', 'عميل نقدي'),
                          ),
                        ),
                        ErpColumn(
                          label: strings.t('PAYMENT', 'الدفع'),
                          cellBuilder: (r) => Text(
                            _paymentSummary(r, strings),
                            style: ErpTypography.caption(context),
                          ),
                        ),
                        ErpColumn(
                          label: strings.t('STATUS', 'الحالة'),
                          cellBuilder: (r) => ErpBadge(
                            label: _statusLabel(
                              (r['status'] ?? '').toString(),
                              strings,
                            ),
                            tone: _statusTone((r['status'] ?? '').toString()),
                          ),
                        ),
                        ErpColumn(
                          label: strings.t('TOTAL', 'الإجمالي'),
                          numeric: true,
                          cellBuilder: (r) => Text(
                            _fmt(r['totalAmount']),
                            style: ErpTypography.tabular(context,
                                weight: FontWeight.w600),
                          ),
                        ),
                        ErpColumn(
                          label: strings.t('PAID', 'المدفوع'),
                          numeric: true,
                          cellBuilder: (r) => Text(
                            _fmt(r['paidAmount']),
                            style: ErpTypography.tabular(context),
                          ),
                        ),
                        ErpColumn(
                          label: strings.t('REMAINING', 'المتبقي'),
                          numeric: true,
                          cellBuilder: (r) {
                            final raw =
                                _num(r['totalAmount']) - _num(r['paidAmount']);
                            // Overpayment is simply change, not negative credit.
                            final remaining = raw < 0 ? 0.0 : raw;
                            return Text(
                              _fmt(remaining),
                              style: ErpTypography.tabular(context,
                                      weight: FontWeight.w600)
                                  .copyWith(
                                color: remaining > 0
                                    ? ErpColors.warning
                                    : ErpColors.success,
                              ),
                            );
                          },
                        ),
                        ErpColumn(
                          label: strings.t('ACTIONS', 'إجراءات'),
                          cellBuilder: (r) => _invoiceActions(r, strings),
                        ),
                      ],
                    ),
                  ),
                ),
                heldAsync.when(
                  loading: () => const ErpLoadingState(),
                  error: (e, _) => ErpErrorState(
                    title: strings.t('Held Orders', 'الطلبات المعلقة'),
                    message: _errMsg(e),
                    onRetry: () => ref.invalidate(heldSalesProvider),
                  ),
                  data: (_) => SingleChildScrollView(
                    child: ErpDataTable<Map<String, dynamic>>(
                      rows: heldRows,
                      emptyTitle: strings.t(
                        'No held orders queued',
                        'لا توجد طلبات معلقة',
                      ),
                      columns: [
                        ErpColumn(
                          label: strings.t('ORDER REF', 'مرجع الطلب'),
                          cellBuilder: (r) => Text(
                            (r['invoiceNumber'] ?? '').toString(),
                            style: ErpTypography.tabular(context,
                                weight: FontWeight.w700),
                          ),
                        ),
                        ErpColumn(
                          label: strings.t('DATE', 'التاريخ'),
                          cellBuilder: (r) => Text(
                            _fmtDate((r['createdAt'] ?? '').toString()),
                            style: ErpTypography.caption(context),
                          ),
                        ),
                        ErpColumn(
                          label: strings.t('CUSTOMER', 'العميل'),
                          cellBuilder: (r) => Text(
                            (r['customer'] as Map?)?['name']?.toString() ??
                                strings.t('Walk-in', 'عميل نقدي'),
                          ),
                        ),
                        ErpColumn(
                          label: strings.t('ITEMS', 'الأصناف'),
                          numeric: true,
                          cellBuilder: (r) => Text(
                            '${(r['items'] as List<dynamic>? ?? []).length}',
                            style: ErpTypography.tabular(context),
                          ),
                        ),
                        ErpColumn(
                          label: strings.t('TOTAL', 'الإجمالي'),
                          numeric: true,
                          cellBuilder: (r) => Text(
                            _fmt(r['totalAmount']),
                            style: ErpTypography.tabular(context,
                                weight: FontWeight.w600),
                          ),
                        ),
                        ErpColumn(
                          label: strings.t('ACTIONS', 'إجراءات'),
                          cellBuilder: (r) => Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ErpButton(
                                label: strings.t('Resume & Post', 'استئناف وترحيل'),
                                icon: Icons.play_arrow_outlined,
                                onPressed: () => _resumeHeld(r),
                              ),
                              const SizedBox(width: 6),
                              IconButton(
                                tooltip: strings.t(
                                  'Discard held order',
                                  'حذف الطلب المعلق',
                                ),
                                icon: const Icon(
                                  Icons.delete_outline,
                                  size: 18,
                                  color: ErpColors.danger,
                                ),
                                onPressed: () => _cancelInvoice(r),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
  }
}
