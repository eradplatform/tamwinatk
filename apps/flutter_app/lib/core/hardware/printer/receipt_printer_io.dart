import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'receipt_printer.dart';

ReceiptPrinter createPlatformReceiptPrinter() => Platform.environment.containsKey('FLUTTER_TEST')
    ? ConsoleReceiptPrinter()
    : _IoReceiptPrinter();

class _IoReceiptPrinter implements ReceiptPrinter {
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
    final dir = await getTemporaryDirectory();
    final safeInv = invoiceNumber.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final file = File('${dir.path}${Platform.pathSeparator}receipt_$safeInv.html');
    await file.writeAsString(html, flush: true);
    await launchUrl(Uri.file(file.path), mode: LaunchMode.externalApplication);
  }

  @override
  Future<void> openCashDrawer() async {}
}
