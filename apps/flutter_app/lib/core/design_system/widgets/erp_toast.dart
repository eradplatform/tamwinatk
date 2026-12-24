import 'package:flutter/material.dart';
import '../erp_tokens.dart';
import 'erp_badge.dart';

/// Displays crisp floating enterprise toast notifications styled with semantic status tokens.
class ErpToast {
  ErpToast._();

  static void show(
    BuildContext context,
    String message, {
    ErpBadgeTone tone = ErpBadgeTone.info,
    Duration duration = const Duration(seconds: 3),
  }) {
    final (IconData icon, Color accent) = switch (tone) {
      ErpBadgeTone.success => (Icons.check_circle_outline, ErpColors.success),
      ErpBadgeTone.warning => (Icons.warning_amber_rounded, ErpColors.warning),
      ErpBadgeTone.danger => (Icons.error_outline, ErpColors.danger),
      ErpBadgeTone.primary => (Icons.info_outline, ErpColors.primary),
      ErpBadgeTone.info => (Icons.info_outline, ErpColors.info),
      ErpBadgeTone.neutral => (Icons.notifications_none, ErpColors.textSecondary(context)),
    };

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          duration: duration,
          elevation: 0,
          backgroundColor: ErpColors.surface(context),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(ErpRadius.md),
            side: BorderSide(color: accent.withValues(alpha: 0.45)),
          ),
          content: Row(
            children: [
              Icon(icon, size: 18, color: accent),
              const SizedBox(width: ErpSpacing.xs),
              Expanded(
                child: Text(
                  message,
                  style: ErpTypography.body(context),
                ),
              ),
            ],
          ),
        ),
      );
  }
}
