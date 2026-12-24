import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../core/l10n/erp_strings.dart';
import 'report_pdf_generator.dart';

class _XlsxSheetData {
  final String name;
  final List<String> rowsXml;
  final List<double> colWidths;
  final String? autoFilterRef;
  final int? freezeRow;
  final bool rightToLeft;
  final List<String> mergedRefs;

  _XlsxSheetData({
    required this.name,
    required this.rowsXml,
    required this.colWidths,
    this.autoFilterRef,
    this.freezeRow,
    this.rightToLeft = false,
    this.mergedRefs = const [],
  });
}

/// Generates styled, multi-sheet OpenXML Excel (.xlsx) workbooks for all Grocery reports.
class ReportXlsxGenerator {
  ReportXlsxGenerator._();

  /// Builds a standardized filename such as `Sales_Report_2026-12-01_to_2026-12-16.xlsx`.
  static String buildFilename(String reportType, DateTime start, DateTime end) {
    final pdfName = ReportPdfGenerator.buildFilename(reportType, start, end);
    return pdfName.replaceAll(RegExp(r'\.pdf$'), '.xlsx');
  }

  static String _xmlEscape(String input) => input
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');

  static String _colLetter(int index0) {
    var n = index0 + 1;
    final sb = StringBuffer();
    while (n > 0) {
      final rem = (n - 1) % 26;
      sb.writeCharCode(65 + rem);
      n = (n - 1) ~/ 26;
    }
    return sb.toString().split('').reversed.join();
  }

  static String _inlineCell(int row1, int col0, String text, int styleIdx) {
    final ref = '${_colLetter(col0)}$row1';
    return '<c r="$ref" t="inlineStr" s="$styleIdx"><is><t xml:space="preserve">${_xmlEscape(text)}</t></is></c>';
  }

  static String _numCell(int row1, int col0, num value, int styleIdx) {
    final ref = '${_colLetter(col0)}$row1';
    return '<c r="$ref" t="n" s="$styleIdx"><v>$value</v></c>';
  }

  static String _formulaCell(int row1, int col0, String formula, int styleIdx) {
    final ref = '${_colLetter(col0)}$row1';
    return '<c r="$ref" s="$styleIdx"><f>$formula</f></c>';
  }

  static bool _isSummableCol(String col) {
    final lower = col.toLowerCase();
    return lower.contains('total') ||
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
  }

  /// Style indices in xl/styles.xml:
  /// 0: default
  /// 1: title (bold 14pt teal)
  /// 2: subtitle / meta (10pt grey)
  /// 3: table header (bold 10pt white on #0F766E)
  /// 4: data text even (bordered)
  /// 5: data text odd (#F8FAFC bordered)
  /// 6: data number even (#,##0.00 bordered)
  /// 7: data number odd (#,##0.00 #F8FAFC bordered)
  /// 8: totals text (bold #E2E8F0 bordered)
  /// 9: totals number (bold #,##0.00 #E2E8F0 bordered)
  static Uint8List generateBytes({
    required String reportType,
    required String reportTitle,
    required ReportCompanyProfile company,
    required DateTime start,
    required DateTime end,
    required Map<String, dynamic> data,
    required Locale locale,
  }) {
    final strings = ErpStrings.fromLocale(locale);
    final isArabic = strings.isArabic;
    final fmtDate = DateFormat('yyyy-MM-dd');
    final generatedAt = DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now());
    final periodText = '${fmtDate.format(start)} -> ${fmtDate.format(end)}';

    final summary = (data['summary'] as Map?)?.cast<String, dynamic>() ?? const {};
    final rows = ((data['rows'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => e.cast<String, dynamic>())
        .toList();
    final breakdown = ((data['breakdown'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => e.cast<String, dynamic>())
        .toList();

    final contactParts = <String>[
      if (company.address != null && company.address!.isNotEmpty) company.address!,
      if (company.phone != null && company.phone!.isNotEmpty) company.phone!,
      if (company.email != null && company.email!.isNotEmpty) company.email!,
      if (company.taxNumber != null && company.taxNumber!.isNotEmpty)
        '${strings.t('Tax No.', 'الرقم الضريبي')}: ${company.taxNumber!}',
    ];

    final sheets = <_XlsxSheetData>[];

    // Sheet 1: Summary
    final summaryRows = <String>[];
    var r = 1;
    summaryRows.add('<row r="$r" ht="24" customHeight="1">${_inlineCell(r, 0, company.name, 1)}</row>');
    r++;
    if (contactParts.isNotEmpty) {
      summaryRows.add('<row r="$r">${_inlineCell(r, 0, contactParts.join(' • '), 2)}</row>');
      r++;
    }
    summaryRows.add('<row r="$r" ht="20" customHeight="1">${_inlineCell(r, 0, reportTitle, 1)}</row>');
    r++;
    summaryRows.add('<row r="$r">${_inlineCell(r, 0, '${strings.t('Period', 'الفترة')}: $periodText', 2)}${_inlineCell(r, 1, '${strings.t('Currency', 'العملة')}: ${company.currency}', 2)}</row>');
    r++;
    summaryRows.add('<row r="$r">${_inlineCell(r, 0, '${strings.t('Generated', 'تاريخ الإصدار')}: $generatedAt', 2)}</row>');
    r += 2;

    if (summary.isNotEmpty) {
      final hdrRow = r;
      summaryRows.add(
        '<row r="$r" ht="20" customHeight="1">${_inlineCell(r, 0, strings.t('Metric', 'البند'), 3)}${_inlineCell(r, 1, strings.t('Value', 'القيمة'), 3)}</row>',
      );
      r++;
      var idx = 0;
      for (final entry in summary.entries) {
        final odd = idx.isOdd;
        final label = ReportPdfGenerator.localizeFieldLabel(entry.key, strings);
        final valCell = entry.value is num
            ? _numCell(r, 1, entry.value as num, odd ? 7 : 6)
            : _inlineCell(r, 1, entry.value?.toString() ?? '-', odd ? 5 : 4);
        summaryRows.add('<row r="$r">${_inlineCell(r, 0, label, odd ? 5 : 4)}$valCell</row>');
        r++;
        idx++;
      }
      sheets.add(_XlsxSheetData(
        name: reportType == 'sales'
            ? strings.t('Sales Summary', 'ملخص المبيعات')
            : strings.t('Summary', 'الملخص'),
        rowsXml: summaryRows,
        colWidths: const [32, 24],
        autoFilterRef: 'A$hdrRow:B${r - 1}',
        freezeRow: hdrRow,
        rightToLeft: isArabic,
        mergedRefs: const ['A1:B1'],
      ));
    } else {
      sheets.add(_XlsxSheetData(
        name: reportType == 'sales'
            ? strings.t('Sales Summary', 'ملخص المبيعات')
            : strings.t('Summary', 'الملخص'),
        rowsXml: summaryRows,
        colWidths: const [32, 24],
        rightToLeft: isArabic,
        mergedRefs: const ['A1:B1'],
      ));
    }

    // Sheet 2: Details
    final detailRows = <String>[];
    var dr = 1;
    detailRows.add('<row r="$dr" ht="24" customHeight="1">${_inlineCell(dr, 0, '${company.name} — $reportTitle', 1)}</row>');
    dr++;
    detailRows.add('<row r="$dr">${_inlineCell(dr, 0, '${strings.t('Period', 'الفترة')}: $periodText • ${strings.t('Currency', 'العملة')}: ${company.currency}', 2)}</row>');
    dr += 2;

    if (rows.isNotEmpty) {
      final cols = rows.first.keys.toList();
      final widths = List<double>.filled(cols.length, 14);
      final hdrRow = dr;
      final hdrCells = <String>[];
      for (var c = 0; c < cols.length; c++) {
        final hText = ReportPdfGenerator.localizeFieldLabel(cols[c], strings);
        if (hText.length + 4 > widths[c]) widths[c] = (hText.length + 4).toDouble();
        hdrCells.add(_inlineCell(dr, c, hText, 3));
      }
      detailRows.add('<row r="$dr" ht="22" customHeight="1">${hdrCells.join()}</row>');
      dr++;

      final dataStartRow = dr;
      for (var i = 0; i < rows.length; i++) {
        final odd = i.isOdd;
        final rowMap = rows[i];
        final cells = <String>[];
        for (var c = 0; c < cols.length; c++) {
          final v = rowMap[cols[c]];
          final strLen = (v?.toString() ?? '').length + 3;
          if (strLen > widths[c]) widths[c] = strLen.clamp(12, 36).toDouble();
          if (v is num) {
            cells.add(_numCell(dr, c, v, odd ? 7 : 6));
          } else {
            cells.add(_inlineCell(dr, c, v?.toString() ?? '-', odd ? 5 : 4));
          }
        }
        detailRows.add('<row r="$dr">${cells.join()}</row>');
        dr++;
      }
      final dataEndRow = dr - 1;

      // Totals row with real Excel SUM(...) formulas
      final totalCells = <String>[];
      var anyFormula = false;
      for (var c = 0; c < cols.length; c++) {
        if (_isSummableCol(cols[c]) && rows.any((rm) => rm[cols[c]] is num)) {
          final colLet = _colLetter(c);
          totalCells.add(_formulaCell(dr, c, 'SUM($colLet$dataStartRow:$colLet$dataEndRow)', 9));
          anyFormula = true;
        } else if (c == 0) {
          totalCells.add(_inlineCell(dr, c, strings.t('TOTAL', 'الإجمالي'), 8));
        } else {
          totalCells.add(_inlineCell(dr, c, '', 8));
        }
      }
      if (anyFormula) {
        detailRows.add('<row r="$dr" ht="20" customHeight="1">${totalCells.join()}</row>');
      }

      final lastCol = _colLetter(cols.length - 1);
      sheets.add(_XlsxSheetData(
        name: reportType == 'sales'
            ? strings.t('Sales Details', 'تفاصيل المبيعات')
            : strings.t('Details', 'التفاصيل'),
        rowsXml: detailRows,
        colWidths: widths,
        autoFilterRef: 'A$hdrRow:$lastCol$dataEndRow',
        freezeRow: hdrRow,
        rightToLeft: isArabic,
        mergedRefs: ['A1:${lastCol}1', 'A2:${lastCol}2'],
      ));
    } else {
      detailRows.add('<row r="$dr">${_inlineCell(dr, 0, strings.t('No records found for the selected period.', 'لا توجد سجلات مطابقة للفترة المحددة.'), 4)}</row>');
      sheets.add(_XlsxSheetData(
        name: reportType == 'sales'
            ? strings.t('Sales Details', 'تفاصيل المبيعات')
            : strings.t('Details', 'التفاصيل'),
        rowsXml: detailRows,
        colWidths: const [40],
        rightToLeft: isArabic,
      ));
    }

    // Sheet 3: Breakdown / Payment Summary (when non-empty)
    if (breakdown.isNotEmpty) {
      final bRows = <String>[];
      var br = 1;
      bRows.add('<row r="$br" ht="22" customHeight="1">${_inlineCell(br, 0, '${strings.t('Breakdown', 'التفصيل')} — $reportTitle', 1)}</row>');
      br += 2;
      final bCols = breakdown.first.keys.toList();
      final bWidths = List<double>.filled(bCols.length, 16);
      final hdrRow = br;
      final bHdr = <String>[];
      for (var c = 0; c < bCols.length; c++) {
        final h = ReportPdfGenerator.localizeFieldLabel(bCols[c], strings);
        if (h.length + 4 > bWidths[c]) bWidths[c] = (h.length + 4).toDouble();
        bHdr.add(_inlineCell(br, c, h, 3));
      }
      bRows.add('<row r="$br" ht="20" customHeight="1">${bHdr.join()}</row>');
      br++;
      for (var i = 0; i < breakdown.length; i++) {
        final odd = i.isOdd;
        final rm = breakdown[i];
        final cells = <String>[];
        for (var c = 0; c < bCols.length; c++) {
          final v = rm[bCols[c]];
          cells.add(v is num
              ? _numCell(br, c, v, odd ? 7 : 6)
              : _inlineCell(br, c, v?.toString() ?? '-', odd ? 5 : 4));
        }
        bRows.add('<row r="$br">${cells.join()}</row>');
        br++;
      }
      final lastCol = _colLetter(bCols.length - 1);
      sheets.add(_XlsxSheetData(
        name: reportType == 'sales'
            ? strings.t('Payment Summary', 'ملخص الدفع')
            : strings.t('Breakdown', 'التفصيل'),
        rowsXml: bRows,
        colWidths: bWidths,
        autoFilterRef: 'A$hdrRow:$lastCol${br - 1}',
        freezeRow: hdrRow,
        rightToLeft: isArabic,
      ));
    }

    return _buildZipPackage(sheets);
  }

  static Uint8List _buildZipPackage(List<_XlsxSheetData> sheets) {
    final archive = Archive();

    void addXml(String path, String xml) {
      final bytes = utf8.encode(xml);
      archive.addFile(ArchiveFile(path, bytes.length, bytes));
    }

    final contentTypesOverrides = List.generate(
      sheets.length,
      (i) => '<Override PartName="/xl/worksheets/sheet${i + 1}.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>',
    ).join();

    addXml(
      '[Content_Types].xml',
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
      '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
      '$contentTypesOverrides'
      '</Types>',
    );

    addXml(
      '_rels/.rels',
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
      '</Relationships>',
    );

    final sheetEntries = List.generate(
      sheets.length,
      (i) => '<sheet name="${_xmlEscape(sheets[i].name)}" sheetId="${i + 1}" r:id="rId${i + 1}"/>',
    ).join();

    addXml(
      'xl/workbook.xml',
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
      '<sheets>$sheetEntries</sheets>'
      '</workbook>',
    );

    final sheetRels = List.generate(
      sheets.length,
      (i) => '<Relationship Id="rId${i + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet${i + 1}.xml"/>',
    ).join();

    addXml(
      'xl/_rels/workbook.xml.rels',
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '$sheetRels'
      '<Relationship Id="rId${sheets.length + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
      '</Relationships>',
    );

    addXml('xl/styles.xml', _stylesXml);

    for (var i = 0; i < sheets.length; i++) {
      final s = sheets[i];
      final colsXml = List.generate(
        s.colWidths.length,
        (c) => '<col min="${c + 1}" max="${c + 1}" width="${s.colWidths[c].toStringAsFixed(1)}" customWidth="1"/>',
      ).join();
      final freezeXml = s.freezeRow != null
          ? '<pane ySplit="${s.freezeRow}" topLeftCell="A${s.freezeRow! + 1}" activePane="bottomLeft" state="frozen"/>'
          : '';
      final mergeXml = s.mergedRefs.isNotEmpty
          ? '<mergeCells count="${s.mergedRefs.length}">${s.mergedRefs.map((m) => '<mergeCell ref="$m"/>').join()}</mergeCells>'
          : '';
      final filterXml = s.autoFilterRef != null ? '<autoFilter ref="${s.autoFilterRef}"/>' : '';

      addXml(
        'xl/worksheets/sheet${i + 1}.xml',
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
        '<sheetViews><sheetView workbookViewId="0" rightToLeft="${s.rightToLeft ? 1 : 0}">$freezeXml</sheetView></sheetViews>'
        '<cols>$colsXml</cols>'
        '<sheetData>${s.rowsXml.join()}</sheetData>'
        '$filterXml'
        '$mergeXml'
        '<pageMargins left="0.7" right="0.7" top="0.75" bottom="0.75" header="0.3" footer="0.3"/>'
        '<pageSetup orientation="landscape" paperSize="9"/>'
        '</worksheet>',
      );
    }

    final encoded = ZipEncoder().encode(archive);
    return Uint8List.fromList(encoded);
  }

  static const String _stylesXml = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
      '<numFmts count="1"><numFmt numFmtId="164" formatCode="#,##0.00"/></numFmts>'
      '<fonts count="4">'
      '<font><sz val="10"/><name val="Tahoma"/></font>'
      '<font><b/><sz val="13"/><color rgb="FF0F766E"/><name val="Tahoma"/></font>'
      '<font><sz val="9"/><color rgb="FF475569"/><name val="Tahoma"/></font>'
      '<font><b/><sz val="10"/><color rgb="FFFFFFFF"/><name val="Tahoma"/></font>'
      '</fonts>'
      '<fills count="5">'
      '<fill><patternFill patternType="none"/></fill>'
      '<fill><patternFill patternType="gray125"/></fill>'
      '<fill><patternFill patternType="solid"><fgColor rgb="FF0F766E"/></patternFill></fill>'
      '<fill><patternFill patternType="solid"><fgColor rgb="FFF8FAFC"/></patternFill></fill>'
      '<fill><patternFill patternType="solid"><fgColor rgb="FFE2E8F0"/></patternFill></fill>'
      '</fills>'
      '<borders count="2">'
      '<border><left/><right/><top/><bottom/><diagonal/></border>'
      '<border><left style="thin"><color rgb="FFCBD5E1"/></left><right style="thin"><color rgb="FFCBD5E1"/></right><top style="thin"><color rgb="FFCBD5E1"/></top><bottom style="thin"><color rgb="FFCBD5E1"/></bottom><diagonal/></border>'
      '</borders>'
      '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
      '<cellXfs count="10">'
      '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
      '<xf numFmtId="0" fontId="1" fillId="0" borderId="0" xfId="0" applyFont="1"/>'
      '<xf numFmtId="0" fontId="2" fillId="0" borderId="0" xfId="0" applyFont="1"/>'
      '<xf numFmtId="0" fontId="3" fillId="2" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment vertical="center"/></xf>'
      '<xf numFmtId="0" fontId="0" fillId="0" borderId="1" xfId="0" applyBorder="1"/>'
      '<xf numFmtId="0" fontId="0" fillId="3" borderId="1" xfId="0" applyFill="1" applyBorder="1"/>'
      '<xf numFmtId="164" fontId="0" fillId="0" borderId="1" xfId="0" applyNumberFormat="1" applyBorder="1"/>'
      '<xf numFmtId="164" fontId="0" fillId="3" borderId="1" xfId="0" applyNumberFormat="1" applyFill="1" applyBorder="1"/>'
      '<xf numFmtId="0" fontId="0" fillId="4" borderId="1" xfId="0" applyFill="1" applyBorder="1"/>'
      '<xf numFmtId="164" fontId="0" fillId="4" borderId="1" xfId="0" applyNumberFormat="1" applyFill="1" applyBorder="1"/>'
      '</cellXfs>'
      '<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>'
      '</styleSheet>';
}
