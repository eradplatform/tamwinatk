import 'receipt_printer_stub.dart'
    if (dart.library.js_interop) 'receipt_printer_web.dart'
    if (dart.library.io) 'receipt_printer_io.dart';

/// Platform-agnostic hardware abstraction for thermal POS receipt printers and cash drawers.
abstract class ReceiptPrinter {
  /// Prints a formatted sales receipt containing line items, tax/discount breakdown, and payment summary.
  Future<void> printReceipt({
    required String invoiceNumber,
    required DateTime timestamp,
    required List<Map<String, String>> lines,
    required String subtotal,
    required String discount,
    required String tax,
    required String total,
    required String paid,
    required String change,
    String storeName = 'تمويناتك',
    bool isArabic = true,
  });

  /// Sends an ESC/POS drawer-kick pulse to open the attached physical cash drawer.
  Future<void> openCashDrawer();
}

/// Returns the active platform [ReceiptPrinter] (Web print dialog on browser, no-op on VM/tests).
ReceiptPrinter createReceiptPrinter() => createPlatformReceiptPrinter();

String _escapeHtml(String input) => input
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&#39;');

/// Builds a clean 80mm thermal-printer & standard-printer compatible HTML receipt document.
String buildReceiptHtml({
  required String invoiceNumber,
  required DateTime timestamp,
  required List<Map<String, String>> lines,
  required String subtotal,
  required String discount,
  required String tax,
  required String total,
  required String paid,
  required String change,
  String storeName = 'تمويناتك',
  bool isArabic = true,
}) {
  final dir = isArabic ? 'rtl' : 'ltr';
  final formattedDate =
      '${timestamp.year}-${timestamp.month.toString().padLeft(2, '0')}-${timestamp.day.toString().padLeft(2, '0')} '
      '${timestamp.hour.toString().padLeft(2, '0')}:${timestamp.minute.toString().padLeft(2, '0')}';

  final rowsHtml = lines.map((line) {
    final name = _escapeHtml(line['name'] ?? '');
    final qty = _escapeHtml(line['qty'] ?? '1');
    final price = _escapeHtml(line['price'] ?? '0.00');
    final lineTotal = _escapeHtml(line['total'] ?? '0.00');
    return '<tr>'
        '<td class="item">$name<div class="sub">$qty × $price</div></td>'
        '<td class="num">$lineTotal</td>'
        '</tr>';
  }).join();

  final lInvoice = isArabic ? 'رقم الفاتورة' : 'Invoice';
  final lDate = isArabic ? 'التاريخ' : 'Date';
  final lItem = isArabic ? 'الصنف' : 'Item';
  final lAmount = isArabic ? 'الإجمالي' : 'Amount';
  final lSubtotal = isArabic ? 'المجموع الفرعي' : 'Subtotal';
  final lDiscount = isArabic ? 'الخصم' : 'Discount';
  final lTax = isArabic ? 'الضريبة' : 'Tax';
  final lTotal = isArabic ? 'الإجمالي النهائي' : 'Total';
  final lPaid = isArabic ? 'المدفوع' : 'Paid';
  final lChange = isArabic ? 'الباقي للعميل' : 'Change';
  final lThanks = isArabic ? 'شكراً لتسوقكم من ${_escapeHtml(storeName)}' : 'Thank you for shopping at ${_escapeHtml(storeName)}';

  return '''
<!DOCTYPE html>
<html lang="${isArabic ? 'ar' : 'en'}" dir="$dir">
<head>
<meta charset="UTF-8">
<title>${_escapeHtml(invoiceNumber)}</title>
<style>
  @page { size: 80mm auto; margin: 4mm; }
  * { box-sizing: border-box; }
  body {
    font-family: 'Segoe UI', Tahoma, Arial, sans-serif;
    width: 72mm;
    max-width: 100%;
    margin: 0 auto;
    padding: 4mm 2mm;
    color: #000;
    font-size: 12px;
    line-height: 1.45;
  }
  .center { text-align: center; }
  .store { font-size: 18px; font-weight: 800; margin-bottom: 2px; }
  .meta { font-size: 11px; color: #333; margin-bottom: 8px; }
  .sep { border-top: 1px dashed #444; margin: 8px 0; }
  table { width: 100%; border-collapse: collapse; }
  th { font-size: 11px; border-bottom: 1px solid #000; padding: 4px 0; text-align: start; }
  th.num, td.num { text-align: end; white-space: nowrap; font-variant-numeric: tabular-nums; }
  td { padding: 5px 0; vertical-align: top; border-bottom: 1px dotted #ccc; }
  .sub { font-size: 10px; color: #444; }
  .sum-row { display: flex; justify-content: space-between; margin: 3px 0; font-variant-numeric: tabular-nums; }
  .sum-total { font-size: 15px; font-weight: 800; border-top: 1px solid #000; border-bottom: 1px solid #000; padding: 5px 0; margin: 6px 0; }
  .thanks { margin-top: 12px; font-size: 11px; font-weight: 600; }
</style>
</head>
<body>
  <div class="center">
    <div class="store">${_escapeHtml(storeName)}</div>
    <div class="meta">$lInvoice: ${_escapeHtml(invoiceNumber)}<br>$lDate: $formattedDate</div>
  </div>
  <div class="sep"></div>
  <table>
    <thead>
      <tr><th>$lItem</th><th class="num">$lAmount</th></tr>
    </thead>
    <tbody>$rowsHtml</tbody>
  </table>
  <div class="sep"></div>
  <div class="sum-row"><span>$lSubtotal</span><span>${_escapeHtml(subtotal)}</span></div>
  ${discount != '0.00' && discount != '0' ? '<div class="sum-row"><span>$lDiscount</span><span>-${_escapeHtml(discount)}</span></div>' : ''}
  <div class="sum-row"><span>$lTax</span><span>${_escapeHtml(tax)}</span></div>
  <div class="sum-row sum-total"><span>$lTotal</span><span>${_escapeHtml(total)}</span></div>
  <div class="sum-row"><span>$lPaid</span><span>${_escapeHtml(paid)}</span></div>
  ${change != '0.00' && change != '0' ? '<div class="sum-row"><span>$lChange</span><span>${_escapeHtml(change)}</span></div>' : ''}
  <div class="center thanks">$lThanks</div>
</body>
</html>
''';
}

/// Default no-op / fallback receipt printer adapter used when no physical printer is bound.
class ConsoleReceiptPrinter implements ReceiptPrinter {
  @override
  Future<void> printReceipt({
    required String invoiceNumber,
    required DateTime timestamp,
    required List<Map<String, String>> lines,
    required String subtotal,
    required String discount,
    required String tax,
    required String total,
    required String paid,
    required String change,
    String storeName = 'تمويناتك',
    bool isArabic = true,
  }) async {}

  @override
  Future<void> openCashDrawer() async {}
}
