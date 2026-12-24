import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import '../../../core/l10n/erp_strings.dart';
import 'report_pdf_generator.dart';

/// Generates clean, flat, Excel-compatible UTF-8 BOM CSV exports.
/// Uses `;` delimiter by default (matching Windows `ar-SA` regional Excel list separator)
/// without `sep=` so Excel preserves UTF-8 BOM Arabic decoding.
class ReportCsvGenerator {
  ReportCsvGenerator._();

  /// Builds a standardized filename such as `Sales_Report_2026-12-01_to_2026-12-16.csv`.
  static String buildFilename(String reportType, DateTime start, DateTime end) {
    final pdfName = ReportPdfGenerator.buildFilename(reportType, start, end);
    return pdfName.replaceAll(RegExp(r'\.pdf$'), '.csv');
  }

  /// Default domain columns when a report has 0 matching rows for the period.
  static List<String> _defaultColumnsFor(String reportType) {
    switch (reportType) {
      case 'sales':
        return ['invoiceNumber', 'date', 'customer', 'cashier', 'paymentMethod', 'subtotal', 'discount', 'tax', 'total', 'paymentStatus'];
      case 'purchases':
        return ['reference', 'date', 'supplier', 'total', 'paid', 'balance', 'status'];
      case 'inventory':
        return ['sku', 'product', 'category', 'stock', 'minStock', 'cost', 'valuation'];
      case 'expenses':
        return ['date', 'category', 'description', 'paymentMethod', 'amount'];
      case 'customers':
        return ['name', 'count', 'totalSales', 'paid', 'balance'];
      case 'suppliers':
        return ['name', 'count', 'totalPurchases', 'paid', 'balance'];
      default:
        return ['label', 'date', 'amount', 'status'];
    }
  }

  /// Escapes a single CSV cell according to RFC-4180 and mitigates formula injection.
  static String escapeCell(dynamic value, {String delimiter = ';'}) {
    if (value == null) return '';
    if (value is num) {
      return value is int ? value.toString() : value.toStringAsFixed(2);
    }
    var text = value.toString();
    if (text.isNotEmpty &&
        (text.startsWith('=') ||
            text.startsWith('+') ||
            text.startsWith('-') ||
            text.startsWith('@') ||
            text.startsWith('\t') ||
            text.startsWith('\r'))) {
      text = "'$text";
    }
    if (text.contains(delimiter) ||
        text.contains('"') ||
        text.contains('\n') ||
        text.contains('\r')) {
      return '"${text.replaceAll('"', '""')}"';
    }
    return text;
  }

  static String _rowLine(List<dynamic> cells, String delimiter) =>
      '${cells.map((c) => escapeCell(c, delimiter: delimiter)).join(delimiter)}\r\n';

  /// Generates clean tabular UTF-8 BOM CSV bytes.
  static Uint8List generateBytes({
    required String reportType,
    required String reportTitle,
    required ReportCompanyProfile company,
    required DateTime start,
    required DateTime end,
    required Map<String, dynamic> data,
    required Locale locale,
    String delimiter = ';',
  }) {
    final strings = ErpStrings.fromLocale(locale);
    final rows = ((data['rows'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => e.cast<String, dynamic>())
        .toList();

    final buf = StringBuffer();
    final columns = rows.isNotEmpty ? rows.first.keys.toList() : _defaultColumnsFor(reportType);
    final headers = columns
        .map((c) => ReportPdfGenerator.localizeFieldLabel(c, strings))
        .toList();
    buf.write(_rowLine(headers, delimiter));

    for (final row in rows) {
      buf.write(_rowLine(columns.map((c) => row[c]).toList(), delimiter));
    }

    final encoded = utf8.encode(buf.toString());
    return Uint8List.fromList([0xEF, 0xBB, 0xBF, ...encoded]);
  }

  /// Parses CSV text (without BOM) back into rows for round-trip verification.
  static List<List<String>> parseCsv(String text, {String delimiter = ';'}) {
    final rows = <List<String>>[];
    var currentRow = <String>[];
    final currentCell = StringBuffer();
    var inQuotes = false;

    for (var i = 0; i < text.length; i++) {
      final ch = text[i];
      if (inQuotes) {
        if (ch == '"') {
          if (i + 1 < text.length && text[i + 1] == '"') {
            currentCell.write('"');
            i++;
          } else {
            inQuotes = false;
          }
        } else {
          currentCell.write(ch);
        }
      } else {
        if (ch == '"') {
          inQuotes = true;
        } else if (ch == delimiter) {
          currentRow.add(currentCell.toString());
          currentCell.clear();
        } else if (ch == '\r') {
          if (i + 1 < text.length && text[i + 1] == '\n') i++;
          currentRow.add(currentCell.toString());
          currentCell.clear();
          rows.add(currentRow);
          currentRow = <String>[];
        } else if (ch == '\n') {
          currentRow.add(currentCell.toString());
          currentCell.clear();
          rows.add(currentRow);
          currentRow = <String>[];
        } else {
          currentCell.write(ch);
        }
      }
    }
    if (currentCell.isNotEmpty || currentRow.isNotEmpty) {
      currentRow.add(currentCell.toString());
      rows.add(currentRow);
    }
    return rows;
  }
}
