import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/l10n/erp_strings.dart';
import '../../../core/network/dio_client.dart';
import 'sales_providers.dart';

export 'sales_providers.dart';

/// Enterprise Sales Invoices, Held Carts, Cancellations & Returns screen.
class SalesScreen extends ConsumerStatefulWidget {
  /// Optional initial tab: 0 = Sales & Returns, 1 = Held Carts.
  final int initialIndex;

  const SalesScreen({super.key, this.initialIndex = 0});

  @override
  ConsumerState<SalesScreen> createState() => _SalesScreenState();
}

class _SalesScreenState extends ConsumerState<SalesScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialIndex.clamp(0, 1),
    );
  }

  @override
  void didUpdateWidget(covariant SalesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialIndex != widget.initialIndex) {
      final target = widget.initialIndex.clamp(0, 1);
      if (_tabController.index != target) _tabController.animateTo(target);
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _refreshAll() {
    ref.invalidate(salesInvoicesProvider);
    ref.invalidate(heldSalesProvider);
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
      isDanger: true,
    );
    if (!confirmed || !mounted) return;
    try {
      await ref.read(dioProvider).post('/sales/${inv['id']}/cancel');
      _refreshAll();
      if (mounted) {
        ErpToast.show(
          context,
          strings.t('Invoice ${inv['invoiceNumber']} cancelled', 'تم إلغاء الفاتورة ${inv['invoiceNumber']}'),
          tone: ErpBadgeTone.warning,
        );
      }
    } catch (e) {
      if (mounted) ErpToast.show(context, _errMsg(e), tone: ErpBadgeTone.danger);
    }
  }

  Future<void> _resumeHeldSale(Map<String, dynamic> inv) async {
    final strings = ErpStrings.of(context);
    final confirmed = await showErpConfirmDialog(
      context: context,
      title: strings.t('Resume Held Sale', 'استئناف البيع المعلق'),
      message: strings.t(
        'Post ${inv['invoiceNumber']} as a completed sale and deduct warehouse stock?',
        'ترحيل ${inv['invoiceNumber']} كعملية بيع مكتملة وخصم المخزون؟',
      ),
      confirmLabel: strings.t('Post Sale', 'ترحيل البيع'),
    );
    if (!confirmed || !mounted) return;
    try {
      await ref.read(dioProvider).post('/sales/${inv['id']}/resume', data: {});
      _refreshAll();
      if (mounted) {
        ErpToast.show(
          context,
          strings.t('Held sale ${inv['invoiceNumber']} posted', 'تم ترحيل البيع المعلق ${inv['invoiceNumber']}'),
          tone: ErpBadgeTone.success,
        );
        _tabController.animateTo(0);
      }
    } catch (e) {
      if (mounted) ErpToast.show(context, _errMsg(e), tone: ErpBadgeTone.danger);
    }
  }

  Future<void> _openReturnDialog(Map<String, dynamic> inv) async {
    final strings = ErpStrings.of(context);
    final items = (inv['items'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
    if (items.isEmpty) {
      ErpToast.show(
        context,
        strings.t('Invoice has no returnable line items', 'لا تحتوي الفاتورة على أصناف قابلة للإرجاع'),
        tone: ErpBadgeTone.warning,
      );
      return;
    }

    final qtyControllers = [
      for (final item in items) TextEditingController(text: item['quantity']?.toString() ?? '1'),
    ];
    final reasonCtrl = TextEditingController();
    String refundMethod = 'CASH';
    bool saving = false;

    await showErpDialog<void>(
      context: context,
      title: strings.t('Process Sales Return', 'معالجة مرتجع مبيعات'),
      subtitle: strings.t(
        'Invoice ${inv['invoiceNumber']} (per-line return quantities validated by server)',
        'الفاتورة ${inv['invoiceNumber']} (يتم التحقق من كميات الإرجاع لكل بند من الخادم)',
      ),
      maxWidth: 620,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            ErpDropdown<String>(
              label: strings.t('Refund Method', 'طريقة الاسترداد'),
              value: refundMethod,
              items: [
                DropdownMenuItem(value: 'CASH', child: Text(strings.t('Cash', 'نقداً'))),
                DropdownMenuItem(value: 'CARD', child: Text(strings.t('Card', 'بطاقة'))),
                DropdownMenuItem(value: 'WALLET', child: Text(strings.t('Wallet', 'محفظة إلكترونية'))),
                DropdownMenuItem(value: 'CREDIT', child: Text(strings.t('Customer Credit', 'رصيد العميل'))),
              ],
              onChanged: (v) {
                if (v != null) setModalState(() => refundMethod = v);
              },
            ),
            const SizedBox(height: ErpSpacing.sm),
            ErpTextField(
              label: strings.t('Return Reason', 'سبب الإرجاع'),
              controller: reasonCtrl,
              hintText: strings.t('Damaged / Customer request', 'تالف / طلب العميل'),
            ),
            const SizedBox(height: ErpSpacing.sm),
            Text(strings.t('Line Items', 'بنود الفاتورة'), style: ErpTypography.h3(ctx)),
            const SizedBox(height: ErpSpacing.xs),
            for (int i = 0; i < items.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: ErpSpacing.xs),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            (items[i]['product'] as Map<String, dynamic>?)?['name']?.toString() ??
                                items[i]['productId'].toString(),
                            style: ErpTypography.body(ctx),
                          ),
                          Text(
                            strings.t(
                              'Sold: ${items[i]['quantity']} @ ${items[i]['unitPrice']}',
                              'المباع: ${items[i]['quantity']} بسعر ${items[i]['unitPrice']}',
                            ),
                            style: ErpTypography.caption(ctx),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(
                      width: 110,
                      child: ErpTextField(
                        label: i == 0 ? strings.t('Return Qty', 'كمية الإرجاع') : null,
                        controller: qtyControllers[i],
                        keyboardType: TextInputType.number,
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: ErpSpacing.md),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                ErpButton(
                  label: strings.t('Cancel', 'إلغاء'),
                  variant: ErpButtonVariant.secondary,
                  onPressed: () => Navigator.of(ctx).pop(),
                ),
                const SizedBox(width: ErpSpacing.xs),
                ErpButton(
                  label: strings.t('Submit Return', 'تأكيد الإرجاع'),
                  variant: ErpButtonVariant.danger,
                  isLoading: saving,
                  onPressed: () async {
                    final payloadItems = <Map<String, dynamic>>[];
                    for (int i = 0; i < items.length; i++) {
                      final q = qtyControllers[i].text.trim();
                      final parsed = double.tryParse(q) ?? 0;
                      if (parsed > 0) {
                        payloadItems.add({
                          'productId': items[i]['productId'],
                          'unitId': items[i]['unitId'],
                          'quantity': q,
                          'unitPrice': items[i]['unitPrice'].toString(),
                        });
                      }
                    }
                    if (payloadItems.isEmpty) {
                      ErpToast.show(
                        context,
                        strings.t('Enter a positive quantity on at least one item', 'أدخل كمية موجبة لصنف واحد على الأقل'),
                        tone: ErpBadgeTone.warning,
                      );
                      return;
                    }
                    setModalState(() => saving = true);
                    try {
                      await ref.read(dioProvider).post(
                        '/sales/${inv['id']}/return',
                        data: {
                          'refundMethod': refundMethod,
                          if (reasonCtrl.text.trim().isNotEmpty) 'reason': reasonCtrl.text.trim(),
                          'items': payloadItems,
                        },
                      );
                      _refreshAll();
                      if (ctx.mounted) Navigator.of(ctx).pop();
                      if (mounted) {
                        ErpToast.show(
                          context,
                          strings.t('Sales return recorded', 'تم تسجيل مرتجع المبيعات'),
                          tone: ErpBadgeTone.success,
                        );
                      }
                    } catch (e) {
                      setModalState(() => saving = false);
                      if (mounted) ErpToast.show(context, _errMsg(e), tone: ErpBadgeTone.danger);
                    }
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = ErpStrings.of(context);
    final salesAsync = ref.watch(salesInvoicesProvider);
    final heldAsync = ref.watch(heldSalesProvider);
    final invoices = salesAsync.valueOrNull ?? [];
    final held = heldAsync.valueOrNull ?? [];

    final grossVolume = invoices
        .where((i) => i['isReturn'] != true && i['status'] != 'CANCELLED')
        .fold<double>(0, (sum, i) => sum + (double.tryParse((i['totalAmount'] ?? '0').toString()) ?? 0));
    final returnsCount = invoices.where((i) => i['isReturn'] == true || i['status'] == 'RETURNED').length;

    return Padding(
      padding: const EdgeInsets.all(ErpSpacing.md),
      child: NestedScrollView(
        headerSliverBuilder: (context, _) => [
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
          ErpSectionHeader(
            title: strings.t('Sales, Returns & Held Carts', 'المبيعات والمرتجعات والسلات المعلقة'),
            subtitle: strings.t(
              'Posted receipts, partial returns with batch restock, and held checkout queues',
              'الفواتير المرحلة والمرتجعات الجزئية مع إعادة التخزين والسلات المعلقة',
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ErpButton(
                  label: strings.t('Invoices & Orders', 'الفواتير والطلبات'),
                  icon: Icons.list_alt_outlined,
                  variant: ErpButtonVariant.secondary,
                  onPressed: () => context.go('/sales/invoices'),
                ),
                const SizedBox(width: ErpSpacing.xs),
                ErpButton(
                  label: strings.t('Refresh', 'تحديث'),
                  variant: ErpButtonVariant.secondary,
                  icon: Icons.refresh,
                  onPressed: _refreshAll,
                ),
              ],
            ),
          ),
          const SizedBox(height: ErpSpacing.md),
          LayoutBuilder(
            builder: (ctx, c) {
              final cols = c.maxWidth >= 900 ? 4 : 2;
              final w = (c.maxWidth - (cols - 1) * ErpSpacing.sm) / cols;
              return Wrap(
                spacing: ErpSpacing.sm,
                runSpacing: ErpSpacing.sm,
                children: [
                  SizedBox(
                    width: w,
                    child: ErpKpiCard(
                      label: strings.t('Total Invoices', 'إجمالي الفواتير'),
                      value: '${invoices.length}',
                      icon: Icons.receipt_long_outlined,
                    ),
                  ),
                  SizedBox(
                    width: w,
                    child: ErpKpiCard(
                      label: strings.t('Sales Volume', 'حجم المبيعات'),
                      value: grossVolume.toStringAsFixed(2),
                      icon: Icons.payments_outlined,
                      iconColor: ErpColors.success,
                    ),
                  ),
                  SizedBox(
                    width: w,
                    child: ErpKpiCard(
                      label: strings.t('Held Carts', 'السلات المعلقة'),
                      value: '${held.length}',
                      icon: Icons.pause_circle_outline,
                      iconColor: ErpColors.warning,
                    ),
                  ),
                  SizedBox(
                    width: w,
                    child: ErpKpiCard(
                      label: strings.t('Returns', 'المرتجعات'),
                      value: '$returnsCount',
                      icon: Icons.assignment_return_outlined,
                      iconColor: ErpColors.info,
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: ErpSpacing.md),
          ErpCard(
            padding: const EdgeInsets.symmetric(horizontal: ErpSpacing.sm),
            child: TabBar(
              controller: _tabController,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              tabs: [
                Tab(icon: const Icon(Icons.receipt_long_outlined, size: 18), text: strings.t('Sales & Returns', 'المبيعات والمرتجعات')),
                Tab(icon: const Icon(Icons.pause_circle_outline, size: 18), text: strings.t('Held Carts', 'السلات المعلقة')),
              ],
            ),
          ),
          const SizedBox(height: ErpSpacing.sm),
              ],
            ),
          ),
        ],
        body: TabBarView(
              controller: _tabController,
              children: [
                salesAsync.when(
                  loading: () => const ErpLoadingState(),
                  error: (e, _) => ErpErrorState(
                    title: strings.t('Sales Invoices', 'فواتير المبيعات'),
                    message: _errMsg(e),
                    onRetry: () => ref.invalidate(salesInvoicesProvider),
                  ),
                  data: (rows) => SingleChildScrollView(
                    child: ErpDataTable<Map<String, dynamic>>(
                      rows: rows,
                      emptyTitle: strings.t('No sales invoices posted yet', 'لا توجد فواتير مبيعات مرحلة بعد'),
                      searchHint: strings.t('Search invoice number, customer, or status...', 'ابحث برقم الفاتورة أو العميل أو الحالة...'),
                      searchFilter: (r, q) =>
                          (r['invoiceNumber'] ?? '').toString().toLowerCase().contains(q) ||
                          ((r['customer'] as Map?)?['name'] ?? '').toString().toLowerCase().contains(q) ||
                          (r['status'] ?? '').toString().toLowerCase().contains(q),
                      columns: [
                        ErpColumn(
                          label: strings.t('INVOICE', 'الفاتورة'),
                          cellBuilder: (r) => Text(
                            r['invoiceNumber']?.toString() ?? '',
                            style: ErpTypography.tabular(context, weight: FontWeight.w600),
                          ),
                        ),
                        ErpColumn(
                          label: strings.t('CUSTOMER', 'العميل'),
                          cellBuilder: (r) => Text((r['customer'] as Map?)?['name']?.toString() ?? strings.t('Walk-in', 'عميل نقدي')),
                        ),
                        ErpColumn(
                          label: strings.t('STATUS', 'الحالة'),
                          cellBuilder: (r) => ErpBadge(
                            label: r['isReturn'] == true ? strings.t('RETURN DOC', 'مستند مرتجع') : (r['status']?.toString() ?? ''),
                            tone: _statusTone(r['status']?.toString() ?? ''),
                          ),
                        ),
                        ErpColumn(
                          label: strings.t('TOTAL', 'الإجمالي'),
                          numeric: true,
                          cellBuilder: (r) => Text(
                            double.parse((r['totalAmount'] ?? '0').toString()).toStringAsFixed(2),
                            style: ErpTypography.tabular(context, weight: FontWeight.w600),
                          ),
                        ),
                        ErpColumn(
                          label: strings.t('PAID', 'المدفوع'),
                          numeric: true,
                          cellBuilder: (r) => Text(
                            double.parse((r['paidAmount'] ?? '0').toString()).toStringAsFixed(2),
                            style: ErpTypography.tabular(context),
                          ),
                        ),
                        ErpColumn(
                          label: strings.t('ACTIONS', 'الإجراءات'),
                          cellBuilder: (r) {
                            final status = r['status']?.toString() ?? '';
                            final blocked = status == 'CANCELLED' || r['isReturn'] == true;
                            if (blocked) return Text('-', style: ErpTypography.caption(context));
                            return Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: strings.t('Return items', 'إرجاع أصناف'),
                                  icon: const Icon(Icons.assignment_return_outlined, size: 18),
                                  onPressed: () => _openReturnDialog(r),
                                ),
                                IconButton(
                                  tooltip: strings.t('Cancel sale', 'إلغاء البيع'),
                                  icon: const Icon(Icons.cancel_outlined, size: 18, color: ErpColors.danger),
                                  onPressed: () => _cancelInvoice(r),
                                ),
                              ],
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
                heldAsync.when(
                  loading: () => const ErpLoadingState(),
                  error: (e, _) => ErpErrorState(
                    title: strings.t('Held Carts', 'السلات المعلقة'),
                    message: _errMsg(e),
                    onRetry: () => ref.invalidate(heldSalesProvider),
                  ),
                  data: (rows) => SingleChildScrollView(
                    child: ErpDataTable<Map<String, dynamic>>(
                      rows: rows,
                      emptyTitle: strings.t('No held POS carts queued', 'لا توجد سلات بيع معلقة'),
                      columns: [
                        ErpColumn(
                          label: strings.t('HELD REF', 'مرجع التعليق'),
                          cellBuilder: (r) => Text(
                            r['invoiceNumber']?.toString() ?? '',
                            style: ErpTypography.tabular(context, weight: FontWeight.w600),
                          ),
                        ),
                        ErpColumn(
                          label: strings.t('CUSTOMER', 'العميل'),
                          cellBuilder: (r) => Text((r['customer'] as Map?)?['name']?.toString() ?? strings.t('Walk-in', 'عميل نقدي')),
                        ),
                        ErpColumn(
                          label: strings.t('TOTAL', 'الإجمالي'),
                          numeric: true,
                          cellBuilder: (r) => Text(
                            double.parse((r['totalAmount'] ?? '0').toString()).toStringAsFixed(2),
                            style: ErpTypography.tabular(context),
                          ),
                        ),
                        ErpColumn(
                          label: strings.t('ACTIONS', 'الإجراءات'),
                          cellBuilder: (r) => Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ErpButton(
                                label: strings.t('Resume & Post', 'استئناف وترحيل'),
                                icon: Icons.play_arrow_outlined,
                                onPressed: () => _resumeHeldSale(r),
                              ),
                              const SizedBox(width: 6),
                              IconButton(
                                tooltip: strings.t('Discard held cart', 'حذف السلة المعلقة'),
                                icon: const Icon(Icons.delete_outline, size: 18, color: ErpColors.danger),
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
