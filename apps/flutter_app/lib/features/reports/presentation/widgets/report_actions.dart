import 'package:flutter/material.dart';
import '../../../../core/design_system/design_system.dart';
import '../../../../core/l10n/erp_strings.dart';

/// Reusable toolbar action bar displaying Export Excel (.xlsx) as the recommended
/// spreadsheet option alongside Download PDF, Export CSV, and Print Report.
class ReportActions extends StatelessWidget {
  final bool isBusy;
  final VoidCallback onDownloadPdf;
  final VoidCallback onExportExcel;
  final VoidCallback onExportCsv;
  final VoidCallback onPrintReport;

  const ReportActions({
    super.key,
    required this.isBusy,
    required this.onDownloadPdf,
    required this.onExportExcel,
    required this.onExportCsv,
    required this.onPrintReport,
  });

  @override
  Widget build(BuildContext context) {
    final strings = ErpStrings.of(context);
    return Wrap(
      spacing: ErpSpacing.xs,
      runSpacing: ErpSpacing.xs,
      children: [
        ErpButton(
          label: strings.t('Export Excel (.xlsx)', 'تصدير Excel (.xlsx)'),
          icon: Icons.grid_on_outlined,
          isLoading: isBusy,
          onPressed: isBusy ? null : onExportExcel,
        ),
        ErpButton(
          label: strings.t('Download PDF', 'تحميل PDF'),
          icon: Icons.picture_as_pdf_outlined,
          variant: ErpButtonVariant.secondary,
          onPressed: isBusy ? null : onDownloadPdf,
        ),
        ErpButton(
          label: strings.t('Export CSV', 'تصدير CSV'),
          icon: Icons.table_view_outlined,
          variant: ErpButtonVariant.secondary,
          onPressed: isBusy ? null : onExportCsv,
        ),
        ErpButton(
          label: strings.t('Print Report', 'طباعة التقرير'),
          icon: Icons.print_outlined,
          variant: ErpButtonVariant.secondary,
          onPressed: isBusy ? null : onPrintReport,
        ),
      ],
    );
  }
}
