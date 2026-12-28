import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:grocery_erp/core/l10n/erp_strings.dart';
import 'package:grocery_erp/features/customers/data/customer_statement_pdf_generator.dart';
import 'package:grocery_erp/features/reports/data/report_pdf_generator.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // 1x1 transparent PNG
  const samplePngDataUrl =
      'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=';

  test('CustomerStatementPdfGenerator unwraps nested customer, computes debit/credit, and embeds photo', () async {
    await initializeDateFormatting('en');
    final strings = ErpStrings.fromLocale(const Locale('ar'));
    final nestedLedger = <String, dynamic>{
      'customer': {
        'id': 'cust-1',
        'name': 'أم فارس',
        'code': 'CUS-0013',
        'phone': '779890988',
        'creditLimit': 50000,
        'balance': 7000,
      },
      'transactions': [
        {
          'id': 'tx-2',
          'type': 'CUSTOMER_PAYMENT',
          'amount': '1000', // positive amount offline for payment
          'notes': 'سداد جزئي',
          'createdAt': '2026-12-20T10:45:00.000Z',
          'notePhoto': samplePngDataUrl,
        },
        {
          'id': 'tx-1',
          'type': 'INVOICE_DEBT',
          'amount': '8000',
          'notes': 'بضاعة',
          'createdAt': '2026-12-18T10:29:00.000Z',
        },
      ],
    };

    final data = CustomerStatementData.fromLedger(
      customer: nestedLedger,
      transactions: (nestedLedger['transactions'] as List).cast<Map<String, dynamic>>(),
      strings: strings,
      currency: 'YER',
    );

    expect(data.customerName, 'أم فارس');
    expect(data.customerCode, 'CUS-0013');
    expect(data.customerPhone, '779890988');
    expect(data.creditLimit, 50000.0);
    expect(data.openingBalance, 0.0);
    expect(data.totalDebit, 8000.0);
    expect(data.totalCredit, 1000.0);
    expect(data.closingBalance, 7000.0);
    expect(data.entries.length, 2);
    expect(data.entries.first.debit, 8000.0);
    expect(data.entries.first.balanceAfter, 8000.0);
    expect(data.entries.last.credit, 1000.0);
    expect(data.entries.last.balanceAfter, 7000.0);
    expect(data.entries.last.photoBytes, isNotNull);

    final bytes = await CustomerStatementPdfGenerator.generate(
      data: data,
      company: const ReportCompanyProfile(name: 'بقالة المعافا', currency: 'YER'),
      strings: strings,
    );

    expect(bytes.length, greaterThan(1000));
    expect(ascii.decode(bytes.sublist(0, 5)), '%PDF-');
  });
}
