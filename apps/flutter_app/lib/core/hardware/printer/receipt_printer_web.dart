import 'dart:js_interop';
import 'package:web/web.dart' as web;
import 'receipt_printer.dart';

ReceiptPrinter createPlatformReceiptPrinter() => WebReceiptPrinter();

/// Browser print adapter that renders an 80mm thermal-friendly HTML receipt into
/// a hidden iframe and invokes the native OS/browser print dialog (works with
/// USB/Bluetooth/network thermal printers as well as standard A4/PDF printers).
class WebReceiptPrinter implements ReceiptPrinter {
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
  }) async {
    final html = buildReceiptHtml(
      invoiceNumber: invoiceNumber,
      timestamp: timestamp,
      lines: lines,
      subtotal: subtotal,
      discount: discount,
      tax: tax,
      total: total,
      paid: paid,
      change: change,
      storeName: storeName,
      isArabic: isArabic,
    );

    const frameId = 'tamwinatak-receipt-print-frame';
    web.document.getElementById(frameId)?.remove();

    final iframe = web.document.createElement('iframe') as web.HTMLIFrameElement;
    iframe.id = frameId;
    iframe.style.position = 'fixed';
    iframe.style.right = '0';
    iframe.style.bottom = '0';
    iframe.style.width = '0';
    iframe.style.height = '0';
    iframe.style.border = '0';
    iframe.srcdoc = html.toJS;

    iframe.addEventListener(
      'load',
      (web.Event _) {
        try {
          iframe.contentWindow?.focus();
          iframe.contentWindow?.print();
        } catch (_) {}
      }.toJS,
    );

    web.document.body?.append(iframe);
  }

  @override
  Future<void> openCashDrawer() async {}
}
