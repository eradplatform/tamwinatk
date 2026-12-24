import 'package:flutter/material.dart';
import '../design_system/design_system.dart';
import '../l10n/erp_strings.dart';

/// Fallback barcode scanner dialog for non-web/test environments allowing manual entry.
Future<String?> showPlatformBarcodeScanner(BuildContext context) async {
  final strings = ErpStrings.of(context);
  final ctrl = TextEditingController();
  return showErpDialog<String>(
    context: context,
    title: strings.t('Scan Barcode with Camera', 'مسح الباركود بالكاميرا'),
    maxWidth: 380,
    builder: (ctx) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          strings.t(
            'Camera scanning is available in the mobile/web browser. You can enter a barcode below:',
            'مسح الكاميرا متاح عبر متصفح الجوال/الويب. يمكنك إدخال الباركود يدوياً أدناه:',
          ),
          style: ErpTypography.caption(ctx),
        ),
        const SizedBox(height: ErpSpacing.sm),
        ErpTextField(
          label: strings.t('Barcode', 'الباركود'),
          controller: ctrl,
          autofocus: true,
          prefixIcon: Icons.qr_code_scanner_rounded,
          onSubmitted: (v) {
            if (v.trim().isNotEmpty) Navigator.of(ctx).pop(v.trim());
          },
        ),
        const SizedBox(height: ErpSpacing.md),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            ErpButton(
              label: strings.t('Cancel', 'إلغاء'),
              variant: ErpButtonVariant.secondary,
              onPressed: () => Navigator.of(ctx).pop(),
            ),
            const SizedBox(width: ErpSpacing.xs),
            ErpButton(
              label: strings.t('Confirm', 'تأكيد'),
              onPressed: () {
                final v = ctrl.text.trim();
                Navigator.of(ctx).pop(v.isEmpty ? null : v);
              },
            ),
          ],
        ),
      ],
    ),
  );
}
