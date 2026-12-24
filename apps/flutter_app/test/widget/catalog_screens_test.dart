import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_erp/core/design_system/design_system.dart';
import 'package:grocery_erp/core/theme/app_theme.dart';
import 'package:grocery_erp/features/auth/presentation/auth_provider.dart';
import 'package:grocery_erp/features/products/domain/product_entity.dart';
import 'package:grocery_erp/features/products/presentation/catalog_provider.dart';
import 'package:grocery_erp/features/products/presentation/categories_screen.dart';
import 'package:grocery_erp/features/products/presentation/products_screen.dart';

class _TestAuthNotifier extends AuthNotifier {
  @override
  AuthState build() => const AuthState(
        accessToken: 'tok',
        tenantId: 'ten-1',
        role: 'SuperAdmin',
        roleCode: 'SUPER_ADMIN',
        permissions: ['*'],
      );
}

void main() {
  test('ProductEntity.fromJson parses barcodes, conversions, and exact Decimal values', () {
    final entity = ProductEntity.fromJson({
      'id': 'prod-1',
      'sku': 'SKU-0001',
      'name': 'Water 330ml',
      'nameAr': 'مياه ٣٣٠ مل',
      'costPrice': '0.5000',
      'salePrice': '1.0000',
      'wholesalePrice': '0.8500',
      'taxRate': '15.00',
      'minStockLevel': '12.0000',
      'stockQty': 48,
      'trackBatches': true,
      'trackExpiry': true,
      'expiryDate': '2027-06-30T00:00:00.000Z',
      'baseUnitId': 'unit-pcs',
      'baseUnit': {'id': 'unit-pcs', 'name': 'Piece', 'symbol': 'pcs'},
      'category': {'id': 'cat-1', 'name': 'Beverages'},
      'brand': {'id': 'br-1', 'name': 'Nova'},
      'barcodes': [
        {
          'id': 'bc-1',
          'code': '628100000001',
          'unitId': 'unit-pcs',
          'isPrimary': true,
          'unit': {'symbol': 'pcs'},
        },
      ],
      'conversions': [
        {
          'id': 'conv-1',
          'unitId': 'unit-box',
          'conversionFactor': '24.0000',
          'salePrice': '22.0000',
          'unit': {'name': 'Box', 'symbol': 'box'},
        },
      ],
    });

    expect(entity.barcode, '628100000001');
    expect(entity.wholesalePrice, Decimal.parse('0.85'));
    expect(entity.expiryDate, DateTime.parse('2027-06-30T00:00:00.000Z'));
    expect(entity.categoryName, 'Beverages');
    expect(entity.conversions.length, 1);
    expect(entity.conversions.first.conversionFactor, Decimal.parse('24'));
    expect(entity.conversions.first.salePrice, Decimal.parse('22'));
  });

  testWidgets('ProductsScreen and CategoriesScreen render and filter cleanly',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final sampleUnits = [
      const UnitEntity(id: 'u-pcs', code: 'PCS', name: 'Piece', nameAr: 'قطعة', symbol: 'pcs'),
      const UnitEntity(id: 'u-kg', code: 'KG', name: 'Kilogram', nameAr: 'كيلو', symbol: 'kg', isFractional: true),
    ];
    final sampleCats = [
      const CategoryEntity(id: 'c-1', name: 'Beverages', nameAr: 'مشروبات', productCount: 1),
    ];
    final sampleProducts = [
      ProductEntity(
        id: 'p-1',
        sku: 'SKU-0001',
        name: 'Fresh Milk 1L',
        nameAr: 'حليب طازج',
        barcode: '62810001',
        costPrice: Decimal.parse('3.00'),
        salePrice: Decimal.parse('4.50'),
        taxRate: Decimal.parse('15'),
        stockQty: 25,
        categoryId: 'c-1',
        categoryName: 'Beverages',
        baseUnitId: 'u-pcs',
        baseUnitName: 'Piece',
        baseUnitSymbol: 'pcs',
        trackBatches: true,
        trackExpiry: true,
        conversions: [
          ProductConversionEntity(
            id: 'cv-1',
            unitId: 'u-box',
            unitName: 'Box',
            unitSymbol: 'box',
            conversionFactor: Decimal.parse('24'),
          ),
        ],
      ),
    ];

    Widget wrap(Widget child) => ProviderScope(
          key: UniqueKey(),
          overrides: [
            authProvider.overrideWith(() => _TestAuthNotifier()),
            unitsProvider.overrideWith((ref) async => sampleUnits),
            categoriesProvider.overrideWith((ref) async => sampleCats),
            productsProvider.overrideWith((ref) async => sampleProducts),
          ],
          child: MaterialApp(theme: AppTheme.light(), home: Scaffold(body: child)),
        );

    // 1. ProductsScreen renders KPIs, DataTable, and Add Product modal
    await tester.pumpWidget(wrap(const ProductsScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Fresh Milk 1L'), findsOneWidget);
    expect(find.text('SKU-0001'), findsOneWidget);

    await tester.tap(find.text('Add Product'));
    await tester.pumpAndSettle();
    expect(find.text('Create Product'), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();

    // 2. CategoriesScreen renders nested categories table
    await tester.pumpWidget(wrap(const CategoriesScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Beverages'), findsOneWidget);
  });

  testWidgets('ProductsScreen Add Product dialog shows Barcode, Name, Category, Stock, Cost, Sale, and Wholesale fields in Arabic',
      (tester) async {
    tester.view.physicalSize = const Size(400, 860);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final sampleUnits = [
      const UnitEntity(id: 'u-pcs', code: 'PCS', name: 'Piece', nameAr: 'قطعة', symbol: 'pcs'),
    ];
    final sampleCats = [
      const CategoryEntity(id: 'c-1', name: 'Beverages', nameAr: 'مشروبات', productCount: 1),
    ];

    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          authProvider.overrideWith(() => _TestAuthNotifier()),
          unitsProvider.overrideWith((ref) async => sampleUnits),
          categoriesProvider.overrideWith((ref) async => sampleCats),
          productsProvider.overrideWith((ref) async => []),
        ],
        child: MaterialApp(
          locale: const Locale('ar'),
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [Locale('en'), Locale('ar')],
          theme: AppTheme.light(),
          home: const Scaffold(body: ProductsScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('إضافة منتج'));
    await tester.pumpAndSettle();

    expect(find.text('الباركود'), findsOneWidget);
    expect(find.text('الاسم'), findsOneWidget);
    expect(find.text('التصنيف'), findsWidgets);
    expect(find.text('المخزون'), findsWidgets);
    expect(find.text('سعر التكلفة'), findsOneWidget);
    expect(find.text('سعر البيع'), findsOneWidget);
    expect(find.text('سعر الجملة'), findsOneWidget);
    expect(find.text('تاريخ الانتهاء'), findsWidgets);

    // Wholesale auto-calculates as costPrice * stock, but stays manually editable
    final stockField = find.byType(TextFormField).at(2);
    final costField = find.byType(TextFormField).at(3);
    final wholesaleField = find.byType(TextFormField).at(5);

    await tester.enterText(costField, '5');
    await tester.enterText(stockField, '10');
    await tester.pump();
    expect(tester.widget<TextFormField>(wholesaleField).controller?.text, '50.00');

    // Manual override stays preserved even when stock changes
    await tester.enterText(wholesaleField, '42.50');
    await tester.enterText(stockField, '12');
    await tester.pump();
    expect(tester.widget<TextFormField>(wholesaleField).controller?.text, '42.50');
  });

  testWidgets('CategoriesScreen Add Category dialog shows اسم التصنيف and رئيسي / فرعي selector in Arabic',
      (tester) async {
    tester.view.physicalSize = const Size(420, 860);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final sampleCats = [
      const CategoryEntity(id: 'c-1', name: 'Beverages', nameAr: 'مشروبات', productCount: 1),
    ];

    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          authProvider.overrideWith(() => _TestAuthNotifier()),
          categoriesProvider.overrideWith((ref) async => sampleCats),
        ],
        child: MaterialApp(
          locale: const Locale('ar'),
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [Locale('en'), Locale('ar')],
          theme: AppTheme.light(),
          home: const Scaffold(body: CategoriesScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('إضافة تصنيف'));
    await tester.pumpAndSettle();

    expect(find.text('اسم التصنيف'), findsOneWidget);
    expect(find.text('فئة التصنيف'), findsWidgets);
    expect(find.text('رئيسي'), findsWidgets);
    expect(find.text('فرعي'), findsWidgets);

    // Selecting فرعي reveals parent category selector
    await tester.tap(find.text('فرعي').first);
    await tester.pumpAndSettle();
    expect(find.text('التصنيف الرئيسي'), findsWidgets);
  });

  testWidgets('Numeric ErpTextField strips leading zero automatically when entering a new digit',
      (tester) async {
    final ctrl = TextEditingController(text: '0');
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: ErpTextField(
            label: 'Stock',
            controller: ctrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
        ),
      ),
    );

    // Simulating typing after existing 0 ('05' -> '5'), while preserving decimals ('0.5')
    await tester.enterText(find.byType(TextFormField), '05');
    await tester.pump();
    expect(ctrl.text, '5');

    await tester.enterText(find.byType(TextFormField), '0.5');
    await tester.pump();
    expect(ctrl.text, '0.5');
  });
}
