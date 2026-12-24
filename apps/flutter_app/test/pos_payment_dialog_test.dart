import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_erp/features/customers/presentation/customers_screen.dart';
import 'package:grocery_erp/features/pos/domain/pos_cart_state.dart';
import 'package:grocery_erp/features/pos/presentation/widgets/pos_payment_dialog.dart';

void main() {
  final sampleCustomers = [
    {
      'id': 'cust-1',
      'code': 'CUS-001',
      'name': 'أحمد علي',
      'phone': '777111222',
      'currentBalance': '200.00',
      'creditLimit': '1000.00',
      'isFrozen': false,
    },
    {
      'id': 'cust-2',
      'code': 'CUS-002',
      'name': 'خالد محمد',
      'phone': '777333444',
      'currentBalance': '450.00',
      'creditLimit': '500.00',
      'isFrozen': false,
    },
  ];

  Widget buildHarness(Widget child) {
    return ProviderScope(
      overrides: [
        customersDirectoryProvider.overrideWith((ref) async => sampleCustomers),
      ],
      child: MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Scaffold(body: child),
      ),
    );
  }

  test('PosCartState tracks credit payments and tax totals accurately', () {
    final cart = PosCartState(
      cartDiscount: Decimal.zero,
      customerId: 'cust-1',
      customerName: 'أحمد علي',
      items: [
        PosCartItem(
          productId: 'p1',
          unitId: 'u1',
          name: 'حليب',
          unitPrice: Decimal.parse('100'),
          quantity: Decimal.parse('2'),
          discountAmount: Decimal.zero,
          taxRate: Decimal.parse('15'),
        ),
      ],
      payments: [
        PosPaymentEntry(method: 'CREDIT', amount: Decimal.parse('230')),
      ],
    );
    expect(cart.subtotal, Decimal.parse('200'));
    expect(cart.taxTotal, Decimal.parse('30'));
    expect(cart.grandTotal, Decimal.parse('230'));
    expect(cart.hasCreditPayment, isTrue);
    expect(cart.creditTotal, Decimal.parse('230'));
  });

  testWidgets('PosPaymentDialog renders all 4 Arabic payment options and validates credit', (tester) async {
    PosPaymentDialogResult? result;
    await tester.pumpWidget(
      buildHarness(
        Builder(
          builder: (ctx) => ElevatedButton(
            onPressed: () async {
              result = await showPosPaymentDialog(
                ctx,
                amountDue: Decimal.parse('517.50'),
                initialMethod: 'CARD',
              );
            },
            child: const Text('Open'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.text('دفع نقدي'), findsOneWidget);
    expect(find.text('بطاقة / شبكة'), findsOneWidget);
    expect(find.text('محفظة إلكترونية'), findsOneWidget);
    expect(find.text('دفع آجل'), findsOneWidget);

    // Switch to Credit
    await tester.tap(find.text('دفع آجل'));
    await tester.pumpAndSettle();

    // Confirm without customer -> must reject
    await tester.tap(find.text('تأكيد البيع الآجل'));
    await tester.pumpAndSettle();
    expect(find.text('يجب اختيار عميل لإتمام الدفع الآجل'), findsOneWidget);
    expect(result, isNull);

    // Select customer exceeding credit limit (450 + 517.50 > 500)
    await tester.tap(find.text('خالد محمد'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تأكيد البيع الآجل'));
    await tester.pumpAndSettle();
    expect(find.textContaining('تجاوز حد الائتمان المسموح'), findsOneWidget);
    expect(result, isNull);

    // Select valid customer (200 + 517.50 = 717.50 <= 1000)
    await tester.tap(find.text('أحمد علي'));
    await tester.pumpAndSettle();
    expect(find.text('717.50'), findsOneWidget);

    await tester.tap(find.text('تأكيد البيع الآجل'));
    await tester.pumpAndSettle();
    expect(result, isNotNull);
    expect(result!.method, 'CREDIT');
    expect(result!.customerId, 'cust-1');
    expect(result!.amount, Decimal.parse('517.50'));
  });
}
