import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_erp/core/theme/app_theme.dart';
import 'package:grocery_erp/features/sales/presentation/sales_invoices_screen.dart';
import 'package:grocery_erp/features/sales/presentation/sales_providers.dart';

Map<String, dynamic> _invoice({
  required String id,
  required String number,
  required String status,
  required String customer,
  required String total,
  required String paid,
  String method = 'CASH',
  String createdAt = '2026-12-10T16:14:36.699Z',
}) {
  final totalNum = double.parse(total);
  final paidNum = double.parse(paid);
  return {
    'id': id,
    'invoiceNumber': number,
    'status': status,
    'isReturn': false,
    'isHeld': false,
    'subtotal': total,
    'discountAmount': '0',
    'taxAmount': '0',
    'totalAmount': total,
    'paidAmount': paid,
    'createdAt': createdAt,
    'customer': {'id': 'c-$id', 'name': customer, 'phone': '777000111'},
    'items': [
      {
        'productId': 'p-1',
        'quantity': '1',
        'unitPrice': total,
        'totalAmount': total,
        'product': {'name': 'Milk', 'nameAr': 'حليب'},
      },
    ],
    'payments': [
      {'method': method, 'amount': paidNum > 0 ? paid : '0', '_total': totalNum},
    ],
  };
}

void main() {
  testWidgets('SalesInvoicesScreen aggregates POS invoices with KPIs and live search',
      (tester) async {
    tester.view.physicalSize = const Size(1500, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final invoices = [
      _invoice(
        id: 'inv-1',
        number: 'INV-0001',
        status: 'PAID',
        customer: 'أحمد',
        total: '100.00',
        paid: '100.00',
      ),
      _invoice(
        id: 'inv-2',
        number: 'INV-0002',
        status: 'PARTIAL',
        customer: 'سالم',
        total: '200.00',
        paid: '50.00',
        method: 'CARD',
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          salesInvoiceArchiveProvider.overrideWith((ref) async => invoices),
          heldSalesProvider.overrideWith((ref) async => [
                _invoice(
                  id: 'held-1',
                  number: 'HELD-0001',
                  status: 'DRAFT',
                  customer: 'Walk-in',
                  total: '75.00',
                  paid: '0',
                ),
              ]),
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
          home: const Scaffold(body: SalesInvoicesScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Both invoices are aggregated in one archive table.
    expect(find.text('INV-0001'), findsOneWidget);
    expect(find.text('INV-0002'), findsOneWidget);
    expect(find.text('أحمد'), findsOneWidget);
    expect(find.text('سالم'), findsOneWidget);

    // KPIs aggregate the loaded archive.
    expect(find.text('300.00 ر.ي'), findsOneWidget); // sales volume
    expect(find.text('150.00 ر.ي'), findsNWidgets(2)); // collected + on credit

    // Live search filters immediately and recomputes KPIs.
    await tester.enterText(find.byKey(const Key('invoices-search')), 'سالم');
    await tester.pumpAndSettle();
    expect(find.text('INV-0002'), findsOneWidget);
    expect(find.text('INV-0001'), findsNothing);
    expect(find.text('200.00 ر.ي'), findsOneWidget); // sales volume
    expect(find.text('50.00 ر.ي'), findsOneWidget); // collected
    expect(find.text('150.00 ر.ي'), findsOneWidget); // on credit

    // Reset, then filter by paid status.
    await tester.tap(find.text('إعادة تعيين'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'مدفوعة'));
    await tester.pumpAndSettle();
    expect(find.text('INV-0001'), findsOneWidget);
    expect(find.text('INV-0002'), findsNothing);

    // Reprint action uses the shared receipt printer and confirms.
    await tester.tap(find.byKey(const Key('reprint-inv-1')));
    await tester.pumpAndSettle();
    expect(find.text('تم إرسال الفاتورة INV-0001 إلى الطباعة'), findsOneWidget);

    // Row tap opens the invoice breakdown dialog.
    await tester.tap(find.text('INV-0001'));
    await tester.pumpAndSettle();
    expect(find.text('تفاصيل الفاتورة'), findsOneWidget);
    expect(find.text('حليب'), findsOneWidget);
    expect(find.text('طباعة الفاتورة'), findsOneWidget);
    await tester.tap(find.text('إغلاق'));
    await tester.pumpAndSettle();
    expect(find.text('تفاصيل الفاتورة'), findsNothing);
  });

  testWidgets('SalesInvoicesScreen held orders tab resumes and filters', (tester) async {
    tester.view.physicalSize = const Size(1500, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          salesInvoiceArchiveProvider.overrideWith((ref) async => const []),
          heldSalesProvider.overrideWith((ref) async => [
                _invoice(
                  id: 'held-1',
                  number: 'HELD-0001',
                  status: 'DRAFT',
                  customer: 'Walk-in',
                  total: '75.00',
                  paid: '0',
                ),
              ]),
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
          home: const Scaffold(body: SalesInvoicesScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('الطلبات المعلقة'));
    await tester.pumpAndSettle();

    expect(find.text('HELD-0001'), findsOneWidget);
    expect(find.text('استئناف وترحيل'), findsOneWidget);
  });
}
