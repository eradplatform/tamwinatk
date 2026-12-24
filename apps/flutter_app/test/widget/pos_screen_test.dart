import 'package:decimal/decimal.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_erp/core/database/app_database.dart';
import 'package:grocery_erp/core/theme/app_theme.dart';
import 'package:grocery_erp/features/pos/presentation/pos_screen.dart';
import 'package:grocery_erp/features/products/domain/product_entity.dart';
import 'package:grocery_erp/features/products/presentation/catalog_provider.dart';

void main() {
  final sampleCats = [
    const CategoryEntity(id: 'c-1', name: 'Beverages', nameAr: 'مشروبات', productCount: 1),
    const CategoryEntity(id: 'c-2', name: 'Dairy', nameAr: 'ألبان', productCount: 1),
  ];

  final sampleProducts = [
    ProductEntity(
      id: 'p-1',
      sku: 'SKU-0001',
      name: 'Fresh Milk 1L',
      nameAr: 'حليب طازج',
      barcode: '62810001',
      costPrice: Decimal.parse('3.00'),
      salePrice: Decimal.parse('10.00'),
      taxRate: Decimal.parse('15'),
      stockQty: 25,
      categoryId: 'c-2',
      categoryName: 'Dairy',
      baseUnitId: 'u-pcs',
    ),
    ProductEntity(
      id: 'p-2',
      sku: 'SKU-0002',
      name: 'Orange Juice',
      nameAr: 'عصير برتقال',
      barcode: '62810002',
      costPrice: Decimal.parse('4.00'),
      salePrice: Decimal.parse('12.00'),
      taxRate: Decimal.parse('15'),
      stockQty: 0,
      categoryId: 'c-1',
      categoryName: 'Beverages',
      baseUnitId: 'u-pcs',
    ),
  ];

  testWidgets('PosScreen renders real POS catalog, category chips, quick cash, and receipt preview in Arabic',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    // In-memory Drift database so checkout can persist its outbox row
    final database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);

    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          appDatabaseProvider.overrideWithValue(database),
          categoriesProvider.overrideWith((ref) async => sampleCats),
          productsProvider.overrideWith((ref) async => sampleProducts),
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
          home: const Scaffold(body: PosScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // By default, products are hidden and Barcode Scan Mode + Camera + Show Products are visible
    expect(find.text('وضع المسح بالباركود'), findsOneWidget);
    expect(find.text('فتح الكاميرا'), findsOneWidget);
    expect(find.text('حليب طازج'), findsNothing);
    expect(find.text('عصير برتقال'), findsNothing);

    // Pressing Show Products reveals the product grid and category chips
    await tester.tap(find.text('عرض المنتجات').first);
    await tester.pumpAndSettle();
    expect(find.text('حليب طازج'), findsOneWidget);
    expect(find.text('عصير برتقال'), findsOneWidget);

    // Filter by category chip 'ألبان'
    await tester.tap(find.text('ألبان'));
    await tester.pumpAndSettle();
    expect(find.text('حليب طازج'), findsOneWidget);
    expect(find.text('عصير برتقال'), findsNothing);

    // Tap product to add to cart
    await tester.tap(find.text('حليب طازج'));
    await tester.pumpAndSettle();
    expect(find.text('×1'), findsOneWidget);

    // Tap quick cash 50 -> displays Change Due (الباقي للعميل)
    await tester.tap(find.text('50'));
    await tester.pumpAndSettle();
    expect(find.text('الباقي للعميل'), findsOneWidget);

    // Complete checkout -> opens Receipt preview dialog
    await tester.tap(find.text('دفع نقدي وإتمام البيع'));
    await tester.pumpAndSettle();
    expect(find.text('تم البيع · معاينة الفاتورة'), findsOneWidget);
    expect(find.text('طباعة الفاتورة'), findsOneWidget);
    expect(find.text('فاتورة جديدة'), findsOneWidget);
  });

  testWidgets('PosScreen renders cleanly on mobile (390x844) without overflow', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          categoriesProvider.overrideWith((ref) async => sampleCats),
          productsProvider.overrideWith((ref) async => sampleProducts),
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
          home: const Scaffold(body: PosScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('المنتجات'), findsOneWidget);
    expect(find.text('الفاتورة (0)'), findsOneWidget);
  });
}
