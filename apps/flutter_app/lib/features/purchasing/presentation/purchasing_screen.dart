import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/l10n/erp_strings.dart';
import '../../../core/network/dio_client.dart';
import '../domain/purchasing_models.dart';
import 'purchasing_provider.dart';

export 'purchasing_provider.dart';

/// Procurement workspace covering the purchase order lifecycle, receiving,
/// supplier invoices, capped purchase returns, and supplier payables.
class PurchasingScreen extends ConsumerStatefulWidget {
  /// Optional tab to open first (0 orders, 1 invoices, 2 suppliers).
  final int initialIndex;

  const PurchasingScreen({super.key, this.initialIndex = 0});

  @override
  ConsumerState<PurchasingScreen> createState() => _PurchasingScreenState();
}

class _PurchasingScreenState extends ConsumerState<PurchasingScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  static const _tabCount = 3;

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
  void didUpdateWidget(covariant PurchasingScreen oldWidget) {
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

  /// Refreshes every purchasing-backed provider after a mutation.
  void _refreshAll() {
    ref.invalidate(purchaseOrdersProvider);
    ref.invalidate(purchaseInvoicesProvider);
    ref.invalidate(purchasingSuppliersProvider);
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

  ErpBadgeTone _orderTone(String status) {
    switch (status) {
      case 'DRAFT':
        return ErpBadgeTone.neutral;
      case 'SUBMITTED':
        return ErpBadgeTone.warning;
      case 'APPROVED':
        return ErpBadgeTone.info;
      case 'PARTIALLY_RECEIVED':
        return ErpBadgeTone.primary;
      case 'RECEIVED':
        return ErpBadgeTone.success;
      case 'CANCELLED':
        return ErpBadgeTone.danger;
      default:
        return ErpBadgeTone.neutral;
    }
  }

  ErpBadgeTone _invoiceTone(PurchaseInvoiceRow row) {
    if (row.isReturn) return ErpBadgeTone.neutral;
    switch (row.status) {
      case 'PAID':
        return ErpBadgeTone.success;
      case 'PARTIAL':
        return ErpBadgeTone.warning;
      case 'POSTED':
        return ErpBadgeTone.info;
      case 'CANCELLED':
        return ErpBadgeTone.danger;
      default:
        return ErpBadgeTone.neutral;
    }
  }

  String _orderStatusLabel(String status, ErpStrings strings) {
    switch (status) {
      case 'DRAFT':
        return strings.t('DRAFT', 'مسودة');
      case 'SUBMITTED':
        return strings.t('SUBMITTED', 'مرسل');
      case 'APPROVED':
        return strings.t('APPROVED', 'معتمد');
      case 'PARTIALLY_RECEIVED':
        return strings.t('PARTIALLY RECEIVED', 'مستلم جزئياً');
      case 'RECEIVED':
        return strings.t('RECEIVED', 'مستلم');
      case 'CANCELLED':
        return strings.t('CANCELLED', 'ملغي');
      default:
        return status.replaceAll('_', ' ');
    }
  }

  String _invoiceStatusLabel(PurchaseInvoiceRow row, ErpStrings strings) {
    if (row.isReturn) return strings.t('RETURN', 'مرتجع');
    switch (row.status) {
      case 'PAID':
        return strings.t('PAID', 'مدفوع');
      case 'PARTIAL':
        return strings.t('PARTIAL', 'مدفوع جزئياً');
      case 'POSTED':
        return strings.t('POSTED', 'مرحّل');
      case 'CANCELLED':
        return strings.t('CANCELLED', 'ملغي');
      default:
        return row.status;
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ErpStrings.of(context);
    final orders = ref.watch(purchaseOrdersProvider).valueOrNull ?? [];
    final invoices = ref.watch(purchaseInvoicesProvider).valueOrNull ?? [];
    final suppliers = ref.watch(purchasingSuppliersProvider).valueOrNull ?? [];

    // Aggregate the procurement headline KPIs from loaded data
    final openOrders = orders
        .where((order) => order.status != 'RECEIVED' && order.status != 'CANCELLED')
        .length;
    final awaitingApproval = orders.where((order) => order.status == 'SUBMITTED').length;
    final payables = suppliers.fold<double>(0, (sum, supplier) => sum + supplier.balance);

    return Padding(
      padding: const EdgeInsets.all(ErpSpacing.md),
      child: NestedScrollView(
        headerSliverBuilder: (context, _) => [
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
          ErpSectionHeader(
            title: strings.t('Procurement & Suppliers', 'المشتريات والموردون'),
            subtitle: strings.t(
              'Purchase orders, receiving, supplier invoices, returns, and payables',
              'أوامر الشراء، الاستلام، فواتير الموردين، المرتجعات، والذمم الدائنة',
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
                  label: strings.t('New Purchase Order', 'أمر شراء جديد'),
                  icon: Icons.add_shopping_cart,
                  onPressed: _openOrderDialog,
                ),
              ],
            ),
          ),
          const SizedBox(height: ErpSpacing.md),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 1000
                  ? 4
                  : constraints.maxWidth >= 680
                      ? 2
                      : 1;
              final width =
                  (constraints.maxWidth - (columns - 1) * ErpSpacing.sm) / columns;
              return Wrap(
                spacing: ErpSpacing.sm,
                runSpacing: ErpSpacing.sm,
                children: [
                  SizedBox(
                    width: width,
                    child: ErpKpiCard(
                      label: strings.t('Open Orders', 'أوامر مفتوحة'),
                      value: '$openOrders',
                      icon: Icons.pending_actions,
                      iconColor: ErpColors.info,
                    ),
                  ),
                  SizedBox(
                    width: width,
                    child: ErpKpiCard(
                      label: strings.t('Awaiting Approval', 'بانتظار الاعتماد'),
                      value: '$awaitingApproval',
                      icon: Icons.rule,
                      iconColor: ErpColors.warning,
                    ),
                  ),
                  SizedBox(
                    width: width,
                    child: ErpKpiCard(
                      label: strings.t('Purchase Invoices', 'فواتير المشتريات'),
                      value: '${invoices.where((invoice) => !invoice.isReturn).length}',
                      icon: Icons.receipt_long_outlined,
                      iconColor: ErpColors.primary,
                    ),
                  ),
                  SizedBox(
                    width: width,
                    child: ErpKpiCard(
                      label: strings.t('Supplier Payables', 'مستحقات الموردين'),
                      value: payables.toStringAsFixed(2),
                      icon: Icons.account_balance_wallet_outlined,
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
                  icon: const Icon(Icons.shopping_cart_outlined, size: 18),
                  text: strings.t('Orders', 'الأوامر'),
                ),
                Tab(
                  icon: const Icon(Icons.receipt_long_outlined, size: 18),
                  text: strings.t('Invoices', 'الفواتير'),
                ),
                Tab(
                  icon: const Icon(Icons.storefront_outlined, size: 18),
                  text: strings.t('Suppliers', 'الموردون'),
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
            _buildOrdersTab(),
            _buildInvoicesTab(),
            _buildSuppliersTab(),
          ],
        ),
      ),
    );
  }

  Widget _buildOrdersTab() {
    final strings = ErpStrings.of(context);
    final async = ref.watch(purchaseOrdersProvider);
    return async.when(
      loading: () => const ErpLoadingState(),
      error: (err, _) => ErpErrorState(
        title: strings.t('Purchase orders', 'أوامر الشراء'),
        message: _errorMessage(err),
        onRetry: () => ref.invalidate(purchaseOrdersProvider),
      ),
      data: (rows) => SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: ErpSpacing.md),
        child: ErpDataTable<PurchaseOrderRow>(
          rows: rows,
          emptyTitle: strings.t('No purchase orders recorded', 'لا توجد أوامر شراء مسجلة'),
          searchHint: strings.t(
            'Search order, supplier, warehouse, or status...',
            'ابحث عن أمر أو مورد أو مستودع أو حالة...',
          ),
          searchFilter: (row, query) =>
              row.orderNumber.toLowerCase().contains(query) ||
              row.supplierName.toLowerCase().contains(query) ||
              row.warehouseName.toLowerCase().contains(query) ||
              row.status.toLowerCase().contains(query),
          columns: [
            ErpColumn(
              label: strings.t('ORDER', 'الأمر'),
              cellBuilder: (row) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(row.orderNumber, style: ErpTypography.tabular(context)),
                  Text(
                    row.invoiceCount == 0
                        ? strings.t('No receipts', 'بدون استلام')
                        : strings.t(
                            '${row.invoiceCount} receipt(s)',
                            '${row.invoiceCount} إيصال استلام',
                          ),
                    style: ErpTypography.caption(context),
                  ),
                ],
              ),
            ),
            ErpColumn(
              label: strings.t('SUPPLIER', 'المورد'),
              cellBuilder: (row) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(row.supplierName, style: ErpTypography.h3(context)),
                  Text(row.warehouseName, style: ErpTypography.caption(context)),
                ],
              ),
            ),
            ErpColumn(
              label: strings.t('STATUS', 'الحالة'),
              cellBuilder: (row) => ErpBadge(
                label: _orderStatusLabel(row.status, strings),
                tone: _orderTone(row.status),
              ),
            ),
            ErpColumn(
              label: strings.t('RECEIVED', 'المستلم'),
              numeric: true,
              cellBuilder: (row) => Text(
                '${row.totalReceived.toStringAsFixed(1)} / ${row.totalOrdered.toStringAsFixed(1)}',
                style: ErpTypography.tabular(context),
              ),
            ),
            ErpColumn(
              label: strings.t('VALUE', 'القيمة'),
              numeric: true,
              cellBuilder: (row) => Text(
                row.totalValue.toStringAsFixed(2),
                style: ErpTypography.tabular(context, weight: FontWeight.w600),
              ),
            ),
            ErpColumn(
              label: strings.t('EXPECTED', 'تاريخ التوقع'),
              cellBuilder: (row) => Text(_formatDate(row.expectedDate)),
            ),
            ErpColumn(
              label: strings.t('ACTIONS', 'الإجراءات'),
              cellBuilder: (row) => _orderActions(row, strings),
            ),
          ],
        ),
      ),
    );
  }

  Widget _orderActions(PurchaseOrderRow row, ErpStrings strings) {
    final actions = <Widget>[];

    if (row.status == 'DRAFT') {
      actions.add(
        IconButton(
          tooltip: strings.t('Submit order', 'إرسال الأمر'),
          icon: const Icon(Icons.send_outlined, size: 18),
          color: ErpColors.info,
          onPressed: () => _submitOrder(row),
        ),
      );
    }
    if (row.status == 'SUBMITTED') {
      actions.add(
        IconButton(
          tooltip: strings.t('Approve order', 'اعتماد الأمر'),
          icon: const Icon(Icons.check_circle_outline, size: 18),
          color: ErpColors.success,
          onPressed: () => _approveOrder(row),
        ),
      );
    }
    if (row.canReceive) {
      actions.add(
        IconButton(
          tooltip: strings.t('Receive goods', 'استلام البضائع'),
          icon: const Icon(Icons.move_to_inbox_outlined, size: 18),
          color: ErpColors.primary,
          onPressed: () => _openReceiveDialog(row),
        ),
      );
    }
    if (row.status == 'DRAFT' ||
        row.status == 'SUBMITTED' ||
        row.status == 'APPROVED') {
      actions.add(
        IconButton(
          tooltip: strings.t('Cancel order', 'إلغاء الأمر'),
          icon: const Icon(Icons.cancel_outlined, size: 18),
          color: ErpColors.danger,
          onPressed: () => _cancelOrder(row),
        ),
      );
    }

    if (actions.isEmpty) {
      return Text('-', style: ErpTypography.caption(context));
    }
    return Row(mainAxisSize: MainAxisSize.min, children: actions);
  }

  Widget _buildInvoicesTab() {
    final strings = ErpStrings.of(context);
    final async = ref.watch(purchaseInvoicesProvider);
    return async.when(
      loading: () => const ErpLoadingState(),
      error: (err, _) => ErpErrorState(
        title: strings.t('Purchase invoices', 'فواتير المشتريات'),
        message: _errorMessage(err),
        onRetry: () => ref.invalidate(purchaseInvoicesProvider),
      ),
      data: (rows) => SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: ErpSpacing.md),
        child: ErpDataTable<PurchaseInvoiceRow>(
          rows: rows,
          emptyTitle: strings.t('No purchase invoices recorded', 'لا توجد فواتير مشتريات مسجلة'),
          searchHint: strings.t(
            'Search invoice, supplier, or status...',
            'ابحث عن فاتورة أو مورد أو حالة...',
          ),
          searchFilter: (row, query) =>
              row.invoiceNumber.toLowerCase().contains(query) ||
              row.supplierName.toLowerCase().contains(query) ||
              row.status.toLowerCase().contains(query),
          columns: [
            ErpColumn(
              label: strings.t('INVOICE', 'الفاتورة'),
              cellBuilder: (row) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(row.invoiceNumber, style: ErpTypography.tabular(context)),
                  Text(
                    row.isReturn
                        ? strings.t('Purchase return', 'مرتجع مشتريات')
                        : strings.t('Supplier invoice', 'فاتورة مورد'),
                    style: ErpTypography.caption(context),
                  ),
                ],
              ),
            ),
            ErpColumn(
              label: strings.t('SUPPLIER', 'المورد'),
              cellBuilder: (row) => Text(row.supplierName),
            ),
            ErpColumn(
              label: strings.t('STATUS', 'الحالة'),
              cellBuilder: (row) => ErpBadge(
                label: _invoiceStatusLabel(row, strings),
                tone: _invoiceTone(row),
              ),
            ),
            ErpColumn(
              label: strings.t('TOTAL', 'الإجمالي'),
              numeric: true,
              cellBuilder: (row) => Text(
                row.totalAmount.toStringAsFixed(2),
                style: ErpTypography.tabular(context, weight: FontWeight.w600),
              ),
            ),
            ErpColumn(
              label: strings.t('OUTSTANDING', 'المتبقي'),
              numeric: true,
              cellBuilder: (row) => Text(row.outstandingAmount.toStringAsFixed(2)),
            ),
            ErpColumn(
              label: strings.t('CREATED', 'تاريخ الإنشاء'),
              cellBuilder: (row) => Text(_formatDateTime(row.createdAt)),
            ),
            ErpColumn(
              label: strings.t('ACTIONS', 'الإجراءات'),
              cellBuilder: (row) {
                if (row.isReturn || row.lines.isEmpty) {
                  return Text('-', style: ErpTypography.caption(context));
                }
                return IconButton(
                  tooltip: strings.t('Return goods', 'إرجاع بضائع'),
                  icon: const Icon(Icons.assignment_return_outlined, size: 18),
                  color: ErpColors.warning,
                  onPressed: () => _openReturnDialog(row),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSuppliersTab() {
    final strings = ErpStrings.of(context);
    final async = ref.watch(purchasingSuppliersProvider);
    return async.when(
      loading: () => const ErpLoadingState(),
      error: (err, _) => ErpErrorState(
        title: strings.t('Suppliers', 'الموردون'),
        message: _errorMessage(err),
        onRetry: () => ref.invalidate(purchasingSuppliersProvider),
      ),
      data: (rows) => SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: ErpSpacing.md),
        child: ErpDataTable<PurchasingSupplierOption>(
          rows: rows,
          emptyTitle: strings.t('No suppliers found', 'لا يوجد موردون'),
          searchHint: strings.t(
            'Search supplier name, code, or phone...',
            'ابحث عن اسم المورد أو الرمز أو الهاتف...',
          ),
          searchFilter: (row, query) =>
              row.name.toLowerCase().contains(query) ||
              row.code.toLowerCase().contains(query) ||
              (row.phone ?? '').toLowerCase().contains(query),
          columns: [
            ErpColumn(
              label: strings.t('SUPPLIER', 'المورد'),
              cellBuilder: (row) => Text(row.name, style: ErpTypography.h3(context)),
            ),
            ErpColumn(
              label: strings.t('CODE', 'الرمز'),
              cellBuilder: (row) => Text(row.code, style: ErpTypography.tabular(context)),
            ),
            ErpColumn(
              label: strings.t('PHONE', 'الهاتف'),
              cellBuilder: (row) => Text(row.phone ?? '-'),
            ),
            ErpColumn(
              label: strings.t('PAYABLE BALANCE', 'الرصيد المستحق'),
              numeric: true,
              cellBuilder: (row) => Text(
                row.balance.toStringAsFixed(2),
                style: ErpTypography.tabular(context, weight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submitOrder(PurchaseOrderRow row) async {
    final strings = ErpStrings.of(context);
    try {
      await ref.read(dioProvider).post('/purchases/orders/${row.id}/submit');
      _refreshAll();
      if (mounted) {
        ErpToast.show(
          context,
          strings.t(
            '${row.orderNumber} submitted for approval',
            'تم إرسال ${row.orderNumber} للاعتماد',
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

  Future<void> _approveOrder(PurchaseOrderRow row) async {
    final strings = ErpStrings.of(context);
    try {
      await ref.read(dioProvider).post('/purchases/orders/${row.id}/approve');
      _refreshAll();
      if (mounted) {
        ErpToast.show(
          context,
          strings.t(
            '${row.orderNumber} approved and ready for receiving',
            'تم اعتماد ${row.orderNumber} وهو جاهز للاستلام',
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

  Future<void> _cancelOrder(PurchaseOrderRow row) async {
    final strings = ErpStrings.of(context);
    final confirmed = await showErpConfirmDialog(
      context: context,
      title: strings.t('Cancel Purchase Order', 'إلغاء أمر الشراء'),
      message: strings.t(
        'Cancel ${row.orderNumber}? No stock has been received against it.',
        'هل تريد إلغاء ${row.orderNumber}؟ لم يتم استلام أي مخزون عليه.',
      ),
      confirmLabel: strings.t('Cancel Order', 'إلغاء الأمر'),
      isDanger: true,
    );
    if (!confirmed || !mounted) return;
    try {
      await ref.read(dioProvider).post('/purchases/orders/${row.id}/cancel');
      _refreshAll();
      if (mounted) {
        ErpToast.show(
          context,
          strings.t('${row.orderNumber} cancelled', 'تم إلغاء ${row.orderNumber}'),
          tone: ErpBadgeTone.warning,
        );
      }
    } catch (error) {
      if (mounted) {
        ErpToast.show(context, _errorMessage(error), tone: ErpBadgeTone.danger);
      }
    }
  }

  Future<void> _openOrderDialog() async {
    final strings = ErpStrings.of(context);
    final List<PurchasingWarehouseOption> warehouses;
    final List<PurchasingSupplierOption> suppliers;
    final List<PurchasingProductOption> products;
    try {
      warehouses = await ref.read(purchasingWarehousesProvider.future);
      suppliers = await ref.read(purchasingSuppliersProvider.future);
      products = await ref.read(purchasingProductsProvider.future);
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
    if (suppliers.isEmpty) {
      ErpToast.show(
        context,
        strings.t('No active suppliers found', 'لا يوجد موردون نشطون'),
        tone: ErpBadgeTone.warning,
      );
      return;
    }
    if (products.isEmpty) {
      ErpToast.show(
        context,
        strings.t('No products available to order', 'لا توجد منتجات متاحة للطلب'),
        tone: ErpBadgeTone.warning,
      );
      return;
    }

    // Index products so line drafts can resolve units and default costs
    final productMap = {for (final product in products) product.id: product};
    final expectedDateController = TextEditingController();
    final notesController = TextEditingController();
    var warehouseId = warehouses.first.id;
    var supplierId = suppliers.first.id;
    final lines = <_OrderLineDraft>[
      _OrderLineDraft(
        productId: products.first.id,
        unitCost: products.first.costPrice.toStringAsFixed(2),
      ),
    ];
    var saving = false;

    await showErpDialog<void>(
      context: context,
      title: strings.t('New Purchase Order', 'أمر شراء جديد'),
      subtitle: strings.t(
        'Orders remain drafts until submitted and approved.',
        'تبقى الأوامر مسودات حتى يتم إرسالها واعتمادها.',
      ),
      maxWidth: 900,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setModalState) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: ErpDropdown<String>(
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
                ),
                const SizedBox(width: ErpSpacing.sm),
                Expanded(
                  child: ErpDropdown<String>(
                    label: strings.t('Supplier', 'المورد'),
                    value: supplierId,
                    items: suppliers
                        .map(
                          (supplier) => DropdownMenuItem(
                            value: supplier.id,
                            child: Text(supplier.name),
                          ),
                        )
                        .toList(),
                    onChanged: (value) {
                      if (value != null) setModalState(() => supplierId = value);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: ErpSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: ErpTextField(
                    label: strings.t('Expected Date (optional)', 'التاريخ المتوقع (اختياري)'),
                    controller: expectedDateController,
                    hintText: 'YYYY-MM-DD',
                  ),
                ),
                const SizedBox(width: ErpSpacing.sm),
                Expanded(
                  child: ErpTextField(
                    label: strings.t('Notes (optional)', 'ملاحظات (اختياري)'),
                    controller: notesController,
                    hintText: strings.t('Delivery instructions or reference', 'تعليمات التسليم أو المرجع'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: ErpSpacing.md),
            Row(
              children: [
                Text(strings.t('Order Lines', 'بنود الأمر'), style: ErpTypography.h3(context)),
                const Spacer(),
                ErpButton(
                  label: strings.t('Add Line', 'إضافة بند'),
                  variant: ErpButtonVariant.secondary,
                  icon: Icons.add,
                  onPressed: () => setModalState(
                    () => lines.add(
                      _OrderLineDraft(
                        productId: products.first.id,
                        unitCost: products.first.costPrice.toStringAsFixed(2),
                      ),
                    ),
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
                      flex: 3,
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
                          if (value == null) return;
                          final product = productMap[value];
                          setModalState(() {
                            lines[index].productId = value;
                            lines[index].unitCostController.text =
                                (product?.costPrice ?? 0).toStringAsFixed(2);
                          });
                        },
                      ),
                    ),
                    const SizedBox(width: ErpSpacing.xs),
                    SizedBox(
                      width: 110,
                      child: ErpTextField(
                        label: index == 0 ? strings.t('Quantity', 'الكمية') : null,
                        controller: lines[index].quantityController,
                        keyboardType: TextInputType.number,
                      ),
                    ),
                    const SizedBox(width: ErpSpacing.xs),
                    SizedBox(
                      width: 120,
                      child: ErpTextField(
                        label: index == 0 ? strings.t('Unit Cost', 'تكلفة الوحدة') : null,
                        controller: lines[index].unitCostController,
                        keyboardType: TextInputType.number,
                      ),
                    ),
                    const SizedBox(width: ErpSpacing.xs),
                    SizedBox(
                      width: 120,
                      child: ErpTextField(
                        label: index == 0 ? strings.t('Tax (optional)', 'الضريبة (اختياري)') : null,
                        controller: lines[index].taxController,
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
                  label: strings.t('Create Order', 'إنشاء الأمر'),
                  isLoading: saving,
                  onPressed: () async {
                    final items = <Map<String, dynamic>>[];
                    for (final line in lines) {
                      final quantity = line.quantityController.text.trim();
                      final unitCost = line.unitCostController.text.trim();
                      if (quantity.isEmpty || unitCost.isEmpty) {
                        ErpToast.show(
                          context,
                          strings.t(
                            'Enter a quantity and unit cost for every line',
                            'يرجى إدخال الكمية وتكلفة الوحدة لكل بند',
                          ),
                          tone: ErpBadgeTone.warning,
                        );
                        return;
                      }
                      final product = productMap[line.productId];
                      if (product == null || product.baseUnitId.isEmpty) {
                        ErpToast.show(
                          context,
                          strings.t(
                            'Selected product has no base unit configured',
                            'المنتج المحدد ليس له وحدة أساسية مهيأة',
                          ),
                          tone: ErpBadgeTone.danger,
                        );
                        return;
                      }
                      items.add({
                        'productId': line.productId,
                        'unitId': product.baseUnitId,
                        'quantity': quantity,
                        'unitCost': unitCost,
                        if (line.taxController.text.trim().isNotEmpty)
                          'taxAmount': line.taxController.text.trim(),
                      });
                    }

                    DateTime? expectedDate;
                    if (expectedDateController.text.trim().isNotEmpty) {
                      expectedDate = DateTime.tryParse(expectedDateController.text.trim());
                      if (expectedDate == null) {
                        ErpToast.show(
                          context,
                          strings.t(
                            'Expected date must be YYYY-MM-DD',
                            'يجب أن يكون التاريخ المتوقع بصيغة YYYY-MM-DD',
                          ),
                          tone: ErpBadgeTone.warning,
                        );
                        return;
                      }
                    }

                    final warehouse =
                        warehouses.firstWhere((entry) => entry.id == warehouseId);
                    setModalState(() => saving = true);
                    try {
                      await ref.read(dioProvider).post(
                        '/purchases/orders',
                        data: {
                          'branchId': warehouse.branchId,
                          'warehouseId': warehouseId,
                          'supplierId': supplierId,
                          if (expectedDate != null)
                            'expectedDate': expectedDate.toIso8601String(),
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
                            'Purchase order created as a draft',
                            'تم إنشاء أمر الشراء كمسودة',
                          ),
                          tone: ErpBadgeTone.success,
                        );
                        _tabController.animateTo(0);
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

  Future<void> _openReceiveDialog(PurchaseOrderRow row) async {
    final strings = ErpStrings.of(context);
    final outstanding = row.lines.where((line) => line.remainingQuantity > 0).toList();
    if (outstanding.isEmpty) {
      ErpToast.show(
        context,
        strings.t(
          'All ordered quantities have already been received',
          'تم استلام جميع الكميات المطلوبة مسبقاً',
        ),
        tone: ErpBadgeTone.warning,
      );
      return;
    }

    final invoiceController = TextEditingController();
    final notesController = TextEditingController();
    final drafts = <_ReceiveLineDraft>[
      for (final line in outstanding)
        _ReceiveLineDraft(
          line: line,
          quantity: line.remainingQuantity.toStringAsFixed(2),
        ),
    ];
    var saving = false;

    await showErpDialog<void>(
      context: context,
      title: strings.t('Receive ${row.orderNumber}', 'استلام ${row.orderNumber}'),
      subtitle: strings.t(
        'Received quantities post stock, batches, and a supplier invoice.',
        'الكميات المستلمة تضيف المخزون والدفعات وتنشئ فاتورة مورد.',
      ),
      maxWidth: 960,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setModalState) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: ErpTextField(
                    label: strings.t('Supplier Invoice # (optional)', 'رقم فاتورة المورد (اختياري)'),
                    controller: invoiceController,
                    hintText: strings.t('Generated when left empty', 'يتم توليده تلقائياً إذا تُرك فارغاً'),
                  ),
                ),
                const SizedBox(width: ErpSpacing.sm),
                Expanded(
                  child: ErpTextField(
                    label: strings.t('Receiving Notes (optional)', 'ملاحظات الاستلام (اختياري)'),
                    controller: notesController,
                    hintText: strings.t('Delivery note or inspection notes', 'إشعار التسليم أو ملاحظات الفحص'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: ErpSpacing.md),
            for (final draft in drafts)
              Padding(
                padding: const EdgeInsets.only(bottom: ErpSpacing.sm),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            draft.line.productName,
                            style: ErpTypography.h3(context),
                          ),
                        ),
                        Text(
                          strings.t(
                            'Outstanding ${draft.line.remainingQuantity.toStringAsFixed(2)}',
                            'المتبقي ${draft.line.remainingQuantity.toStringAsFixed(2)}',
                          ),
                          style: ErpTypography.caption(context),
                        ),
                      ],
                    ),
                    const SizedBox(height: ErpSpacing.xs),
                    Row(
                      children: [
                        SizedBox(
                          width: 130,
                          child: ErpTextField(
                            label: strings.t('Receive Qty', 'الكمية المستلمة'),
                            controller: draft.quantityController,
                            keyboardType: TextInputType.number,
                          ),
                        ),
                        const SizedBox(width: ErpSpacing.xs),
                        SizedBox(
                          width: 180,
                          child: ErpTextField(
                            label: strings.t('Batch (optional)', 'الدفعة (اختياري)'),
                            controller: draft.batchController,
                          ),
                        ),
                        const SizedBox(width: ErpSpacing.xs),
                        SizedBox(
                          width: 170,
                          child: ErpTextField(
                            label: strings.t('Expiry (optional)', 'تاريخ الانتهاء (اختياري)'),
                            controller: draft.expiryController,
                            hintText: 'YYYY-MM-DD',
                          ),
                        ),
                      ],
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
                  label: strings.t('Receive Goods', 'استلام البضائع'),
                  isLoading: saving,
                  onPressed: () async {
                    final items = <Map<String, dynamic>>[];
                    for (final draft in drafts) {
                      final quantityText = draft.quantityController.text.trim();
                      if (quantityText.isEmpty) continue;
                      final quantity = double.tryParse(quantityText);
                      if (quantity == null || quantity <= 0) {
                        ErpToast.show(
                          context,
                          strings.t(
                            'Received quantities must be positive numbers',
                            'يجب أن تكون الكميات المستلمة أرقاماً موجبة',
                          ),
                          tone: ErpBadgeTone.warning,
                        );
                        return;
                      }
                      if (quantity > draft.line.remainingQuantity + 0.0001) {
                        ErpToast.show(
                          context,
                          strings.t(
                            'Received quantity exceeds the outstanding quantity for ${draft.line.productName}',
                            'الكمية المستلمة تتجاوز الكمية المتبقية للمنتج ${draft.line.productName}',
                          ),
                          tone: ErpBadgeTone.warning,
                        );
                        return;
                      }
                      final expiryText = draft.expiryController.text.trim();
                      DateTime? expiryDate;
                      if (expiryText.isNotEmpty) {
                        expiryDate = DateTime.tryParse(expiryText);
                        if (expiryDate == null) {
                          ErpToast.show(
                            context,
                            strings.t(
                              'Expiry must be YYYY-MM-DD',
                              'يجب أن يكون تاريخ الانتهاء بصيغة YYYY-MM-DD',
                            ),
                            tone: ErpBadgeTone.warning,
                          );
                          return;
                        }
                      }
                      items.add({
                        'purchaseOrderItemId': draft.line.id,
                        'quantity': quantityText,
                        if (draft.batchController.text.trim().isNotEmpty)
                          'batchNumber': draft.batchController.text.trim(),
                        if (expiryDate != null)
                          'expiryDate': expiryDate.toIso8601String(),
                      });
                    }
                    if (items.isEmpty) {
                      ErpToast.show(
                        context,
                        strings.t(
                          'Enter at least one received quantity',
                          'يرجى إدخال كمية مستلمة واحدة على الأقل',
                        ),
                        tone: ErpBadgeTone.warning,
                      );
                      return;
                    }

                    setModalState(() => saving = true);
                    try {
                      final response = await ref.read(dioProvider).post(
                        '/purchases/orders/${row.id}/receive',
                        data: {
                          if (invoiceController.text.trim().isNotEmpty)
                            'invoiceNumber': invoiceController.text.trim(),
                          if (notesController.text.trim().isNotEmpty)
                            'notes': notesController.text.trim(),
                          'items': items,
                        },
                      );
                      final invoice = response.data['invoice'] as Map<String, dynamic>?;
                      final invoiceNumber = invoice?['invoiceNumber']?.toString();
                      _refreshAll();
                      if (dialogContext.mounted) Navigator.of(dialogContext).pop();
                      if (mounted) {
                        ErpToast.show(
                          context,
                          invoiceNumber == null
                              ? strings.t(
                                  'Goods received and invoice posted',
                                  'تم استلام البضائع وترحيل الفاتورة',
                                )
                              : strings.t(
                                  'Goods received and invoice $invoiceNumber posted',
                                  'تم استلام البضائع وترحيل الفاتورة $invoiceNumber',
                                ),
                          tone: ErpBadgeTone.success,
                        );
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

  Future<void> _openReturnDialog(PurchaseInvoiceRow invoice) async {
    final strings = ErpStrings.of(context);
    final drafts = <_ReturnLineDraft>[
      for (final line in invoice.lines)
        _ReturnLineDraft(
          line: line,
          quantity: line.quantity.toStringAsFixed(2),
        ),
    ];
    var saving = false;

    await showErpDialog<void>(
      context: context,
      title: strings.t(
        'Return Against ${invoice.invoiceNumber}',
        'مرتجع على الفاتورة ${invoice.invoiceNumber}',
      ),
      subtitle: strings.t(
        'Returned quantities are capped by the original quantity minus prior returns.',
        'الكميات المرتجعة محددة بالكمية الأصلية مطروحاً منها المرتجعات السابقة.',
      ),
      maxWidth: 760,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setModalState) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final draft in drafts)
              Padding(
                padding: const EdgeInsets.only(bottom: ErpSpacing.xs),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(draft.line.productName, style: ErpTypography.h3(context)),
                          Text(
                            '${strings.t('Original ${draft.line.quantity.toStringAsFixed(2)}', 'الأصلية ${draft.line.quantity.toStringAsFixed(2)}')}'
                            '${draft.line.batchNumber == null ? '' : ' • ${draft.line.batchNumber}'}',
                            style: ErpTypography.caption(context),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(
                      width: 140,
                      child: ErpTextField(
                        label: strings.t('Return Qty', 'كمية المرتجع'),
                        controller: draft.quantityController,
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
                  onPressed: () => Navigator.of(dialogContext).pop(),
                ),
                const SizedBox(width: ErpSpacing.xs),
                ErpButton(
                  label: strings.t('Post Return', 'ترحيل المرتجع'),
                  isLoading: saving,
                  onPressed: () async {
                    final items = <Map<String, dynamic>>[];
                    for (final draft in drafts) {
                      final quantityText = draft.quantityController.text.trim();
                      if (quantityText.isEmpty) continue;
                      final quantity = double.tryParse(quantityText);
                      if (quantity == null || quantity < 0) {
                        ErpToast.show(
                          context,
                          strings.t(
                            'Return quantities must be zero or positive numbers',
                            'يجب أن تكون كميات المرتجع صفراً أو أرقاماً موجبة',
                          ),
                          tone: ErpBadgeTone.warning,
                        );
                        return;
                      }
                      if (quantity > 0) {
                        items.add({
                          'productId': draft.line.productId,
                          'quantity': quantityText,
                        });
                      }
                    }
                    if (items.isEmpty) {
                      ErpToast.show(
                        context,
                        strings.t(
                          'Enter at least one return quantity',
                          'يرجى إدخال كمية مرتجع واحدة على الأقل',
                        ),
                        tone: ErpBadgeTone.warning,
                      );
                      return;
                    }

                    setModalState(() => saving = true);
                    try {
                      await ref.read(dioProvider).post(
                        '/purchases/${invoice.id}/return',
                        data: {'items': items},
                      );
                      _refreshAll();
                      if (dialogContext.mounted) Navigator.of(dialogContext).pop();
                      if (mounted) {
                        ErpToast.show(
                          context,
                          strings.t(
                            'Purchase return posted and supplier payable reduced',
                            'تم ترحيل مرتجع المشتريات وتخفيض رصيد المورد',
                          ),
                          tone: ErpBadgeTone.success,
                        );
                        _tabController.animateTo(1);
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
}

/// Mutable purchase order line draft with its own text controllers.
class _OrderLineDraft {
  String productId;
  final TextEditingController quantityController = TextEditingController();
  final TextEditingController unitCostController = TextEditingController();
  final TextEditingController taxController = TextEditingController();

  _OrderLineDraft({required this.productId, String unitCost = ''}) {
    unitCostController.text = unitCost;
  }
}

/// Mutable receiving line draft bound to an ordered line.
class _ReceiveLineDraft {
  final PurchaseOrderLine line;
  final TextEditingController quantityController = TextEditingController();
  final TextEditingController batchController = TextEditingController();
  final TextEditingController expiryController = TextEditingController();

  _ReceiveLineDraft({required this.line, String quantity = ''}) {
    quantityController.text = quantity;
  }
}

/// Mutable return line draft bound to an original invoice line.
class _ReturnLineDraft {
  final PurchaseInvoiceLine line;
  final TextEditingController quantityController = TextEditingController();

  _ReturnLineDraft({required this.line, String quantity = ''}) {
    quantityController.text = quantity;
  }
}
