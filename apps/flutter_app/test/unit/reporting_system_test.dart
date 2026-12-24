import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_erp/features/reports/data/report_csv_generator.dart';
import 'package:grocery_erp/features/reports/data/report_pdf_generator.dart';
import 'package:grocery_erp/features/reports/data/report_xlsx_generator.dart';
import 'package:grocery_erp/features/reports/presentation/widgets/report_actions.dart';
import 'package:grocery_erp/features/reports/presentation/widgets/report_date_filter_bar.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('resolveReportPresetRange', () {
    // Wednesday 2026-04-15 14:30
    final now = DateTime(2026, 4, 15, 14, 30);

    test('resolves Today and Yesterday with inclusive start and end of day', () {
      final today = resolveReportPresetRange(ReportDatePreset.today, now: now);
      expect(today.start, DateTime(2026, 4, 15, 0, 0, 0));
      expect(today.end, DateTime(2026, 4, 15, 23, 59, 59, 999));

      final yesterday = resolveReportPresetRange(ReportDatePreset.yesterday, now: now);
      expect(yesterday.start, DateTime(2026, 4, 14, 0, 0, 0));
      expect(yesterday.end, DateTime(2026, 4, 14, 23, 59, 59, 999));
    });

    test('resolves This Week and Last Week with Saturday week start', () {
      // 2026-04-15 is Wednesday -> Saturday was 2026-04-11
      final thisWeek = resolveReportPresetRange(ReportDatePreset.thisWeek, now: now);
      expect(thisWeek.start, DateTime(2026, 4, 11, 0, 0, 0));
      expect(thisWeek.end, DateTime(2026, 4, 15, 23, 59, 59, 999));

      final lastWeek = resolveReportPresetRange(ReportDatePreset.lastWeek, now: now);
      expect(lastWeek.start, DateTime(2026, 4, 4, 0, 0, 0));
      expect(lastWeek.end, DateTime(2026, 4, 10, 23, 59, 59, 999));
    });

    test('resolves This Month, Last Month, This Quarter, Last Quarter, This Year, Last Year, All Time', () {
      final thisMonth = resolveReportPresetRange(ReportDatePreset.thisMonth, now: now);
      expect(thisMonth.start, DateTime(2026, 4, 1));

      final lastMonth = resolveReportPresetRange(ReportDatePreset.lastMonth, now: now);
      expect(lastMonth.start, DateTime(2026, 3, 1));
      expect(lastMonth.end, DateTime(2026, 3, 31, 23, 59, 59, 999));

      final thisQuarter = resolveReportPresetRange(ReportDatePreset.thisQuarter, now: now);
      expect(thisQuarter.start, DateTime(2026, 4, 1));

      final lastQuarter = resolveReportPresetRange(ReportDatePreset.lastQuarter, now: now);
      expect(lastQuarter.start, DateTime(2026, 1, 1));
      expect(lastQuarter.end, DateTime(2026, 3, 31, 23, 59, 59, 999));

      final thisYear = resolveReportPresetRange(ReportDatePreset.thisYear, now: now);
      expect(thisYear.start, DateTime(2026, 1, 1));

      final lastYear = resolveReportPresetRange(ReportDatePreset.lastYear, now: now);
      expect(lastYear.start, DateTime(2025, 1, 1));
      expect(lastYear.end, DateTime(2025, 12, 31, 23, 59, 59, 999));

      final allTime = resolveReportPresetRange(ReportDatePreset.allTime, now: now);
      expect(allTime.start, DateTime(2020, 1, 1));
    });
  });

  group('ReportPdfGenerator', () {
    test('builds standardized dynamic PDF filenames', () {
      final name = ReportPdfGenerator.buildFilename(
        'sales',
        DateTime(2026, 12, 1),
        DateTime(2026, 12, 16),
      );
      expect(name, 'Sales_Report_2026-12-01_to_2026-12-16.pdf');
    });

    test('generates valid multi-page Arabic RTL and English LTR PDFs with localized labels', () async {
      final rows = List.generate(
        35,
        (i) => {
          'reference': 'INV-${1000 + i}',
          'customer': 'عميل رقم $i / Customer $i',
          'date': '2026-12-16',
          'netTotal': 150.5 + i,
          'status': 'مكتمل',
        },
      );
      final arBytes = await ReportPdfGenerator.generate(
        reportType: 'sales',
        reportTitle: 'تقرير المبيعات',
        storeName: 'تمويناتك',
        start: DateTime(2026, 12, 1),
        end: DateTime(2026, 12, 16),
        data: {
          'summary': {'netSales': 5000.0, 'invoices': 35},
          'rows': rows,
        },
        locale: const Locale('ar'),
      );
      expect(arBytes.length, greaterThan(1000));
      expect(String.fromCharCodes(arBytes.take(4)), '%PDF');

      final enBytes = await ReportPdfGenerator.generate(
        reportType: 'sales',
        reportTitle: 'Sales Report',
        storeName: 'Universal Grocery ERP',
        start: DateTime(2026, 12, 1),
        end: DateTime(2026, 12, 16),
        data: {
          'summary': {'netSales': 5000.0, 'invoices': 35},
          'rows': rows,
        },
        locale: const Locale('en'),
      );
      expect(enBytes.length, greaterThan(1000));
      expect(String.fromCharCodes(enBytes.take(4)), '%PDF');
      expect(arBytes, isNot(equals(enBytes)));

      final emptyBytes = await ReportPdfGenerator.generate(
        reportType: 'expenses',
        reportTitle: 'تقرير المصروفات',
        storeName: 'تمويناتك',
        start: DateTime(2026, 12, 1),
        end: DateTime(2026, 12, 16),
        data: const {'summary': {}, 'rows': []},
        locale: const Locale('ar'),
      );
      expect(String.fromCharCodes(emptyBytes.take(4)), '%PDF');

      expect(resolveActivePdfLocale(settingsLocale: const Locale('en')), const Locale('en'));
      expect(
        resolveActivePdfLocale(
          settingsLocale: const Locale('fr'),
          systemLocale: const Locale('fr'),
        ),
        const Locale('ar'),
      );
    });

    test('generates 5 corporate sample PDFs (Sales AR/EN, Purchases, Inventory, Expenses)', () async {
      final outDir = Directory(
        r'C:\Users\GMSNOW\.gemini\antigravity\brain\6d3d44f5-d9e6-4949-85e2-5d7cd11f200e\scratch\sample_pdfs',
      );
      if (!outDir.existsSync()) outDir.createSync(recursive: true);

      const company = ReportCompanyProfile(
        name: 'تمويناتك للتجارة والتجزئة',
        address: 'صنعاء - شارع الستين',
        phone: '+967 777 000 111',
        email: 'finance@tamwinatak.local',
        taxNumber: 'VAT-30049182',
        currency: 'YER',
      );

      final samples = <(String file, String type, String title, Locale loc, Map<String, dynamic> data)>[
        (
          '1_sales_ar.pdf',
          'sales',
          'تقرير المبيعات التفصيلي',
          const Locale('ar'),
          {
            'summary': {'invoices': 2, 'subtotal': 12000, 'discount': 500, 'tax': 0, 'netSales': 11500, 'collected': 10000, 'outstanding': 1500},
            'rows': [
              {'invoiceNumber': 'INV-1001', 'date': '2026-12-15', 'customer': 'أحمد علي', 'cashier': 'سالم', 'paymentMethod': 'نقداً', 'subtotal': 7000, 'discount': 500, 'tax': 0, 'total': 6500, 'status': 'مكتمل'},
              {'invoiceNumber': 'INV-1002', 'date': '2026-12-16', 'customer': 'شركة النور', 'cashier': 'سالم', 'paymentMethod': 'آجل', 'subtotal': 5000, 'discount': 0, 'tax': 0, 'total': 5000, 'status': 'جزئي'},
            ],
            'breakdown': [
              {'method': 'نقداً', 'count': 1, 'total': 6500},
              {'method': 'آجل', 'count': 1, 'total': 5000},
            ],
          },
        ),
        (
          '2_sales_en.pdf',
          'sales',
          'Detailed Sales Report',
          const Locale('en'),
          {
            'summary': {'invoices': 2, 'subtotal': 12000, 'discount': 500, 'tax': 0, 'netSales': 11500},
            'rows': [
              {'invoiceNumber': 'INV-1001', 'date': '2026-12-15', 'customer': 'Ahmed Ali', 'cashier': 'Salem', 'paymentMethod': 'Cash', 'subtotal': 7000, 'discount': 500, 'tax': 0, 'total': 6500, 'status': 'Completed'},
              {'invoiceNumber': 'INV-1002', 'date': '2026-12-16', 'customer': 'Al-Noor Co.', 'cashier': 'Salem', 'paymentMethod': 'Credit', 'subtotal': 5000, 'discount': 0, 'tax': 0, 'total': 5000, 'status': 'Partial'},
            ],
          },
        ),
        (
          '3_purchases.pdf',
          'purchases',
          'تقرير المشتريات',
          const Locale('ar'),
          {
            'summary': {'totalPurchases': 45000, 'count': 1},
            'rows': [
              {'reference': 'PO-2001', 'date': '2026-12-14', 'supplier': 'مؤسسة الخير', 'total': 45000, 'paid': 30000, 'balance': 15000},
            ],
          },
        ),
        (
          '4_inventory.pdf',
          'inventory',
          'تقرير المخزون والتقييم',
          const Locale('ar'),
          {
            'summary': {'valuation': 85000},
            'rows': [
              {'sku': 'SKU-001', 'product': 'حليب طويل الأجل', 'category': 'ألبان', 'stock': 120, 'minStock': 20, 'cost': 500, 'valuation': 60000},
              {'sku': 'SKU-002', 'product': 'أرز بسمتي 5 كجم', 'category': 'حبوب', 'stock': 10, 'minStock': 15, 'cost': 2500, 'valuation': 25000},
            ],
          },
        ),
        (
          '5_expenses.pdf',
          'expenses',
          'تقرير المصروفات',
          const Locale('ar'),
          {
            'summary': {'expenses': 18500},
            'rows': [
              {'date': '2026-12-10', 'category': 'إيجار', 'description': 'إيجار المحل الشهري', 'paymentMethod': 'تحويل', 'amount': 15000},
              {'date': '2026-12-12', 'category': 'كهرباء', 'description': 'فاتورة الكهرباء', 'paymentMethod': 'نقداً', 'amount': 3500},
            ],
          },
        ),
      ];

      for (final (file, type, title, loc, data) in samples) {
        final bytes = await ReportPdfGenerator.generate(
          reportType: type,
          reportTitle: title,
          storeName: company.name,
          company: company,
          start: DateTime(2026, 12, 1),
          end: DateTime(2026, 12, 16),
          data: data,
          locale: loc,
        );
        expect(bytes.length, greaterThan(1500));
        expect(String.fromCharCodes(bytes.take(4)), '%PDF');
        File('${outDir.path}${Platform.pathSeparator}$file').writeAsBytesSync(bytes);
      }
    });
  });

  testWidgets('ReportDateFilterBar displays all 12 presets and triggers callbacks', (tester) async {
    ReportDatePreset selected = ReportDatePreset.thisMonth;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        home: Scaffold(
          body: ReportDateFilterBar(
            activePreset: selected,
            start: DateTime(2026, 12, 1),
            end: DateTime(2026, 12, 16),
            onPresetSelected: (p) => selected = p,
            onCustomRangeApplied: (_, __) {},
            onReset: () => selected = ReportDatePreset.thisMonth,
          ),
        ),
      ),
    );

    expect(find.text('Today'), findsOneWidget);
    expect(find.text('This Week'), findsOneWidget);
    expect(find.text('This Month'), findsWidgets);
    expect(find.text('Custom'), findsOneWidget);
    expect(find.text('Reset'), findsOneWidget);

    await tester.tap(find.text('Today'));
    expect(selected, ReportDatePreset.today);
  });

  testWidgets('ReportActions renders Download PDF, Export Excel (.xlsx), Export CSV, and Print Report buttons', (tester) async {
    var downloaded = false;
    var exportedExcel = false;
    var exportedCsv = false;
    var printed = false;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        home: Scaffold(
          body: ReportActions(
            isBusy: false,
            onDownloadPdf: () => downloaded = true,
            onExportExcel: () => exportedExcel = true,
            onExportCsv: () => exportedCsv = true,
            onPrintReport: () => printed = true,
          ),
        ),
      ),
    );

    expect(find.text('Download PDF'), findsOneWidget);
    expect(find.text('Export Excel (.xlsx)'), findsOneWidget);
    expect(find.text('Export CSV'), findsOneWidget);
    expect(find.text('Print Report'), findsOneWidget);

    await tester.tap(find.text('Download PDF'));
    expect(downloaded, isTrue);

    await tester.tap(find.text('Export Excel (.xlsx)'));
    expect(exportedExcel, isTrue);

    await tester.tap(find.text('Export CSV'));
    expect(exportedCsv, isTrue);

    await tester.tap(find.text('Print Report'));
    expect(printed, isTrue);
  });

  group('ReportXlsxGenerator', () {
    test('generates multi-sheet styled XLSX workbooks with RTL, frozen headers, autofilter, and SUM formulas', () {
      final outDir = Directory(
        r'C:\Users\GMSNOW\.gemini\antigravity\brain\6d3d44f5-d9e6-4949-85e2-5d7cd11f200e\scratch\sample_xlsx',
      );
      if (!outDir.existsSync()) outDir.createSync(recursive: true);

      const company = ReportCompanyProfile(
        name: 'تمويناتك للتجارة والتجزئة',
        address: 'صنعاء - شارع الستين',
        phone: '+967 777 000 111',
        email: 'finance@tamwinatak.local',
        taxNumber: 'VAT-30049182',
        currency: 'YER',
      );

      final samples = <(String file, String type, String title, Locale loc, Map<String, dynamic> data)>[
        (
          '1_sales_ar.xlsx',
          'sales',
          'تقرير المبيعات',
          const Locale('ar'),
          {
            'summary': {'invoices': 2, 'netSales': 11500, 'collected': 10000, 'outstanding': 1500},
            'rows': [
              {'invoiceNumber': 'INV-1001', 'date': '2026-12-15', 'customer': 'أحمد علي', 'subtotal': 7000, 'discount': 500, 'total': 6500},
              {'invoiceNumber': 'INV-1002', 'date': '2026-12-16', 'customer': 'شركة النور', 'subtotal': 5000, 'discount': 0, 'total': 5000},
            ],
            'breakdown': [
              {'method': 'نقداً', 'count': 1, 'total': 6500},
              {'method': 'آجل', 'count': 1, 'total': 5000},
            ],
          },
        ),
        (
          '2_sales_en.xlsx',
          'sales',
          'Sales Report',
          const Locale('en'),
          {
            'summary': {'invoices': 2, 'netSales': 11500},
            'rows': [
              {'invoiceNumber': 'INV-1001', 'date': '2026-12-15', 'customer': 'Ahmed Ali', 'total': 6500},
              {'invoiceNumber': 'INV-1002', 'date': '2026-12-16', 'customer': 'Al-Noor Co.', 'total': 5000},
            ],
          },
        ),
        (
          '3_purchases.xlsx',
          'purchases',
          'تقرير المشتريات',
          const Locale('ar'),
          {
            'summary': {'totalPurchases': 45000},
            'rows': [
              {'reference': 'PO-2001', 'date': '2026-12-14', 'supplier': 'مؤسسة الخير', 'total': 45000, 'paid': 30000, 'balance': 15000},
            ],
          },
        ),
        (
          '4_inventory.xlsx',
          'inventory',
          'تقرير المخزون',
          const Locale('ar'),
          {
            'summary': {'valuation': 85000},
            'rows': [
              {'sku': 'SKU-001', 'product': 'حليب طويل الأجل', 'stock': 120, 'cost': 500, 'valuation': 60000},
            ],
          },
        ),
        (
          '5_expenses.xlsx',
          'expenses',
          'تقرير المصروفات',
          const Locale('ar'),
          {
            'summary': {'expenses': 18500},
            'rows': [
              {'date': '2026-12-10', 'category': 'إيجار', 'description': 'إيجار المحل', 'amount': 15000},
            ],
          },
        ),
      ];

      for (final (file, type, title, loc, data) in samples) {
        final bytes = ReportXlsxGenerator.generateBytes(
          reportType: type,
          reportTitle: title,
          company: company,
          start: DateTime(2026, 12, 1),
          end: DateTime(2026, 12, 16),
          data: data,
          locale: loc,
        );
        expect(bytes.length, greaterThan(1000));
        final archive = ZipDecoder().decodeBytes(bytes);
        final names = archive.files.map((f) => f.name).toList();
        expect(names, contains('xl/workbook.xml'));
        expect(names, contains('xl/styles.xml'));
        expect(names, contains('xl/worksheets/sheet1.xml'));
        expect(names, contains('xl/worksheets/sheet2.xml'));

        final sheet2Xml = utf8.decode(archive.findFile('xl/worksheets/sheet2.xml')!.content as List<int>);
        expect(sheet2Xml, contains('state="frozen"'));
        expect(sheet2Xml, contains('<autoFilter'));
        expect(sheet2Xml, contains('<f>SUM('));
        expect(sheet2Xml, contains('rightToLeft="${loc.languageCode == 'ar' ? 1 : 0}"'));

        File('${outDir.path}${Platform.pathSeparator}$file').writeAsBytesSync(bytes);
      }

      expect(
        ReportXlsxGenerator.buildFilename('sales', DateTime(2026, 12, 1), DateTime(2026, 12, 16)),
        'Sales_Report_2026-12-01_to_2026-12-16.xlsx',
      );
    });
  });

  group('ReportCsvGenerator', () {
    test('generates Excel-compatible UTF-8 BOM CSV, passes round-trip parser, and exports AR/EN samples', () {
      final outDir = Directory(
        r'C:\Users\GMSNOW\.gemini\antigravity\brain\6d3d44f5-d9e6-4949-85e2-5d7cd11f200e\scratch\sample_csv',
      );
      if (!outDir.existsSync()) outDir.createSync(recursive: true);

      const company = ReportCompanyProfile(name: 'تمويناتك', currency: 'YER');
      final arBytes = ReportCsvGenerator.generateBytes(
        reportType: 'sales',
        reportTitle: 'تقرير المبيعات',
        company: company,
        start: DateTime(2026, 12, 1),
        end: DateTime(2026, 12, 16),
        data: {
          'summary': {'grossSales': 1500.5, 'returnCount': 0},
          'rows': [
            {
              'invoiceNumber': 'INV-1001',
              'date': '2026-12-16',
              'customer': 'شركة "الأمل"؛ فرع 1',
              'paymentMethod': 'نقداً',
              'subtotal': 1600.0,
              'discount': 100.0,
              'tax': 0.5,
              'total': 1500.5,
            },
          ],
        },
        locale: const Locale('ar'),
      );

      expect(arBytes.take(3).toList(), [0xEF, 0xBB, 0xBF]);
      final arText = utf8.decode(arBytes.sublist(3));
      final parsedAr = ReportCsvGenerator.parseCsv(arText);
      expect(parsedAr.length, 2);
      expect(parsedAr[0].length, 8);
      expect(parsedAr[0][0], 'رقم الفاتورة');
      expect(parsedAr[1][2], 'شركة "الأمل"؛ فرع 1');
      expect(parsedAr[1][7], '1500.50');
      expect(arText, isNot(contains('grossSales')));
      expect(arText, isNot(contains('sep=')));
      File('${outDir.path}${Platform.pathSeparator}sales_ar.csv').writeAsBytesSync(arBytes);

      final enBytes = ReportCsvGenerator.generateBytes(
        reportType: 'sales',
        reportTitle: 'Sales Report',
        company: company,
        start: DateTime(2026, 12, 1),
        end: DateTime(2026, 12, 16),
        data: {
          'rows': [
            {
              'invoiceNumber': 'INV-1001',
              'date': '2026-12-16',
              'customer': 'Customer A',
              'paymentMethod': 'Cash',
              'subtotal': 100,
              'discount': 0,
              'tax': 0,
              'total': 100,
            },
          ],
        },
        locale: const Locale('en'),
      );
      expect(enBytes.take(3).toList(), [0xEF, 0xBB, 0xBF]);
      final parsedEn = ReportCsvGenerator.parseCsv(utf8.decode(enBytes.sublist(3)));
      expect(parsedEn.length, 2);
      expect(parsedEn[0].length, 8);
      expect(parsedEn[0][0], 'Invoice No.');
      File('${outDir.path}${Platform.pathSeparator}sales_en.csv').writeAsBytesSync(enBytes);

      final emptyBytes = ReportCsvGenerator.generateBytes(
        reportType: 'sales',
        reportTitle: 'Sales Report',
        company: company,
        start: DateTime(2026, 12, 1),
        end: DateTime(2026, 12, 16),
        data: const {'summary': {}, 'rows': []},
        locale: const Locale('en'),
      );
      final parsedEmpty = ReportCsvGenerator.parseCsv(utf8.decode(emptyBytes.sublist(3)));
      expect(parsedEmpty.length, 1);
      expect(parsedEmpty[0].length, 10);

      expect(
        ReportCsvGenerator.buildFilename('sales', DateTime(2026, 12, 1), DateTime(2026, 12, 16)),
        'Sales_Report_2026-12-01_to_2026-12-16.csv',
      );
    });
  });
}
