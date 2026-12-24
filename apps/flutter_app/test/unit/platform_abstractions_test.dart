import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_erp/core/hardware/printer/receipt_printer.dart';
import 'package:grocery_erp/features/auth/data/auth_session_storage.dart';

void main() {
  test('auth_session_storage saves, reads, and clears session JSON cleanly', () {
    clearStoredAuthJson();
    expect(readStoredAuthJson(), isNull);

    const sample = '{"accessToken":"tok","tenantId":"ten-1"}';
    saveStoredAuthJson(sample);
    expect(readStoredAuthJson(), sample);

    clearStoredAuthJson();
    expect(readStoredAuthJson(), isNull);
  });

  test('buildReceiptHtml renders Arabic RTL receipt with invoice and totals', () {
    final html = buildReceiptHtml(
      invoiceNumber: 'INV-1001',
      timestamp: DateTime(2026, 12, 16, 14, 30),
      lines: [
        {'name': 'حليب', 'qty': '2', 'price': '500', 'total': '1000'},
      ],
      subtotal: '1000',
      discount: '0',
      tax: '0',
      total: '1000',
      paid: '1000',
      change: '0',
      storeName: 'تمويناتك',
      isArabic: true,
    );
    expect(html, contains('dir="rtl"'));
    expect(html, contains('INV-1001'));
    expect(html, contains('تمويناتك'));
    expect(html, contains('حليب'));
  });
}
