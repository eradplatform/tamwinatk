import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/hardware/printer/receipt_printer.dart';
import '../../../core/l10n/erp_strings.dart';
import '../../../core/widgets/barcode_scanner_dialog.dart';
import '../../customers/presentation/customers_screen.dart';
import '../../products/domain/product_entity.dart';
import '../../products/presentation/catalog_provider.dart';
import '../domain/pos_cart_state.dart';
import 'pos_controller.dart';
import 'widgets/pos_payment_dialog.dart';

/// Real-world Grocery Point of Sale screen featuring instant barcode/SKU scanning,
/// live search & category department chips, stock-aware product cards, quantity keypad/stepper,
/// invoice discounts, quick cash denominations & split payments, held sales, and receipt preview.
class PosScreen extends ConsumerStatefulWidget {
  const PosScreen({super.key});

  @override
  ConsumerState<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends ConsumerState<PosScreen> {
  final _barcodeController = TextEditingController();
  String _searchQuery = '';
  String? _selectedCategoryId;
  bool _showProducts = false;

  Future<void> _scanWithCamera(List<ProductEntity> products, ErpStrings strings) async {
    final code = await showPlatformBarcodeScanner(context);
    if (!mounted || code == null || code.trim().isEmpty) return;
    _handleBarcodeSubmit(code.trim(), products, strings);
  }

  @override
  void dispose() {
    _barcodeController.dispose();
    super.dispose();
  }

  void _handleBarcodeSubmit(String rawValue, List<ProductEntity> products, ErpStrings strings) {
    final query = rawValue.trim().toLowerCase();
    if (query.isEmpty) return;

    final exactMatch = products.where(
      (p) =>
          (p.barcode ?? '').toLowerCase() == query ||
          p.barcodes.any((b) => b.code.toLowerCase() == query) ||
          p.sku.toLowerCase() == query,
    );

    final match = exactMatch.isNotEmpty
        ? exactMatch.first
        : products
            .where((p) =>
                p.name.toLowerCase().contains(query) ||
                (p.nameAr ?? '').toLowerCase().contains(query))
            .firstOrNull;

    if (match != null) {
      ref.read(posCartProvider.notifier).addProduct(match);
      _barcodeController.clear();
      setState(() => _searchQuery = '');
      final displayName = strings.isArabic ? (match.nameAr ?? match.name) : match.name;
      ErpToast.show(
        context,
        strings.t('Added $displayName', 'تمت إضافة $displayName'),
        tone: ErpBadgeTone.success,
      );
    } else {
      ErpToast.show(
        context,
        strings.t('No matching product for "$rawValue"', 'لم يتم العثور على منتج مطابق لـ "$rawValue"'),
        tone: ErpBadgeTone.warning,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ErpStrings.of(context);
    final cart = ref.watch(posCartProvider);
    final productsAsync = ref.watch(productsProvider);
    final categories = ref.watch(categoriesProvider).valueOrNull ?? [];
    final isWide = MediaQuery.sizeOf(context).width >= 900;

    final qtyByProduct = <String, Decimal>{
      for (final item in cart.items) item.productId: item.quantity,
    };

    final catalogPane = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Top POS Scanner & Search Toolbar
        Container(
          padding: const EdgeInsets.fromLTRB(ErpSpacing.md, ErpSpacing.sm, ErpSpacing.md, ErpSpacing.xs),
          decoration: BoxDecoration(
            color: ErpColors.surface(context),
            border: Border(bottom: BorderSide(color: ErpColors.border(context))),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: ErpTextField(
                      controller: _barcodeController,
                      autofocus: true,
                      prefixIcon: Icons.qr_code_scanner_rounded,
                      hintText: strings.t(
                        'Scan barcode or SKU...',
                        'امسح الباركود أو أدخل رمز المنتج...',
                      ),
                      suffixIcon: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_searchQuery.isNotEmpty)
                            IconButton(
                              icon: const Icon(Icons.close_rounded, size: 18),
                              onPressed: () {
                                _barcodeController.clear();
                                setState(() => _searchQuery = '');
                              },
                            ),
                          IconButton(
                            tooltip: strings.t('Scan with Camera', 'مسح بالكاميرا'),
                            icon: Icon(
                              Icons.camera_alt_outlined,
                              size: 20,
                              color: ErpColors.primaryOf(context),
                            ),
                            onPressed: () => _scanWithCamera(
                              productsAsync.valueOrNull ?? [],
                              strings,
                            ),
                          ),
                        ],
                      ),
                      onChanged: (v) => setState(() => _searchQuery = v.trim().toLowerCase()),
                      onSubmitted: (v) => _handleBarcodeSubmit(
                        v,
                        productsAsync.valueOrNull ?? [],
                        strings,
                      ),
                    ),
                  ),
                  const SizedBox(width: ErpSpacing.xs),
                  ErpButton(
                    label: _showProducts
                        ? strings.t('Hide Products', 'إخفاء المنتجات')
                        : strings.t('Show Products', 'عرض المنتجات'),
                    icon: _showProducts
                        ? Icons.visibility_off_outlined
                        : Icons.grid_view_rounded,
                    variant: _showProducts
                        ? ErpButtonVariant.primary
                        : ErpButtonVariant.secondary,
                    onPressed: () => setState(() => _showProducts = !_showProducts),
                  ),
                ],
              ),
              if (_showProducts && categories.isNotEmpty) ...[
                const SizedBox(height: ErpSpacing.xs),
                SizedBox(
                  height: 36,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      _CategoryChip(
                        label: strings.t('All Departments', 'الكل'),
                        selected: _selectedCategoryId == null,
                        onTap: () => setState(() => _selectedCategoryId = null),
                      ),
                      for (final c in categories) ...[
                        const SizedBox(width: 6),
                        _CategoryChip(
                          label: strings.isArabic ? (c.nameAr ?? c.name) : c.name,
                          selected: _selectedCategoryId == c.id,
                          onTap: () => setState(() => _selectedCategoryId = c.id),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),

        // Product Grid (hidden by default until user clicks Show Products)
        Expanded(
          child: !_showProducts
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(ErpSpacing.lg),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 72,
                          height: 72,
                          decoration: BoxDecoration(
                            color: ErpColors.primaryOf(context).withValues(alpha: 0.12),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.qr_code_scanner_rounded,
                            size: 36,
                            color: ErpColors.primaryOf(context),
                          ),
                        ),
                        const SizedBox(height: ErpSpacing.md),
                        Text(
                          strings.t('Barcode Scan Mode', 'وضع المسح بالباركود'),
                          style: ErpTypography.h2(context),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          strings.t(
                            'Scan a barcode with a scanner or phone camera, or press "Show Products" to browse.',
                            'امسح الباركود بالقارئ أو بكاميرا الجوال، أو اضغط على "عرض المنتجات" لإظهار القائمة.',
                          ),
                          textAlign: TextAlign.center,
                          style: ErpTypography.caption(context),
                        ),
                        const SizedBox(height: ErpSpacing.md),
                        Wrap(
                          spacing: ErpSpacing.sm,
                          runSpacing: ErpSpacing.xs,
                          alignment: WrapAlignment.center,
                          children: [
                            ErpButton(
                              label: strings.t('Open Camera', 'فتح الكاميرا'),
                              icon: Icons.camera_alt_outlined,
                              onPressed: () => _scanWithCamera(
                                productsAsync.valueOrNull ?? [],
                                strings,
                              ),
                            ),
                            ErpButton(
                              label: strings.t('Show Products', 'عرض المنتجات'),
                              icon: Icons.grid_view_rounded,
                              variant: ErpButtonVariant.secondary,
                              onPressed: () => setState(() => _showProducts = true),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                )
              : productsAsync.when(
            loading: () => const ErpLoadingState(),
            error: (err, _) => ErpErrorState(
              title: strings.t('Catalog Unavailable', 'تعذر تحميل المنتجات'),
              message: err.toString(),
              onRetry: () => ref.invalidate(productsProvider),
            ),
            data: (allProducts) {
              final filtered = allProducts.where((p) {
                if (_selectedCategoryId != null && p.categoryId != _selectedCategoryId) {
                  return false;
                }
                if (_searchQuery.isEmpty) return true;
                return p.name.toLowerCase().contains(_searchQuery) ||
                    (p.nameAr ?? '').toLowerCase().contains(_searchQuery) ||
                    p.sku.toLowerCase().contains(_searchQuery) ||
                    (p.barcode ?? '').toLowerCase().contains(_searchQuery) ||
                    p.barcodes.any((b) => b.code.toLowerCase().contains(_searchQuery));
              }).toList();

              if (filtered.isEmpty) {
                return ErpEmptyState(
                  title: strings.t('No matching products', 'لا توجد منتجات مطابقة'),
                  subtitle: strings.t(
                    'Try clearing your search or selecting another category',
                    'جرّب مسح البحث أو اختيار تصنيف آخر',
                  ),
                  icon: Icons.search_off_rounded,
                );
              }

              return GridView.builder(
                padding: const EdgeInsets.all(ErpSpacing.md),
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 210,
                  childAspectRatio: 1.05,
                  crossAxisSpacing: ErpSpacing.sm,
                  mainAxisSpacing: ErpSpacing.sm,
                ),
                itemCount: filtered.length,
                itemBuilder: (context, index) {
                  final p = filtered[index];
                  final inCartQty = qtyByProduct[p.id];
                  return _PosProductCard(
                    product: p,
                    inCartQty: inCartQty,
                    strings: strings,
                    onTap: () => ref.read(posCartProvider.notifier).addProduct(p),
                  );
                },
              );
            },
          ),
        ),
      ],
    );

    final cartPane = _PosCartPane(cart: cart);

    if (isWide) {
      return Row(
        children: [
          Expanded(flex: 3, child: catalogPane),
          Container(width: 1, color: ErpColors.border(context)),
          SizedBox(width: 430, child: cartPane),
        ],
      );
    }

    return DefaultTabController(
      length: 2,
      child: Builder(
        builder: (tabCtx) => Column(
          children: [
            Material(
              color: ErpColors.surface(context),
              child: TabBar(
                tabs: [
                  Tab(
                    icon: const Icon(Icons.grid_view_rounded, size: 18),
                    text: strings.t('Catalog', 'المنتجات'),
                  ),
                  Tab(
                    icon: const Icon(Icons.shopping_cart_outlined, size: 18),
                    text: cart.items.isEmpty
                        ? strings.t('Cart (0)', 'الفاتورة (0)')
                        : strings.t(
                            'Cart (${cart.items.length}) · ${cart.grandTotal.toStringAsFixed(2)}',
                            'الفاتورة (${cart.items.length}) · ${cart.grandTotal.toStringAsFixed(2)}',
                          ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: TabBarView(
                children: [
                  Column(
                    children: [
                      Expanded(child: catalogPane),
                      if (cart.items.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: ErpSpacing.md,
                            vertical: ErpSpacing.xs,
                          ),
                          decoration: BoxDecoration(
                            color: ErpColors.surface(context),
                            border: Border(
                              top: BorderSide(color: ErpColors.border(context)),
                            ),
                            boxShadow: ErpShadows.subtle(context),
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: ErpColors.primaryOf(context).withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(ErpRadius.pill),
                                ),
                                child: Text(
                                  '${cart.items.length}',
                                  style: ErpTypography.tabular(
                                    context,
                                    weight: FontWeight.w800,
                                  ).copyWith(color: ErpColors.primaryOf(context)),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      strings.t('Current Total', 'إجمالي الفاتورة'),
                                      style: ErpTypography.micro(context),
                                    ),
                                    Text(
                                      cart.grandTotal.toStringAsFixed(2),
                                      style: ErpTypography.tabular(
                                        context,
                                        weight: FontWeight.w800,
                                      ).copyWith(
                                        fontSize: 16,
                                        color: ErpColors.primaryOf(context),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              FilledButton.icon(
                                onPressed: () =>
                                    DefaultTabController.of(tabCtx).animateTo(1),
                                icon: const Icon(Icons.payments_outlined, size: 17),
                                label: Text(
                                  strings.t('Checkout', 'إتمام البيع'),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  cartPane,
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoryChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _CategoryChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final primary = ErpColors.primaryOf(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(ErpRadius.pill),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? primary : ErpColors.surface(context),
          borderRadius: BorderRadius.circular(ErpRadius.pill),
          border: Border.all(
            color: selected ? primary : ErpColors.border(context),
          ),
        ),
        child: Center(
          child: Text(
            label,
            style: ErpTypography.caption(context).copyWith(
              color: selected ? Colors.white : ErpColors.textPrimary(context),
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}

class _PosProductCard extends StatelessWidget {
  final ProductEntity product;
  final Decimal? inCartQty;
  final ErpStrings strings;
  final VoidCallback onTap;

  const _PosProductCard({
    required this.product,
    required this.inCartQty,
    required this.strings,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final primary = ErpColors.primaryOf(context);
    final isSelected = inCartQty != null && inCartQty! > Decimal.zero;
    final outOfStock = product.stockQty <= 0;
    final lowStock = !outOfStock && product.stockQty <= product.minStockLevel.toDouble();
    final stockTone = outOfStock
        ? ErpBadgeTone.danger
        : (lowStock ? ErpBadgeTone.warning : ErpBadgeTone.success);
    final displayName = strings.isArabic ? (product.nameAr ?? product.name) : product.name;

    return ErpHoverLift(
      liftY: -2.0,
      child: Material(
        color: ErpColors.surface(context),
        borderRadius: BorderRadius.circular(ErpRadius.cardOf(context)),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(ErpRadius.cardOf(context)),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(ErpRadius.cardOf(context)),
              border: Border.all(
                color: isSelected ? primary : ErpColors.border(context),
                width: isSelected ? 1.6 : 1.0,
              ),
              boxShadow: ErpShadows.subtle(context),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    ErpBadge(
                      label: '${strings.t('Stock', 'مخزون')}: ${product.stockQty.toStringAsFixed(0)}',
                      tone: stockTone,
                    ),
                    const Spacer(),
                    if (isSelected)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: primary,
                          borderRadius: BorderRadius.circular(ErpRadius.pill),
                        ),
                        child: Text(
                          '×$inCartQty',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  displayName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: ErpTypography.h3(context),
                ),
                Text(
                  product.barcode ?? product.sku,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ErpTypography.micro(context),
                ),
                const SizedBox(height: 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      product.salePrice.toStringAsFixed(2),
                      style: ErpTypography.tabular(
                        context,
                        weight: FontWeight.w800,
                      ).copyWith(fontSize: 16, color: primary),
                    ),
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(ErpRadius.sm),
                      ),
                      child: Icon(Icons.add_rounded, size: 18, color: primary),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PosCartPane extends ConsumerWidget {
  final PosCartState cart;

  const _PosCartPane({required this.cart});

  Future<void> _openDiscountDialog(
    BuildContext context,
    PosCartNotifier notifier,
    ErpStrings strings,
  ) async {
    final ctrl = TextEditingController(
      text: cart.cartDiscount > Decimal.zero ? cart.cartDiscount.toString() : '',
    );
    await showErpDialog<void>(
      context: context,
      title: strings.t('Invoice Discount', 'خصم الفاتورة'),
      maxWidth: 360,
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ErpTextField(
            label: strings.t('Discount Amount', 'قيمة الخصم'),
            controller: ctrl,
            hintText: '0.00',
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
          const SizedBox(height: ErpSpacing.md),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              ErpButton(
                label: strings.t('Clear', 'إزالة'),
                variant: ErpButtonVariant.secondary,
                onPressed: () {
                  notifier.applyCartDiscount(Decimal.zero);
                  Navigator.of(ctx).pop();
                },
              ),
              const SizedBox(width: ErpSpacing.xs),
              ErpButton(
                label: strings.t('Apply', 'تطبيق'),
                onPressed: () {
                  final parsed = Decimal.tryParse(ctrl.text.trim()) ?? Decimal.zero;
                  notifier.applyCartDiscount(parsed < Decimal.zero ? Decimal.zero : parsed);
                  Navigator.of(ctx).pop();
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _openQtyDialog(
    BuildContext context,
    PosCartNotifier notifier,
    PosCartItem item,
    ErpStrings strings,
  ) async {
    final ctrl = TextEditingController(text: item.quantity.toString());
    await showErpDialog<void>(
      context: context,
      title: item.name,
      maxWidth: 340,
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ErpTextField(
            label: strings.t('Quantity', 'الكمية'),
            controller: ctrl,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onSubmitted: (_) {
              final qty = Decimal.tryParse(ctrl.text.trim());
              if (qty != null) notifier.setQuantity(item.productId, qty);
              Navigator.of(ctx).pop();
            },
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
                label: strings.t('Update', 'تحديث'),
                onPressed: () {
                  final qty = Decimal.tryParse(ctrl.text.trim());
                  if (qty != null) notifier.setQuantity(item.productId, qty);
                  Navigator.of(ctx).pop();
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _printInvoice({
    required String invoiceNumber,
    required PosCartState snapshot,
    required Decimal paidAmount,
    required Decimal changeAmount,
    required ErpStrings strings,
  }) async {
    await createReceiptPrinter().printReceipt(
      invoiceNumber: invoiceNumber,
      timestamp: DateTime.now(),
      lines: snapshot.items
          .map((i) => {
                'name': i.name,
                'qty': i.quantity.toString(),
                'price': i.unitPrice.toStringAsFixed(2),
                'total': i.lineTotal.toStringAsFixed(2),
              })
          .toList(),
      subtotal: snapshot.subtotal.toStringAsFixed(2),
      discount: snapshot.totalDiscount.toStringAsFixed(2),
      tax: snapshot.taxTotal.toStringAsFixed(2),
      total: snapshot.grandTotal.toStringAsFixed(2),
      paid: paidAmount.toStringAsFixed(2),
      change: changeAmount.toStringAsFixed(2),
      storeName: strings.appName,
      isArabic: strings.isArabic,
    );
  }

  Future<void> _showReceiptPreview(
    BuildContext context, {
    required String invoiceNumber,
    required PosCartState snapshot,
    required Decimal paidAmount,
    required Decimal changeAmount,
    required ErpStrings strings,
  }) async {
    await showErpDialog<void>(
      context: context,
      title: strings.t('Sale Completed · Receipt', 'تم البيع · معاينة الفاتورة'),
      maxWidth: 440,
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Theme.of(ctx).scaffoldBackgroundColor,
              borderRadius: BorderRadius.circular(ErpRadius.md),
              border: Border.all(color: ErpColors.border(ctx)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  strings.appName,
                  textAlign: TextAlign.center,
                  style: ErpTypography.h2(ctx),
                ),
                Text(
                  invoiceNumber,
                  textAlign: TextAlign.center,
                  style: ErpTypography.micro(ctx),
                ),
                const Divider(height: 18),
                for (final item in snapshot.items)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${item.name} × ${item.quantity}',
                            style: ErpTypography.caption(ctx),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Text(
                          item.lineTotal.toStringAsFixed(2),
                          style: ErpTypography.tabular(ctx),
                        ),
                      ],
                    ),
                  ),
                const Divider(height: 16),
                _SummaryRow(
                  label: strings.t('Subtotal', 'المجموع الفرعي'),
                  value: snapshot.subtotal.toStringAsFixed(2),
                ),
                if (snapshot.totalDiscount > Decimal.zero)
                  _SummaryRow(
                    label: strings.t('Discount', 'الخصم'),
                    value: '-${snapshot.totalDiscount.toStringAsFixed(2)}',
                  ),
                _SummaryRow(
                  label: strings.t('Tax', 'الضريبة'),
                  value: snapshot.taxTotal.toStringAsFixed(2),
                ),
                const Divider(height: 12),
                _SummaryRow(
                  label: strings.t('Total', 'الإجمالي'),
                  value: snapshot.grandTotal.toStringAsFixed(2),
                  isBold: true,
                ),
                if (snapshot.customerName != null)
                  _SummaryRow(
                    label: strings.t('Customer', 'العميل'),
                    value: snapshot.customerName!,
                  ),
                _SummaryRow(
                  label: strings.t('Paid', 'المدفوع'),
                  value: paidAmount.toStringAsFixed(2),
                ),
                if (snapshot.creditTotal > Decimal.zero)
                  _SummaryRow(
                    label: strings.t('Credit (On Account)', 'دفع آجل (على الحساب)'),
                    value: snapshot.creditTotal.toStringAsFixed(2),
                    isBold: true,
                  ),
                if (changeAmount > Decimal.zero)
                  _SummaryRow(
                    label: strings.t('Change', 'الباقي للعميل'),
                    value: changeAmount.toStringAsFixed(2),
                    isBold: true,
                  ),
              ],
            ),
          ),
          const SizedBox(height: ErpSpacing.md),
          Wrap(
            spacing: ErpSpacing.xs,
            runSpacing: ErpSpacing.xs,
            alignment: WrapAlignment.end,
            children: [
              ErpButton(
                label: strings.t('Print Receipt', 'طباعة الفاتورة'),
                icon: Icons.print_rounded,
                variant: ErpButtonVariant.secondary,
                onPressed: () => _printInvoice(
                  invoiceNumber: invoiceNumber,
                  snapshot: snapshot,
                  paidAmount: paidAmount,
                  changeAmount: changeAmount,
                  strings: strings,
                ),
              ),
              ErpButton(
                label: strings.t('New Sale', 'فاتورة جديدة'),
                icon: Icons.add_shopping_cart_rounded,
                onPressed: () => Navigator.of(ctx).pop(),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<Map<String, dynamic>?> _showCustomerPickerDialog(
    BuildContext context,
    ErpStrings strings,
  ) async {
    String query = '';
    return showErpDialog<Map<String, dynamic>>(
      context: context,
      title: strings.t('Select Customer', 'اختيار العميل'),
      subtitle: strings.t(
        'Choose a customer for this sale or deferred credit payment',
        'اختر عميلاً لهذه الفاتورة أو للبيع بالدفع الآجل',
      ),
      maxWidth: 520,
      builder: (ctx) => Consumer(
        builder: (ctx, ref, _) {
          final asyncCustomers = ref.watch(customersDirectoryProvider);
          return StatefulBuilder(
            builder: (ctx, setModalState) => SizedBox(
              height: 380,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    autofocus: true,
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search_rounded),
                      hintText: strings.t(
                        'Search by name, code, or phone...',
                        'ابحث بالاسم أو الكود أو رقم الهاتف...',
                      ),
                      suffixIcon: VoiceMicButton(
                        onTextRecognized: (v) => setModalState(() => query = v.trim().toLowerCase()),
                      ),
                    ),
                    onChanged: (v) => setModalState(() => query = v.trim().toLowerCase()),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: asyncCustomers.when(
                      loading: () => const Center(child: CircularProgressIndicator()),
                      error: (err, _) => Center(
                        child: Text(
                          strings.t(
                            'Unable to load customers: $err',
                            'تعذر تحميل العملاء: $err',
                          ),
                          style: ErpTypography.caption(ctx),
                          textAlign: TextAlign.center,
                        ),
                      ),
                      data: (customers) {
                        final filtered = customers.where((c) {
                          if (query.isEmpty) return true;
                          final name = (c['name'] ?? '').toString().toLowerCase();
                          final code = (c['code'] ?? '').toString().toLowerCase();
                          final phone = (c['phone'] ?? '').toString().toLowerCase();
                          return name.contains(query) ||
                              code.contains(query) ||
                              phone.contains(query);
                        }).toList();
                        if (filtered.isEmpty) {
                          return Center(
                            child: Text(
                              strings.t('No matching customers', 'لا يوجد عملاء مطابقون'),
                              style: ErpTypography.caption(ctx),
                            ),
                          );
                        }
                        return ListView.separated(
                          itemCount: filtered.length,
                          separatorBuilder: (_, __) => Divider(
                            height: 1,
                            color: ErpColors.border(ctx),
                          ),
                          itemBuilder: (_, idx) {
                            final c = filtered[idx];
                            final frozen = c['isFrozen'] == true || c['isBalanceFrozen'] == true;
                            final name = (c['name'] ?? '').toString();
                            final code = (c['code'] ?? '').toString();
                            final phone = (c['phone'] ?? '').toString();
                            final balance = (c['currentBalance'] ?? '0').toString();
                            final limit = (c['creditLimit'] ?? '0').toString();
                            return ListTile(
                              dense: true,
                              enabled: !frozen,
                              leading: CircleAvatar(
                                radius: 16,
                                backgroundColor: frozen
                                    ? ErpColors.danger.withValues(alpha: 0.14)
                                    : ErpColors.primaryOf(ctx).withValues(alpha: 0.14),
                                child: Icon(
                                  frozen ? Icons.ac_unit_rounded : Icons.person_outline,
                                  size: 16,
                                  color: frozen ? ErpColors.danger : ErpColors.primaryOf(ctx),
                                ),
                              ),
                              title: Text(
                                code.isNotEmpty ? '$name ($code)' : name,
                                style: ErpTypography.body(ctx).copyWith(fontWeight: FontWeight.w600),
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                [
                                  if (phone.isNotEmpty) phone,
                                  '${strings.t('Balance', 'الرصيد')}: $balance',
                                  '${strings.t('Limit', 'الحد')}: $limit',
                                  if (frozen) strings.t('Frozen', 'مجمد'),
                                ].join(' • '),
                                style: ErpTypography.caption(ctx),
                                overflow: TextOverflow.ellipsis,
                              ),
                              trailing: frozen
                                  ? null
                                  : const Icon(Icons.chevron_right_rounded, size: 18),
                              onTap: frozen ? null : () => Navigator.of(ctx).pop(c),
                            );
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _openPaymentMethodDialog(
    BuildContext context,
    WidgetRef ref,
    PosCartNotifier notifier,
    ErpStrings strings, {
    String initialMethod = 'CARD',
  }) async {
    if (cart.items.isEmpty || cart.isSubmitting) return;
    final due = cart.remainingDue > Decimal.zero ? cart.remainingDue : cart.grandTotal;
    final result = await showPosPaymentDialog(
      context,
      amountDue: due,
      initialMethod: initialMethod,
      initialCustomerId: cart.customerId,
      initialCustomerName: cart.customerName,
    );
    if (result == null || !context.mounted) return;
    if (result.customerId != null && result.customerId!.isNotEmpty) {
      notifier.setCustomer(
        customerId: result.customerId,
        customerName: result.customerName,
      );
    }
    notifier.addPayment(
      result.method,
      result.amount,
      referenceNo: result.referenceNo,
    );
    await _completeCheckout(
      context,
      ref,
      notifier,
      strings,
      notes: result.notes,
      dueDate: result.dueDate,
    );
  }

  Future<void> _completeCheckout(
    BuildContext context,
    WidgetRef ref,
    PosCartNotifier notifier,
    ErpStrings strings, {
    String? autoMethod,
    String? notes,
    DateTime? dueDate,
  }) async {
    if (cart.items.isEmpty || cart.isSubmitting) return;
    final currentCart = ref.read(posCartProvider);
    if (currentCart.remainingDue > Decimal.zero && autoMethod != null) {
      notifier.addPayment(autoMethod, currentCart.remainingDue);
    }
    final snapshot = ref.read(posCartProvider);
    final cashPaidTotal = snapshot.payments
        .where((p) => p.method != 'CREDIT')
        .fold(Decimal.zero, (acc, p) => acc + p.amount);
    final changeTotal = cashPaidTotal > snapshot.grandTotal
        ? cashPaidTotal - snapshot.grandTotal
        : Decimal.zero;

    late final String inv;
    try {
      inv = await notifier.checkoutOfflineFirst(notes: notes, dueDate: dueDate);
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: ErpColors.danger,
          content: Text(e.toString().replaceFirst('Bad state: ', '')),
        ),
      );
      return;
    }

    if (snapshot.customerId != null) {
      ref.invalidate(customersDirectoryProvider);
    }
    if (!context.mounted) return;
    await _printInvoice(
      invoiceNumber: inv,
      snapshot: snapshot,
      paidAmount: cashPaidTotal,
      changeAmount: changeTotal,
      strings: strings,
    );
    if (!context.mounted) return;
    final isCredit = snapshot.hasCreditPayment;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          isCredit && snapshot.customerName != null
              ? strings.t(
                  'Credit sale $inv saved for ${snapshot.customerName}',
                  'تم حفظ فاتورة الدفع الآجل $inv للعميل ${snapshot.customerName}',
                )
              : strings.t('Sale $inv saved', 'تم حفظ الفاتورة $inv بنجاح'),
        ),
      ),
    );
    await _showReceiptPreview(
      context,
      invoiceNumber: inv,
      snapshot: snapshot,
      paidAmount: cashPaidTotal,
      changeAmount: changeTotal,
      strings: strings,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ErpStrings.of(context);
    final notifier = ref.read(posCartProvider.notifier);
    final primary = ErpColors.primaryOf(context);

    return Container(
      color: ErpColors.surface(context),
      child: Column(
        children: [
          // Cart Header Bar
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: ErpSpacing.md, vertical: ErpSpacing.sm),
            child: Row(
              children: [
                Icon(Icons.point_of_sale_rounded, size: 20, color: primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    strings.t('Current Sale', 'الفاتورة الحالية'),
                    style: ErpTypography.h2(context),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (cart.heldCarts.isNotEmpty)
                  TextButton.icon(
                    onPressed: () => notifier.resumeHeldCart(0),
                    icon: const Icon(Icons.play_circle_outline, size: 17),
                    label: Text(strings.t('Held (${cart.heldCarts.length})', 'المعلقة (${cart.heldCarts.length})')),
                  ),
                IconButton(
                  tooltip: strings.t('Hold Sale', 'تعليق الفاتورة'),
                  icon: const Icon(Icons.pause_circle_outline),
                  onPressed: cart.items.isEmpty ? null : notifier.holdCurrentCart,
                ),
                IconButton(
                  tooltip: strings.t('Clear Cart', 'مسح السلة'),
                  icon: const Icon(Icons.delete_sweep_outlined, color: ErpColors.danger),
                  onPressed: cart.items.isEmpty ? null : notifier.clearCart,
                ),
              ],
            ),
          ),
          Divider(height: 1, color: ErpColors.border(context)),

          // Customer Selector Bar (Walk-in or specific customer for Credit / On-Account sales)
          InkWell(
            onTap: () async {
              final picked = await _showCustomerPickerDialog(context, strings);
              if (picked != null) {
                notifier.setCustomer(
                  customerId: picked['id']?.toString(),
                  customerName: picked['name']?.toString(),
                );
              }
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: ErpSpacing.md, vertical: 8),
              decoration: BoxDecoration(
                color: cart.customerId != null
                    ? primary.withValues(alpha: 0.08)
                    : ErpColors.surface(context),
                border: Border(bottom: BorderSide(color: ErpColors.border(context))),
              ),
              child: Row(
                children: [
                  Icon(
                    cart.customerId != null ? Icons.person_rounded : Icons.person_outline,
                    size: 18,
                    color: cart.customerId != null ? primary : ErpColors.textMuted(context),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      cart.customerName ??
                          strings.t('Walk-in Customer (Select for Credit)', 'عميل نقدي (اختر عميلاً للدفع الآجل)'),
                      style: ErpTypography.caption(context).copyWith(
                        fontWeight: cart.customerId != null ? FontWeight.w700 : FontWeight.w500,
                        color: cart.customerId != null ? primary : null,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (cart.customerId != null)
                    InkWell(
                      onTap: () => notifier.setCustomer(),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Icon(Icons.close_rounded, size: 16, color: ErpColors.textMuted(context)),
                      ),
                    )
                  else
                    Icon(Icons.arrow_drop_down_rounded, size: 20, color: ErpColors.textMuted(context)),
                ],
              ),
            ),
          ),

          // Cart Lines
          Expanded(
            child: cart.items.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.shopping_basket_outlined,
                          size: 46,
                          color: ErpColors.textMuted(context),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          strings.t('Scan or tap a product to begin', 'امسح الباركود أو اضغط على منتج للبدء'),
                          style: ErpTypography.caption(context),
                        ),
                      ],
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    itemCount: cart.items.length,
                    separatorBuilder: (_, __) => Divider(height: 1, color: ErpColors.border(context)),
                    itemBuilder: (context, index) {
                      final item = cart.items[index];
                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: ErpTypography.h3(context),
                                  ),
                                  Text(
                                    '${item.unitPrice.toStringAsFixed(2)} × ${item.quantity}',
                                    style: ErpTypography.caption(context),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(Icons.remove_circle_outline, size: 20),
                              onPressed: () => notifier.updateQuantity(item.productId, -Decimal.one),
                            ),
                            InkWell(
                              onTap: () => _openQtyDialog(context, notifier, item, strings),
                              borderRadius: BorderRadius.circular(6),
                              child: Container(
                                constraints: const BoxConstraints(minWidth: 32),
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: Theme.of(context).scaffoldBackgroundColor,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: ErpColors.border(context)),
                                ),
                                child: Text(
                                  '${item.quantity}',
                                  textAlign: TextAlign.center,
                                  style: ErpTypography.tabular(context, weight: FontWeight.w700),
                                ),
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(Icons.add_circle_outline, size: 20),
                              onPressed: () => notifier.updateQuantity(item.productId, Decimal.one),
                            ),
                            SizedBox(
                              width: 68,
                              child: Text(
                                item.lineTotal.toStringAsFixed(2),
                                textAlign: TextAlign.end,
                                style: ErpTypography.tabular(context, weight: FontWeight.w700),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),

          Divider(height: 1, color: ErpColors.border(context)),

          // Quick Cash Denominations & Discount Strip
          if (cart.items.isNotEmpty)
            Container(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
              color: Theme.of(context).scaffoldBackgroundColor.withValues(alpha: 0.65),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Text(
                        strings.t('Quick Cash', 'دفع سريع'),
                        style: ErpTypography.micro(context),
                      ),
                      const Spacer(),
                      InkWell(
                        onTap: () => _openDiscountDialog(context, notifier, strings),
                        child: Text(
                          strings.t('+ Discount', '+ خصم'),
                          style: ErpTypography.caption(context).copyWith(
                            color: primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (cart.payments.isNotEmpty) ...[
                        const SizedBox(width: 12),
                        InkWell(
                          onTap: notifier.clearPayments,
                          child: Text(
                            strings.t('Reset Pay', 'مسح الدفع'),
                            style: ErpTypography.caption(context).copyWith(
                              color: ErpColors.danger,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final amt in ['10', '20', '50', '100', '500'])
                        ActionChip(
                          visualDensity: VisualDensity.compact,
                          label: Text(amt, style: ErpTypography.tabular(context)),
                          onPressed: () => notifier.addPayment('CASH', Decimal.parse(amt)),
                        ),
                    ],
                  ),
                ],
              ),
            ),

          // Totals & Checkout Footer
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                _SummaryRow(label: strings.t('Subtotal', 'المجموع الفرعي'), value: cart.subtotal.toStringAsFixed(2)),
                _SummaryRow(label: strings.t('Discount', 'الخصم'), value: '-${cart.totalDiscount.toStringAsFixed(2)}'),
                _SummaryRow(label: strings.t('Tax', 'الضريبة'), value: cart.taxTotal.toStringAsFixed(2)),
                const Divider(height: 12),
                _SummaryRow(
                  label: strings.t('Total', 'الإجمالي'),
                  value: cart.grandTotal.toStringAsFixed(2),
                  isBold: true,
                ),
                if (cart.paidTotal > Decimal.zero) ...[
                  const SizedBox(height: 2),
                  _SummaryRow(
                    label: strings.t('Paid', 'المدفوع'),
                    value: cart.paidTotal.toStringAsFixed(2),
                  ),
                  _SummaryRow(
                    label: cart.changeDue > Decimal.zero
                        ? strings.t('Change Due', 'الباقي للعميل')
                        : strings.t('Remaining Due', 'المتبقي'),
                    value: (cart.changeDue > Decimal.zero ? cart.changeDue : cart.remainingDue)
                        .toStringAsFixed(2),
                    isBold: true,
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: cart.items.isEmpty || cart.isSubmitting
                            ? null
                            : () => _openPaymentMethodDialog(context, ref, notifier, strings, initialMethod: 'CARD'),
                        icon: const Icon(Icons.credit_card_rounded, size: 17),
                        label: Text(
                          strings.t('Card / Pay', 'بطاقة / شبكة'),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: cart.items.isEmpty || cart.isSubmitting
                            ? null
                            : () => _openPaymentMethodDialog(context, ref, notifier, strings, initialMethod: 'CREDIT'),
                        icon: const Icon(Icons.account_balance_wallet_outlined, size: 17),
                        label: Text(
                          strings.t('Credit', 'دفع آجل'),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: cart.items.isEmpty || cart.isSubmitting
                        ? null
                        : () => _completeCheckout(context, ref, notifier, strings, autoMethod: 'CASH'),
                    icon: const Icon(Icons.payments_outlined, size: 18),
                    label: Text(strings.t('Pay Cash & Checkout', 'دفع نقدي وإتمام البيع')),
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

class _SummaryRow extends StatelessWidget {
  final String label;
  final String value;
  final bool isBold;

  const _SummaryRow({required this.label, required this.value, this.isBold = false});

  @override
  Widget build(BuildContext context) {
    final style = isBold
        ? ErpTypography.h3(context).copyWith(fontWeight: FontWeight.w800)
        : ErpTypography.body(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [Text(label, style: style), Text(value, style: style)],
      ),
    );
  }
}
