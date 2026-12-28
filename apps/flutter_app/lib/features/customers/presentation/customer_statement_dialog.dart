import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/design_system/design_system.dart';
import '../../../core/hardware/pdf/report_pdf_saver.dart';
import '../../../core/hardware/pdf/report_print_service.dart';
import '../../../core/l10n/erp_strings.dart';
import '../../../core/network/dio_client.dart';
import '../../reports/data/report_pdf_generator.dart';
import '../data/customer_statement_pdf_generator.dart';

/// Opens the A4 Account Statement preview dialog with Print, Download PDF, and
/// Share PDF (via WhatsApp / any installed app) actions.
Future<void> showCustomerStatementDialog({
  required BuildContext context,
  required WidgetRef ref,
  required Map<String, dynamic> ledger,
}) async {
  final strings = ErpStrings.of(context);
  final fallbackName = strings.t('Universal Grocery ERP', 'تمويناتك');
  ReportCompanyProfile company = ReportCompanyProfile(name: fallbackName);
  try {
    final dio = ref.read(dioProvider);
    final res = await dio.get('/settings');
    final list = res.data is List ? res.data as List : const [];
    company = ReportCompanyProfile.fromSettingsList(
      list,
      fallbackName: fallbackName,
    );
    if (company.name == fallbackName || company.name == 'تمويناتك') {
      try {
        final tRes = await dio.get('/tenants/current');
        if (tRes.data is Map) {
          final rawMap = tRes.data as Map;
          final inner = rawMap['tenant'] is Map ? rawMap['tenant'] as Map : rawMap;
          final tName = (inner['nameAr'] ?? inner['name'] ?? '').toString().trim();
          if (tName.isNotEmpty) {
            company = ReportCompanyProfile(
              name: tName,
              address: company.address,
              phone: company.phone,
              email: company.email,
              taxNumber: company.taxNumber,
              currency: company.currency,
            );
          }
        }
      } catch (_) {}
    }
  } catch (_) {
    // Keep fallback profile when offline or settings fail.
  }

  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (_) => CustomerStatementDialog(
      ledger: ledger,
      company: company,
    ),
  );
}

class CustomerStatementDialog extends StatefulWidget {
  final Map<String, dynamic> ledger;
  final ReportCompanyProfile company;

  const CustomerStatementDialog({
    super.key,
    required this.ledger,
    required this.company,
  });

  @override
  State<CustomerStatementDialog> createState() =>
      _CustomerStatementDialogState();
}

class _CustomerStatementDialogState extends State<CustomerStatementDialog> {
  DateTime? _fromDate;
  DateTime? _toDate;
  bool _busyShare = false;
  bool _busyDownload = false;
  bool _busyPrint = false;

  bool get _anyBusy => _busyShare || _busyDownload || _busyPrint;

  CustomerStatementData _buildData(ErpStrings strings) {
    final txns = (widget.ledger['transactions'] as List<dynamic>? ?? [])
        .cast<Map<String, dynamic>>();
    return CustomerStatementData.fromLedger(
      customer: widget.ledger,
      transactions: txns,
      strings: strings,
      currency: widget.company.currency,
      fromDate: _fromDate,
      toDate: _toDate,
    );
  }

  Future<(Uint8List, String)> _generatePdf(ErpStrings strings) async {
    final data = _buildData(strings);
    final bytes = await CustomerStatementPdfGenerator.generate(
      data: data,
      company: widget.company,
      strings: strings,
    );
    return (bytes, CustomerStatementPdfGenerator.buildFilename(data));
  }

  Future<void> _sharePdf() async {
    if (_anyBusy) return;
    final strings = ErpStrings.of(context);
    setState(() => _busyShare = true);
    try {
      final (bytes, filename) = await _generatePdf(strings);
      final data = _buildData(strings);
      final ok = await shareReportPdfBytes(
        bytes,
        filename,
        subject: '${strings.t('Account Statement', 'كشف حساب')} - ${data.customerName}',
        body: '${strings.t('Account Statement', 'كشف حساب')}: ${data.customerName}',
      );
      if (!mounted) return;
      if (!ok) {
        ErpToast.show(
          context,
          strings.t('Share cancelled', 'تم إلغاء المشاركة'),
          tone: ErpBadgeTone.warning,
        );
      }
    } catch (e) {
      if (mounted) {
        ErpToast.show(context, e.toString(), tone: ErpBadgeTone.danger);
      }
    } finally {
      if (mounted) setState(() => _busyShare = false);
    }
  }

  Future<void> _downloadPdf() async {
    if (_anyBusy) return;
    final strings = ErpStrings.of(context);
    setState(() => _busyDownload = true);
    try {
      final (bytes, filename) = await _generatePdf(strings);
      await saveReportPdfBytes(bytes, filename);
      if (mounted) {
        ErpToast.show(
          context,
          strings.t('PDF saved: $filename', 'تم حفظ ملف PDF: $filename'),
          tone: ErpBadgeTone.success,
        );
      }
    } catch (e) {
      if (mounted) {
        ErpToast.show(context, e.toString(), tone: ErpBadgeTone.danger);
      }
    } finally {
      if (mounted) setState(() => _busyDownload = false);
    }
  }

  Future<void> _printPdf() async {
    if (_anyBusy) return;
    final strings = ErpStrings.of(context);
    setState(() => _busyPrint = true);
    try {
      final (bytes, filename) = await _generatePdf(strings);
      final printed = await printReportPdfBytes(bytes, filename);
      if (mounted && !printed) {
        ErpToast.show(
          context,
          strings.t('Printing cancelled', 'تم إلغاء الطباعة'),
          tone: ErpBadgeTone.warning,
        );
      }
    } catch (e) {
      if (mounted) {
        ErpToast.show(context, e.toString(), tone: ErpBadgeTone.danger);
      }
    } finally {
      if (mounted) setState(() => _busyPrint = false);
    }
  }

  Future<void> _pickDate({required bool isFrom}) async {
    final now = DateTime.now();
    final initial = isFrom
        ? (_fromDate ?? DateTime(now.year, now.month, 1))
        : (_toDate ?? now);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 2),
    );
    if (picked == null) return;
    setState(() {
      if (isFrom) {
        _fromDate = picked;
        if (_toDate != null && _toDate!.isBefore(picked)) {
          _toDate = picked;
        }
      } else {
        _toDate = picked;
        if (_fromDate != null && _fromDate!.isAfter(picked)) {
          _fromDate = picked;
        }
      }
    });
  }

  String _fmtMoney(double value, String currencyLabel) {
    final formatted = NumberFormat('#,##0.##', 'en').format(value);
    return '$formatted $currencyLabel';
  }

  String _fmtDateTime(DateTime? dt) {
    if (dt == null) return '-';
    return DateFormat('yyyy-MM-dd  hh:mm a', 'en').format(dt);
  }

  @override
  Widget build(BuildContext context) {
    final strings = ErpStrings.of(context);
    final data = _buildData(strings);
    final isAr = strings.isArabic;
    final currencyLabel =
        isAr && data.currency.toUpperCase() == 'YER' ? 'ر.ي' : data.currency;
    final nowStr = DateFormat('yyyy-MM-dd  hh:mm a', 'en').format(DateTime.now());
    final periodStr = (_fromDate != null && _toDate != null)
        ? '${DateFormat('yyyy-MM-dd', 'en').format(_fromDate!)}  ->  ${DateFormat('yyyy-MM-dd', 'en').format(_toDate!)}'
        : strings.t('All Movements', 'جميع الحركات');

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
      backgroundColor: ErpColors.surface(context),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 960, maxHeight: 860),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Top Toolbar
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: ErpColors.border(context))),
              ),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.close),
                        tooltip: strings.t('Close', 'إغلاق'),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '${strings.t('Statement', 'كشف حساب')} — ${data.customerName}',
                        style: ErpTypography.h3(context),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _anyBusy ? null : _sharePdf,
                        icon: _busyShare
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.share_outlined, size: 18),
                        label: Text(strings.t('Share PDF', 'مشاركة PDF')),
                      ),
                      OutlinedButton.icon(
                        onPressed: _anyBusy ? null : _downloadPdf,
                        icon: _busyDownload
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.picture_as_pdf_outlined, size: 18),
                        label: const Text('PDF'),
                      ),
                      FilledButton.icon(
                        onPressed: _anyBusy ? null : _printPdf,
                        icon: _busyPrint
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.print_outlined, size: 18),
                        label: Text(strings.t('Print', 'طباعة')),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // Period Filter Bar
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: ErpColors.border(context))),
              ),
              child: Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ChoiceChip(
                    label: Text(strings.t('All', 'الكل')),
                    selected: _fromDate == null && _toDate == null,
                    onSelected: (_) => setState(() {
                      _fromDate = null;
                      _toDate = null;
                    }),
                  ),
                  ChoiceChip(
                    label: Text(strings.t('This Month', 'هذا الشهر')),
                    selected: false,
                    onSelected: (_) {
                      final now = DateTime.now();
                      setState(() {
                        _fromDate = DateTime(now.year, now.month, 1);
                        _toDate = now;
                      });
                    },
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _pickDate(isFrom: true),
                    icon: const Icon(Icons.date_range_outlined, size: 16),
                    label: Text(
                      _fromDate == null
                          ? strings.t('From Date', 'من تاريخ')
                          : DateFormat('yyyy-MM-dd', 'en').format(_fromDate!),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _pickDate(isFrom: false),
                    icon: const Icon(Icons.date_range_outlined, size: 16),
                    label: Text(
                      _toDate == null
                          ? strings.t('To Date', 'إلى تاريخ')
                          : DateFormat('yyyy-MM-dd', 'en').format(_toDate!),
                    ),
                  ),
                ],
              ),
            ),

            // A4 White Paper Preview
            Expanded(
              child: Container(
                color: const Color(0xFF1F242D),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Center(
                    child: Container(
                      width: 780,
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(4),
                        boxShadow: const [
                          BoxShadow(
                            color: Colors.black26,
                            blurRadius: 12,
                            offset: Offset(0, 4),
                          ),
                        ],
                      ),
                      child: DefaultTextStyle(
                        style: const TextStyle(
                          color: Color(0xFF111827),
                          fontSize: 12.5,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Header (100% matching reference)
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  widget.company.name,
                                  style: const TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF111827),
                                  ),
                                ),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      strings.t('Account Statement', 'كشف حساب'),
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w700,
                                        color: Color(0xFF111827),
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      '${strings.t('Print Date', 'تاريخ الطباعة')}: $nowStr',
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        color: Color(0xFF6B7280),
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${strings.t('Period', 'الفترة')}: $periodStr',
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        color: Color(0xFF6B7280),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            const Divider(color: Color(0xFF4B5563), height: 1, thickness: 1),
                            const SizedBox(height: 12),

                            // Clean Two-Column Customer Metadata
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${strings.t('Name', 'الاسم')}: ${data.customerName}',
                                      style: const TextStyle(fontSize: 12.5, color: Color(0xFF111827)),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '${strings.t('Phone', 'الهاتف')}: ${data.customerPhone}',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: Color(0xFF374151),
                                      ),
                                    ),
                                  ],
                                ),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${strings.t('Code', 'الكود')}: ${data.customerCode}',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: Color(0xFF374151),
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '${strings.t('Credit Limit', 'حد الائتمان')}: ${_fmtMoney(data.creditLimit, currencyLabel)}',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: Color(0xFF374151),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(width: 48),
                              ],
                            ),
                            const SizedBox(height: 14),

                            // Statement Table
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: SizedBox(
                                width: 730,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    // Header Row
                                    _PreviewRow(
                                      background: const Color(0xFFF9FAFB),
                                      topBorder: true,
                                      cells: [
                                        _PreviewCell(strings.t('Date', 'التاريخ'), flex: 3, bold: true),
                                        _PreviewCell(strings.t('Description', 'البيان'), flex: 5, bold: true),
                                        _PreviewCell(strings.t('Debit', 'دين'), flex: 2, bold: true, center: true),
                                        _PreviewCell(strings.t('Credit', 'سداد'), flex: 2, bold: true, center: true),
                                        _PreviewCell(strings.t('Balance After', 'الرصيد بعدها'), flex: 3, bold: true, center: true),
                                      ],
                                    ),
                                    // Opening Balance
                                    _PreviewRow(
                                      cells: [
                                        _PreviewCell(
                                          strings.t('Opening Balance', 'رصيد أول المدة'),
                                          flex: 8,
                                          bold: true,
                                        ),
                                        const _PreviewCell('—', flex: 2, center: true),
                                        const _PreviewCell('—', flex: 2, center: true),
                                        _PreviewCell(
                                          _fmtMoney(data.openingBalance, currencyLabel),
                                          flex: 3,
                                          bold: true,
                                          center: true,
                                        ),
                                      ],
                                    ),
                                    // Transactions + Inline Photos
                                    for (final entry in data.entries) ...[
                                      _PreviewRow(
                                        cells: [
                                          _PreviewCell(_fmtDateTime(entry.createdAt), flex: 3),
                                          _PreviewCell(entry.description, flex: 5),
                                          _PreviewCell(
                                            entry.debit > 0
                                                ? _fmtMoney(entry.debit, currencyLabel)
                                                : '—',
                                            flex: 2,
                                            center: true,
                                          ),
                                          _PreviewCell(
                                            entry.credit > 0
                                                ? _fmtMoney(entry.credit, currencyLabel)
                                                : '—',
                                            flex: 2,
                                            center: true,
                                            color: entry.credit > 0
                                                ? const Color(0xFF15803D)
                                                : null,
                                          ),
                                          _PreviewCell(
                                            _fmtMoney(entry.balanceAfter, currencyLabel),
                                            flex: 3,
                                            bold: true,
                                            center: true,
                                          ),
                                        ],
                                      ),
                                      if (entry.photoBytes != null &&
                                          entry.photoBytes!.isNotEmpty)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 10,
                                            horizontal: 14,
                                          ),
                                          decoration: const BoxDecoration(
                                            border: Border(
                                              left: BorderSide(color: Color(0xFFD1D5DB)),
                                              right: BorderSide(color: Color(0xFFD1D5DB)),
                                              bottom: BorderSide(color: Color(0xFFD1D5DB)),
                                            ),
                                          ),
                                          child: Center(
                                            child: ConstrainedBox(
                                              constraints: const BoxConstraints(
                                                maxHeight: 240,
                                                maxWidth: 420,
                                              ),
                                              child: Image.memory(
                                                entry.photoBytes!,
                                                fit: BoxFit.contain,
                                              ),
                                            ),
                                          ),
                                        ),
                                    ],
                                    // Totals Row
                                    _PreviewRow(
                                      background: const Color(0xFFF9FAFB),
                                      cells: [
                                        _PreviewCell(
                                          strings.t('Total', 'الإجمالي'),
                                          flex: 8,
                                          bold: true,
                                        ),
                                        _PreviewCell(
                                          _fmtMoney(data.totalDebit, currencyLabel),
                                          flex: 2,
                                          bold: true,
                                          center: true,
                                        ),
                                        _PreviewCell(
                                          _fmtMoney(data.totalCredit, currencyLabel),
                                          flex: 2,
                                          bold: true,
                                          center: true,
                                        ),
                                        const _PreviewCell('', flex: 3),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),

                            // Footer: Closing Balance Pill & Signature
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF3F4F6),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    '${strings.t('Closing Balance', 'رصيد آخر المدة')}: ${_fmtMoney(data.closingBalance, currencyLabel)}',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF111827),
                                    ),
                                  ),
                                ),
                                Container(
                                  width: 150,
                                  padding: const EdgeInsets.only(top: 16),
                                  decoration: const BoxDecoration(
                                    border: Border(
                                      top: BorderSide(color: Color(0xFF6B7280)),
                                    ),
                                  ),
                                  child: Center(
                                    child: Text(
                                      strings.t('Signature', 'التوقيع'),
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: Color(0xFF4B5563),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PreviewRow extends StatelessWidget {
  final List<Widget> cells;
  final Color? background;
  final bool topBorder;

  const _PreviewRow({
    required this.cells,
    this.background,
    this.topBorder = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: background,
        border: Border(
          top: topBorder
              ? const BorderSide(color: Color(0xFFD1D5DB))
              : BorderSide.none,
          left: const BorderSide(color: Color(0xFFD1D5DB)),
          right: const BorderSide(color: Color(0xFFD1D5DB)),
          bottom: const BorderSide(color: Color(0xFFD1D5DB)),
        ),
      ),
      child: Row(children: cells),
    );
  }
}

class _PreviewCell extends StatelessWidget {
  final String text;
  final int flex;
  final bool bold;
  final bool center;
  final Color? color;

  const _PreviewCell(
    this.text, {
    required this.flex,
    this.bold = false,
    this.center = false,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      flex: flex,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
        child: Text(
          text,
          textAlign: center ? TextAlign.center : TextAlign.start,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
            color: color ?? const Color(0xFF111827),
          ),
        ),
      ),
    );
  }
}
