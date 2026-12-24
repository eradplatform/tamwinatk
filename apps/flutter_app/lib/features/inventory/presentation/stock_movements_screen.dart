import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/l10n/erp_strings.dart';
import '../domain/inventory_models.dart';
import 'inventory_provider.dart';

/// Immutable stock movement ledger workspace.
///
/// Shows every inbound/outbound stock event with KPI totals, server-side
/// filtering (warehouse, movement type, date range, free text), pagination,
/// and a detailed per-row inspector.
class StockMovementsScreen extends ConsumerStatefulWidget {
  const StockMovementsScreen({super.key});

  @override
  ConsumerState<StockMovementsScreen> createState() =>
      _StockMovementsScreenState();
}

class _StockMovementsScreenState extends ConsumerState<StockMovementsScreen> {
  final _searchCtrl = TextEditingController();
  Timer? _debounce;
  MovementQuery _query = const MovementQuery();

  static const _movementTypes = <String>[
    'PURCHASE_IN',
    'PURCHASE_RETURN_OUT',
    'SALE_OUT',
    'SALE_RETURN_IN',
    'ADJUSTMENT_IN',
    'ADJUSTMENT_OUT',
    'TRANSFER_IN',
    'TRANSFER_OUT',
    'EXPIRED_WRITE_OFF',
  ];

  @override
  void dispose() {
    _debounce?.cancel();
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

  String _fmtQty(double value) {
    if (value == value.roundToDouble()) {
      return NumberFormat('#,##0', 'en').format(value);
    }
    return NumberFormat('#,##0.##', 'en').format(value);
  }

  String _fmtMoney(double value) =>
      NumberFormat('#,##0.00', 'en').format(value);

  String _fmtDate(DateTime? dt) {
    if (dt == null) return '-';
    return DateFormat('yyyy-MM-dd  hh:mm a').format(dt.toLocal());
  }

  String _typeLabel(String type, ErpStrings strings) {
    switch (type) {
      case 'PURCHASE_IN':
        return strings.t('Purchase In', 'شراء وارد');
      case 'PURCHASE_RETURN_OUT':
        return strings.t('Purchase Return', 'مرتجع مشتريات');
      case 'SALE_OUT':
        return strings.t('Sale', 'بيع صادر');
      case 'SALE_RETURN_IN':
        return strings.t('Sale Return', 'مرتجع بيع');
      case 'ADJUSTMENT_IN':
        return strings.t('Adjustment In', 'تسوية إضافة');
      case 'ADJUSTMENT_OUT':
        return strings.t('Adjustment Out', 'تسوية خصم');
      case 'TRANSFER_IN':
        return strings.t('Transfer In', 'تحويل وارد');
      case 'TRANSFER_OUT':
        return strings.t('Transfer Out', 'تحويل صادر');
      case 'EXPIRED_WRITE_OFF':
        return strings.t('Expired Write-off', 'إتلاف منتهي');
      default:
        return type;
    }
  }

  ErpBadgeTone _typeTone(String type) {
    switch (type) {
      case 'PURCHASE_IN':
      case 'SALE_RETURN_IN':
      case 'ADJUSTMENT_IN':
        return ErpBadgeTone.success;
      case 'PURCHASE_RETURN_OUT':
      case 'ADJUSTMENT_OUT':
        return ErpBadgeTone.warning;
      case 'TRANSFER_IN':
      case 'TRANSFER_OUT':
        return ErpBadgeTone.info;
      case 'EXPIRED_WRITE_OFF':
        return ErpBadgeTone.danger;
      default:
        return ErpBadgeTone.neutral;
    }
  }

  IconData _typeIcon(String type) {
    switch (type) {
      case 'PURCHASE_IN':
        return Icons.call_received;
      case 'PURCHASE_RETURN_OUT':
        return Icons.undo;
      case 'SALE_OUT':
        return Icons.call_made;
      case 'SALE_RETURN_IN':
        return Icons.replay;
      case 'ADJUSTMENT_IN':
        return Icons.add_box_outlined;
      case 'ADJUSTMENT_OUT':
        return Icons.indeterminate_check_box_outlined;
      case 'TRANSFER_IN':
        return Icons.move_to_inbox_outlined;
      case 'TRANSFER_OUT':
        return Icons.outbox_outlined;
      case 'EXPIRED_WRITE_OFF':
        return Icons.delete_forever_outlined;
      default:
        return Icons.swap_vert;
    }
  }

  String _referenceLabel(String type, ErpStrings strings) {
    switch (type) {
      case 'SALES_INVOICE':
        return strings.t('Sales Invoice', 'فاتورة بيع');
      case 'PURCHASE_ORDER':
        return strings.t('Purchase Order', 'أمر شراء');
      case 'STOCK_TRANSFER':
        return strings.t('Stock Transfer', 'تحويل مخزون');
      case 'STOCKTAKE':
        return strings.t('Stocktake', 'جرد');
      case 'MANUAL_ADJUSTMENT':
        return strings.t('Manual Adjustment', 'تسوية يدوية');
      default:
        return type.isEmpty ? '-' : type;
    }
  }

  void _updateQuery(MovementQuery next) {
    setState(() => _query = next);
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) return;
      _updateQuery(_query.copyWith(search: value, page: 1));
    });
  }

  void _resetFilters() {
    _debounce?.cancel();
    _searchCtrl.clear();
    setState(() => _query = const MovementQuery());
  }

  Future<void> _pickDate({required bool isFrom}) async {
    final now = DateTime.now();
    final initial = (isFrom ? _query.from : _query.to) ?? now;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (picked == null) return;
    _updateQuery(
      isFrom
          ? _query.copyWith(from: picked, page: 1)
          : _query.copyWith(to: picked, page: 1),
    );
  }

  void _showDetails(StockMovementRow row) {
    final strings = ErpStrings.of(context);
    final qtyColor =
        row.isInbound ? ErpColors.success : ErpColors.danger;
    final sign = row.isInbound ? '+' : '';
    final unit = row.unitSymbol.isEmpty ? '' : ' ${row.unitSymbol}';

    Widget line(String label, Widget value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 150,
                child: Text(label, style: ErpTypography.caption(context)),
              ),
              Expanded(child: value),
            ],
          ),
        );

    showErpDialog<void>(
      context: context,
      title: strings.t('Movement Details', 'تفاصيل الحركة'),
      subtitle: row.id,
      maxWidth: 560,
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(_typeIcon(row.type), color: qtyColor, size: 20),
              const SizedBox(width: 8),
              ErpBadge(
                label: _typeLabel(row.type, strings),
                tone: _typeTone(row.type),
              ),
            ],
          ),
          const SizedBox(height: ErpSpacing.sm),
          line(
            strings.t('Product', 'المنتج'),
            Text(
              '${row.productDisplayName(strings.isArabic)}  (${row.sku})',
              style: ErpTypography.body(context),
            ),
          ),
          line(
            strings.t('Warehouse', 'المستودع'),
            Text(row.warehouseDisplayName(strings.isArabic)),
          ),
          line(
            strings.t('Quantity', 'الكمية'),
            Text(
              '$sign${_fmtQty(row.quantityDelta)}$unit',
              style: ErpTypography.tabular(context, weight: FontWeight.w700)
                  .copyWith(color: qtyColor),
            ),
          ),
          line(
            strings.t('Unit Cost', 'كلفة الوحدة'),
            Text(
              '${_fmtMoney(row.unitCost)} ${strings.currencyLabel('YER')}',
              style: ErpTypography.tabular(context),
            ),
          ),
          line(
            strings.t('Reference', 'المرجع'),
            Text(
              '${_referenceLabel(row.referenceType, strings)} • ${row.referenceId}',
            ),
          ),
          line(
            strings.t('Date', 'التاريخ'),
            Text(_fmtDate(row.createdAt)),
          ),
          line(
            strings.t('Notes', 'ملاحظات'),
            Text(
              (row.notes == null || row.notes!.isEmpty)
                  ? strings.t('None', 'لا يوجد')
                  : row.notes!,
            ),
          ),
        ],
      ),
      actionsBuilder: (ctx) => [
        ErpButton(
          label: strings.t('Close', 'إغلاق'),
          variant: ErpButtonVariant.secondary,
          onPressed: () => Navigator.of(ctx).pop(),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = ErpStrings.of(context);
    final async = ref.watch(stockMovementsProvider(_query));
    final warehousesAsync = ref.watch(inventoryWarehousesProvider);
    final warehouses = warehousesAsync.valueOrNull ?? const <WarehouseOption>[];
    final page = async.valueOrNull;
    final total = page?.total ?? 0;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(ErpSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ErpSectionHeader(
            title: strings.t('Stock Movements', 'حركات المخزون'),
            subtitle: strings.t(
              'Complete audit trail of every inbound and outbound stock event',
              'سجل تدقيق كامل لكل حركة إدخال أو إخراج على المخزون',
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ErpButton(
                  label: strings.t('Refresh', 'تحديث'),
                  variant: ErpButtonVariant.secondary,
                  icon: Icons.refresh,
                  onPressed: () =>
                      ref.invalidate(stockMovementsProvider(_query)),
                ),
                const SizedBox(width: ErpSpacing.xs),
                ErpButton(
                  key: const Key('stock-movements-reset'),
                  label: strings.t('Reset Filters', 'إعادة تعيين'),
                  variant: ErpButtonVariant.secondary,
                  icon: Icons.filter_alt_off_outlined,
                  onPressed: _resetFilters,
                ),
              ],
            ),
          ),
          const SizedBox(height: ErpSpacing.md),

          // KPI strip: overall totals for the active filter selection.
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
                      key: const Key('stock-movements-kpi-total'),
                      label: strings.t('Total Movements', 'إجمالي الحركات'),
                      value: NumberFormat('#,##0', 'en').format(total),
                      icon: Icons.swap_vert,
                      subtitle: strings.t(
                        '${page?.items.length ?? 0} on this page',
                        '${page?.items.length ?? 0} في هذه الصفحة',
                      ),
                    ),
                  ),
                  SizedBox(
                    width: w,
                    child: ErpKpiCard(
                      key: const Key('stock-movements-kpi-in'),
                      label: strings.t('Inbound Quantity', 'الكمية الواردة'),
                      value: '+${_fmtQty(page?.inboundQuantity ?? 0)}',
                      icon: Icons.call_received,
                      iconColor: ErpColors.success,
                    ),
                  ),
                  SizedBox(
                    width: w,
                    child: ErpKpiCard(
                      key: const Key('stock-movements-kpi-out'),
                      label: strings.t('Outbound Quantity', 'الكمية الصادرة'),
                      value: _fmtQty(page?.outboundQuantity ?? 0),
                      icon: Icons.call_made,
                      iconColor: ErpColors.danger,
                    ),
                  ),
                  SizedBox(
                    width: w,
                    child: ErpKpiCard(
                      key: const Key('stock-movements-kpi-net'),
                      label: strings.t('Net Change', 'صافي التغيير'),
                      value: (page?.netQuantity ?? 0) >= 0
                          ? '+${_fmtQty(page?.netQuantity ?? 0)}'
                          : _fmtQty(page?.netQuantity ?? 0),
                      icon: Icons.balance_outlined,
                      iconColor: (page?.netQuantity ?? 0) >= 0
                          ? ErpColors.info
                          : ErpColors.warning,
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: ErpSpacing.md),

          // Filter bar.
          Wrap(
            spacing: ErpSpacing.sm,
            runSpacing: ErpSpacing.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 340,
                child: TextField(
                  key: const Key('stock-movements-search'),
                  controller: _searchCtrl,
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search, size: 18),
                    hintText: strings.t(
                      'Search product, SKU, reference, or note...',
                      'ابحث بالمنتج أو SKU أو المرجع أو الملاحظة...',
                    ),
                    isDense: true,
                    suffixIcon: VoiceMicButton(
                      controller: _searchCtrl,
                      onTextRecognized: _onSearchChanged,
                    ),
                  ),
                  onChanged: _onSearchChanged,
                ),
              ),
              SizedBox(
                width: 210,
                child: ErpDropdown<String>(
                  key: const Key('stock-movements-warehouse'),
                  value: _query.warehouseId ?? '',
                  items: [
                    DropdownMenuItem<String>(
                      value: '',
                      child: Text(strings.t('All warehouses', 'كل المستودعات')),
                    ),
                    for (final w in warehouses)
                      DropdownMenuItem<String>(
                        value: w.id,
                        child: Text(
                          w.displayName(strings.isArabic),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (v) {
                    if (v == null) return;
                    _updateQuery(
                      v.isEmpty
                          ? _query.copyWith(clearWarehouse: true, page: 1)
                          : _query.copyWith(warehouseId: v, page: 1),
                    );
                  },
                ),
              ),
              SizedBox(
                width: 200,
                child: ErpDropdown<String>(
                  key: const Key('stock-movements-type'),
                  value: _query.type ?? '',
                  items: [
                    DropdownMenuItem<String>(
                      value: '',
                      child: Text(strings.t('All types', 'كل الأنواع')),
                    ),
                    for (final type in _movementTypes)
                      DropdownMenuItem<String>(
                        value: type,
                        child: Text(
                          _typeLabel(type, strings),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (v) {
                    if (v == null) return;
                    _updateQuery(
                      v.isEmpty
                          ? _query.copyWith(clearType: true, page: 1)
                          : _query.copyWith(type: v, page: 1),
                    );
                  },
                ),
              ),
              _DateFilter(
                key: const Key('stock-movements-from'),
                icon: Icons.event_available_outlined,
                label: strings.t('From date', 'من تاريخ'),
                clearTooltip: strings.t('Clear', 'مسح'),
                value: MovementQuery.dateOnly(_query.from),
                onPick: () => _pickDate(isFrom: true),
                onClear: () => _updateQuery(
                  _query.copyWith(clearFrom: true, page: 1),
                ),
              ),
              _DateFilter(
                key: const Key('stock-movements-to'),
                icon: Icons.event_busy_outlined,
                label: strings.t('To date', 'إلى تاريخ'),
                clearTooltip: strings.t('Clear', 'مسح'),
                value: MovementQuery.dateOnly(_query.to),
                onPick: () => _pickDate(isFrom: false),
                onClear: () => _updateQuery(
                  _query.copyWith(clearTo: true, page: 1),
                ),
              ),
            ],
          ),
          const SizedBox(height: ErpSpacing.md),

          async.when(
              loading: () => const ErpLoadingState(),
              error: (e, _) => ErpErrorState(
                title: strings.t('Stock Movements', 'حركات المخزون'),
                message: _errMsg(e),
                retryLabel: strings.refresh,
                onRetry: () =>
                    ref.invalidate(stockMovementsProvider(_query)),
              ),
              data: (page) {
                if (page.items.isEmpty) {
                  return ErpEmptyState(
                    icon: Icons.swap_vert,
                    title: strings.t(
                      'No stock movements match the current filters',
                      'لا توجد حركات مخزون مطابقة للفلاتر الحالية',
                    ),
                    subtitle: strings.t(
                      'Try widening the date range or clearing filters',
                      'جرّب توسيع نطاق التاريخ أو مسح الفلاتر',
                    ),
                    action: ErpButton(
                      label: strings.t('Reset Filters', 'إعادة تعيين'),
                      variant: ErpButtonVariant.secondary,
                      onPressed: _resetFilters,
                    ),
                  );
                }

                return Column(
                  children: [
                    ErpDataTable<StockMovementRow>(
                          rows: page.items,
                          rowsPerPage: page.items.length,
                          onRowTap: _showDetails,
                          emptyTitle: strings.t(
                            'No stock movements',
                            'لا توجد حركات مخزون',
                          ),
                          columns: [
                            ErpColumn(
                              label: strings.t('DATE', 'التاريخ'),
                              cellBuilder: (row) => Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    DateFormat('yyyy-MM-dd')
                                        .format((row.createdAt ?? DateTime.now())
                                            .toLocal()),
                                    style: ErpTypography.tabular(context,
                                        weight: FontWeight.w600),
                                  ),
                                  Text(
                                    DateFormat('hh:mm a').format(
                                        (row.createdAt ?? DateTime.now())
                                            .toLocal()),
                                    style: ErpTypography.caption(context),
                                  ),
                                ],
                              ),
                            ),
                            ErpColumn(
                              label: strings.t('PRODUCT', 'المنتج'),
                              cellBuilder: (row) => Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    row.productDisplayName(strings.isArabic),
                                    style: ErpTypography.body(context).copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    'SKU ${row.sku}',
                                    style: ErpTypography.caption(context),
                                  ),
                                ],
                              ),
                            ),
                            ErpColumn(
                              label: strings.t('WAREHOUSE', 'المستودع'),
                              cellBuilder: (row) => Text(
                                row.warehouseDisplayName(strings.isArabic),
                              ),
                            ),
                            ErpColumn(
                              label: strings.t('TYPE', 'النوع'),
                              cellBuilder: (row) => ErpBadge(
                                label: _typeLabel(row.type, strings),
                                tone: _typeTone(row.type),
                                icon: _typeIcon(row.type),
                              ),
                            ),
                            ErpColumn(
                              label: strings.t('QTY', 'الكمية'),
                              numeric: true,
                              cellBuilder: (row) => Text(
                                '${row.isInbound ? '+' : ''}'
                                '${_fmtQty(row.quantityDelta)}'
                                '${row.unitSymbol.isEmpty ? '' : ' ${row.unitSymbol}'}',
                                style: ErpTypography.tabular(
                                  context,
                                  weight: FontWeight.w700,
                                ).copyWith(
                                  color: row.isInbound
                                      ? ErpColors.success
                                      : ErpColors.danger,
                                ),
                              ),
                            ),
                            ErpColumn(
                              label: strings.t('UNIT COST', 'كلفة الوحدة'),
                              numeric: true,
                              cellBuilder: (row) => Text(
                                _fmtMoney(row.unitCost),
                                style: ErpTypography.tabular(context),
                              ),
                            ),
                            ErpColumn(
                              label: strings.t('REFERENCE', 'المرجع'),
                              cellBuilder: (row) => ErpBadge(
                                label: _referenceLabel(row.referenceType, strings),
                                tone: ErpBadgeTone.neutral,
                              ),
                            ),
                            ErpColumn(
                              label: strings.t('NOTES', 'ملاحظات'),
                              cellBuilder: (row) => SizedBox(
                                width: 180,
                                child: Text(
                                  (row.notes == null || row.notes!.isEmpty)
                                      ? '—'
                                      : row.notes!,
                                  overflow: TextOverflow.ellipsis,
                                  style: ErpTypography.caption(context),
                                ),
                              ),
                            ),
                          ],
                        ),
                    const SizedBox(height: ErpSpacing.sm),
                    _PaginationBar(
                      page: page,
                      strings: strings,
                      onPrev: page.page > 1
                          ? () => _updateQuery(
                                _query.copyWith(page: page.page - 1),
                              )
                          : null,
                      onNext: page.page * page.limit < page.total
                          ? () => _updateQuery(
                                _query.copyWith(page: page.page + 1),
                              )
                          : null,
                      onLimit: (limit) => _updateQuery(
                        _query.copyWith(limit: limit, page: 1),
                      ),
                    ),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }
}

/// Pill-styled date range selector with an inline clear affordance.
class _DateFilter extends StatelessWidget {
  final String label;
  final String clearTooltip;
  final String? value;
  final IconData icon;
  final VoidCallback onPick;
  final VoidCallback onClear;

  const _DateFilter({
    super.key,
    required this.label,
    required this.clearTooltip,
    required this.value,
    required this.icon,
    required this.onPick,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final active = value != null;
    return SizedBox(
      height: 40,
      child: Container(
        padding: const EdgeInsets.only(left: 12, right: 4),
        decoration: BoxDecoration(
          color: active
              ? ErpColors.primaryOf(context).withValues(alpha: 0.08)
              : ErpColors.surface(context),
          borderRadius: BorderRadius.circular(ErpRadius.md),
          border: Border.all(
            color: active
                ? ErpColors.primaryOf(context).withValues(alpha: 0.45)
                : ErpColors.border(context),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: ErpColors.textSecondary(context)),
            const SizedBox(width: 8),
            InkWell(
              onTap: onPick,
              child: Text(
                value ?? label,
                style: ErpTypography.body(context).copyWith(
                  fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
            if (active)
              IconButton(
                tooltip: clearTooltip,
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.close, size: 15),
                onPressed: onClear,
              )
            else
              const SizedBox(width: 8),
          ],
        ),
      ),
    );
  }
}

/// Server-side pagination footer with range summary and page-size selector.
class _PaginationBar extends StatelessWidget {
  final StockMovementPage page;
  final ErpStrings strings;
  final VoidCallback? onPrev;
  final VoidCallback? onNext;
  final ValueChanged<int> onLimit;

  const _PaginationBar({
    required this.page,
    required this.strings,
    required this.onPrev,
    required this.onNext,
    required this.onLimit,
  });

  @override
  Widget build(BuildContext context) {
    final totalPages =
        page.total == 0 ? 1 : (page.total / page.limit).ceil();
    final start = page.total == 0 ? 0 : (page.page - 1) * page.limit + 1;
    final end = (page.page - 1) * page.limit + page.items.length;

    return ErpCard(
      padding: const EdgeInsets.symmetric(
        horizontal: ErpSpacing.md,
        vertical: ErpSpacing.xs,
      ),
      child: Row(
        children: [
          Text(
            strings.t(
              'Showing $start-$end of ${page.total}',
              'عرض $start-$end من ${page.total}',
            ),
            style: ErpTypography.caption(context),
          ),
          const Spacer(),
          SizedBox(
            width: 108,
            child: ErpDropdown<String>(
              value: '${page.limit}',
              items: [
                for (final size in const [10, 25, 50, 100])
                  DropdownMenuItem(
                    value: '$size',
                    child: Text(
                      strings.t('$size / page', '$size / صفحة'),
                    ),
                  ),
              ],
              onChanged: (v) {
                if (v != null) onLimit(int.tryParse(v) ?? 25);
              },
            ),
          ),
          const SizedBox(width: ErpSpacing.sm),
          IconButton(
            key: const Key('stock-movements-prev'),
            tooltip: strings.t('Previous', 'السابق'),
            icon: const Icon(Icons.chevron_left, size: 20),
            onPressed: onPrev,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              strings.t(
                'Page ${page.page} of $totalPages',
                'صفحة ${page.page} من $totalPages',
              ),
              style: ErpTypography.caption(context),
            ),
          ),
          IconButton(
            key: const Key('stock-movements-next'),
            tooltip: strings.t('Next', 'التالي'),
            icon: const Icon(Icons.chevron_right, size: 20),
            onPressed: onNext,
          ),
        ],
      ),
    );
  }
}
