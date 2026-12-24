import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/l10n/erp_strings.dart';
import '../../../core/network/dio_client.dart';
import '../../auth/presentation/auth_provider.dart';
import '../domain/product_entity.dart';
import 'catalog_provider.dart';

/// Nested Category tree management screen backed by `/products/categories` with parent cycle guard.
class CategoriesScreen extends ConsumerStatefulWidget {
  const CategoriesScreen({super.key});

  @override
  ConsumerState<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends ConsumerState<CategoriesScreen> {
  Future<void> _openCategoryDialog(List<CategoryEntity> all, {CategoryEntity? existing}) async {
    final strings = ErpStrings.of(context);
    final nameCtrl = TextEditingController(
      text: existing == null
          ? ''
          : (strings.isArabic ? (existing.nameAr ?? existing.name) : existing.name),
    );
    final secondaryNameCtrl = TextEditingController(
      text: existing == null
          ? ''
          : (strings.isArabic ? existing.name : (existing.nameAr ?? '')),
    );
    final sortCtrl = TextEditingController(
      text: existing != null ? '${existing.sortOrder}' : '',
    );
    String? parentId = existing?.parentId;
    bool isSubcategory = existing?.parentId != null;
    bool saving = false;

    final eligibleParents = all.where((c) => c.id != existing?.id).toList();
    if (isSubcategory && parentId == null && eligibleParents.isNotEmpty) {
      parentId = eligibleParents.first.id;
    }

    await showErpDialog<void>(
      context: context,
      title: existing == null
          ? strings.t('New Category', 'إضافة تصنيف')
          : strings.t('Edit Category', 'تعديل التصنيف'),
      maxWidth: 460,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            ErpTextField(
              label: strings.t('Category Name', 'اسم التصنيف'),
              controller: nameCtrl,
              hintText: strings.t('e.g. Beverages', 'مثال: مشروبات'),
            ),
            const SizedBox(height: ErpSpacing.sm),
            Text(
              strings.t('Category Type', 'فئة التصنيف'),
              style: ErpTypography.caption(ctx).copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            SegmentedButton<bool>(
              segments: [
                ButtonSegment<bool>(
                  value: false,
                  label: Text(strings.t('Main', 'رئيسي')),
                  icon: const Icon(Icons.folder_outlined, size: 16),
                ),
                ButtonSegment<bool>(
                  value: true,
                  label: Text(strings.t('Sub', 'فرعي')),
                  icon: const Icon(Icons.subdirectory_arrow_right_rounded, size: 16),
                ),
              ],
              selected: {isSubcategory},
              onSelectionChanged: (selection) {
                final nextIsSub = selection.first;
                setModalState(() {
                  isSubcategory = nextIsSub;
                  if (!isSubcategory) {
                    parentId = null;
                  } else if (parentId == null && eligibleParents.isNotEmpty) {
                    parentId = eligibleParents.first.id;
                  }
                });
              },
            ),
            if (isSubcategory) ...[
              const SizedBox(height: ErpSpacing.sm),
              if (eligibleParents.isEmpty)
                Text(
                  strings.t(
                    'Create a main category first before adding a subcategory.',
                    'يرجى إضافة تصنيف رئيسي أولاً قبل إضافة تصنيف فرعي.',
                  ),
                  style: ErpTypography.caption(ctx).copyWith(color: ErpColors.warning),
                )
              else
                ErpDropdown<String?>(
                  label: strings.t('Parent Category', 'التصنيف الرئيسي'),
                  value: parentId,
                  items: eligibleParents
                      .map(
                        (c) => DropdownMenuItem<String?>(
                          value: c.id,
                          child: Text(strings.isArabic ? (c.nameAr ?? c.name) : c.name),
                        ),
                      )
                      .toList(),
                  onChanged: (v) => setModalState(() => parentId = v),
                ),
            ],
            const SizedBox(height: ErpSpacing.xs),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(top: ErpSpacing.xs),
              title: Text(
                strings.t('Additional Options', 'خيارات إضافية'),
                style: ErpTypography.caption(ctx),
              ),
              children: [
                ErpTextField(
                  label: strings.t('Name (AR)', 'الاسم بالإنجليزية (اختياري)'),
                  controller: secondaryNameCtrl,
                ),
                const SizedBox(height: ErpSpacing.sm),
                ErpTextField(
                  label: strings.t('Sort Order', 'الترتيب'),
                  controller: sortCtrl,
                  hintText: '0',
                  keyboardType: TextInputType.number,
                ),
              ],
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
                  label: existing == null
                      ? strings.t('Create', 'حفظ')
                      : strings.t('Save', 'حفظ التعديلات'),
                  isLoading: saving,
                  onPressed: () async {
                    final primaryName = nameCtrl.text.trim();
                    final secondaryName = secondaryNameCtrl.text.trim();
                    if (primaryName.isEmpty) {
                      ErpToast.show(
                        context,
                        strings.t('Name is required', 'الاسم مطلوب'),
                        tone: ErpBadgeTone.warning,
                      );
                      return;
                    }
                    if (isSubcategory && parentId == null) {
                      ErpToast.show(
                        context,
                        strings.t('Select a main category', 'يرجى اختيار التصنيف الرئيسي'),
                        tone: ErpBadgeTone.warning,
                      );
                      return;
                    }
                    setModalState(() => saving = true);
                    try {
                      final dio = ref.read(dioProvider);
                      final enName = strings.isArabic
                          ? (secondaryName.isNotEmpty ? secondaryName : primaryName)
                          : primaryName;
                      final arName = strings.isArabic ? primaryName : secondaryName;
                      final payload = {
                        'name': enName,
                        if (arName.isNotEmpty) 'nameAr': arName,
                        'parentId': isSubcategory ? parentId : null,
                        'sortOrder': int.tryParse(sortCtrl.text.trim()) ?? 0,
                      };
                      if (existing == null) {
                        await dio.post('/products/categories', data: payload);
                      } else {
                        await dio.patch('/products/categories/${existing.id}', data: payload);
                      }
                      ref.invalidate(categoriesProvider);
                      if (ctx.mounted) Navigator.of(ctx).pop();
                      if (mounted) {
                        ErpToast.show(
                          context,
                          strings.t('Category saved', 'تم حفظ التصنيف بنجاح'),
                          tone: ErpBadgeTone.success,
                        );
                      }
                    } catch (e) {
                      setModalState(() => saving = false);
                      if (mounted) ErpToast.show(context, e.toString(), tone: ErpBadgeTone.danger);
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
    final asyncCats = ref.watch(categoriesProvider);
    final strings = ErpStrings.of(context);
    final canWrite = ref.watch(authProvider).hasPermission('products.write');

    return SingleChildScrollView(
      padding: const EdgeInsets.all(ErpSpacing.md),
      child: asyncCats.when(
        loading: () => const ErpLoadingState(),
        error: (e, _) => ErpErrorState(
          title: strings.navCategories,
          message: e.toString(),
          onRetry: () => ref.invalidate(categoriesProvider),
        ),
        data: (categories) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ErpSectionHeader(
              title: strings.navCategories,
              subtitle: strings.t(
                'Nested category hierarchy with main & sub-categories',
                'شجرة التصنيفات الرئيسية والفرعية',
              ),
              trailing: canWrite
                  ? ErpButton(
                      label: strings.t('Add Category', 'إضافة تصنيف'),
                      icon: Icons.add,
                      onPressed: () => _openCategoryDialog(categories),
                    )
                  : null,
            ),
            const SizedBox(height: ErpSpacing.md),
            ErpDataTable<CategoryEntity>(
              rows: categories,
              emptyTitle: strings.t('No categories defined yet', 'لا توجد تصنيفات مضافة بعد'),
              searchHint: strings.t('Search categories...', 'ابحث عن تصنيف...'),
              searchFilter: (c, q) =>
                  c.name.toLowerCase().contains(q) || (c.nameAr ?? '').toLowerCase().contains(q),
              columns: [
                ErpColumn(
                  label: strings.t('NAME', 'الاسم'),
                  cellBuilder: (c) => Text(
                    strings.isArabic ? (c.nameAr ?? c.name) : c.name,
                    style: ErpTypography.h3(context),
                  ),
                ),
                ErpColumn(
                  label: strings.t('TYPE', 'فئة التصنيف'),
                  cellBuilder: (c) => ErpBadge(
                    label: c.parentId == null
                        ? strings.t('Main', 'رئيسي')
                        : strings.t('Sub', 'فرعي'),
                    tone: c.parentId == null ? ErpBadgeTone.info : ErpBadgeTone.neutral,
                  ),
                ),
                ErpColumn(
                  label: strings.t('PARENT', 'التصنيف الرئيسي'),
                  cellBuilder: (c) => Text(c.parentName ?? '-'),
                ),
                ErpColumn(
                  label: strings.t('PRODUCTS', 'المنتجات'),
                  numeric: true,
                  cellBuilder: (c) => Text('${c.productCount}'),
                ),
                ErpColumn(
                  label: strings.t('ACTIONS', 'الإجراءات'),
                  cellBuilder: (c) => canWrite
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.edit_outlined, size: 18),
                              onPressed: () => _openCategoryDialog(categories, existing: c),
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete_outline, size: 18, color: ErpColors.danger),
                              onPressed: () async {
                                final ok = await showErpConfirmDialog(
                                  context: context,
                                  title: strings.t('Delete Category', 'حذف التصنيف'),
                                  message: strings.t('Delete "${c.name}"?', 'حذف "${c.nameAr ?? c.name}"؟'),
                                  isDanger: true,
                                );
                                if (!ok) return;
                                try {
                                  await ref.read(dioProvider).delete('/products/categories/${c.id}');
                                  ref.invalidate(categoriesProvider);
                                } catch (e) {
                                  if (context.mounted) {
                                    ErpToast.show(context, e.toString(), tone: ErpBadgeTone.danger);
                                  }
                                }
                              },
                            ),
                          ],
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
