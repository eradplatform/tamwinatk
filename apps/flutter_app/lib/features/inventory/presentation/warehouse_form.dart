import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/l10n/erp_strings.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/providers/workspace_provider.dart';
import 'inventory_provider.dart';
import 'warehouses_provider.dart';

/// Extracts a readable message from API or runtime errors.
String warehouseErrorMessage(Object e) {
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

/// Builds the next free warehouse code (`WH-01`, `WH-02`, ...) from the
/// existing warehouse codes of the company.
String nextWarehouseCode(List<Map<String, dynamic>> warehouses) {
  var max = 0;
  for (final row in warehouses) {
    final match = RegExp(r'WH-(\d+)').firstMatch((row['code'] ?? '').toString());
    if (match == null) continue;
    final n = int.tryParse(match.group(1) ?? '') ?? 0;
    if (n > max) max = n;
  }
  return 'WH-${(max + 1).toString().padLeft(2, '0')}';
}

/// Opens the shared "Add Warehouse" form and creates a new inventory.
///
/// The form asks only for the warehouse name. The branch is the main branch and
/// the code is generated. On success it refreshes every warehouse-backed
/// provider and returns the new warehouse name, or `null` on cancel.
Future<String?> showAddWarehouseDialog(
  BuildContext context,
  WidgetRef ref,
) async {
  final strings = ErpStrings.of(context);

  List<Map<String, dynamic>> branches;
  List<Map<String, dynamic>> warehouses;
  try {
    branches = await ref.read(branchesListProvider.future);
    warehouses = await ref.read(warehousesListProvider.future);
  } catch (e) {
    if (context.mounted) {
      ErpToast.show(context, warehouseErrorMessage(e),
          tone: ErpBadgeTone.danger);
    }
    return null;
  }
  if (!context.mounted) return null;
  if (branches.isEmpty) {
    ErpToast.show(
      context,
      strings.t(
        'Create a branch first, then add warehouses to it',
        'أنشئ فرعاً أولاً ثم أضف إليه المستودعات',
      ),
      tone: ErpBadgeTone.warning,
    );
    return null;
  }

  final activeBranchId = ref.read(selectedBranchIdProvider);
  final initialBranchId = (activeBranchId != null &&
          branches.any((b) => b['id']?.toString() == activeBranchId))
      ? activeBranchId
      : _mainBranchId(branches);

  final createdName = await showErpDialog<String>(
    context: context,
    title: strings.t('Add Warehouse', 'إضافة مستودع'),
    subtitle: strings.t(
      'Every warehouse keeps an independent stock balance',
      'كل مستودع يحتفظ برصيد مخزون مستقل',
    ),
    maxWidth: 540,
    builder: (_) => AddWarehouseDialog(
      branchId: initialBranchId,
      branches: branches,
      nextCode: nextWarehouseCode(warehouses),
    ),
  );

  if (createdName == null) return null;

  ref.invalidate(warehousesListProvider);
  // Refresh transfer/stocktake selectors everywhere.
  ref.invalidate(inventoryWarehousesProvider);
  if (context.mounted) {
    ErpToast.show(
      context,
      strings.t(
        'Warehouse "$createdName" created',
        'تم إنشاء المستودع "$createdName"',
      ),
      tone: ErpBadgeTone.success,
    );
  }
  return createdName;
}

/// Opens the "Edit Warehouse" form for an existing warehouse.
///
/// The form asks only for the warehouse name and saves it with
/// `PATCH /warehouses/:id`. On success it refreshes the warehouse-backed
/// providers and returns the new name, or `null` on cancel.
Future<String?> showEditWarehouseDialog(
  BuildContext context,
  WidgetRef ref,
  Map<String, dynamic> warehouse,
) async {
  final strings = ErpStrings.of(context);
  final id = (warehouse['id'] ?? '').toString();
  final initial = ((warehouse['nameAr'] ?? '').toString().isNotEmpty
          ? warehouse['nameAr']
          : warehouse['name'])
      ?.toString() ??
      '';

  final updatedName = await showErpDialog<String>(
    context: context,
    title: strings.t('Edit Warehouse', 'تعديل المستودع'),
    subtitle: strings.t(
      'Change the warehouse name',
      'تغيير اسم المستودع',
    ),
    maxWidth: 540,
    builder: (_) => EditWarehouseDialog(
      warehouseId: id,
      initialName: initial,
    ),
  );

  if (updatedName == null) return null;

  ref.invalidate(warehousesListProvider);
  // Refresh transfer/stocktake selectors everywhere.
  ref.invalidate(inventoryWarehousesProvider);
  if (context.mounted) {
    ErpToast.show(
      context,
      strings.t(
        'Warehouse renamed to "$updatedName"',
        'تم تغيير اسم المستودع إلى "$updatedName"',
      ),
      tone: ErpBadgeTone.success,
    );
  }
  return updatedName;
}

/// Id of the main branch, or the first branch when none is flagged as main.
String _mainBranchId(List<Map<String, dynamic>> branches) {
  final mainBranch = branches.firstWhere(
    (b) => b['isMain'] == true,
    orElse: () => branches.first,
  );
  return mainBranch['id'].toString();
}

/// Modal form that creates a warehouse (a separate inventory) in a branch.
///
/// Asks only for the warehouse name; the branch and code are supplied by
/// [showAddWarehouseDialog]. Owns its text controller so it is disposed only
/// after the dialog route finishes animating out, and pops with the created
/// warehouse name.
class AddWarehouseDialog extends ConsumerStatefulWidget {
  final String branchId;
  final List<Map<String, dynamic>> branches;
  final String nextCode;

  const AddWarehouseDialog({
    super.key,
    required this.branchId,
    this.branches = const [],
    required this.nextCode,
  });

  @override
  ConsumerState<AddWarehouseDialog> createState() => _AddWarehouseDialogState();
}

class _AddWarehouseDialogState extends ConsumerState<AddWarehouseDialog> {
  final _nameCtrl = TextEditingController();
  late String _selectedBranchId = widget.branchId;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final strings = ErpStrings.of(context);
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      setState(() => _error = strings.t(
            'Warehouse name is required',
            'اسم المستودع مطلوب',
          ));
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(dioProvider).post('/warehouses', data: {
        'branchId': _selectedBranchId,
        'code': widget.nextCode,
        'name': name,
        'isDefault': false,
      });
      if (!mounted) return;
      Navigator.of(context).pop(name);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = warehouseErrorMessage(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ErpStrings.of(context);
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          ErpTextField(
            key: const Key('warehouse-name'),
            label: strings.t('Warehouse Name', 'اسم المستودع'),
            hintText: strings.t('Cold Storage', 'مستودع التبريد'),
            controller: _nameCtrl,
          ),
          if (widget.branches.isNotEmpty) ...[
            const SizedBox(height: ErpSpacing.sm),
            ErpDropdown<String>(
              label: strings.t('Branch', 'الفرع'),
              value: _selectedBranchId,
              items: widget.branches.map((b) {
                final id = (b['id'] ?? '').toString();
                final nameEn = (b['name'] ?? '').toString();
                final nameAr = (b['nameAr'] ?? '').toString();
                final label = strings.isArabic
                    ? (nameAr.isNotEmpty ? nameAr : nameEn)
                    : (nameEn.isNotEmpty ? nameEn : nameAr);
                final code = (b['code'] ?? '').toString();
                return DropdownMenuItem(
                  value: id,
                  child: Text(code.isNotEmpty ? '$label ($code)' : label),
                );
              }).toList(),
              onChanged: (v) {
                if (v != null) setState(() => _selectedBranchId = v);
              },
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: ErpSpacing.sm),
            Text(
              _error!,
              style: ErpTypography.body(context).copyWith(
                color: ErpColors.danger,
              ),
            ),
          ],
          const SizedBox(height: ErpSpacing.md),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              ErpButton(
                label: strings.t('Cancel', 'إلغاء'),
                variant: ErpButtonVariant.secondary,
                onPressed: _saving ? null : () => Navigator.of(context).pop(),
              ),
              const SizedBox(width: ErpSpacing.xs),
              ErpButton(
                key: const Key('warehouse-save'),
                label: _saving
                    ? strings.t('Saving...', 'جارٍ الحفظ...')
                    : strings.t('Create Warehouse', 'إنشاء المستودع'),
                icon: Icons.add_business_outlined,
                onPressed: _saving ? null : _submit,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Modal form that renames an existing warehouse.
///
/// Owns its text controller so it is disposed only after the dialog route
/// finishes animating out, and pops with the saved warehouse name.
class EditWarehouseDialog extends ConsumerStatefulWidget {
  final String warehouseId;
  final String initialName;

  const EditWarehouseDialog({
    super.key,
    required this.warehouseId,
    required this.initialName,
  });

  @override
  ConsumerState<EditWarehouseDialog> createState() =>
      _EditWarehouseDialogState();
}

class _EditWarehouseDialogState extends ConsumerState<EditWarehouseDialog> {
  late final TextEditingController _nameCtrl;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final strings = ErpStrings.of(context);
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      setState(() => _error = strings.t(
            'Warehouse name is required',
            'اسم المستودع مطلوب',
          ));
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(dioProvider).patch('/warehouses/${widget.warehouseId}', data: {
        'name': name,
        'nameAr': name,
      });
      if (!mounted) return;
      Navigator.of(context).pop(name);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = warehouseErrorMessage(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ErpStrings.of(context);
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          ErpTextField(
            key: const Key('warehouse-edit-name'),
            label: strings.t('Warehouse Name', 'اسم المستودع'),
            hintText: strings.t('Cold Storage', 'مستودع التبريد'),
            controller: _nameCtrl,
          ),
          if (_error != null) ...[
            const SizedBox(height: ErpSpacing.sm),
            Text(
              _error!,
              style: ErpTypography.body(context).copyWith(
                color: ErpColors.danger,
              ),
            ),
          ],
          const SizedBox(height: ErpSpacing.md),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              ErpButton(
                label: strings.t('Cancel', 'إلغاء'),
                variant: ErpButtonVariant.secondary,
                onPressed: _saving ? null : () => Navigator.of(context).pop(),
              ),
              const SizedBox(width: ErpSpacing.xs),
              ErpButton(
                key: const Key('warehouse-edit-save'),
                label: _saving
                    ? strings.t('Saving...', 'جارٍ الحفظ...')
                    : strings.t('Save Changes', 'حفظ التعديلات'),
                icon: Icons.check_outlined,
                onPressed: _saving ? null : _submit,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
