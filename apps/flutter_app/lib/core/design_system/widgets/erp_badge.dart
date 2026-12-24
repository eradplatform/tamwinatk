import 'package:flutter/material.dart';
import '../erp_tokens.dart';

/// Semantic color tone for status and metric delta badges.
enum ErpBadgeTone { success, warning, danger, info, neutral, primary }

/// Crisp status/delta pill badge with tinted fill and subtle semantic hairline border.
class ErpBadge extends StatelessWidget {
  final String label;
  final ErpBadgeTone tone;
  final IconData? icon;

  const ErpBadge({
    super.key,
    required this.label,
    this.tone = ErpBadgeTone.neutral,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final (Color fg, Color bg) = switch (tone) {
      ErpBadgeTone.success => (
          ErpColors.success,
          isDark ? ErpColors.successSoftDark : ErpColors.successSoftLight,
        ),
      ErpBadgeTone.warning => (
          ErpColors.warning,
          isDark ? ErpColors.warningSoftDark : ErpColors.warningSoftLight,
        ),
      ErpBadgeTone.danger => (
          ErpColors.danger,
          isDark ? ErpColors.dangerSoftDark : ErpColors.dangerSoftLight,
        ),
      ErpBadgeTone.info => (
          ErpColors.info,
          isDark ? ErpColors.infoSoftDark : ErpColors.infoSoftLight,
        ),
      ErpBadgeTone.primary => (
          isDark ? ErpColors.primaryLightOf(context) : ErpColors.primaryDarkOf(context),
          ErpColors.primaryOf(context).withValues(alpha: isDark ? 0.22 : 0.12),
        ),
      ErpBadgeTone.neutral => (
          ErpColors.textSecondary(context),
          ErpColors.surfaceSubtle(context),
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(ErpRadius.pill),
        border: Border.all(
          color: tone == ErpBadgeTone.neutral
              ? ErpColors.border(context)
              : fg.withValues(alpha: 0.25),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 11, color: fg),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: fg,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
