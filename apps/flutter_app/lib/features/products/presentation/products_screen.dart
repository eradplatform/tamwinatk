import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/l10n/erp_strings.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/widgets/barcode_scanner_dialog.dart';
import '../../auth/presentation/auth_provider.dart';
import '../domain/product_entity.dart';
import 'catalog_provider.dart';

export 'catalog_provider.dart' show productsProvider;

/// Commercial Products & Barcodes screen with KPI strip, Category/Brand filters,
/// searchable paginated DataTable, Add/Edit modals, CSV Import/Export,
/// and a Side Drawer for multi-barcodes and grocery unit conversions.
class ProductsScreen extends ConsumerStatefulWidget {
  const ProductsScreen({super.key});

  @override
  ConsumerState<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends ConsumerState<ProductsScreen> {
  String? _selectedCategoryId;

  Future<void> _openProductDialog({ProductEntity? existing}) async {
    final strings = ErpStrings.of(context);
    final units = await ref.read(unitsProvider.future);
    final categories = ref.read(categoriesProvider).valueOrNull ?? [];
    if (!mounted) return;
    if (units.isEmpty) {
      ErpToast.show(
        context,
        strings.t('No units of measure configured', 'لا توجد وحدات قياس مهيأة'),
        tone: ErpBadgeTone.warning,
      );
      return;
    }

    final barcodeCtrl = TextEditingController(text: existing?.barcode ?? '');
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
    final stockCtrl = TextEditingController(
      text: existing != null ? existing.stockQty.toStringAsFixed(0) : '',
    );
    final costCtrl = TextEditingController(
      text: existing != null ? existing.costPrice.toString() : '',
    );
    final saleCtrl = TextEditingController(
      text: existing != null ? existing.salePrice.toString() : '',
    );
    final wholesaleCtrl = TextEditingController(
      text: existing?.wholesalePrice != null ? existing!.wholesalePrice.toString() : '',
    );
    final expiryCtrl = TextEditingController(
      text: existing?.expiryDate != null
          ? existing!.expiryDate!.toIso8601String().split('T').first
          : '',
    );
    final skuCtrl = TextEditingController(text: existing?.sku ?? '');
    final taxCtrl = TextEditingController(
      text: existing != null ? existing.taxRate.toString() : '15.00',
    );
    final minStockCtrl = TextEditingController(
      text: existing != null ? existing.minStockLevel.toString() : '5',
    );

    String baseUnitId = existing?.baseUnitId ?? units.first.id;
    String? categoryId = existing?.categoryId;
    bool trackBatches = existing?.trackBatches ?? false;
    bool trackExpiry = existing?.trackExpiry ?? false;
    bool saving = false;
    bool wholesaleManuallyEdited = existing?.wholesalePrice != null;

    void recalculateWholesale() {
      if (wholesaleManuallyEdited) return;
      final cost = double.tryParse(costCtrl.text.trim());
      final stock = double.tryParse(stockCtrl.text.trim());
      if (cost != null && stock != null) {
        wholesaleCtrl.text = (cost * stock).toStringAsFixed(2);
      }
    }

    recalculateWholesale();

    String generateBarcode() {
      final ms = DateTime.now().millisecondsSinceEpoch.toString();
      return '628${ms.substring(ms.length - 10)}';
    }

    await showErpDialog<void>(
      context: context,
      title: existing == null
          ? strings.t('Add Product', 'إضافة منتج')
          : strings.t('Edit Product (${existing.sku})', 'تعديل منتج (${existing.sku})'),
      maxWidth: 560,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            // 1. Barcode (الباركود)
            ErpTextField(
              label: strings.t('Barcode', 'الباركود'),
              controller: barcodeCtrl,
              hintText: '6281000000012',
              prefixIcon: Icons.qr_code_scanner,
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: strings.t('Scan with Camera', 'مسح بالكاميرا'),
                    icon: const Icon(Icons.camera_alt_outlined, size: 18),
                    onPressed: () async {
                      final scanned = await showPlatformBarcodeScanner(ctx);
                      if (scanned != null && scanned.trim().isNotEmpty) {
                        setModalState(() => barcodeCtrl.text = scanned.trim());
                      }
                    },
                  ),
                  IconButton(
                    tooltip: strings.t('Generate Barcode', 'توليد باركود'),
                    icon: const Icon(Icons.auto_awesome, size: 18),
                    onPressed: () {
                      setModalState(() => barcodeCtrl.text = generateBarcode());
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: ErpSpacing.sm),

            // 2. Product Name (الاسم)
            ErpTextField(
              label: strings.t('Product Name', 'الاسم'),
              controller: nameCtrl,
              hintText: strings.t('Fresh Milk 1L', 'حليب طازج ١ لتر'),
            ),
            const SizedBox(height: ErpSpacing.sm),

            // 3. Category (التصنيف) & Stock (المخزون)
            Row(
              children: [
                Expanded(
                  child: ErpDropdown<String?>(
                    label: strings.t('Category', 'التصنيف'),
                    value: categoryId,
                    items: [
                      DropdownMenuItem<String?>(
                        value: null,
                        child: Text(strings.t('None', 'بدون تصنيف')),
                      ),
                      ...categories.map(
                        (c) => DropdownMenuItem<String?>(
                          value: c.id,
                          child: Text(
                            strings.isArabic ? (c.nameAr ?? c.name) : c.name,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                    onChanged: (v) => setModalState(() => categoryId = v),
                  ),
                ),
                const SizedBox(width: ErpSpacing.sm),
                Expanded(
                  child: ErpTextField(
                    label: strings.t('Stock', 'المخزون'),
                    controller: stockCtrl,
                    hintText: '0',
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => recalculateWholesale(),
                  ),
                ),
              ],
            ),
            const SizedBox(height: ErpSpacing.sm),

            // 4. Cost Price (سعر التكلفة), Sale Price (سعر البيع), Wholesale Price (سعر الجملة)
            LayoutBuilder(
              builder: (_, c) {
                final costField = ErpTextField(
                  label: strings.t('Cost Price', 'سعر التكلفة'),
                  controller: costCtrl,
                  hintText: '0.00',
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (_) => recalculateWholesale(),
                );
                final saleField = ErpTextField(
                  label: strings.t('Sale Price', 'سعر البيع'),
                  controller: saleCtrl,
                  hintText: '0.00',
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                );
                final wholesaleField = ErpTextField(
                  label: strings.t('Wholesale Price', 'سعر الجملة'),
                  controller: wholesaleCtrl,
                  hintText: '0.00',
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (v) {
                    wholesaleManuallyEdited = v.trim().isNotEmpty;
                  },
                );
                if (c.maxWidth >= 380) {
                  return Row(
                    children: [
                      Expanded(child: costField),
                      const SizedBox(width: ErpSpacing.xs),
                      Expanded(child: saleField),
                      const SizedBox(width: ErpSpacing.xs),
                      Expanded(child: wholesaleField),
                    ],
                  );
                }
                return Column(
                  children: [
                    Row(
                      children: [
                        Expanded(child: costField),
                        const SizedBox(width: ErpSpacing.xs),
                        Expanded(child: saleField),
                      ],
                    ),
                    const SizedBox(height: ErpSpacing.sm),
                    wholesaleField,
                  ],
                );
              },
            ),
            const SizedBox(height: ErpSpacing.sm),

            // 5. Expiry Date (تاريخ الانتهاء)
            ErpTextField(
              label: strings.t('Expiry Date', 'تاريخ الانتهاء'),
              controller: expiryCtrl,
              hintText: 'YYYY-MM-DD',
              prefixIcon: Icons.event_outlined,
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (expiryCtrl.text.trim().isNotEmpty)
                    IconButton(
                      tooltip: strings.t('Clear', 'مسح'),
                      icon: const Icon(Icons.close, size: 16),
                      onPressed: () => setModalState(() => expiryCtrl.clear()),
                    ),
                  IconButton(
                    tooltip: strings.t('Select Date', 'اختيار التاريخ'),
                    icon: const Icon(Icons.calendar_today_outlined, size: 18),
                    onPressed: () async {
                      final parsed = DateTime.tryParse(expiryCtrl.text.trim());
                      final now = DateTime.now();
                      final picked = await showDatePicker(
                        context: ctx,
                        initialDate: parsed ?? now.add(const Duration(days: 180)),
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2100),
                      );
                      if (picked != null) {
                        setModalState(() {
                          expiryCtrl.text = picked.toIso8601String().split('T').first;
                          trackExpiry = true;
                          trackBatches = true;
                        });
                      }
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: ErpSpacing.xs),

            // 6. Optional ERP attributes (Base Unit, Brand, SKU, Secondary Name, Tax, Batch/Expiry)
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(top: ErpSpacing.xs),
              title: Text(
                strings.t('Additional Options (Unit, SKU, Brand, Tax)', 'خيارات إضافية (الوحدة، SKU، الضريبة)'),
                style: ErpTypography.caption(ctx),
              ),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: ErpTextField(
                        label: strings.t('Name (AR)', 'الاسم بالإنجليزية (اختياري)'),
                        controller: secondaryNameCtrl,
                        hintText: strings.t('حليب طازج', 'Fresh Milk 1L'),
                      ),
                    ),
                    const SizedBox(width: ErpSpacing.sm),
                    Expanded(
                      child: ErpDropdown<String>(
                        label: strings.t('Base Unit', 'الوحدة الأساسية'),
                        value: baseUnitId,
                        items: units
                            .map(
                              (u) => DropdownMenuItem(
                                value: u.id,
                                child: Text('${u.displayName(strings.isArabic)} (${u.symbol})'),
                              ),
                            )
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setModalState(() => baseUnitId = v);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: ErpSpacing.sm),
                ErpTextField(
                  label: strings.t('SKU (Auto if empty)', 'رمز SKU (تلقائي)'),
                  controller: skuCtrl,
                  hintText: 'SKU-0001',
                ),
                const SizedBox(height: ErpSpacing.sm),
                Row(
                  children: [
                    Expanded(
                      child: ErpTextField(
                        label: strings.t('Tax %', 'الضريبة %'),
                        controller: taxCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      ),
                    ),
                    const SizedBox(width: ErpSpacing.sm),
                    Expanded(
                      child: ErpTextField(
                        label: strings.t('Min Stock', 'الحد الأدنى للمخزون'),
                        controller: minStockCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: ErpSpacing.xs),
                Wrap(
                  spacing: ErpSpacing.md,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Checkbox(
                          value: trackBatches,
                          onChanged: (v) => setModalState(() => trackBatches = v ?? false),
                        ),
                        Text(strings.t('Track Batches', 'تتبع الدفعات')),
                      ],
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Checkbox(
                          value: trackExpiry,
                          onChanged: (v) => setModalState(() => trackExpiry = v ?? false),
                        ),
                        Text(strings.t('Track Expiry', 'تتبع الصلاحية')),
                      ],
                    ),
                  ],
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
                      ? strings.t('Create Product', 'حفظ المنتج')
                      : strings.t('Save Changes', 'حفظ التعديلات'),
                  isLoading: saving,
                  onPressed: () async {
                    final primaryName = nameCtrl.text.trim();
                    final secondaryName = secondaryNameCtrl.text.trim();
                    if (primaryName.isEmpty) {
                      ErpToast.show(
                        context,
                        strings.t('Product name is required', 'اسم المنتج مطلوب'),
                        tone: ErpBadgeTone.warning,
                      );
                      return;
                    }
                    final costVal = double.tryParse(costCtrl.text.trim());
                    final saleVal = double.tryParse(saleCtrl.text.trim());
                    if (costVal == null || saleVal == null || costVal < 0 || saleVal < 0) {
                      ErpToast.show(
                        context,
                        strings.t('Enter valid cost and sale prices', 'يرجى إدخال سعر تكلفة وسعر بيع صحيحين'),
                        tone: ErpBadgeTone.warning,
                      );
                      return;
                    }
                    if (saleVal < costVal) {
                      ErpToast.show(
                        context,
                        strings.t('Sale price cannot be less than cost price', 'سعر البيع لا يمكن أن يكون أقل من سعر التكلفة'),
                        tone: ErpBadgeTone.warning,
                      );
                      return;
                    }
                    final stockText = stockCtrl.text.trim();
                    final wholesaleText = wholesaleCtrl.text.trim();
                    final barcodeText = barcodeCtrl.text.trim();
                    final expiryText = expiryCtrl.text.trim();
                    if (expiryText.isNotEmpty && DateTime.tryParse(expiryText) == null) {
                      ErpToast.show(
                        context,
                        strings.t('Enter expiry date as YYYY-MM-DD', 'يرجى إدخال تاريخ الانتهاء بصيغة YYYY-MM-DD'),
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

                      final payload = <String, dynamic>{
                        'baseUnitId': baseUnitId,
                        'categoryId': categoryId,
                        if (skuCtrl.text.trim().isNotEmpty) 'sku': skuCtrl.text.trim(),
                        'name': enName,
                        if (arName.isNotEmpty) 'nameAr': arName,
                        'costPrice': costCtrl.text.trim(),
                        'salePrice': saleCtrl.text.trim(),
                        if (wholesaleText.isNotEmpty) 'wholesalePrice': wholesaleText,
                        if (taxCtrl.text.trim().isNotEmpty) 'taxRate': taxCtrl.text.trim(),
                        if (minStockCtrl.text.trim().isNotEmpty) 'minStockLevel': minStockCtrl.text.trim(),
                        'trackBatches': trackBatches || expiryText.isNotEmpty,
                        'trackExpiry': trackExpiry || expiryText.isNotEmpty,
                        if (barcodeText.isNotEmpty) 'barcode': barcodeText,
                        if (expiryText.isNotEmpty) 'expiryDate': expiryText,
                        if (existing == null && stockText.isNotEmpty) 'initialStock': stockText,
                        if (existing != null && stockText.isNotEmpty) 'stockQty': stockText,
                      };
                      if (existing == null) {
                        await dio.post('/products', data: payload);
                      } else {
                        await dio.patch('/products/${existing.id}', data: payload);
                      }
                      ref.invalidate(productsProvider);
                      if (ctx.mounted) Navigator.of(ctx).pop();
                      if (mounted) {
                        ErpToast.show(
                          context,
                          existing == null
                              ? strings.t('Product created', 'تم إضافة المنتج بنجاح')
                              : strings.t('Product updated', 'تم تحديث المنتج بنجاح'),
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

  Future<void> _openImportCsvDialog() async {
    final strings = ErpStrings.of(context);
    final csvCtrl = TextEditingController(
      text:
          'sku,name,nameAr,category,brand,baseUnit,costPrice,salePrice,taxRate,minStockLevel,barcode,trackBatches,trackExpiry\n'
          ',Orange Juice 1L,عصير برتقال,Beverages,Almarai,PCS,3.20,4.50,15,10,6289900011223,true,true',
    );
    bool importing = false;
    String? reportMsg;

    await showErpDialog<void>(
      context: context,
      title: strings.t('Atomic CSV Product Import', 'استيراد المنتجات عبر CSV'),
      subtitle: strings.t(
        'All rows validate atomically; any invalid row aborts the batch cleanly.',
        'يتم التحقق من جميع الصفوف كدفعة واحدة؛ أي صف غير صالح يلغي العملية بأمان.',
      ),
      maxWidth: 620,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            ErpTextField(
              label: strings.t('CSV Content', 'محتوى ملف CSV'),
              controller: csvCtrl,
              maxLines: 7,
            ),
            if (reportMsg != null) ...[
              const SizedBox(height: ErpSpacing.sm),
              Text(reportMsg!, style: ErpTypography.caption(ctx)),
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
                  label: strings.t('Import CSV', 'استيراد CSV'),
                  icon: Icons.upload_file,
                  isLoading: importing,
                  onPressed: () async {
                    setModalState(() => importing = true);
                    try {
                      final res = await ref.read(dioProvider).post(
                        '/products/import',
                        data: {'csvContent': csvCtrl.text},
                      );
                      final data = res.data as Map<String, dynamic>;
                      final imported = data['imported'] ?? 0;
                      final failed = data['failed'] ?? 0;
                      if (failed == 0) {
                        ref.invalidate(productsProvider);
                        ref.invalidate(categoriesProvider);
                        if (ctx.mounted) Navigator.of(ctx).pop();
                        if (mounted) {
                          ErpToast.show(
                            context,
                            strings.t('Imported $imported product(s)', 'تم استيراد $imported منتج'),
                            tone: ErpBadgeTone.success,
                          );
                        }
                      } else {
                        setModalState(() {
                          importing = false;
                          reportMsg = strings.t(
                            'Validation failed on $failed row(s): ${data['errors']}',
                            'فشل التحقق في $failed صف: ${data['errors']}',
                          );
                        });
                      }
                    } catch (e) {
                      setModalState(() {
                        importing = false;
                        reportMsg = e.toString();
                      });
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

  Future<void> _exportCsv() async {
    final strings = ErpStrings.of(context);
    try {
      final res = await ref.read(dioProvider).get('/products/export');
      final csvText = res.data?.toString() ?? '';
      if (!mounted) return;
      await showErpDialog<void>(
        context: context,
        title: strings.t('Exported Catalog CSV', 'تصدير دليل المنتجات CSV'),
        maxWidth: 620,
        builder: (ctx) => SelectableText(csvText, style: ErpTypography.caption(ctx)),
      );
    } catch (e) {
      if (mounted) ErpToast.show(context, e.toString(), tone: ErpBadgeTone.danger);
    }
  }

  Future<void> _openProductInspectorDrawer(ProductEntity product) async {
    final strings = ErpStrings.of(context);
    final units = ref.read(unitsProvider).valueOrNull ?? [];
    final newBarcodeCtrl = TextEditingController();
    final factorCtrl = TextEditingController(text: '24');
    final convSaleCtrl = TextEditingController();
    String selectedUnitId = units
            .where((u) => u.id != product.baseUnitId)
            .firstOrNull
            ?.id ??
        (units.isNotEmpty ? units.first.id : '');

    final baseUnitObj = units.where((u) => u.id == product.baseUnitId).firstOrNull;
    final baseUnitDisplay =
        baseUnitObj?.displayName(strings.isArabic) ?? product.baseUnitName ?? product.baseUnitSymbol ?? 'pcs';

    await showErpSideDrawer<void>(
      context: context,
      title: strings.isArabic ? (product.nameAr ?? product.name) : product.name,
      subtitle:
          '${product.sku} · ${strings.t('Base Unit: $baseUnitDisplay', 'الوحدة الأساسية: $baseUnitDisplay')}',
      width: 460,
      builder: (drawerCtx) => StatefulBuilder(
        builder: (drawerCtx, setDrawerState) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                ErpBadge(
                  label: product.categoryName ?? strings.t('Uncategorized', 'غير مصنف'),
                  tone: ErpBadgeTone.neutral,
                ),
                const Spacer(),
                ErpButton(
                  label: strings.t('Edit', 'تعديل'),
                  variant: ErpButtonVariant.secondary,
                  icon: Icons.edit_outlined,
                  onPressed: () {
                    Navigator.of(drawerCtx).pop();
                    _openProductDialog(existing: product);
                  },
                ),
              ],
            ),
            const SizedBox(height: ErpSpacing.md),
            Text(
              strings.t('Barcodes (${product.barcodes.length})', 'الباركود (${product.barcodes.length})'),
              style: ErpTypography.h3(drawerCtx),
            ),
            const SizedBox(height: ErpSpacing.xs),
            for (final b in product.barcodes)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.qr_code, size: 18),
                title: Text(b.code, style: ErpTypography.tabular(drawerCtx)),
                subtitle: Text(
                  '${b.unitSymbol ?? strings.t('unit', 'وحدة')}${b.isPrimary ? strings.t(' · Primary', ' · أساسي') : ''}',
                ),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline, size: 18, color: ErpColors.danger),
                  onPressed: () async {
                    await ref
                        .read(dioProvider)
                        .delete('/products/${product.id}/barcodes/${b.id}');
                    ref.invalidate(productsProvider);
                    if (drawerCtx.mounted) Navigator.of(drawerCtx).pop();
                  },
                ),
              ),
            Row(
              children: [
                Expanded(
                  child: ErpTextField(
                    controller: newBarcodeCtrl,
                    hintText: strings.t('Add barcode...', 'إضافة باركود...'),
                  ),
                ),
                const SizedBox(width: ErpSpacing.xs),
                ErpButton(
                  label: strings.t('Add', 'إضافة'),
                  onPressed: () async {
                    if (newBarcodeCtrl.text.trim().isEmpty) return;
                    await ref.read(dioProvider).post(
                      '/products/${product.id}/barcodes',
                      data: {'code': newBarcodeCtrl.text.trim(), 'unitId': selectedUnitId},
                    );
                    ref.invalidate(productsProvider);
                    if (drawerCtx.mounted) Navigator.of(drawerCtx).pop();
                  },
                ),
              ],
            ),
            const SizedBox(height: ErpSpacing.lg),
            Text(strings.t('Unit Conversions', 'تحويلات الوحدات'), style: ErpTypography.h3(drawerCtx)),
            const SizedBox(height: ErpSpacing.xs),
            if (product.conversions.isEmpty)
              Text(
                strings.t('No secondary unit conversions configured.', 'لا توجد تحويلات وحدات ثانوية مهيأة.'),
                style: ErpTypography.caption(drawerCtx),
              ),
            for (final c in product.conversions)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(
                  () {
                    final unitObj = units.where((u) => u.id == c.unitId).firstOrNull;
                    final convName = unitObj?.displayName(strings.isArabic) ?? c.unitName ?? c.unitSymbol ?? '';
                    return '1 $convName = ${c.conversionFactor} $baseUnitDisplay';
                  }(),
                  style: ErpTypography.tabular(drawerCtx),
                ),
                subtitle: c.salePrice != null
                    ? Text(strings.t('Override Price: ${c.salePrice}', 'سعر مخصص: ${c.salePrice}'))
                    : null,
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline, size: 18, color: ErpColors.danger),
                  onPressed: () async {
                    await ref
                        .read(dioProvider)
                        .delete('/products/${product.id}/conversions/${c.id}');
                    ref.invalidate(productsProvider);
                    if (drawerCtx.mounted) Navigator.of(drawerCtx).pop();
                  },
                ),
              ),
            const SizedBox(height: ErpSpacing.sm),
            if (units.isNotEmpty) ...[
              ErpDropdown<String>(
                label: strings.t('Packaging Unit', 'وحدة التعبئة'),
                value: selectedUnitId,
                items: units
                    .map((u) => DropdownMenuItem(value: u.id, child: Text('${u.displayName(strings.isArabic)} (${u.symbol})')))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setDrawerState(() => selectedUnitId = v);
                },
              ),
              const SizedBox(height: ErpSpacing.xs),
              Row(
                children: [
                  Expanded(
                    child: ErpTextField(
                      label: strings.t('Factor (to base)', 'المعامل (إلى الأساسية)'),
                      controller: factorCtrl,
                    ),
                  ),
                  const SizedBox(width: ErpSpacing.xs),
                  Expanded(
                    child: ErpTextField(
                      label: strings.t('Unit Sale Price (opt)', 'سعر بيع الوحدة (اختياري)'),
                      controller: convSaleCtrl,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: ErpSpacing.sm),
              ErpButton(
                label: strings.t('Save Unit Conversion', 'حفظ تحويل الوحدة'),
                onPressed: () async {
                  try {
                    await ref.read(dioProvider).post(
                      '/products/${product.id}/conversions',
                      data: {
                        'unitId': selectedUnitId,
                        'conversionFactor': factorCtrl.text.trim(),
                        if (convSaleCtrl.text.trim().isNotEmpty)
                          'salePrice': convSaleCtrl.text.trim(),
                      },
                    );
                    ref.invalidate(productsProvider);
                    if (drawerCtx.mounted) Navigator.of(drawerCtx).pop();
                  } catch (e) {
                    if (mounted) ErpToast.show(context, e.toString(), tone: ErpBadgeTone.danger);
                  }
                },
              ),
            ],
            const SizedBox(height: ErpSpacing.lg),
            ErpButton(
              label: strings.t('Archive Product', 'أرشفة المنتج'),
              variant: ErpButtonVariant.danger,
              icon: Icons.archive_outlined,
              onPressed: () async {
                final ok = await showErpConfirmDialog(
                  context: drawerCtx,
                  title: strings.t('Archive Product', 'أرشفة المنتج'),
                  message: strings.t(
                    'Soft-archive ${product.name}? Historical invoices remain intact.',
                    'هل تريد أرشفة ${product.name}؟ ستبقى الفواتير التاريخية محفوظة.',
                  ),
                  confirmLabel: strings.t('Archive', 'أرشفة'),
                  isDanger: true,
                );
                if (!ok) return;
                await ref.read(dioProvider).delete('/products/${product.id}');
                ref.invalidate(productsProvider);
                if (drawerCtx.mounted) Navigator.of(drawerCtx).pop();
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final productsAsync = ref.watch(productsProvider);
    ref.watch(unitsProvider);
    final categories = ref.watch(categoriesProvider).valueOrNull ?? [];
    final strings = ErpStrings.of(context);
    final canWrite = ref.watch(authProvider).hasPermission('products.write');

    return SingleChildScrollView(
      padding: const EdgeInsets.all(ErpSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ErpSectionHeader(
            title: strings.navProducts,
            subtitle: strings.t(
              'Multilingual grocery catalog, unit conversions & multi-barcodes',
              'دليل المنتجات ثنائي اللغة وتحويلات الوحدات والباركود المتعدد',
            ),
            trailing: Wrap(
              spacing: ErpSpacing.xs,
              children: [
                ErpButton(
                  label: strings.t('Export CSV', 'تصدير CSV'),
                  variant: ErpButtonVariant.secondary,
                  icon: Icons.download_outlined,
                  onPressed: _exportCsv,
                ),
                if (canWrite) ...[
                  ErpButton(
                    label: strings.t('Import CSV', 'استيراد CSV'),
                    variant: ErpButtonVariant.secondary,
                    icon: Icons.upload_file_outlined,
                    onPressed: _openImportCsvDialog,
                  ),
                  ErpButton(
                    label: strings.addProduct,
                    icon: Icons.add,
                    onPressed: () => _openProductDialog(),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: ErpSpacing.md),
          productsAsync.when(
            loading: () => const ErpLoadingState(),
            error: (err, _) => ErpErrorState(
              title: strings.navProducts,
              message: err.toString(),
              onRetry: () => ref.invalidate(productsProvider),
            ),
            data: (allProducts) {
              final filtered = allProducts.where((p) {
                if (_selectedCategoryId != null && p.categoryId != _selectedCategoryId) {
                  return false;
                }
                return true;
              }).toList();
              final batchTracked = allProducts.where((p) => p.trackBatches).length;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LayoutBuilder(
                    builder: (ctx, c) {
                      final cols = c.maxWidth >= 900 ? 3 : 2;
                      final w = (c.maxWidth - (cols - 1) * ErpSpacing.sm) / cols;
                      return Wrap(
                        spacing: ErpSpacing.sm,
                        runSpacing: ErpSpacing.sm,
                        children: [
                          SizedBox(
                            width: w,
                            child: ErpKpiCard(
                              label: strings.kpiTotalProducts,
                              value: '${allProducts.length}',
                              icon: Icons.inventory_2_outlined,
                            ),
                          ),
                          SizedBox(
                            width: w,
                            child: ErpKpiCard(
                              label: strings.navCategories,
                              value: '${categories.length}',
                              icon: Icons.category_outlined,
                            ),
                          ),
                          SizedBox(
                            width: w,
                            child: ErpKpiCard(
                              label: strings.t('Batch/Expiry Tracked', 'تتبع الدفعات/الصلاحية'),
                              value: '$batchTracked',
                              icon: Icons.qr_code_2_outlined,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: ErpSpacing.md),
                  LayoutBuilder(
                    builder: (_, filterConstraints) {
                      final catDropdown = ErpDropdown<String?>(
                        label: strings.navCategories,
                        value: _selectedCategoryId,
                        items: [
                          DropdownMenuItem<String?>(
                            value: null,
                            child: Text(strings.t('All Categories', 'جميع التصنيفات')),
                          ),
                          ...categories.map(
                            (c) => DropdownMenuItem<String?>(
                              value: c.id,
                              child: Text(strings.isArabic ? (c.nameAr ?? c.name) : c.name),
                            ),
                          ),
                        ],
                        onChanged: (v) => setState(() => _selectedCategoryId = v),
                      );
                      if (filterConstraints.maxWidth < 460) {
                        return catDropdown;
                      }
                      return SizedBox(width: 240, child: catDropdown);
                    },
                  ),
                  const SizedBox(height: ErpSpacing.sm),
                  ErpDataTable<ProductEntity>(
                    rows: filtered,
                    emptyTitle: strings.t('No products found', 'لا توجد منتجات'),
                    searchHint: strings.t(
                      'Search SKU, name, or barcode...',
                      'ابحث عن SKU أو الاسم أو الباركود...',
                    ),
                    searchFilter: (p, q) =>
                        p.name.toLowerCase().contains(q) ||
                        (p.nameAr ?? '').toLowerCase().contains(q) ||
                        p.sku.toLowerCase().contains(q) ||
                        (p.barcode ?? '').toLowerCase().contains(q),
                    onRowTap: _openProductInspectorDrawer,
                    columns: [
                      ErpColumn(
                        label: strings.t('BARCODE / SKU', 'الباركود / SKU'),
                        cellBuilder: (p) => Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(p.barcode ?? p.sku, style: ErpTypography.tabular(context, weight: FontWeight.w600)),
                            if (p.barcode != null)
                              Text(p.sku, style: ErpTypography.micro(context)),
                          ],
                        ),
                      ),
                      ErpColumn(
                        label: strings.t('PRODUCT', 'المنتج'),
                        cellBuilder: (p) => Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              strings.isArabic ? (p.nameAr ?? p.name) : p.name,
                              style: ErpTypography.h3(context),
                            ),
                            if (!strings.isArabic && p.nameAr != null)
                              Text(p.nameAr!, style: ErpTypography.caption(context)),
                          ],
                        ),
                      ),
                      ErpColumn(
                        label: strings.t('CATEGORY', 'التصنيف'),
                        cellBuilder: (p) => Text(p.categoryName ?? '-'),
                      ),
                      ErpColumn(
                        label: strings.t('COST', 'سعر التكلفة'),
                        numeric: true,
                        cellBuilder: (p) => Text(p.costPrice.toStringAsFixed(2), style: ErpTypography.tabular(context)),
                      ),
                      ErpColumn(
                        label: strings.t('PRICE', 'سعر البيع'),
                        numeric: true,
                        cellBuilder: (p) => Text(p.salePrice.toStringAsFixed(2), style: ErpTypography.tabular(context, weight: FontWeight.w600)),
                      ),
                      ErpColumn(
                        label: strings.t('WHOLESALE', 'سعر الجملة'),
                        numeric: true,
                        cellBuilder: (p) => Text(
                          p.wholesalePrice != null ? p.wholesalePrice!.toStringAsFixed(2) : '-',
                          style: ErpTypography.tabular(context),
                        ),
                      ),
                      ErpColumn(
                        label: strings.t('STOCK', 'المخزون'),
                        numeric: true,
                        cellBuilder: (p) => Text(p.stockQty.toStringAsFixed(1), style: ErpTypography.tabular(context)),
                      ),
                      ErpColumn(
                        label: strings.t('EXPIRY', 'تاريخ الانتهاء'),
                        cellBuilder: (p) => Text(
                          p.expiryDate != null
                              ? p.expiryDate!.toIso8601String().split('T').first
                              : '-',
                          style: ErpTypography.tabular(context),
                        ),
                      ),
                      ErpColumn(
                        label: strings.t('UNITS / TAGS', 'الوحدات / العلامات'),
                        cellBuilder: (p) => Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (p.conversions.isNotEmpty)
                              ErpBadge(
                                label: strings.t('+${p.conversions.length} units', '+${p.conversions.length} وحدات'),
                                tone: ErpBadgeTone.info,
                              ),
                            if (p.trackExpiry) ...[
                              const SizedBox(width: 4),
                              const ErpBadge(label: 'FEFO', tone: ErpBadgeTone.warning),
                            ],
                          ],
                        ),
                      ),
                    ],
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
