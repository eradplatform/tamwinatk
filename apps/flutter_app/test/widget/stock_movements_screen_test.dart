import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_erp/core/network/dio_client.dart';
import 'package:grocery_erp/features/inventory/domain/inventory_models.dart';
import 'package:grocery_erp/features/inventory/presentation/inventory_provider.dart';
import 'package:grocery_erp/features/inventory/presentation/stock_movements_screen.dart';

/// Serves a canned movement page and records every request for assertions.
class _MovementAdapter implements HttpClientAdapter {
  final List<RequestOptions> requests = [];
  final Map<String, dynamic> payload;

  _MovementAdapter(this.payload);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return ResponseBody.fromString(
      jsonEncode(payload),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Map<String, dynamic> _page() => {
      'items': [
        {
          'id': 'mov-1',
          'type': 'PURCHASE_IN',
          'quantityDelta': '12.0000',
          'unitCost': '3.5000',
          'referenceType': 'PURCHASE_ORDER',
          'referenceId': 'po-1',
          'notes': 'Fresh stock',
          'createdAt': '2026-12-10T09:15:00.000Z',
          'product': {
            'name': 'Milk',
            'nameAr': 'حليب',
            'sku': 'SKU-1',
            'baseUnit': {'symbol': 'L'},
          },
          'warehouse': {
            'name': 'Main Warehouse',
            'nameAr': 'المستودع الرئيسي',
          },
        },
        {
          'id': 'mov-2',
          'type': 'SALE_OUT',
          'quantityDelta': '-4.0000',
          'unitCost': '3.5000',
          'referenceType': 'SALES_INVOICE',
          'referenceId': 'inv-1',
          'notes': null,
          'createdAt': '2026-12-11T14:40:00.000Z',
          'product': {
            'name': 'Bread',
            'nameAr': 'خبز',
            'sku': 'SKU-2',
            'baseUnit': {'symbol': 'pcs'},
          },
          'warehouse': {
            'name': 'Cold Storage',
            'nameAr': 'مستودع التبريد',
          },
        },
      ],
      'total': 30,
      'page': 1,
      'limit': 25,
      'summary': {
        'inboundQuantity': '12.0000',
        'outboundQuantity': '-4.0000',
      },
    };

Widget _app({required List<Override> overrides}) => ProviderScope(
      overrides: overrides,
      child: const MaterialApp(
        locale: Locale('ar'),
        localizationsDelegates: [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: [Locale('en'), Locale('ar')],
        home: Scaffold(body: StockMovementsScreen()),
      ),
    );

void main() {
  testWidgets('StockMovementsScreen renders KPIs, rows, and pagination',
      (tester) async {
    tester.view.physicalSize = const Size(1600, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final adapter = _MovementAdapter(_page());
    final dio = Dio(BaseOptions(baseUrl: 'http://test/api/v1'))
      ..httpClientAdapter = adapter;

    await tester.pumpWidget(_app(overrides: [
      dioProvider.overrideWithValue(dio),
      inventoryWarehousesProvider.overrideWith((ref) async => const [
            WarehouseOption(
              id: 'wh-1',
              name: 'Main Warehouse',
              nameAr: 'المستودع الرئيسي',
            ),
            WarehouseOption(
              id: 'wh-2',
              name: 'Cold Storage',
              nameAr: 'مستودع التبريد',
            ),
          ]),
    ]));
    await tester.pumpAndSettle();

    // Initial request is a scoped page query (page 1, default page size 25).
    expect(adapter.requests, isNotEmpty);
    expect(adapter.requests.first.uri.path, endsWith('/inventory/movements'));
    expect(adapter.requests.first.queryParameters['page'], '1');
    expect(adapter.requests.first.queryParameters['limit'], '25');

    // KPI totals come from the summary payload.
    expect(find.text('30'), findsWidgets);
    expect(find.text('+12'), findsWidgets);
    expect(find.text('-4'), findsWidgets);

    // Locale-aware product and warehouse names.
    expect(find.text('حليب'), findsOneWidget);
    expect(find.text('خبز'), findsOneWidget);
    expect(find.text('المستودع الرئيسي'), findsWidgets);

    // Movement type and quantity rendering.
    expect(find.text('شراء وارد'), findsWidgets);
    expect(find.text('بيع صادر'), findsWidgets);
    expect(find.text('+12 L'), findsOneWidget);
    expect(find.text('-4 pcs'), findsOneWidget);

    // Pagination footer shows page 1 of 2 and can advance to page 2.
    expect(find.text('عرض 1-2 من 30'), findsOneWidget);
    expect(find.text('صفحة 1 من 2'), findsOneWidget);

    await tester.tap(find.byKey(const Key('stock-movements-next')));
    await tester.pumpAndSettle();
    expect(adapter.requests.last.queryParameters['page'], '2');
  });

  testWidgets('StockMovementsScreen debounces live search into the query',
      (tester) async {
    tester.view.physicalSize = const Size(1600, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final adapter = _MovementAdapter(_page());
    final dio = Dio(BaseOptions(baseUrl: 'http://test/api/v1'))
      ..httpClientAdapter = adapter;

    await tester.pumpWidget(_app(overrides: [
      dioProvider.overrideWithValue(dio),
      inventoryWarehousesProvider.overrideWith((ref) async => const []),
    ]));
    await tester.pumpAndSettle();

    final before = adapter.requests.length;
    await tester.enterText(
      find.byKey(const Key('stock-movements-search')),
      'حليب',
    );
    // Allow the 350ms debounce to elapse before the provider refetches.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    expect(adapter.requests.length, greaterThan(before));
    final last = adapter.requests.last;
    expect(last.queryParameters['search'], 'حليب');
    expect(last.queryParameters['page'], '1');
  });
}
