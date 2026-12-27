import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:url_launcher/url_launcher.dart';
import 'receipt_printer.dart';

ReceiptPrinter createPlatformReceiptPrinter() => Platform.environment.containsKey('FLUTTER_TEST')
    ? ConsoleReceiptPrinter()
    : _IoReceiptPrinter();

class _IoReceiptPrinter implements ReceiptPrinter {
  static pw.Font? _regularFont;
  static pw.Font? _boldFont;

  Future<(pw.Font, pw.Font)> _loadFonts() async {
    if (_regularFont != null && _boldFont != null) {
      return (_regularFont!, _boldFont!);
    }
    final regData = await rootBundle.load('assets/fonts/tahoma.ttf');
    final boldData = await rootBundle.load('assets/fonts/tahomabd.ttf');
    _regularFont = pw.Font.ttf(regData);
    _boldFont = pw.Font.ttf(boldData);
    return (_regularFont!, _boldFont!);
  }

  Future<Uint8List> _buildReceiptPdf({
    required String invoiceNumber,
    required DateTime timestamp,
    required List<Map<String, String>> lines,
    required String subtotal,
    required String discount,
    required String tax,
    required String total,
    required String paid,
    required String change,
    required String storeName,
    required bool isArabic,
  }) async {
    final (regular, bold) = await _loadFonts();
    final formattedDate =
        '${timestamp.year}-${timestamp.month.toString().padLeft(2, '0')}-${timestamp.day.toString().padLeft(2, '0')} '
        '${timestamp.hour.toString().padLeft(2, '0')}:${timestamp.minute.toString().padLeft(2, '0')}';

    final doc = pw.Document(
      theme: pw.ThemeData.withFont(base: regular, bold: bold),
    );

    final dir = isArabic ? pw.TextDirection.rtl : pw.TextDirection.ltr;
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
    final lThanks = isArabic ? 'شكراً لتسوقكم من $storeName' : 'Thank you for shopping at $storeName';

    pw.Widget sumRow(String label, String value, {bool strong = false}) {
      final style = pw.TextStyle(
        fontSize: strong ? 11 : 9,
        fontWeight: strong ? pw.FontWeight.bold : pw.FontWeight.normal,
      );
      return pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 2),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(label, style: style),
            pw.Text(value, style: style),
          ],
        ),
      );
    }

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.roll80,
        margin: const pw.EdgeInsets.all(8),
        build: (_) => pw.Directionality(
          textDirection: dir,
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              pw.Text(
                storeName,
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
              ),
              pw.SizedBox(height: 2),
              pw.Text(
                '$lInvoice: $invoiceNumber',
                textAlign: pw.TextAlign.center,
                style: const pw.TextStyle(fontSize: 8.5),
              ),
              pw.Text(
                '$lDate: $formattedDate',
                textAlign: pw.TextAlign.center,
                style: const pw.TextStyle(fontSize: 8),
              ),
              pw.Divider(thickness: 0.7),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(lItem, style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
                  pw.Text(lAmount, style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
                ],
              ),
              pw.Divider(thickness: 0.5),
              for (final line in lines)
                pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(vertical: 2.5),
                  child: pw.Row(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Expanded(
                        child: pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            pw.Text(line['name'] ?? '', style: const pw.TextStyle(fontSize: 9)),
                            pw.Text(
                              '${line['qty'] ?? '1'} × ${line['price'] ?? '0.00'}',
                              style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.grey700),
                            ),
                          ],
                        ),
                      ),
                      pw.Text(line['total'] ?? '0.00', style: const pw.TextStyle(fontSize: 9)),
                    ],
                  ),
                ),
              pw.Divider(thickness: 0.7),
              sumRow(lSubtotal, subtotal),
              if (discount != '0.00' && discount != '0') sumRow(lDiscount, '-$discount'),
              sumRow(lTax, tax),
              pw.Divider(thickness: 0.8),
              sumRow(lTotal, total, strong: true),
              sumRow(lPaid, paid),
              if (change != '0.00' && change != '0') sumRow(lChange, change, strong: true),
              pw.SizedBox(height: 8),
              pw.Text(
                lThanks,
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold),
              ),
            ],
          ),
        ),
      ),
    );
    return doc.save();
  }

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
    final safeInv = invoiceNumber.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');

    // On Android & iOS, file:// URIs fail with FileUriExposedException; print/share native PDF receipt.
    if (Platform.isAndroid || Platform.isIOS) {
      final pdfBytes = await _buildReceiptPdf(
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
      try {
        await Printing.layoutPdf(
          name: 'receipt_$safeInv.pdf',
          onLayout: (_) async => pdfBytes,
        );
      } catch (_) {
        await Printing.sharePdf(bytes: pdfBytes, filename: 'receipt_$safeInv.pdf');
      }
      return;
    }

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
    final file = File('${dir.path}${Platform.pathSeparator}receipt_$safeInv.html');
    await file.writeAsString(html, flush: true);
    await launchUrl(Uri.file(file.path), mode: LaunchMode.externalApplication);
  }

  @override
  Future<void> openCashDrawer() async {}
}
