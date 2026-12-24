import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_erp/core/network/dio_client.dart';
import 'package:grocery_erp/features/inventory/presentation/warehouses_provider.dart';
import 'package:grocery_erp/features/inventory/presentation/warehouses_screen.dart';

/// Records requests and returns a successful JSON response without any network.
class _FakeHttpAdapter implements HttpClientAdapter {
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return ResponseBody.fromString(
      '{"id":"wh-new","code":"WH-02"}',
      201,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Map<String, dynamic> _warehouse({
  required String id,
  required String code,
  required String name,
  String? nameAr,
  bool isDefault = false,
}) =>
    {
      'id': id,
      'code': code,
      'name': name,
      'nameAr': nameAr,
      'isDefault': isDefault,
      'isActive': true,
      'createdAt': '2026-12-01T10:00:00.000Z',
      'branch': {'id': 'branch-1', 'name': 'Main Branch'},
    };

Widget _app({
  required List<Override> overrides,
}) =>
    ProviderScope(
      overrides: overrides,
      child: const MaterialApp(
        locale: Locale('ar'),
        localizationsDelegates: [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: [Locale('en'), Locale('ar')],
        home: Scaffold(body: WarehousesScreen()),
      ),
    );

void main() {
  testWidgets('WarehousesScreen lists inventories and filters live',
      (tester) async {
    tester.view.physicalSize = const Size(1500, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final houses = [
      _warehouse(
        id: 'wh-1',
        code: 'WH-01',
        name: 'Main Warehouse',
        nameAr: 'المستودع الرئيسي',
        isDefault: true,
      ),
      _warehouse(
        id: 'wh-2',
        code: 'WH-02',
        name: 'Cold Storage',
        nameAr: 'مستودع التبريد',
      ),
    ];

    await tester.pumpWidget(_app(overrides: [
      warehousesListProvider.overrideWith((ref) async => houses),
      branchesListProvider.overrideWith(
        (ref) async => [
          {'id': 'branch-1', 'name': 'Main Branch', 'nameAr': 'الفرع الرئيسي', 'isMain': true},
        ],
      ),
    ]));
    await tester.pumpAndSettle();

    // Both warehouses are listed with Arabic names.
    expect(find.text('WH-01'), findsOneWidget);
    expect(find.text('WH-02'), findsOneWidget);
    expect(find.text('المستودع الرئيسي'), findsOneWidget);
    expect(find.text('مستودع التبريد'), findsOneWidget);

    // KPI counts.
    expect(find.text('2'), findsWidgets);

    // Live search narrows the table immediately.
    await tester.enterText(
      find.byKey(const Key('warehouses-search')),
      'تبريد',
    );
    await tester.pumpAndSettle();
    expect(find.text('مستودع التبريد'), findsOneWidget);
    expect(find.text('المستودع الرئيسي'), findsNothing);
  });

  testWidgets('WarehousesScreen creates a new inventory via POST /warehouses',
      (tester) async {
    tester.view.physicalSize = const Size(1500, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final adapter = _FakeHttpAdapter();
    final dio = Dio(BaseOptions(baseUrl: 'http://test/api/v1'))
      ..httpClientAdapter = adapter;

    await tester.pumpWidget(_app(overrides: [
      dioProvider.overrideWithValue(dio),
      warehousesListProvider.overrideWith((ref) async => [
            _warehouse(
              id: 'wh-1',
              code: 'WH-01',
              name: 'Main Warehouse',
              nameAr: 'المستودع الرئيسي',
              isDefault: true,
            ),
          ]),
      branchesListProvider.overrideWith(
        (ref) async => [
          {'id': 'branch-1', 'name': 'Main Branch', 'nameAr': 'الفرع الرئيسي', 'isMain': true},
        ],
      ),
    ]));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('warehouses-add')));
    await tester.pumpAndSettle();
    expect(find.text('كل مستودع يحتفظ برصيد مخزون مستقل'), findsOneWidget);

    // Only the warehouse name is asked for.
    expect(find.byKey(const Key('warehouse-code')), findsNothing);
    expect(find.byKey(const Key('warehouse-name-ar')), findsNothing);
    await tester.enterText(
      find.byKey(const Key('warehouse-name')),
      'Cold Storage',
    );

    await tester.tap(find.byKey(const Key('warehouse-save')));
    await tester.pumpAndSettle();

    final post = adapter.requests.where(
      (r) => r.method == 'POST' && r.uri.path.endsWith('/warehouses'),
    );
    expect(post, isNotEmpty);
    final data = post.first.data as Map<String, dynamic>;
    expect(data['branchId'], 'branch-1');
    expect(data['code'], 'WH-02');
    expect(data['name'], 'Cold Storage');
    expect(data['nameAr'], isNull);

    // Success confirmation and dialog dismissed.
    expect(find.text('تم إنشاء المستودع "Cold Storage"'), findsOneWidget);
    expect(find.text('كل مستودع يحتفظ برصيد مخزون مستقل'), findsNothing);
  });

  testWidgets('WarehousesScreen edits and deletes a warehouse',
      (tester) async {
    tester.view.physicalSize = const Size(1500, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final adapter = _FakeHttpAdapter();
    final dio = Dio(BaseOptions(baseUrl: 'http://test/api/v1'))
      ..httpClientAdapter = adapter;

    await tester.pumpWidget(_app(overrides: [
      dioProvider.overrideWithValue(dio),
      warehousesListProvider.overrideWith((ref) async => [
            _warehouse(
              id: 'wh-1',
              code: 'WH-01',
              name: 'Main Warehouse',
              nameAr: 'المستودع الرئيسي',
              isDefault: true,
            ),
            _warehouse(
              id: 'wh-2',
              code: 'WH-02',
              name: 'Cold Storage',
              nameAr: 'مستودع التبريد',
            ),
          ]),
      branchesListProvider.overrideWith((ref) async => const []),
    ]));
    await tester.pumpAndSettle();

    // Edit the second warehouse name through PATCH /warehouses/wh-2.
    final editKey = const Key('warehouse-edit-wh-2');
    await tester.ensureVisible(find.byKey(editKey));
    await tester.tap(find.byKey(editKey));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('warehouse-edit-name')), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('warehouse-edit-name')),
      'Frozen Goods',
    );
    await tester.tap(find.byKey(const Key('warehouse-edit-save')));
    await tester.pumpAndSettle();

    final patch = adapter.requests.where((r) => r.method == 'PATCH').toList();
    expect(patch, isNotEmpty);
    expect(patch.first.uri.path, endsWith('/warehouses/wh-2'));
    final patchData = patch.first.data as Map<String, dynamic>;
    expect(patchData['name'], 'Frozen Goods');
    expect(patchData['nameAr'], 'Frozen Goods');

    // Delete the first warehouse through DELETE /warehouses/wh-1.
    final deleteKey = const Key('warehouse-delete-wh-1');
    await tester.ensureVisible(find.byKey(deleteKey));
    await tester.tap(find.byKey(deleteKey));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حذف'));
    await tester.pumpAndSettle();

    final deletes =
        adapter.requests.where((r) => r.method == 'DELETE').toList();
    expect(deletes, isNotEmpty);
    expect(deletes.first.uri.path, endsWith('/warehouses/wh-1'));
  });
}
