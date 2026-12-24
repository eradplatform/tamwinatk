import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_erp/core/hardware/printer/receipt_printer.dart';

void main() {
  test('buildReceiptHtml generates 80mm thermal receipt HTML in Arabic RTL and escapes HTML', () {
    final html = buildReceiptHtml(
      invoiceNumber: 'POS-1001',
      timestamp: DateTime(2026, 12, 8, 21, 30),
      lines: const [
        {'name': 'حليب <طازج>', 'qty': '2', 'price': '10.00', 'total': '20.00'},
      ],
      subtotal: '20.00',
      discount: '0.00',
      tax: '3.00',
      total: '23.00',
      paid: '50.00',
      change: '27.00',
      storeName: 'تمويناتك',
      isArabic: true,
    );

    expect(html, contains('dir="rtl"'));
    expect(html, contains('@page { size: 80mm auto; margin: 4mm; }'));
    expect(html, contains('تمويناتك'));
    expect(html, contains('POS-1001'));
    expect(html, contains('حليب &lt;طازج&gt;'));
    expect(html, contains('23.00'));
    expect(html, contains('27.00'));
  });
}
