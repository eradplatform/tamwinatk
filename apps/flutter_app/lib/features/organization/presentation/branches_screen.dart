import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/l10n/erp_strings.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/providers/workspace_provider.dart';

/// Fetches all active branches for the authenticated company.
final branchesListProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final res = await ref.watch(dioProvider).get('/branches');
  final raw = res.data is List ? res.data as List : const [];
  return raw.whereType<Map>().map((e) => e.cast<String, dynamic>()).toList();
});

/// Full Branch Management workspace: list, search, create, edit, delete, and switch active branch.
class BranchesScreen extends ConsumerStatefulWidget {
  const BranchesScreen({super.key});

  @override
  ConsumerState<BranchesScreen> createState() => _BranchesScreenState();
}

class _BranchesScreenState extends ConsumerState<BranchesScreen> {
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

  List<Map<String, dynamic>> _filter(List<Map<String, dynamic>> rows) {
    final q = _search.trim().toLowerCase();
    if (q.isEmpty) return rows;
    return rows.where((r) {
      final hay = [
        r['code'],
        r['name'],
        r['nameAr'],
        r['address'],
        r['phone'],
      ].map((e) => (e ?? '').toString().toLowerCase()).join(' ');
      return hay.contains(q);
    }).toList();
  }

  Future<void> _openBranchDialog({Map<String, dynamic>? existing}) async {
    final strings = ErpStrings.of(context);
    final isEdit = existing != null;
    final formKey = GlobalKey<FormState>();
    final codeCtrl = TextEditingController(text: (existing?['code'] ?? '').toString());
    final nameCtrl = TextEditingController(text: (existing?['name'] ?? '').toString());
    final nameArCtrl = TextEditingController(text: (existing?['nameAr'] ?? '').toString());
    final addressCtrl = TextEditingController(text: (existing?['address'] ?? '').toString());
    final phoneCtrl = TextEditingController(text: (existing?['phone'] ?? '').toString());
    bool isMain = existing?['isMain'] == true;
    bool saving = false;

    await showErpDialog<void>(
      context: context,
      title: isEdit
          ? strings.t('Edit Branch', 'تعديل الفرع')
          : strings.t('Add Branch', 'إضافة فرع'),
      maxWidth: 480,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!isEdit) ...[
                ErpTextField(
                  label: strings.t('Branch Code', 'رمز الفرع'),
                  controller: codeCtrl,
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? strings.t('Code is required', 'الرمز مطلوب')
                      : null,
                ),
                const SizedBox(height: ErpSpacing.sm),
              ],
              ErpTextField(
                label: strings.t('Branch Name (Arabic)', 'اسم الفرع (بالعربية)'),
                controller: nameArCtrl,
                validator: (v) {
                  if ((v == null || v.trim().isEmpty) && nameCtrl.text.trim().isEmpty) {
                    return strings.t('Branch name is required', 'اسم الفرع مطلوب');
                  }
                  return null;
                },
              ),
              const SizedBox(height: ErpSpacing.sm),
              ErpTextField(
                label: strings.t('Branch Name (English)', 'اسم الفرع (بالإنجليزية)'),
                controller: nameCtrl,
              ),
              const SizedBox(height: ErpSpacing.sm),
              ErpTextField(
                label: strings.t('Phone', 'رقم الهاتف'),
                controller: phoneCtrl,
                keyboardType: TextInputType.phone,
              ),
              const SizedBox(height: ErpSpacing.sm),
              ErpTextField(
                label: strings.t('Address', 'العنوان'),
                controller: addressCtrl,
              ),
              const SizedBox(height: ErpSpacing.xs),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(strings.t('Main Headquarters Branch', 'الفرع الرئيسي')),
                value: isMain,
                onChanged: (v) => setDialogState(() => isMain = v),
              ),
              const SizedBox(height: ErpSpacing.md),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  ErpButton(
                    label: strings.t('Cancel', 'إلغاء'),
                    variant: ErpButtonVariant.secondary,
                    onPressed: saving ? null : () => Navigator.of(ctx).pop(),
                  ),
                  const SizedBox(width: ErpSpacing.xs),
                  ErpButton(
                    label: strings.t('Save', 'حفظ'),
                    isLoading: saving,
                    onPressed: saving
                        ? null
                        : () async {
                            if (!formKey.currentState!.validate()) return;
                            setDialogState(() => saving = true);
                            try {
                              final enName = nameCtrl.text.trim().isNotEmpty
                                  ? nameCtrl.text.trim()
                                  : nameArCtrl.text.trim();
                              final arName = nameArCtrl.text.trim().isNotEmpty
                                  ? nameArCtrl.text.trim()
                                  : enName;
                              final payload = <String, dynamic>{
                                if (!isEdit) 'code': codeCtrl.text.trim().toUpperCase(),
                                'name': enName,
                                'nameAr': arName,
                                if (addressCtrl.text.trim().isNotEmpty)
                                  'address': addressCtrl.text.trim(),
                                if (phoneCtrl.text.trim().isNotEmpty)
                                  'phone': phoneCtrl.text.trim(),
                                'isMain': isMain,
                              };
                              final dio = ref.read(dioProvider);
                              if (isEdit) {
                                await dio.patch('/branches/${existing['id']}', data: payload);
                              } else {
                                await dio.post('/branches', data: payload);
                              }
                              ref.invalidate(branchesListProvider);
                              if (ctx.mounted) Navigator.of(ctx).pop();
                              if (mounted) {
                                ErpToast.show(
                                  context,
                                  strings.t('Branch saved', 'تم حفظ الفرع بنجاح'),
                                  tone: ErpBadgeTone.success,
                                );
                              }
                            } catch (e) {
                              setDialogState(() => saving = false);
                              if (mounted) {
                                ErpToast.show(context, _errMsg(e), tone: ErpBadgeTone.danger);
                              }
                            }
                          },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _deleteBranch(Map<String, dynamic> branch) async {
    final strings = ErpStrings.of(context);
    final name = _localizedName(branch, strings);
    final confirmed = await showErpDialog<bool>(
      context: context,
      title: strings.t('Delete Branch', 'حذف الفرع'),
      maxWidth: 380,
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            strings.t(
              'Are you sure you want to delete "$name"?',
              'هل أنت متأكد من حذف الفرع "$name"؟',
            ),
          ),
          const SizedBox(height: ErpSpacing.md),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              ErpButton(
                label: strings.t('Cancel', 'إلغاء'),
                variant: ErpButtonVariant.secondary,
                onPressed: () => Navigator.of(ctx).pop(false),
              ),
              const SizedBox(width: ErpSpacing.xs),
              ErpButton(
                label: strings.t('Delete', 'حذف'),
                variant: ErpButtonVariant.danger,
                onPressed: () => Navigator.of(ctx).pop(true),
              ),
            ],
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref.read(dioProvider).delete('/branches/${branch['id']}');
      if (ref.read(selectedBranchIdProvider) == branch['id']) {
        ref.read(selectedBranchIdProvider.notifier).state = null;
      }
      ref.invalidate(branchesListProvider);
      if (mounted) {
        ErpToast.show(
          context,
          strings.t('Branch deleted', 'تم حذف الفرع'),
          tone: ErpBadgeTone.success,
        );
      }
    } catch (e) {
      if (mounted) ErpToast.show(context, _errMsg(e), tone: ErpBadgeTone.danger);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ErpStrings.of(context);
    final branchesAsync = ref.watch(branchesListProvider);
    final activeBranchId = ref.watch(selectedBranchIdProvider);

    return Padding(
      padding: const EdgeInsets.all(ErpSpacing.md),
      child: NestedScrollView(
        headerSliverBuilder: (context, _) => [
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ErpSectionHeader(
            title: strings.t('Branches', 'الفروع'),
            subtitle: strings.t(
              'Manage store branches, switch active workspace branch, and link warehouses',
              'إدارة فروع المتجر، تبديل الفرع النشط، وربط المستودعات',
            ),
            trailing: Wrap(
              spacing: ErpSpacing.xs,
              children: [
                if (activeBranchId != null)
                  ErpButton(
                    label: strings.t('All Branches', 'كل الفروع'),
                    icon: Icons.filter_alt_off_outlined,
                    variant: ErpButtonVariant.secondary,
                    onPressed: () => ref.read(selectedBranchIdProvider.notifier).state = null,
                  ),
                ErpButton(
                  label: strings.t('Add Branch', 'إضافة فرع'),
                  icon: Icons.add,
                  onPressed: () => _openBranchDialog(),
                ),
                ErpButton(
                  label: strings.t('Refresh', 'تحديث'),
                  icon: Icons.refresh,
                  variant: ErpButtonVariant.secondary,
                  onPressed: () => ref.invalidate(branchesListProvider),
                ),
              ],
            ),
          ),
          const SizedBox(height: ErpSpacing.sm),
              ],
            ),
          ),
        ],
        body: branchesAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_errMsg(err)),
                    const SizedBox(height: ErpSpacing.sm),
                    ErpButton(
                      label: strings.t('Retry', 'إعادة المحاولة'),
                      onPressed: () => ref.invalidate(branchesListProvider),
                    ),
                  ],
                ),
              ),
              data: (rows) {
                final filtered = _filter(rows);
                final totalWarehouses = rows.fold<int>(
                  0,
                  (sum, b) => sum + ((b['warehouses'] as List?)?.length ?? 0),
                );
                final mainBranch = rows.where((b) => b['isMain'] == true).firstOrNull;
                return ListView(
                  children: [
                    LayoutBuilder(
                      builder: (ctx, c) {
                        final cols = c.maxWidth >= 760 ? 3 : 1;
                        final cardW =
                            (c.maxWidth - (cols - 1) * ErpSpacing.sm) / cols;
                        return Wrap(
                          spacing: ErpSpacing.sm,
                          runSpacing: ErpSpacing.sm,
                          children: [
                            SizedBox(
                              width: cardW,
                              child: ErpKpiCard(
                                label: strings.t('Total Branches', 'إجمالي الفروع'),
                                value: '${rows.length}',
                                icon: Icons.storefront_outlined,
                              ),
                            ),
                            SizedBox(
                              width: cardW,
                              child: ErpKpiCard(
                                label: strings.t('Main Branch', 'الفرع الرئيسي'),
                                value: mainBranch != null
                                    ? _localizedName(mainBranch, strings)
                                    : '-',
                                icon: Icons.star_outline,
                              ),
                            ),
                            SizedBox(
                              width: cardW,
                              child: ErpKpiCard(
                                label: strings.t('Total Warehouses', 'إجمالي المستودعات'),
                                value: '$totalWarehouses',
                                icon: Icons.warehouse_outlined,
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: ErpSpacing.md),
                    ErpTextField(
                      label: strings.t('Search branches...', 'ابحث عن فرع...'),
                      controller: _searchCtrl,
                      prefixIcon: Icons.search,
                      onChanged: (v) => setState(() => _search = v),
                    ),
                    const SizedBox(height: ErpSpacing.sm),
                    ErpDataTable<Map<String, dynamic>>(
                      rows: filtered,
                      emptyTitle: strings.t('No branches found', 'لا توجد فروع'),
                      columns: [
                        ErpColumn(
                          label: strings.t('Code', 'الرمز'),
                          cellBuilder: (r) => Text((r['code'] ?? '-').toString()),
                        ),
                        ErpColumn(
                          label: strings.t('Branch Name', 'اسم الفرع'),
                          cellBuilder: (r) => Text(
                            _localizedName(r, strings),
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        ErpColumn(
                          label: strings.t('Phone', 'الهاتف'),
                          cellBuilder: (r) => Text((r['phone'] ?? '-').toString()),
                        ),
                        ErpColumn(
                          label: strings.t('Address', 'العنوان'),
                          cellBuilder: (r) => Text((r['address'] ?? '-').toString()),
                        ),
                        ErpColumn(
                          label: strings.t('Warehouses', 'المستودعات'),
                          cellBuilder: (r) => Text('${(r['warehouses'] as List?)?.length ?? 0}'),
                        ),
                        ErpColumn(
                          label: strings.t('Status', 'الحالة'),
                          cellBuilder: (r) {
                            final isSelected = activeBranchId == r['id'];
                            final isMain = r['isMain'] == true;
                            return Wrap(
                              spacing: 4,
                              children: [
                                if (isMain)
                                  ErpBadge(
                                    label: strings.t('Main', 'رئيسي'),
                                    tone: ErpBadgeTone.info,
                                  ),
                                if (isSelected)
                                  ErpBadge(
                                    label: strings.t('Active Workspace', 'الفرع النشط'),
                                    tone: ErpBadgeTone.success,
                                  )
                                else if (!isMain)
                                  ErpBadge(
                                    label: strings.t('Active', 'نشط'),
                                    tone: ErpBadgeTone.neutral,
                                  ),
                              ],
                            );
                          },
                        ),
                        ErpColumn(
                          label: strings.t('Actions', 'إجراءات'),
                          cellBuilder: (r) {
                            final isSelected = activeBranchId == r['id'];
                            final isMain = r['isMain'] == true;
                            return Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: strings.t('Activate Branch', 'تفعيل الفرع'),
                                  icon: Icon(
                                    isSelected ? Icons.check_circle : Icons.radio_button_unchecked,
                                    color: isSelected ? ErpColors.success : null,
                                    size: 20,
                                  ),
                                  onPressed: () {
                                    ref.read(selectedBranchIdProvider.notifier).state =
                                        isSelected ? null : r['id']?.toString();
                                  },
                                ),
                                IconButton(
                                  tooltip: strings.t('Edit', 'تعديل'),
                                  icon: const Icon(Icons.edit_outlined, size: 18),
                                  onPressed: () => _openBranchDialog(existing: r),
                                ),
                                if (!isMain)
                                  IconButton(
                                    tooltip: strings.t('Delete', 'حذف'),
                                    icon: const Icon(Icons.delete_outline, size: 18, color: ErpColors.danger),
                                    onPressed: () => _deleteBranch(r),
                                  ),
                              ],
                            );
                          },
                        ),
                      ],
                    ),
                  ],
                );
              },
            ),
      ),
    );
  }
}
