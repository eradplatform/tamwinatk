import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/l10n/erp_strings.dart';
import '../../../core/network/dio_client.dart';
import 'inventory_provider.dart';
import 'warehouse_form.dart';
import 'warehouses_provider.dart';

/// Warehouse (inventory location) management workspace.
///
/// A company can split its stock across multiple warehouses; each warehouse
/// belongs to a branch and keeps its own balances, batches, and movements.
/// This screen lists every warehouse and lets you create new ones so a branch
/// can, for example, have both a "Main Warehouse" and a "Cold Storage".
class WarehousesScreen extends ConsumerStatefulWidget {
  const WarehousesScreen({super.key});

  @override
  ConsumerState<WarehousesScreen> createState() => _WarehousesScreenState();
}

class _WarehousesScreenState extends ConsumerState<WarehousesScreen> {
  final _searchCtrl = TextEditingController();
  String _search = '';

  @override
  void dispose() {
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

  String _localizedName(Map<String, dynamic> row, ErpStrings strings) {
    final nameEn = (row['name'] ?? '').toString();
    final nameAr = (row['nameAr'] ?? '').toString();
    if (strings.isArabic) return nameAr.isNotEmpty ? nameAr : nameEn;
    return nameEn.isNotEmpty ? nameEn : nameAr;
  }

  String _fmtDate(String? raw) {
    final dt = DateTime.tryParse(raw ?? '');
    if (dt == null) return '-';
    return DateFormat('yyyy-MM-dd').format(dt.toLocal());
  }

  List<Map<String, dynamic>> _filter(List<Map<String, dynamic>> rows) {
    final query = _search.trim().toLowerCase();
    if (query.isEmpty) return rows;
    return rows.where((r) {
      final branch = (r['branch'] as Map?)?['name'] ?? '';
      return (r['code'] ?? '').toString().toLowerCase().contains(query) ||
          (r['name'] ?? '').toString().toLowerCase().contains(query) ||
          (r['nameAr'] ?? '').toString().toLowerCase().contains(query) ||
          branch.toString().toLowerCase().contains(query);
    }).toList();
  }

  Future<void> _openCreate() async {
    final created = await showAddWarehouseDialog(context, ref);
    if (created != null) ref.invalidate(warehousesListProvider);
  }

  Future<void> _openEdit(Map<String, dynamic> row) async {
    final updated = await showEditWarehouseDialog(context, ref, row);
    if (updated != null) ref.invalidate(warehousesListProvider);
  }

  Future<void> _deleteWarehouse(Map<String, dynamic> row) async {
    final strings = ErpStrings.of(context);
    final name = _localizedName(row, strings);
    final confirmed = await showErpConfirmDialog(
      context: context,
      title: strings.t('Delete Warehouse', 'حذف المستودع'),
      message: strings.t(
        'Delete "$name"? Stock movements and invoices keep their history.',
        'حذف "$name"؟ تبقى حركات المخزون والفواتير محفوظة.',
      ),
      confirmLabel: strings.t('Delete', 'حذف'),
      isDanger: true,
    );
    if (!confirmed || !mounted) return;
    try {
      await ref.read(dioProvider).delete('/warehouses/${row['id']}');
      ref.invalidate(warehousesListProvider);
      ref.invalidate(inventoryWarehousesProvider);
      if (!mounted) return;
      ErpToast.show(
        context,
        strings.t('Warehouse deleted', 'تم حذف المستودع'),
        tone: ErpBadgeTone.success,
      );
    } catch (e) {
      if (!mounted) return;
      ErpToast.show(context, _errMsg(e), tone: ErpBadgeTone.danger);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ErpStrings.of(context);
    final async = ref.watch(warehousesListProvider);
    final allRows = async.valueOrNull ?? const <Map<String, dynamic>>[];
    final rows = _filter(allRows);

    final branchIds = <String>{};
    var defaults = 0;
    for (final row in allRows) {
      final branch = row['branch'] as Map?;
      if (branch != null && branch['id'] != null) {
        branchIds.add(branch['id'].toString());
      }
      if (row['isDefault'] == true) defaults++;
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(ErpSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ErpSectionHeader(
            title: strings.t('Warehouses', 'المستودعات'),
            subtitle: strings.t(
              'Split stock across multiple inventories per branch',
              'وزّع المخزون على عدة مستودعات مستقلة داخل كل فرع',
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ErpButton(
                  label: strings.t('Refresh', 'تحديث'),
                  variant: ErpButtonVariant.secondary,
                  icon: Icons.refresh,
                  onPressed: () => ref.invalidate(warehousesListProvider),
                ),
                const SizedBox(width: ErpSpacing.xs),
                ErpButton(
                  key: const Key('warehouses-add'),
                  label: strings.t('Add Warehouse', 'إضافة مستودع'),
                  icon: Icons.add_business_outlined,
                  onPressed: _openCreate,
                ),
              ],
            ),
          ),
          const SizedBox(height: ErpSpacing.md),
          LayoutBuilder(
            builder: (ctx, c) {
              final cols = c.maxWidth >= 1100 ? 3 : 1;
              final w = (c.maxWidth - (cols - 1) * ErpSpacing.sm) / cols;
              return Wrap(
                spacing: ErpSpacing.sm,
                runSpacing: ErpSpacing.sm,
                children: [
                  SizedBox(
                    width: w,
                    child: ErpKpiCard(
                      key: const Key('warehouses-kpi-count'),
                      label: strings.t('Total Warehouses', 'إجمالي المستودعات'),
                      value: '${allRows.length}',
                      icon: Icons.warehouse_outlined,
                    ),
                  ),
                  SizedBox(
                    width: w,
                    child: ErpKpiCard(
                      key: const Key('warehouses-kpi-branches'),
                      label: strings.t('Branches', 'الفروع'),
                      value: '${branchIds.length}',
                      icon: Icons.domain_outlined,
                      iconColor: ErpColors.info,
                    ),
                  ),
                  SizedBox(
                    width: w,
                    child: ErpKpiCard(
                      key: const Key('warehouses-kpi-defaults'),
                      label: strings.t('Default Warehouses', 'المستودعات الافتراضية'),
                      value: '$defaults',
                      icon: Icons.star_outline,
                      iconColor: ErpColors.warning,
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: ErpSpacing.md),
          SizedBox(
            width: 420,
            child: TextField(
              key: const Key('warehouses-search'),
              controller: _searchCtrl,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search, size: 18),
                hintText: strings.t(
                  'Search warehouse, code, or branch...',
                  'ابحث باسم المستودع أو الكود أو الفرع...',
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
          const SizedBox(height: ErpSpacing.md),
          async.when(
              loading: () => const ErpLoadingState(),
              error: (e, _) => ErpErrorState(
                title: strings.t('Warehouses', 'المستودعات'),
                message: _errMsg(e),
                onRetry: () => ref.invalidate(warehousesListProvider),
              ),
              data: (_) => ErpDataTable<Map<String, dynamic>>(
                  rows: rows,
                  emptyTitle: strings.t(
                    'No warehouses match the current search',
                    'لا توجد مستودعات مطابقة للبحث الحالي',
                  ),
                  columns: [
                    ErpColumn(
                      label: strings.t('CODE', 'الكود'),
                      cellBuilder: (r) => Text(
                        (r['code'] ?? '').toString(),
                        style: ErpTypography.tabular(
                          context,
                          weight: FontWeight.w700,
                        ),
                      ),
                    ),
                    ErpColumn(
                      label: strings.t('WAREHOUSE', 'المستودع'),
                      cellBuilder: (r) => Text(_localizedName(r, strings)),
                    ),
                    ErpColumn(
                      label: strings.t('BRANCH', 'الفرع'),
                      cellBuilder: (r) => Text(
                        ((r['branch'] as Map?)?['name'] ?? '-').toString(),
                      ),
                    ),
                    ErpColumn(
                      label: strings.t('STATUS', 'الحالة'),
                      cellBuilder: (r) => r['isDefault'] == true
                          ? ErpBadge(
                              label: strings.t('DEFAULT', 'افتراضي'),
                              tone: ErpBadgeTone.success,
                            )
                          : ErpBadge(
                              label: strings.t('ACTIVE', 'نشط'),
                              tone: ErpBadgeTone.neutral,
                            ),
                    ),
                    ErpColumn(
                      label: strings.t('CREATED', 'تاريخ الإنشاء'),
                      cellBuilder: (r) => Text(
                        _fmtDate((r['createdAt'] ?? '').toString()),
                        style: ErpTypography.caption(context),
                      ),
                    ),
                    ErpColumn(
                      label: strings.t('ACTIONS', 'إجراءات'),
                      cellBuilder: (r) => Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            key: Key('warehouse-edit-${r['id']}'),
                            tooltip: strings.t('Edit warehouse', 'تعديل المستودع'),
                            icon: const Icon(Icons.edit_outlined, size: 18),
                            onPressed: () => _openEdit(r),
                          ),
                          IconButton(
                            key: Key('warehouse-delete-${r['id']}'),
                            tooltip: strings.t('Delete warehouse', 'حذف المستودع'),
                            icon: const Icon(Icons.delete_outline, size: 18, color: ErpColors.danger),
                            onPressed: () => _deleteWarehouse(r),
                          ),
                        ],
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
