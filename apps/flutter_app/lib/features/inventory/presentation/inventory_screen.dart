import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/l10n/erp_strings.dart';
import '../../../core/network/dio_client.dart';
import '../domain/inventory_models.dart';
import 'inventory_provider.dart';
import 'warehouse_form.dart';

export 'inventory_provider.dart';

/// Multi-warehouse inventory workspace with balances, batches, transfers,
/// stocktake execution, and expiry monitoring.
class InventoryScreen extends ConsumerStatefulWidget {
  /// Optional tab to open first (0 balances, 1 batches, 2 transfers, 3 stocktake, 4 expiry).
  final int initialIndex;

  const InventoryScreen({super.key, this.initialIndex = 0});

  @override
  ConsumerState<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends ConsumerState<InventoryScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  static const _tabCount = 5;

  @override
  void initState() {
    super.initState();
    // Clamp the requested tab so direct routes always land on a valid section
    _tabController = TabController(
      length: _tabCount,
      vsync: this,
      initialIndex: widget.initialIndex.clamp(0, _tabCount - 1),
    );
  }

  @override
  void didUpdateWidget(covariant InventoryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialIndex != widget.initialIndex) {
      final target = widget.initialIndex.clamp(0, _tabCount - 1);
      if (_tabController.index != target) _tabController.animateTo(target);
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  /// Creates a new warehouse (a separate inventory) from this screen.
  Future<void> _openAddWarehouse() async {
    final created = await showAddWarehouseDialog(context, ref);
    if (created != null) _refreshAll();
  }

  /// Refreshes every inventory-backed provider after a mutation.
  void _refreshAll() {
    ref.invalidate(inventoryBalancesProvider);
    ref.invalidate(inventoryBatchesProvider);
    ref.invalidate(expiringBatchesProvider);
    ref.invalidate(inventoryTransfersProvider);
    ref.invalidate(inventoryStocktakesProvider);
  }

  /// Extracts a human-readable message from API or runtime errors.
  String _errorMessage(Object error) {
    if (error is DioException) {
      final data = error.response?.data;
      if (data is Map && data['message'] != null) {
        final message = data['message'];
        if (message is List) return message.join(', ');
        return message.toString();
      }
      return error.message ?? error.toString();
    }
    return error.toString();
  }

  String _formatDate(DateTime? value) {
    if (value == null) return '-';
    final local = value.toLocal();
    final month = local.month.toString().padLeft(2, '0');
    final day = local.day.toString().padLeft(2, '0');
    return '${local.year}-$month-$day';
  }

  String _formatDateTime(DateTime? value) {
    if (value == null) return '-';
    final local = value.toLocal();
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '${_formatDate(local)} $hour:$minute';
  }

  ErpBadgeTone _transferTone(String status) {
    switch (status) {
      case 'RECEIVED':
        return ErpBadgeTone.success;
      case 'CANCELLED':
        return ErpBadgeTone.danger;
      case 'IN_TRANSIT':
        return ErpBadgeTone.warning;
      default:
        return ErpBadgeTone.neutral;
    }
  }

  Widget _expiryBadge(BatchRow batch, ErpStrings strings) {
    final days = batch.daysToExpiry;
    if (days == null) {
      return ErpBadge(
        label: strings.t('No expiry', 'بدون انتهاء'),
        tone: ErpBadgeTone.neutral,
      );
    }
    if (days < 0) {
      return ErpBadge(
        label: strings.t('Expired ${days.abs()}d', 'منتهي منذ ${days.abs()} يوم'),
        tone: ErpBadgeTone.danger,
      );
    }
    if (days <= 30) {
      return ErpBadge(
        label: strings.t('${days}d left', 'متبقي $days يوم'),
        tone: ErpBadgeTone.warning,
      );
    }
    return ErpBadge(
      label: strings.t('${days}d', '$days يوم'),
      tone: ErpBadgeTone.neutral,
    );
  }

  String _transferStatusLabel(String status, ErpStrings strings) {
    switch (status) {
      case 'IN_TRANSIT':
        return strings.t('IN TRANSIT', 'قيد النقل');
      case 'RECEIVED':
        return strings.t('RECEIVED', 'مستلم');
      case 'CANCELLED':
        return strings.t('CANCELLED', 'ملغي');
      default:
        return status.replaceAll('_', ' ');
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ErpStrings.of(context);
    final balances = ref.watch(inventoryBalancesProvider).valueOrNull ?? [];
    final batches = ref.watch(inventoryBatchesProvider).valueOrNull ?? [];
    final transfers = ref.watch(inventoryTransfersProvider).valueOrNull ?? [];
    final expiring = ref.watch(expiringBatchesProvider).valueOrNull ?? [];

    // Aggregate the headline inventory KPIs from loaded data
    final totalQuantity = balances.fold<double>(0, (sum, row) => sum + row.quantity);
    final inTransit = transfers.where((row) => row.status == 'IN_TRANSIT').length;

    return Padding(
      padding: const EdgeInsets.all(ErpSpacing.md),
      child: NestedScrollView(
        headerSliverBuilder: (context, _) => [
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
          ErpSectionHeader(
            title: strings.t('Inventory & Warehousing', 'المخزون والمستودعات'),
            subtitle: strings.t(
              'FEFO batches, inter-warehouse transfers, stocktakes, and expiry control',
              'دفعات FEFO، التحويلات بين المستودعات، الجرد الفعلي، ومراقبة الصلاحية',
            ),
            trailing: Wrap(
              spacing: ErpSpacing.xs,
              children: [
                ErpButton(
                  label: strings.t('Refresh', 'تحديث'),
                  variant: ErpButtonVariant.secondary,
                  icon: Icons.refresh,
                  onPressed: _refreshAll,
                ),
                ErpButton(
                  key: const Key('inventory-open-movements'),
                  label: strings.t('Stock Movements', 'حركات المخزون'),
                  variant: ErpButtonVariant.secondary,
                  icon: Icons.swap_vert,
                  onPressed: () => context.go('/stock-movements'),
                ),
                ErpButton(
                  key: const Key('inventory-add-warehouse'),
                  label: strings.t('Add Warehouse', 'إضافة مستودع'),
                  variant: ErpButtonVariant.secondary,
                  icon: Icons.add_business_outlined,
                  onPressed: _openAddWarehouse,
                ),
                ErpButton(
                  label: strings.t('New Transfer', 'تحويل جديد'),
                  icon: Icons.swap_horiz,
                  onPressed: _openTransferDialog,
                ),
                ErpButton(
                  label: strings.t('Start Stocktake', 'بدء جرد'),
                  variant: ErpButtonVariant.secondary,
                  icon: Icons.fact_check_outlined,
                  onPressed: _openStocktakeDialog,
                ),
              ],
            ),
          ),
          const SizedBox(height: ErpSpacing.md),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 1100
                  ? 5
                  : constraints.maxWidth >= 720
                      ? 3
                      : 2;
              final width =
                  (constraints.maxWidth - (columns - 1) * ErpSpacing.sm) / columns;
              return Wrap(
                spacing: ErpSpacing.sm,
                runSpacing: ErpSpacing.sm,
                children: [
                  SizedBox(
                    width: width,
                    child: ErpKpiCard(
                      label: strings.t('Stocked SKUs', 'الأصناف المخزنة'),
                      value: '${balances.length}',
                      icon: Icons.inventory_2_outlined,
                    ),
                  ),
                  SizedBox(
                    width: width,
                    child: ErpKpiCard(
                      label: strings.t('Total Quantity', 'إجمالي الكمية'),
                      value: totalQuantity.toStringAsFixed(1),
                      icon: Icons.straighten,
                      iconColor: ErpColors.info,
                    ),
                  ),
                  SizedBox(
                    width: width,
                    child: ErpKpiCard(
                      label: strings.t('Active Batches', 'الدفعات النشطة'),
                      value: '${batches.length}',
                      icon: Icons.qr_code_2,
                      iconColor: ErpColors.primary,
                    ),
                  ),
                  SizedBox(
                    width: width,
                    child: ErpKpiCard(
                      label: strings.t('In Transit', 'قيد النقل'),
                      value: '$inTransit',
                      icon: Icons.local_shipping_outlined,
                      iconColor: ErpColors.warning,
                    ),
                  ),
                  SizedBox(
                    width: width,
                    child: ErpKpiCard(
                      label: strings.t('Expiring (30d)', 'تنتهي خلال (٣٠ يوم)'),
                      value: '${expiring.length}',
                      icon: Icons.event_busy,
                      iconColor: ErpColors.danger,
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
                Tab(
                  icon: const Icon(Icons.warehouse_outlined, size: 18),
                  text: strings.t('Balances', 'الأرصدة'),
                ),
                Tab(
                  icon: const Icon(Icons.qr_code_2, size: 18),
                  text: strings.t('Batches', 'الدفعات'),
                ),
                Tab(
                  icon: const Icon(Icons.swap_horiz, size: 18),
                  text: strings.t('Transfers', 'التحويلات'),
                ),
                Tab(
                  icon: const Icon(Icons.fact_check_outlined, size: 18),
                  text: strings.t('Stocktake', 'الجرد'),
                ),
                Tab(
                  icon: const Icon(Icons.event_busy, size: 18),
                  text: strings.t('Expiry', 'الصلاحية'),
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
          controller: _tabController,
          children: [
            _buildBalancesTab(),
            _buildBatchesTab(),
            _buildTransfersTab(),
            _buildStocktakesTab(),
            _buildExpiryTab(),
          ],
        ),
      ),
    );
  }

  Widget _buildBalancesTab() {
    final strings = ErpStrings.of(context);
    final async = ref.watch(inventoryBalancesProvider);
    return async.when(
      loading: () => const ErpLoadingState(),
      error: (err, _) => ErpErrorState(
        title: strings.t('Stock balances', 'أرصدة المخزون'),
        message: _errorMessage(err),
        onRetry: () => ref.invalidate(inventoryBalancesProvider),
      ),
      data: (rows) => SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: ErpSpacing.md),
        child: ErpDataTable<StockBalanceRow>(
          rows: rows,
          emptyTitle: strings.t('No stock balances recorded', 'لا توجد أرصدة مخزون مسجلة'),
          searchHint: strings.t('Search product, SKU, or warehouse...', 'ابحث عن منتج أو SKU أو مستودع...'),
          searchFilter: (row, query) =>
              row.productName.toLowerCase().contains(query) ||
              row.sku.toLowerCase().contains(query) ||
              row.warehouseName.toLowerCase().contains(query),
          columns: [
            ErpColumn(
              label: strings.t('PRODUCT', 'المنتج'),
              cellBuilder: (row) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(row.productName, style: ErpTypography.h3(context)),
                  Text(row.sku, style: ErpTypography.caption(context)),
                ],
              ),
            ),
            ErpColumn(
              label: strings.t('WAREHOUSE', 'المستودع'),
              cellBuilder: (row) => Text(row.warehouseName),
            ),
            ErpColumn(
              label: strings.t('QUANTITY', 'الكمية'),
              numeric: true,
              cellBuilder: (row) => Text(
                row.quantity.toStringAsFixed(2),
                style: ErpTypography.tabular(context, weight: FontWeight.w600),
              ),
            ),
            ErpColumn(
              label: strings.t('UPDATED', 'آخر تحديث'),
              cellBuilder: (row) => Text(_formatDateTime(row.updatedAt)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBatchesTab() {
    final strings = ErpStrings.of(context);
    final async = ref.watch(inventoryBatchesProvider);
    return async.when(
      loading: () => const ErpLoadingState(),
      error: (err, _) => ErpErrorState(
        title: strings.t('Batches', 'الدفعات'),
        message: _errorMessage(err),
        onRetry: () => ref.invalidate(inventoryBatchesProvider),
      ),
      data: (rows) => SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: ErpSpacing.md),
        child: ErpDataTable<BatchRow>(
          rows: rows,
          emptyTitle: strings.t('No batches recorded', 'لا توجد دفعات مسجلة'),
          searchHint: strings.t('Search batch, product, or warehouse...', 'ابحث عن دفعة أو منتج أو مستودع...'),
          searchFilter: (row, query) =>
              row.batchNumber.toLowerCase().contains(query) ||
              row.productName.toLowerCase().contains(query) ||
              row.sku.toLowerCase().contains(query) ||
              row.warehouseName.toLowerCase().contains(query),
          columns: [
            ErpColumn(
              label: strings.t('BATCH', 'الدفعة'),
              cellBuilder: (row) => Text(
                row.batchNumber,
                style: ErpTypography.tabular(context),
              ),
            ),
            ErpColumn(
              label: strings.t('PRODUCT', 'المنتج'),
              cellBuilder: (row) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(row.productName, style: ErpTypography.h3(context)),
                  Text(row.sku, style: ErpTypography.caption(context)),
                ],
              ),
            ),
            ErpColumn(
              label: strings.t('WAREHOUSE', 'المستودع'),
              cellBuilder: (row) => Text(row.warehouseName),
            ),
            ErpColumn(
              label: strings.t('EXPIRY', 'تاريخ الانتهاء'),
              cellBuilder: (row) => Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _expiryBadge(row, strings),
                  const SizedBox(width: 6),
                  Text(_formatDate(row.expiryDate)),
                ],
              ),
            ),
            ErpColumn(
              label: strings.t('QTY', 'الكمية'),
              numeric: true,
              cellBuilder: (row) => Text(
                row.quantity.toStringAsFixed(2),
                style: ErpTypography.tabular(context, weight: FontWeight.w600),
              ),
            ),
            ErpColumn(
              label: strings.t('COST', 'التكلفة'),
              numeric: true,
              cellBuilder: (row) => Text(row.costPrice.toStringAsFixed(2)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTransfersTab() {
    final strings = ErpStrings.of(context);
    final async = ref.watch(inventoryTransfersProvider);
    return async.when(
      loading: () => const ErpLoadingState(),
      error: (err, _) => ErpErrorState(
        title: strings.t('Stock transfers', 'تحويلات المخزون'),
        message: _errorMessage(err),
        onRetry: () => ref.invalidate(inventoryTransfersProvider),
      ),
      data: (rows) => SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: ErpSpacing.md),
        child: ErpDataTable<StockTransferRow>(
          rows: rows,
          emptyTitle: strings.t('No stock transfers recorded', 'لا توجد تحويلات مخزون مسجلة'),
          searchHint: strings.t('Search transfer, route, or status...', 'ابحث عن تحويل أو مسار أو حالة...'),
          searchFilter: (row, query) =>
              row.transferNumber.toLowerCase().contains(query) ||
              row.fromWarehouseName.toLowerCase().contains(query) ||
              row.toWarehouseName.toLowerCase().contains(query) ||
              row.status.toLowerCase().contains(query),
          columns: [
            ErpColumn(
              label: strings.t('TRANSFER', 'التحويل'),
              cellBuilder: (row) => Text(
                row.transferNumber,
                style: ErpTypography.tabular(context),
              ),
            ),
            ErpColumn(
              label: strings.t('ROUTE', 'المسار'),
              cellBuilder: (row) => Text(
                '${row.fromWarehouseName}  →  ${row.toWarehouseName}',
              ),
            ),
            ErpColumn(
              label: strings.t('STATUS', 'الحالة'),
              cellBuilder: (row) => ErpBadge(
                label: _transferStatusLabel(row.status, strings),
                tone: _transferTone(row.status),
              ),
            ),
            ErpColumn(
              label: strings.t('ITEMS', 'الأصناف'),
              numeric: true,
              cellBuilder: (row) => Text('${row.itemCount}'),
            ),
            ErpColumn(
              label: strings.t('CREATED', 'تاريخ الإنشاء'),
              cellBuilder: (row) => Text(_formatDateTime(row.createdAt)),
            ),
            ErpColumn(
              label: strings.t('ACTIONS', 'الإجراءات'),
              cellBuilder: (row) {
                if (row.status != 'IN_TRANSIT') {
                  return Text('-', style: ErpTypography.caption(context));
                }
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: strings.t('Receive transfer', 'استلام التحويل'),
                      icon: const Icon(Icons.move_to_inbox_outlined, size: 18),
                      color: ErpColors.success,
                      onPressed: () => _receiveTransfer(row),
                    ),
                    IconButton(
                      tooltip: strings.t('Cancel transfer', 'إلغاء التحويل'),
                      icon: const Icon(Icons.cancel_outlined, size: 18),
                      color: ErpColors.danger,
                      onPressed: () => _cancelTransfer(row),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStocktakesTab() {
    final strings = ErpStrings.of(context);
    final async = ref.watch(inventoryStocktakesProvider);
    return async.when(
      loading: () => const ErpLoadingState(),
      error: (err, _) => ErpErrorState(
        title: strings.t('Stocktakes', 'عمليات الجرد'),
        message: _errorMessage(err),
        onRetry: () => ref.invalidate(inventoryStocktakesProvider),
      ),
      data: (rows) => SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: ErpSpacing.md),
        child: ErpDataTable<StocktakeRow>(
          rows: rows,
          emptyTitle: strings.t('No stocktakes recorded', 'لا توجد عمليات جرد مسجلة'),
          searchHint: strings.t('Search stocktake number or warehouse...', 'ابحث عن رقم الجرد أو المستودع...'),
          searchFilter: (row, query) =>
              row.stocktakeNumber.toLowerCase().contains(query) ||
              row.warehouseName.toLowerCase().contains(query) ||
              row.status.toLowerCase().contains(query),
          columns: [
            ErpColumn(
              label: strings.t('STOCKTAKE', 'الجرد'),
              cellBuilder: (row) => Text(
                row.stocktakeNumber,
                style: ErpTypography.tabular(context),
              ),
            ),
            ErpColumn(
              label: strings.t('WAREHOUSE', 'المستودع'),
              cellBuilder: (row) => Text(row.warehouseName),
            ),
            ErpColumn(
              label: strings.t('ITEMS', 'الأصناف'),
              numeric: true,
              cellBuilder: (row) => Text('${row.itemCount}'),
            ),
            ErpColumn(
              label: strings.t('COUNTED', 'المعدود'),
              numeric: true,
              cellBuilder: (row) => Text(row.totalCounted.toStringAsFixed(2)),
            ),
            ErpColumn(
              label: strings.t('TOTAL VARIANCE', 'إجمالي الفروقات'),
              numeric: true,
              cellBuilder: (row) => Text(
                row.totalVariance.toStringAsFixed(2),
                style: ErpTypography.tabular(
                  context,
                  weight: FontWeight.w600,
                ).copyWith(
                  color: row.totalVariance > 0
                      ? ErpColors.warning
                      : ErpColors.textMuted(context),
                ),
              ),
            ),
            ErpColumn(
              label: strings.t('STATUS', 'الحالة'),
              cellBuilder: (row) => ErpBadge(
                label: row.status == 'COMPLETED'
                    ? strings.t('COMPLETED', 'مكتمل')
                    : row.status,
                tone: row.status == 'COMPLETED'
                    ? ErpBadgeTone.success
                    : ErpBadgeTone.danger,
              ),
            ),
            ErpColumn(
              label: strings.t('CREATED', 'تاريخ الإنشاء'),
              cellBuilder: (row) => Text(_formatDateTime(row.createdAt)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildExpiryTab() {
    final strings = ErpStrings.of(context);
    final async = ref.watch(expiringBatchesProvider);
    return async.when(
      loading: () => const ErpLoadingState(),
      error: (err, _) => ErpErrorState(
        title: strings.t('Expiring batches', 'الدفعات قريبة الانتهاء'),
        message: _errorMessage(err),
        onRetry: () => ref.invalidate(expiringBatchesProvider),
      ),
      data: (rows) => SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: ErpSpacing.md),
        child: ErpDataTable<BatchRow>(
          rows: rows,
          emptyTitle: strings.t('No batches expiring within 30 days', 'لا توجد دفعات تنتهي خلال ٣٠ يوماً'),
          searchHint: strings.t('Search batch, product, or warehouse...', 'ابحث عن دفعة أو منتج أو مستودع...'),
          searchFilter: (row, query) =>
              row.batchNumber.toLowerCase().contains(query) ||
              row.productName.toLowerCase().contains(query) ||
              row.warehouseName.toLowerCase().contains(query),
          columns: [
            ErpColumn(
              label: strings.t('BATCH', 'الدفعة'),
              cellBuilder: (row) => Text(
                row.batchNumber,
                style: ErpTypography.tabular(context),
              ),
            ),
            ErpColumn(
              label: strings.t('PRODUCT', 'المنتج'),
              cellBuilder: (row) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(row.productName, style: ErpTypography.h3(context)),
                  Text(row.sku, style: ErpTypography.caption(context)),
                ],
              ),
            ),
            ErpColumn(
              label: strings.t('WAREHOUSE', 'المستودع'),
              cellBuilder: (row) => Text(row.warehouseName),
            ),
            ErpColumn(
              label: strings.t('EXPIRY', 'تاريخ الانتهاء'),
              cellBuilder: (row) => Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _expiryBadge(row, strings),
                  const SizedBox(width: 6),
                  Text(_formatDate(row.expiryDate)),
                ],
              ),
            ),
            ErpColumn(
              label: strings.t('QTY', 'الكمية'),
              numeric: true,
              cellBuilder: (row) => Text(
                row.quantity.toStringAsFixed(2),
                style: ErpTypography.tabular(context, weight: FontWeight.w600),
              ),
            ),
            ErpColumn(
              label: strings.t('COST', 'التكلفة'),
              numeric: true,
              cellBuilder: (row) => Text(row.costPrice.toStringAsFixed(2)),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openTransferDialog() async {
    final strings = ErpStrings.of(context);
    final List<WarehouseOption> warehouses;
    final List<ProductOption> products;
    try {
      warehouses = await ref.read(inventoryWarehousesProvider.future);
      products = await ref.read(inventoryProductsProvider.future);
    } catch (error) {
      if (mounted) {
        ErpToast.show(context, _errorMessage(error), tone: ErpBadgeTone.danger);
      }
      return;
    }
    if (!mounted) return;
    if (warehouses.length < 2) {
      ErpToast.show(
        context,
        strings.t(
          'At least two warehouses are required to create a transfer',
          'يلزم وجود مستودعين على الأقل لإنشاء تحويل',
        ),
        tone: ErpBadgeTone.warning,
      );
      return;
    }
    if (products.isEmpty) {
      ErpToast.show(
        context,
        strings.t('No products available to transfer', 'لا توجد منتجات متاحة للتحويل'),
        tone: ErpBadgeTone.warning,
      );
      return;
    }

    final notesController = TextEditingController();
    var fromWarehouseId = warehouses.first.id;
    var toWarehouseId = warehouses[1].id;
    final lines = <_TransferLineDraft>[
      _TransferLineDraft(productId: products.first.id),
    ];
    var saving = false;

    await showErpDialog<void>(
      context: context,
      title: strings.t('New Stock Transfer', 'تحويل مخزون جديد'),
      subtitle: strings.t(
        'Stock leaves the source immediately and stays in transit until received.',
        'يخرج المخزون من المصدر فوراً ويبقى قيد النقل حتى يتم استلامه.',
      ),
      maxWidth: 720,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setModalState) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: ErpDropdown<String>(
                    label: strings.t('From Warehouse', 'من مستودع'),
                    value: fromWarehouseId,
                    items: warehouses
                        .map(
                          (warehouse) => DropdownMenuItem(
                            value: warehouse.id,
                            child: Text(warehouse.name),
                          ),
                        )
                        .toList(),
                    onChanged: (value) {
                      if (value != null) setModalState(() => fromWarehouseId = value);
                    },
                  ),
                ),
                const SizedBox(width: ErpSpacing.sm),
                Expanded(
                  child: ErpDropdown<String>(
                    label: strings.t('To Warehouse', 'إلى مستودع'),
                    value: toWarehouseId,
                    items: warehouses
                        .map(
                          (warehouse) => DropdownMenuItem(
                            value: warehouse.id,
                            child: Text(warehouse.name),
                          ),
                        )
                        .toList(),
                    onChanged: (value) {
                      if (value != null) setModalState(() => toWarehouseId = value);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: ErpSpacing.sm),
            ErpTextField(
              label: strings.t('Notes (optional)', 'ملاحظات (اختياري)'),
              controller: notesController,
              hintText: strings.t('Dispatch reference or reason', 'مرجع الشحن أو السبب'),
            ),
            const SizedBox(height: ErpSpacing.md),
            Row(
              children: [
                Text(strings.t('Transfer Lines', 'بنود التحويل'), style: ErpTypography.h3(context)),
                const Spacer(),
                ErpButton(
                  label: strings.t('Add Line', 'إضافة بند'),
                  variant: ErpButtonVariant.secondary,
                  icon: Icons.add,
                  onPressed: () => setModalState(
                    () => lines.add(_TransferLineDraft(productId: products.first.id)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: ErpSpacing.xs),
            for (var index = 0; index < lines.length; index++)
              Padding(
                padding: const EdgeInsets.only(bottom: ErpSpacing.xs),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: ErpDropdown<String>(
                        label: index == 0 ? strings.t('Product', 'المنتج') : null,
                        value: lines[index].productId,
                        items: products
                            .map(
                              (product) => DropdownMenuItem(
                                value: product.id,
                                child: Text('${product.name} (${product.sku})'),
                              ),
                            )
                            .toList(),
                        onChanged: (value) {
                          if (value != null) {
                            setModalState(() => lines[index].productId = value);
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: ErpSpacing.xs),
                    SizedBox(
                      width: 100,
                      child: ErpTextField(
                        label: index == 0 ? strings.t('Quantity', 'الكمية') : null,
                        controller: lines[index].quantityController,
                        keyboardType: TextInputType.number,
                      ),
                    ),
                    const SizedBox(width: ErpSpacing.xs),
                    SizedBox(
                      width: 130,
                      child: ErpTextField(
                        label: index == 0 ? strings.t('Batch (optional)', 'الدفعة (اختياري)') : null,
                        controller: lines[index].batchController,
                      ),
                    ),
                    IconButton(
                      tooltip: strings.t('Remove line', 'حذف البند'),
                      icon: const Icon(Icons.remove_circle_outline, size: 18),
                      onPressed: lines.length == 1
                          ? null
                          : () => setModalState(() => lines.removeAt(index)),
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
                  onPressed: () => Navigator.of(dialogContext).pop(),
                ),
                const SizedBox(width: ErpSpacing.xs),
                ErpButton(
                  label: strings.t('Create Transfer', 'إنشاء التحويل'),
                  isLoading: saving,
                  onPressed: () async {
                    if (fromWarehouseId == toWarehouseId) {
                      ErpToast.show(
                        context,
                        strings.t(
                          'Source and destination warehouses must differ',
                          'يجب أن يختلف المستودع المصدر عن المستودع الوجهة',
                        ),
                        tone: ErpBadgeTone.warning,
                      );
                      return;
                    }
                    final items = <Map<String, dynamic>>[];
                    for (final line in lines) {
                      final quantity = line.quantityController.text.trim();
                      if (quantity.isEmpty) {
                        ErpToast.show(
                          context,
                          strings.t(
                            'Enter a quantity for every line',
                            'يرجى إدخال الكمية لكل بند',
                          ),
                          tone: ErpBadgeTone.warning,
                        );
                        return;
                      }
                      items.add({
                        'productId': line.productId,
                        'quantity': quantity,
                        if (line.batchController.text.trim().isNotEmpty)
                          'batchNumber': line.batchController.text.trim(),
                      });
                    }
                    setModalState(() => saving = true);
                    try {
                      await ref.read(dioProvider).post(
                        '/inventory/transfers',
                        data: {
                          'fromWarehouseId': fromWarehouseId,
                          'toWarehouseId': toWarehouseId,
                          if (notesController.text.trim().isNotEmpty)
                            'notes': notesController.text.trim(),
                          'items': items,
                        },
                      );
                      _refreshAll();
                      if (dialogContext.mounted) Navigator.of(dialogContext).pop();
                      if (mounted) {
                        ErpToast.show(
                          context,
                          strings.t(
                            'Transfer created and stock moved to in-transit',
                            'تم إنشاء التحويل ونقل المخزون إلى حالة قيد النقل',
                          ),
                          tone: ErpBadgeTone.success,
                        );
                        _tabController.animateTo(2);
                      }
                    } catch (error) {
                      setModalState(() => saving = false);
                      if (mounted) {
                        ErpToast.show(
                          context,
                          _errorMessage(error),
                          tone: ErpBadgeTone.danger,
                        );
                      }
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

  Future<void> _openStocktakeDialog() async {
    final strings = ErpStrings.of(context);
    final List<WarehouseOption> warehouses;
    final List<ProductOption> products;
    try {
      warehouses = await ref.read(inventoryWarehousesProvider.future);
      products = await ref.read(inventoryProductsProvider.future);
    } catch (error) {
      if (mounted) {
        ErpToast.show(context, _errorMessage(error), tone: ErpBadgeTone.danger);
      }
      return;
    }
    if (!mounted) return;
    if (warehouses.isEmpty) {
      ErpToast.show(
        context,
        strings.t('No warehouses configured', 'لا توجد مستودعات مهيأة'),
        tone: ErpBadgeTone.warning,
      );
      return;
    }
    if (products.isEmpty) {
      ErpToast.show(
        context,
        strings.t('No products available to count', 'لا توجد منتجات متاحة للجرد'),
        tone: ErpBadgeTone.warning,
      );
      return;
    }

    final notesController = TextEditingController();
    var warehouseId = warehouses.first.id;
    final lines = <_StocktakeLineDraft>[
      _StocktakeLineDraft(productId: products.first.id),
    ];
    var saving = false;

    await showErpDialog<void>(
      context: context,
      title: strings.t('Physical Stocktake', 'الجرد الفعلي للمخزون'),
      subtitle: strings.t(
        'Counted quantities replace system balances and post variance adjustments.',
        'الكميات المعدودة تستبدل أرصدة النظام وتسجل قيود تسوية الفروقات.',
      ),
      maxWidth: 720,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setModalState) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            ErpDropdown<String>(
              label: strings.t('Warehouse', 'المستودع'),
              value: warehouseId,
              items: warehouses
                  .map(
                    (warehouse) => DropdownMenuItem(
                      value: warehouse.id,
                      child: Text(warehouse.name),
                    ),
                  )
                  .toList(),
              onChanged: (value) {
                if (value != null) setModalState(() => warehouseId = value);
              },
            ),
            const SizedBox(height: ErpSpacing.sm),
            ErpTextField(
              label: strings.t('Notes (optional)', 'ملاحظات (اختياري)'),
              controller: notesController,
              hintText: strings.t('Shift, aisle, or audit reference', 'الوردية أو الممر أو مرجع التدقيق'),
            ),
            const SizedBox(height: ErpSpacing.md),
            Row(
              children: [
                Text(strings.t('Counted Lines', 'البنود المعدودة'), style: ErpTypography.h3(context)),
                const Spacer(),
                ErpButton(
                  label: strings.t('Add Line', 'إضافة بند'),
                  variant: ErpButtonVariant.secondary,
                  icon: Icons.add,
                  onPressed: () => setModalState(
                    () => lines.add(_StocktakeLineDraft(productId: products.first.id)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: ErpSpacing.xs),
            for (var index = 0; index < lines.length; index++)
              Padding(
                padding: const EdgeInsets.only(bottom: ErpSpacing.xs),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: ErpDropdown<String>(
                        label: index == 0 ? strings.t('Product', 'المنتج') : null,
                        value: lines[index].productId,
                        items: products
                            .map(
                              (product) => DropdownMenuItem(
                                value: product.id,
                                child: Text('${product.name} (${product.sku})'),
                              ),
                            )
                            .toList(),
                        onChanged: (value) {
                          if (value != null) {
                            setModalState(() => lines[index].productId = value);
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: ErpSpacing.xs),
                    SizedBox(
                      width: 120,
                      child: ErpTextField(
                        label: index == 0 ? strings.t('Counted Qty', 'الكمية المعدودة') : null,
                        controller: lines[index].countedController,
                        keyboardType: TextInputType.number,
                      ),
                    ),
                    IconButton(
                      tooltip: strings.t('Remove line', 'حذف البند'),
                      icon: const Icon(Icons.remove_circle_outline, size: 18),
                      onPressed: lines.length == 1
                          ? null
                          : () => setModalState(() => lines.removeAt(index)),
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
                  onPressed: () => Navigator.of(dialogContext).pop(),
                ),
                const SizedBox(width: ErpSpacing.xs),
                ErpButton(
                  label: strings.t('Complete Stocktake', 'إتمام الجرد'),
                  isLoading: saving,
                  onPressed: () async {
                    final items = <Map<String, dynamic>>[];
                    for (final line in lines) {
                      final counted = line.countedController.text.trim();
                      if (counted.isEmpty) {
                        ErpToast.show(
                          context,
                          strings.t(
                            'Enter a counted quantity for every line',
                            'يرجى إدخال الكمية المعدودة لكل بند',
                          ),
                          tone: ErpBadgeTone.warning,
                        );
                        return;
                      }
                      items.add({
                        'productId': line.productId,
                        'countedQuantity': counted,
                      });
                    }
                    setModalState(() => saving = true);
                    try {
                      await ref.read(dioProvider).post(
                        '/inventory/stocktakes',
                        data: {
                          'warehouseId': warehouseId,
                          if (notesController.text.trim().isNotEmpty)
                            'notes': notesController.text.trim(),
                          'items': items,
                        },
                      );
                      _refreshAll();
                      if (dialogContext.mounted) Navigator.of(dialogContext).pop();
                      if (mounted) {
                        ErpToast.show(
                          context,
                          strings.t(
                            'Stocktake completed and balances reconciled',
                            'تم إتمام الجرد وتسوية الأرصدة',
                          ),
                          tone: ErpBadgeTone.success,
                        );
                        _tabController.animateTo(3);
                      }
                    } catch (error) {
                      setModalState(() => saving = false);
                      if (mounted) {
                        ErpToast.show(
                          context,
                          _errorMessage(error),
                          tone: ErpBadgeTone.danger,
                        );
                      }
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

  Future<void> _receiveTransfer(StockTransferRow row) async {
    final strings = ErpStrings.of(context);
    final confirmed = await showErpConfirmDialog(
      context: context,
      title: strings.t('Receive Transfer', 'استلام التحويل'),
      message: strings.t(
        'Receive ${row.transferNumber} into ${row.toWarehouseName}? Destination stock will increase.',
        'هل تريد استلام التحويل ${row.transferNumber} في ${row.toWarehouseName}؟ سيزداد مخزون الوجهة.',
      ),
      confirmLabel: strings.t('Receive', 'استلام'),
    );
    if (!confirmed || !mounted) return;
    try {
      await ref
          .read(dioProvider)
          .post('/inventory/transfers/${row.id}/receive');
      _refreshAll();
      if (mounted) {
        ErpToast.show(
          context,
          strings.t(
            'Transfer ${row.transferNumber} received',
            'تم استلام التحويل ${row.transferNumber}',
          ),
          tone: ErpBadgeTone.success,
        );
      }
    } catch (error) {
      if (mounted) {
        ErpToast.show(context, _errorMessage(error), tone: ErpBadgeTone.danger);
      }
    }
  }

  Future<void> _cancelTransfer(StockTransferRow row) async {
    final strings = ErpStrings.of(context);
    final confirmed = await showErpConfirmDialog(
      context: context,
      title: strings.t('Cancel Transfer', 'إلغاء التحويل'),
      message: strings.t(
        'Cancel ${row.transferNumber}? Source stock will be restored and the transfer closed.',
        'هل تريد إلغاء التحويل ${row.transferNumber}؟ سيتم إعادة مخزون المصدر وإغلاق التحويل.',
      ),
      confirmLabel: strings.t('Cancel Transfer', 'إلغاء التحويل'),
      isDanger: true,
    );
    if (!confirmed || !mounted) return;
    try {
      await ref
          .read(dioProvider)
          .post('/inventory/transfers/${row.id}/cancel');
      _refreshAll();
      if (mounted) {
        ErpToast.show(
          context,
          strings.t(
            'Transfer ${row.transferNumber} cancelled',
            'تم إلغاء التحويل ${row.transferNumber}',
          ),
          tone: ErpBadgeTone.warning,
        );
      }
    } catch (error) {
      if (mounted) {
        ErpToast.show(context, _errorMessage(error), tone: ErpBadgeTone.danger);
      }
    }
  }
}

/// Mutable transfer line draft holding its own text controllers.
class _TransferLineDraft {
  String productId;
  final TextEditingController quantityController = TextEditingController();
  final TextEditingController batchController = TextEditingController();

  _TransferLineDraft({required this.productId});
}

/// Mutable stocktake line draft holding its counted-quantity controller.
class _StocktakeLineDraft {
  String productId;
  final TextEditingController countedController = TextEditingController();

  _StocktakeLineDraft({required this.productId});
}
