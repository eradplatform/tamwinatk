import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/hardware/media/note_photo_picker.dart';
import '../../../core/l10n/erp_strings.dart';
import '../../reports/data/report_pdf_generator.dart';

/// Prepared single row for the customer account statement (both UI preview & PDF).
class CustomerStatementEntry {
  final String id;
  final DateTime? createdAt;
  final String type;
  final String description;
  final double debit;
  final double credit;
  final double balanceAfter;
  final Uint8List? photoBytes;

  const CustomerStatementEntry({
    required this.id,
    required this.createdAt,
    required this.type,
    required this.description,
    required this.debit,
    required this.credit,
    required this.balanceAfter,
    this.photoBytes,
  });
}

/// Prepared statement dataset shared between the A4 preview dialog and PDF export.
class CustomerStatementData {
  final String customerName;
  final String customerCode;
  final String customerPhone;
  final double creditLimit;
  final double openingBalance;
  final double totalDebit;
  final double totalCredit;
  final double closingBalance;
  final DateTime? fromDate;
  final DateTime? toDate;
  final String currency;
  final List<CustomerStatementEntry> entries;

  const CustomerStatementData({
    required this.customerName,
    required this.customerCode,
    required this.customerPhone,
    required this.creditLimit,
    required this.openingBalance,
    required this.totalDebit,
    required this.totalCredit,
    required this.closingBalance,
    required this.fromDate,
    required this.toDate,
    required this.currency,
    required this.entries,
  });

  static double _num(dynamic value) =>
      double.tryParse((value ?? '0').toString()) ?? 0.0;

  static String typeLabel(String type, ErpStrings strings) {
    switch (type.toUpperCase()) {
      case 'SALE_CREDIT':
      case 'INVOICE_DEBT':
      case 'DEBT':
      case 'DEBIT':
      case 'MANUAL_DEBT':
        return strings.t('Debt', 'دين');
      case 'PAYMENT':
      case 'CUSTOMER_PAYMENT':
      case 'SETTLEMENT':
      case 'ACCOUNT_SETTLEMENT':
        return strings.t('Payment', 'سداد');
      case 'RETURN_CREDIT':
      case 'CREDIT_NOTE':
        return strings.t('Return Credit', 'مرتجع');
      case 'CANCELLATION_REVERSAL':
        return strings.t('Reversal', 'عكس');
      case 'LOYALTY_EARN':
        return strings.t('Loyalty Earn', 'نقاط');
      case 'LOYALTY_REDEEM':
        return strings.t('Loyalty Redeem', 'استبدال');
      default:
        return type;
    }
  }

  static bool _isCreditType(String type, double rawAmount) {
    final t = type.toUpperCase();
    if (t == 'PAYMENT' ||
        t == 'CUSTOMER_PAYMENT' ||
        t == 'RETURN_CREDIT' ||
        t == 'CREDIT_NOTE' ||
        t == 'SETTLEMENT' ||
        t == 'ACCOUNT_SETTLEMENT' ||
        t == 'CANCELLATION_REVERSAL') {
      return true;
    }
    if (t == 'SALE_CREDIT' ||
        t == 'INVOICE_DEBT' ||
        t == 'DEBT' ||
        t == 'DEBIT' ||
        t == 'MANUAL_DEBT') {
      return rawAmount < 0;
    }
    return rawAmount < 0;
  }

  /// Builds chronological statement data from a customer ledger response.
  factory CustomerStatementData.fromLedger({
    required Map<String, dynamic> customer,
    required List<Map<String, dynamic>> transactions,
    required ErpStrings strings,
    String currency = 'YER',
    DateTime? fromDate,
    DateTime? toDate,
  }) {
    // Support both flat ledger responses and `{ customer: {...}, transactions: [...] }`.
    final custMap = customer['customer'] is Map
        ? Map<String, dynamic>.from(customer['customer'] as Map)
        : customer;

    final startBound = fromDate == null
        ? null
        : DateTime(fromDate.year, fromDate.month, fromDate.day);
    final endBound = toDate == null
        ? null
        : DateTime(toDate.year, toDate.month, toDate.day, 23, 59, 59, 999);

    // Sort oldest -> newest so running balance flows naturally down the table.
    final sorted = List<Map<String, dynamic>>.from(transactions)
      ..sort((a, b) {
        final da = DateTime.tryParse((a['createdAt'] ?? '').toString()) ??
            DateTime.fromMillisecondsSinceEpoch(0);
        final db = DateTime.tryParse((b['createdAt'] ?? '').toString()) ??
            DateTime.fromMillisecondsSinceEpoch(0);
        return da.compareTo(db);
      });

    // Compute running balance for every transaction anchored to the customer's
    // actual current balance so offline entries without `balanceAfter` stay exact.
    final currentBalance = _num(custMap['balance']);
    double netAll = 0.0;
    final parsedAll = <({
      Map<String, dynamic> raw,
      DateTime? dt,
      double debit,
      double credit,
      double? explicitBalanceAfter,
    })>[];

    for (final t in sorted) {
      final dt = DateTime.tryParse((t['createdAt'] ?? '').toString())?.toLocal();
      final type = (t['type'] ?? '').toString();
      final rawAmount = _num(t['amount']);
      final isCredit = _isCreditType(type, rawAmount);
      final absAmt = rawAmount.abs();
      final debit = isCredit ? 0.0 : absAmt;
      final credit = isCredit ? absAmt : 0.0;
      netAll += (debit - credit);
      final explicitBal = t['balanceAfter'] != null
          ? double.tryParse(t['balanceAfter'].toString())
          : null;
      parsedAll.add((
        raw: t,
        dt: dt,
        debit: debit,
        credit: credit,
        explicitBalanceAfter: explicitBal,
      ));
    }

    var runningBal = parsedAll.isNotEmpty && parsedAll.first.explicitBalanceAfter != null
        ? (parsedAll.first.explicitBalanceAfter! -
            (parsedAll.first.debit - parsedAll.first.credit))
        : (currentBalance - netAll);

    double openingBalance = runningBal;
    var hasEnteredRange = false;
    var totalDebit = 0.0;
    var totalCredit = 0.0;
    final entries = <CustomerStatementEntry>[];

    for (final item in parsedAll) {
      runningBal += (item.debit - item.credit);
      final effectiveAfter = item.explicitBalanceAfter ?? runningBal;
      runningBal = effectiveAfter;

      final dt = item.dt;
      if (startBound != null && dt != null && dt.isBefore(startBound)) {
        openingBalance = effectiveAfter;
        continue;
      }
      if (endBound != null && dt != null && dt.isAfter(endBound)) {
        continue;
      }
      if (!hasEnteredRange) {
        openingBalance = effectiveAfter - (item.debit - item.credit);
        hasEnteredRange = true;
      }

      final t = item.raw;
      final type = (t['type'] ?? '').toString();
      totalDebit += item.debit;
      totalCredit += item.credit;

      final label = typeLabel(type, strings);
      final notes = (t['notes'] ?? '').toString().trim();
      final refNo = (t['referenceNo'] ?? t['referenceId'] ?? '').toString().trim();
      final descParts = <String>[
        label,
        if (notes.isNotEmpty)
          notes
        else if (refNo.isNotEmpty)
          '#${refNo.substring(0, refNo.length > 10 ? 10 : refNo.length)}',
      ];
      final description = descParts.join(' — ');

      final rawPhoto = (t['notePhoto'] ?? t['attachmentUrl'])?.toString();
      final photoBytes = decodeNotePhotoBytes(rawPhoto);

      entries.add(CustomerStatementEntry(
        id: (t['id'] ?? '').toString(),
        createdAt: dt,
        type: type,
        description: description,
        debit: item.debit,
        credit: item.credit,
        balanceAfter: effectiveAfter,
        photoBytes: photoBytes,
      ));
    }

    final closingBalance = entries.isNotEmpty
        ? entries.last.balanceAfter
        : (startBound == null && endBound == null ? currentBalance : openingBalance);

    String cleanField(dynamic v) {
      final s = (v ?? '').toString().trim();
      return s.isEmpty ? '-' : s;
    }

    return CustomerStatementData(
      customerName: cleanField(custMap['name']),
      customerCode: cleanField(custMap['code']),
      customerPhone: cleanField(custMap['phone']),
      creditLimit: _num(custMap['creditLimit']),
      openingBalance: openingBalance,
      totalDebit: totalDebit,
      totalCredit: totalCredit,
      closingBalance: closingBalance,
      fromDate: fromDate,
      toDate: toDate,
      currency: currency,
      entries: entries,
    );
  }
}

/// Generates a clean, A4 corporate Customer Account Statement PDF with
/// inline embedded transaction photos.
class CustomerStatementPdfGenerator {
  CustomerStatementPdfGenerator._();

  static pw.Font? _regularFont;
  static pw.Font? _boldFont;

  static Future<(pw.Font, pw.Font)> _loadFonts() async {
    if (_regularFont != null && _boldFont != null) {
      return (_regularFont!, _boldFont!);
    }
    final regData = await rootBundle.load('assets/fonts/arial.ttf');
    final boldData = await rootBundle.load('assets/fonts/arialbd.ttf');
    _regularFont = pw.Font.ttf(regData);
    _boldFont = pw.Font.ttf(boldData);
    return (_regularFont!, _boldFont!);
  }

  static String buildFilename(CustomerStatementData data) {
    final safeName = data.customerName
        .replaceAll(RegExp(r'[\\/:*?"<>|]'), '_')
        .trim();
    final date = DateFormat('yyyy-MM-dd').format(DateTime.now());
    return 'Statement_${safeName.isEmpty ? data.customerCode : safeName}_$date.pdf';
  }

  static const _arMonths = <int, String>{
    1: 'يناير',
    2: 'فبراير',
    3: 'مارس',
    4: 'أبريل',
    5: 'مايو',
    6: 'يونيو',
    7: 'يوليو',
    8: 'أغسطس',
    9: 'سبتمبر',
    10: 'أكتوبر',
    11: 'نوفمبر',
    12: 'ديسمبر',
  };

  static String _fmtMoney(double value, String currencyLabel) {
    final formatted = NumberFormat('#,##0.##', 'en').format(value);
    return '$formatted $currencyLabel';
  }

  static String _fmtDateTime(DateTime? dt, {required bool isArabic}) {
    if (dt == null) return '-';
    if (!isArabic) {
      return DateFormat('yyyy-MM-dd  hh:mm a', 'en').format(dt);
    }
    final month = _arMonths[dt.month] ?? '${dt.month}';
    final hour12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final hh = hour12.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    final amPm = dt.hour >= 12 ? 'م' : 'ص';
    return '${dt.day} $month ${dt.year}، $hh:$mm $amPm';
  }

  static String _fmtDateOnly(DateTime dt, {required bool isArabic}) {
    if (!isArabic) {
      return DateFormat('yyyy-MM-dd', 'en').format(dt);
    }
    final month = _arMonths[dt.month] ?? '${dt.month}';
    return '${dt.day} $month ${dt.year}';
  }

  static Future<Uint8List> generate({
    required CustomerStatementData data,
    required ReportCompanyProfile company,
    required ErpStrings strings,
  }) async {
    final (regFont, boldFont) = await _loadFonts();
    final isAr = strings.isArabic;
    final dir = isAr ? pw.TextDirection.rtl : pw.TextDirection.ltr;
    final currencyLabel = isAr && data.currency.toUpperCase() == 'YER'
        ? 'ر.ي'
        : data.currency;

    final nowStr = _fmtDateTime(DateTime.now(), isArabic: isAr);
    final periodStr = (data.fromDate != null && data.toDate != null)
        ? '${_fmtDateOnly(data.fromDate!, isArabic: isAr)}  ${strings.t('to', 'حتى')}  ${_fmtDateOnly(data.toDate!, isArabic: isAr)}'
        : strings.t('All Movements', 'جميع الحركات');

    final borderSide = const pw.BorderSide(color: PdfColor.fromInt(0xFFE5E7EB), width: 0.6);
    final headerBg = const PdfColor.fromInt(0xFFF9FAFB);

    pw.Widget cell(
      String text, {
      int flex = 2,
      bool bold = false,
      pw.TextAlign align = pw.TextAlign.start,
      PdfColor? color,
      bool rightBorder = false,
    }) {
      return pw.Expanded(
        flex: flex,
        child: pw.Container(
          decoration: rightBorder
              ? pw.BoxDecoration(border: pw.Border(left: borderSide))
              : null,
          padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 6),
          child: pw.Text(
            text,
            textAlign: align,
            style: pw.TextStyle(
              font: bold ? boldFont : regFont,
              fontSize: 8.5,
              color: color ?? PdfColors.grey900,
            ),
          ),
        ),
      );
    }

    pw.Widget tableRowBox({
      required List<pw.Widget> children,
      PdfColor? background,
      bool topBorder = false,
    }) {
      return pw.Container(
        decoration: pw.BoxDecoration(
          color: background ?? PdfColors.white,
          border: pw.Border(
            top: topBorder ? borderSide : pw.BorderSide.none,
            left: borderSide,
            right: borderSide,
            bottom: borderSide,
          ),
        ),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.center,
          children: children,
        ),
      );
    }

    final doc = pw.Document(
      title: '${strings.t('Account Statement', 'كشف حساب')} - ${data.customerName}',
      author: company.name,
    );

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 28, vertical: 26),
        textDirection: dir,
        theme: pw.ThemeData.withFont(base: regFont, bold: boldFont),
        build: (ctx) {
          final widgets = <pw.Widget>[
            // Top Document Header (100% matching reference)
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  company.name,
                  style: pw.TextStyle(font: boldFont, fontSize: 17, color: PdfColors.black),
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text(
                      strings.t('Account Statement', 'كشف حساب'),
                      style: pw.TextStyle(font: boldFont, fontSize: 14, color: PdfColors.black),
                    ),
                    pw.SizedBox(height: 3),
                    pw.Text(
                      '${strings.t('Print Date', 'تاريخ الطباعة')}: $nowStr',
                      style: pw.TextStyle(font: regFont, fontSize: 8, color: PdfColors.grey600),
                    ),
                    pw.SizedBox(height: 1.5),
                    pw.Text(
                      '${strings.t('Period', 'الفترة')}: $periodStr',
                      style: pw.TextStyle(font: regFont, fontSize: 8, color: PdfColors.grey600),
                    ),
                  ],
                ),
              ],
            ),
            pw.SizedBox(height: 10),
            pw.Divider(color: const PdfColor.fromInt(0xFF4B5563), thickness: 1.0),
            pw.SizedBox(height: 10),

            // Clean Two-Column Customer Info (no gray box)
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      '${strings.t('Name', 'الاسم')}: ${data.customerName}',
                      style: pw.TextStyle(font: regFont, fontSize: 9.5, color: PdfColors.grey900),
                    ),
                    pw.SizedBox(height: 3),
                    pw.Text(
                      '${strings.t('Phone', 'الهاتف')}: ${data.customerPhone}',
                      style: pw.TextStyle(font: regFont, fontSize: 9, color: PdfColors.grey800),
                    ),
                  ],
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      '${strings.t('Code', 'الكود')}: ${data.customerCode}',
                      style: pw.TextStyle(font: regFont, fontSize: 9, color: PdfColors.grey800),
                    ),
                    pw.SizedBox(height: 3),
                    pw.Text(
                      '${strings.t('Credit Limit', 'حد الائتمان')}: ${_fmtMoney(data.creditLimit, currencyLabel)}',
                      style: pw.TextStyle(font: regFont, fontSize: 9, color: PdfColors.grey800),
                    ),
                  ],
                ),
                pw.SizedBox(width: 40),
              ],
            ),
            pw.SizedBox(height: 14),

            // Table Header
            tableRowBox(
              background: headerBg,
              topBorder: true,
              children: [
                cell(strings.t('Date', 'التاريخ'), flex: 3, bold: true),
                cell(strings.t('Description', 'البيان'), flex: 5, bold: true),
                cell(strings.t('Debit', 'دين'), flex: 2, bold: true, align: pw.TextAlign.center),
                cell(strings.t('Credit', 'سداد'), flex: 2, bold: true, align: pw.TextAlign.center),
                cell(strings.t('Balance After', 'الرصيد بعدها'), flex: 3, bold: true, align: pw.TextAlign.center),
              ],
            ),

            // Opening Balance Row (merged Date+Description)
            tableRowBox(
              background: PdfColors.white,
              children: [
                cell(strings.t('Opening Balance', 'رصيد أول المدة'), flex: 8, bold: true),
                cell('—', flex: 2, align: pw.TextAlign.center),
                cell('—', flex: 2, align: pw.TextAlign.center),
                cell(_fmtMoney(data.openingBalance, currencyLabel), flex: 3, bold: true, align: pw.TextAlign.center),
              ],
            ),
          ];

          // Transaction Rows + Inline Embedded Photos
          for (var i = 0; i < data.entries.length; i++) {
            final entry = data.entries[i];
            widgets.add(
              tableRowBox(
                background: PdfColors.white,
                children: [
                  cell(_fmtDateTime(entry.createdAt, isArabic: isAr), flex: 3),
                  cell(entry.description, flex: 5),
                  cell(
                    entry.debit > 0 ? _fmtMoney(entry.debit, currencyLabel) : '—',
                    flex: 2,
                    align: pw.TextAlign.center,
                  ),
                  cell(
                    entry.credit > 0 ? _fmtMoney(entry.credit, currencyLabel) : '—',
                    flex: 2,
                    align: pw.TextAlign.center,
                    color: entry.credit > 0 ? PdfColors.green800 : null,
                  ),
                  cell(
                    _fmtMoney(entry.balanceAfter, currencyLabel),
                    flex: 3,
                    bold: true,
                    align: pw.TextAlign.center,
                  ),
                ],
              ),
            );

            if (entry.photoBytes != null && entry.photoBytes!.isNotEmpty) {
              try {
                final pdfImage = pw.MemoryImage(entry.photoBytes!);
                widgets.add(
                  pw.Container(
                    width: double.infinity,
                    padding: const pw.EdgeInsets.symmetric(vertical: 10, horizontal: 14),
                    decoration: pw.BoxDecoration(
                      color: PdfColors.white,
                      border: pw.Border(
                        left: borderSide,
                        right: borderSide,
                        bottom: borderSide,
                      ),
                    ),
                    child: pw.Center(
                      child: pw.ConstrainedBox(
                        constraints: const pw.BoxConstraints(maxHeight: 230, maxWidth: 420),
                        child: pw.Image(pdfImage, fit: pw.BoxFit.contain),
                      ),
                    ),
                  ),
                );
              } catch (_) {
                // Skip invalid image bytes without breaking the PDF.
              }
            }
          }

          if (data.entries.isEmpty) {
            widgets.add(
              pw.Container(
                width: double.infinity,
                padding: const pw.EdgeInsets.all(14),
                decoration: pw.BoxDecoration(
                  border: pw.Border(left: borderSide, right: borderSide, bottom: borderSide),
                ),
                child: pw.Center(
                  child: pw.Text(
                    strings.t('No transactions in selected period', 'لا توجد حركات في الفترة المحددة'),
                    style: pw.TextStyle(font: regFont, fontSize: 9, color: PdfColors.grey600),
                  ),
                ),
              ),
            );
          }

          // Totals Row (merged Date+Description)
          widgets.add(
            tableRowBox(
              background: headerBg,
              children: [
                cell(strings.t('Total', 'الإجمالي'), flex: 8, bold: true),
                cell(_fmtMoney(data.totalDebit, currencyLabel), flex: 2, bold: true, align: pw.TextAlign.center),
                cell(_fmtMoney(data.totalCredit, currencyLabel), flex: 2, bold: true, align: pw.TextAlign.center),
                cell('', flex: 3),
              ],
            ),
          );

          widgets.add(pw.SizedBox(height: 16));

          // Closing Balance Pill (right in RTL) & Signature (left in RTL)
          widgets.add(
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                pw.Container(
                  padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: pw.BoxDecoration(
                    color: const PdfColor.fromInt(0xFFF3F4F6),
                    borderRadius: pw.BorderRadius.circular(4),
                  ),
                  child: pw.Text(
                    '${strings.t('Closing Balance', 'رصيد آخر المدة')}: ${_fmtMoney(data.closingBalance, currencyLabel)}',
                    style: pw.TextStyle(font: boldFont, fontSize: 10.5, color: PdfColors.black),
                  ),
                ),
                pw.Container(
                  width: 150,
                  padding: const pw.EdgeInsets.only(top: 18),
                  decoration: const pw.BoxDecoration(
                    border: pw.Border(top: pw.BorderSide(color: PdfColors.grey500, width: 0.7)),
                  ),
                  child: pw.Center(
                    child: pw.Text(
                      strings.t('Signature', 'التوقيع'),
                      style: pw.TextStyle(font: regFont, fontSize: 8.5, color: PdfColors.grey600),
                    ),
                  ),
                ),
              ],
            ),
          );

          return widgets;
        },
      ),
    );

    return doc.save();
  }
}
