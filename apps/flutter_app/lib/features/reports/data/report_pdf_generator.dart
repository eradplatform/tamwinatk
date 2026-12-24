import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../../../core/l10n/erp_strings.dart';

/// Company branding and contact metadata loaded from Grocery Settings.
class ReportCompanyProfile {
  final String name;
  final String? address;
  final String? phone;
  final String? email;
  final String? taxNumber;
  final String currency;

  const ReportCompanyProfile({
    required this.name,
    this.address,
    this.phone,
    this.email,
    this.taxNumber,
    this.currency = 'YER',
  });

  factory ReportCompanyProfile.fromSettingsList(
    List<dynamic> items, {
    required String fallbackName,
    String fallbackCurrency = 'YER',
  }) {
    final map = <String, String>{};
    for (final item in items) {
      if (item is Map) {
        final k = (item['key'] ?? '').toString().trim();
        final v = (item['value'] ?? '').toString().trim();
        if (k.isNotEmpty && v.isNotEmpty) {
          map[k] = v;
        }
      }
    }
    return ReportCompanyProfile(
      name: map['store_name'] ?? map['company_name'] ?? map['business_name'] ?? fallbackName,
      address: map['address'] ?? map['store_address'],
      phone: map['phone'] ?? map['store_phone'],
      email: map['email'] ?? map['store_email'],
      taxNumber: map['tax_number'] ?? map['vat_number'],
      currency: map['currency'] ?? map['default_currency'] ?? fallbackCurrency,
    );
  }
}

/// Resolves the active PDF locale using the required priority:
/// 1. Explicit language selected in Grocery Settings ([settingsLocale])
/// 2. Current Flutter application locale (`Localizations.maybeLocaleOf(context)`)
/// 3. Device system locale (`platformDispatcher.locale`)
/// 4. Fallback to default Arabic (`ar`).
Locale resolveActivePdfLocale({
  Locale? settingsLocale,
  BuildContext? context,
  Locale? systemLocale,
}) {
  final candidates = <Locale?>[
    settingsLocale,
    if (context != null) Localizations.maybeLocaleOf(context),
    systemLocale ?? ui.PlatformDispatcher.instance.locale,
  ];
  for (final loc in candidates) {
    if (loc != null && (loc.languageCode == 'ar' || loc.languageCode == 'en')) {
      return Locale(loc.languageCode);
    }
  }
  return const Locale('ar');
}

/// Generates table-first corporate PDF documents for all Grocery reports.
class ReportPdfGenerator {
  ReportPdfGenerator._();

  static pw.Font? _regularFont;
  static pw.Font? _boldFont;

  static Future<(pw.Font, pw.Font)> _loadFonts() async {
    if (_regularFont != null && _boldFont != null) {
      return (_regularFont!, _boldFont!);
    }
    final regData = await rootBundle.load('assets/fonts/tahoma.ttf');
    final boldData = await rootBundle.load('assets/fonts/tahomabd.ttf');
    _regularFont = pw.Font.ttf(regData);
    _boldFont = pw.Font.ttf(boldData);
    return (_regularFont!, _boldFont!);
  }

  /// Builds a standardized dynamic filename such as `Sales_Report_2026-12-01_to_2026-12-16.pdf`.
  static String buildFilename(String reportType, DateTime start, DateTime end) {
    final titlePart = switch (reportType) {
      'sales' => 'Sales_Report',
      'purchases' => 'Purchases_Report',
      'profit' => 'Profit_Loss_Report',
      'inventory' => 'Inventory_Report',
      'customers' => 'Customers_Report',
      'suppliers' => 'Suppliers_Report',
      'expenses' => 'Expenses_Report',
      'summary' => 'Financial_Summary_Report',
      _ => '${reportType}_Report',
    };
    final fmt = DateFormat('yyyy-MM-dd');
    return '${titlePart}_${fmt.format(start)}_to_${fmt.format(end)}.pdf';
  }

  static String localizeFieldLabel(String key, ErpStrings strings) {
    const labels = <String, (String en, String ar)>{
      'netSales': ('Net Sales', 'صافي المبيعات'),
      'grossSales': ('Gross Sales', 'إجمالي المبيعات'),
      'totalSales': ('Total Sales', 'إجمالي المبيعات'),
      'totalRevenue': ('Total Revenue', 'إجمالي الإيرادات'),
      'collected': ('Collected', 'المحصّل'),
      'outstanding': ('Outstanding', 'المتبقي'),
      'returns': ('Returns', 'المرتجعات'),
      'returnCount': ('Return Count', 'عدد المرتجعات'),
      'totalReturns': ('Total Returns', 'إجمالي المرتجعات'),
      'invoices': ('Invoices', 'عدد الفواتير'),
      'invoiceCount': ('Invoice Count', 'عدد الفواتير'),
      'averageInvoice': ('Avg Invoice', 'متوسط الفاتورة'),
      'reference': ('Reference', 'المرجع'),
      'invoiceNumber': ('Invoice No.', 'رقم الفاتورة'),
      'customer': ('Customer', 'العميل'),
      'cashier': ('Cashier', 'الكاشير'),
      'supplier': ('Supplier', 'المورد'),
      'product': ('Product', 'المنتج'),
      'sku': ('SKU', 'رمز الصنف'),
      'name': ('Name', 'الاسم'),
      'category': ('Category', 'التصنيف'),
      'date': ('Date', 'التاريخ'),
      'createdAt': ('Date', 'التاريخ'),
      'quantity': ('Qty', 'الكمية'),
      'stock': ('Stock', 'المخزون'),
      'minStock': ('Min Stock', 'الحد الأدنى'),
      'lowStockCount': ('Low Stock Items', 'أصناف منخفضة المخزون'),
      'outOfStockCount': ('Out of Stock Items', 'أصناف نافدة'),
      'price': ('Price', 'السعر'),
      'cost': ('Cost', 'التكلفة'),
      'totalCost': ('Total Cost', 'إجمالي التكلفة'),
      'valuation': ('Valuation', 'القيمة'),
      'subtotal': ('Subtotal', 'المجموع الفرعي'),
      'discount': ('Discount', 'الخصم'),
      'totalDiscount': ('Total Discount', 'إجمالي الخصم'),
      'tax': ('Tax', 'الضريبة'),
      'totalTax': ('Total Tax', 'إجمالي الضريبة'),
      'total': ('Total', 'الإجمالي'),
      'netTotal': ('Net Total', 'الصافي'),
      'paid': ('Paid', 'المدفوع'),
      'balance': ('Balance', 'الرصيد'),
      'status': ('Status', 'الحالة'),
      'paymentStatus': ('Payment Status', 'حالة الدفع'),
      'revenue': ('Revenue', 'الإيرادات'),
      'cogs': ('COGS', 'تكلفة البضاعة'),
      'grossProfit': ('Gross Profit', 'مجمل الربح'),
      'grossMargin': ('Gross Margin %', 'هامش الربح %'),
      'expenses': ('Expenses', 'المصروفات'),
      'totalExpenses': ('Total Expenses', 'إجمالي المصروفات'),
      'netProfit': ('Net Profit', 'صافي الربح'),
      'totalProfit': ('Total Profit', 'إجمالي الربح'),
      'purchases': ('Purchases', 'المشتريات'),
      'totalPurchases': ('Total Purchases', 'إجمالي المشتريات'),
      'paymentMethod': ('Payment Method', 'طريقة الدفع'),
      'method': ('Method', 'الطريقة'),
      'payments': ('Payments', 'المدفوعات'),
      'count': ('Count', 'العدد'),
      'amount': ('Amount', 'المبلغ'),
      'description': ('Description', 'الوصف'),
      'type': ('Type', 'النوع'),
      'label': ('Item', 'البند'),
    };
    final pair = labels[key];
    return pair != null ? strings.t(pair.$1, pair.$2) : key;
  }

  static String _formatValue(dynamic value) {
    if (value == null) return '-';
    if (value is num) {
      return value is int
          ? NumberFormat('#,##0').format(value)
          : NumberFormat('#,##0.00').format(value);
    }
    return value.toString();
  }

  static List<String>? _buildTotalsRow(
    List<String> orderedColumns,
    List<Map<String, dynamic>> rows,
    ErpStrings strings,
  ) {
    if (rows.isEmpty || orderedColumns.isEmpty) return null;
    final totals = <num?>[];
    var anyNumeric = false;
    for (final col in orderedColumns) {
      final lower = col.toLowerCase();
      final isSummable = lower.contains('total') ||
          lower.contains('amount') ||
          lower.contains('sales') ||
          lower.contains('paid') ||
          lower.contains('discount') ||
          lower.contains('tax') ||
          lower.contains('subtotal') ||
          lower.contains('balance') ||
          lower.contains('cost') ||
          lower.contains('valuation') ||
          lower.contains('qty') ||
          lower.contains('quantity') ||
          lower == 'stock' ||
          lower == 'count';
      if (!isSummable) {
        totals.add(null);
        continue;
      }
      num sum = 0;
      var foundNum = false;
      for (final row in rows) {
        final v = row[col];
        if (v is num) {
          sum += v;
          foundNum = true;
        }
      }
      if (foundNum) {
        totals.add(sum);
        anyNumeric = true;
      } else {
        totals.add(null);
      }
    }
    if (!anyNumeric) return null;
    final result = List<String>.filled(orderedColumns.length, '');
    for (var i = 0; i < orderedColumns.length; i++) {
      if (totals[i] != null) {
        result[i] = _formatValue(totals[i]);
      }
    }
    final labelIdx = strings.isArabic ? orderedColumns.length - 1 : 0;
    if (result[labelIdx].isEmpty) {
      result[labelIdx] = strings.t('TOTAL', 'الإجمالي');
    }
    return result;
  }

  /// Generates a table-first corporate PDF buffer from a live `/reports/:type` response map.
  static Future<Uint8List> generate({
    required String reportType,
    required String reportTitle,
    required String storeName,
    ReportCompanyProfile? company,
    required DateTime start,
    required DateTime end,
    required Map<String, dynamic> data,
    required Locale locale,
  }) async {
    final strings = ErpStrings.fromLocale(locale);
    final isArabic = strings.isArabic;
    final (regularFont, boldFont) = await _loadFonts();
    final profile = company ??
        ReportCompanyProfile(
          name: storeName.isNotEmpty
              ? storeName
              : strings.t('Universal Grocery ERP', 'تمويناتك'),
        );

    final summary = (data['summary'] as Map?)?.cast<String, dynamic>() ?? const {};
    final rows = ((data['rows'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => e.cast<String, dynamic>())
        .toList();
    final breakdown = ((data['breakdown'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => e.cast<String, dynamic>())
        .toList();

    final rawColumns = rows.isNotEmpty ? rows.first.keys.toList() : const <String>[];
    final orderedColumns = isArabic ? rawColumns.reversed.toList() : rawColumns;
    final localizedHeaders = orderedColumns.map((c) => localizeFieldLabel(c, strings)).toList();
    final totalsRow = _buildTotalsRow(orderedColumns, rows, strings);

    final isLandscape = orderedColumns.length >= 6;
    final pageFormat = isLandscape ? PdfPageFormat.a4.landscape : PdfPageFormat.a4;
    final textDir = isArabic ? pw.TextDirection.rtl : pw.TextDirection.ltr;

    final fmtDate = DateFormat('yyyy-MM-dd');
    final generatedAt = DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now());
    final periodText = '${fmtDate.format(start)}  →  ${fmtDate.format(end)}';

    final contactParts = <String>[
      if (profile.address != null && profile.address!.isNotEmpty) profile.address!,
      if (profile.phone != null && profile.phone!.isNotEmpty) profile.phone!,
      if (profile.email != null && profile.email!.isNotEmpty) profile.email!,
      if (profile.taxNumber != null && profile.taxNumber!.isNotEmpty)
        '${strings.t('Tax No.', 'الرقم الضريبي')}: ${profile.taxNumber!}',
    ];

    final doc = pw.Document(
      theme: pw.ThemeData.withFont(base: regularFont, bold: boldFont),
    );

    doc.addPage(
      pw.MultiPage(
        pageFormat: pageFormat,
        textDirection: textDir,
        margin: const pw.EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        header: (ctx) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            pw.Container(
              padding: const pw.EdgeInsets.only(bottom: 8),
              decoration: const pw.BoxDecoration(
                border: pw.Border(
                  bottom: pw.BorderSide(color: PdfColor.fromInt(0xFF0F766E), width: 1.5),
                ),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          profile.name,
                          style: pw.TextStyle(
                            font: boldFont,
                            fontSize: 14,
                            color: const PdfColor.fromInt(0xFF0F766E),
                          ),
                        ),
                        if (contactParts.isNotEmpty) ...[
                          pw.SizedBox(height: 2),
                          pw.Text(
                            contactParts.join('  •  '),
                            style: pw.TextStyle(
                              font: regularFont,
                              fontSize: 7.5,
                              color: PdfColors.grey700,
                            ),
                          ),
                        ],
                        pw.SizedBox(height: 4),
                        pw.Text(
                          reportTitle,
                          style: pw.TextStyle(font: boldFont, fontSize: 12, color: PdfColors.grey900),
                        ),
                      ],
                    ),
                  ),
                  pw.SizedBox(width: 12),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Text(
                        '${strings.t('Period', 'الفترة')}: $periodText',
                        style: pw.TextStyle(font: boldFont, fontSize: 8.5, color: PdfColors.grey800),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        '${strings.t('Generated', 'تاريخ الإصدار')}: $generatedAt',
                        style: pw.TextStyle(font: regularFont, fontSize: 8, color: PdfColors.grey700),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        '${strings.t('Currency', 'العملة')}: ${profile.currency}',
                        style: pw.TextStyle(font: regularFont, fontSize: 8, color: PdfColors.grey700),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 8),
          ],
        ),
        footer: (ctx) => pw.Container(
          padding: const pw.EdgeInsets.only(top: 6),
          decoration: const pw.BoxDecoration(
            border: pw.Border(top: pw.BorderSide(color: PdfColors.grey300, width: 0.5)),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                profile.name,
                style: pw.TextStyle(font: regularFont, fontSize: 7.5, color: PdfColors.grey600),
              ),
              pw.Text(
                isArabic
                    ? 'صفحة ${ctx.pageNumber} من ${ctx.pagesCount}'
                    : 'Page ${ctx.pageNumber} of ${ctx.pagesCount}',
                style: pw.TextStyle(font: regularFont, fontSize: 7.5, color: PdfColors.grey600),
              ),
            ],
          ),
        ),
        build: (ctx) => [
          if (summary.isNotEmpty) ...[
            pw.Container(
              padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: pw.BoxDecoration(
                color: const PdfColor.fromInt(0xFFF8FAFC),
                border: pw.Border.all(color: const PdfColor.fromInt(0xFFCBD5E1), width: 0.6),
                borderRadius: pw.BorderRadius.circular(3),
              ),
              child: pw.Wrap(
                spacing: 16,
                runSpacing: 4,
                children: summary.entries.map((entry) {
                  return pw.Row(
                    mainAxisSize: pw.MainAxisSize.min,
                    children: [
                      pw.Text(
                        '${localizeFieldLabel(entry.key, strings)}: ',
                        style: pw.TextStyle(font: regularFont, fontSize: 8, color: PdfColors.grey700),
                      ),
                      pw.Text(
                        _formatValue(entry.value),
                        style: pw.TextStyle(font: boldFont, fontSize: 8.5, color: PdfColors.grey900),
                      ),
                    ],
                  );
                }).toList(),
              ),
            ),
            pw.SizedBox(height: 10),
          ],
          if (rows.isEmpty)
            pw.Container(
              padding: const pw.EdgeInsets.all(16),
              alignment: pw.Alignment.center,
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: const PdfColor.fromInt(0xFFCBD5E1), width: 0.6),
                borderRadius: pw.BorderRadius.circular(3),
              ),
              child: pw.Text(
                strings.t(
                  'No records found for the selected period.',
                  'لا توجد سجلات مطابقة للفترة المحددة.',
                ),
                style: pw.TextStyle(font: regularFont, fontSize: 10, color: PdfColors.grey700),
              ),
            )
          else
            pw.TableHelper.fromTextArray(
              headers: localizedHeaders,
              data: [
                ...rows.map(
                  (row) => orderedColumns.map((col) => _formatValue(row[col])).toList(),
                ),
                if (totalsRow != null) totalsRow,
              ],
              border: pw.TableBorder.all(
                color: const PdfColor.fromInt(0xFFCBD5E1),
                width: 0.5,
              ),
              headerStyle: pw.TextStyle(font: boldFont, fontSize: 8.5, color: PdfColors.white),
              headerDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFF0F766E)),
              cellStyle: pw.TextStyle(font: regularFont, fontSize: 8, color: PdfColors.grey900),
              cellPadding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4),
              oddRowDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFFF8FAFC)),
              headerAlignment: isArabic ? pw.Alignment.centerRight : pw.Alignment.centerLeft,
              cellAlignment: isArabic ? pw.Alignment.centerRight : pw.Alignment.centerLeft,
            ),
          if (breakdown.isNotEmpty) ...[
            pw.SizedBox(height: 14),
            pw.Text(
              strings.t('Breakdown Summary', 'ملخص التفصيل'),
              style: pw.TextStyle(font: boldFont, fontSize: 10, color: PdfColors.grey900),
            ),
            pw.SizedBox(height: 4),
            _buildBreakdownTable(breakdown, isArabic, strings, regularFont, boldFont),
          ],
        ],
      ),
    );

    return doc.save();
  }

  static pw.Widget _buildBreakdownTable(
    List<Map<String, dynamic>> breakdown,
    bool isArabic,
    ErpStrings strings,
    pw.Font regularFont,
    pw.Font boldFont,
  ) {
    final rawCols = breakdown.first.keys.toList();
    final cols = isArabic ? rawCols.reversed.toList() : rawCols;
    final headers = cols.map((c) => localizeFieldLabel(c, strings)).toList();
    return pw.TableHelper.fromTextArray(
      headers: headers,
      data: breakdown
          .map((row) => cols.map((c) => _formatValue(row[c])).toList())
          .toList(),
      border: pw.TableBorder.all(color: const PdfColor.fromInt(0xFFCBD5E1), width: 0.5),
      headerStyle: pw.TextStyle(font: boldFont, fontSize: 8, color: PdfColors.grey900),
      headerDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFFE2E8F0)),
      cellStyle: pw.TextStyle(font: regularFont, fontSize: 8, color: PdfColors.grey900),
      cellPadding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4),
      headerAlignment: isArabic ? pw.Alignment.centerRight : pw.Alignment.centerLeft,
      cellAlignment: isArabic ? pw.Alignment.centerRight : pw.Alignment.centerLeft,
    );
  }
}
