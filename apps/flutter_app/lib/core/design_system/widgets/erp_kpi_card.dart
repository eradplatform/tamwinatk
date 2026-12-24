import 'package:flutter/material.dart';
import '../erp_tokens.dart';
import 'erp_badge.dart';
import 'erp_card.dart';
import 'erp_motion.dart';

/// Flagship enterprise KPI card with subtle top accent bar, tinted icon well,
/// bold tabular metric value, hover lift, and semantic trend badge.
class ErpKpiCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color? iconColor;
  final String? deltaText;
  final ErpBadgeTone deltaTone;
  final String? subtitle;
  final VoidCallback? onTap;

  const ErpKpiCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.iconColor,
    this.deltaText,
    this.deltaTone = ErpBadgeTone.neutral,
    this.subtitle,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final rt = ErpThemeRuntime.of(context);
    final accent = iconColor ?? rt.primaryColor;
    return ErpHoverLift(
      liftY: -3.0,
      child: ErpCard(
        onTap: onTap,
        padding: EdgeInsets.zero,
        child: ClipRRect(
          borderRadius: BorderRadius.circular((rt.cardRadius - 1).clamp(2.0, 24.0)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                height: 3,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [accent, accent.withValues(alpha: 0.35)],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(ErpSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(ErpRadius.md),
                            border: Border.all(color: accent.withValues(alpha: 0.22)),
                          ),
                          child: Icon(icon, size: 17, color: accent),
                        ),
                        const SizedBox(width: ErpSpacing.xs),
                        Expanded(
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: ErpTypography.caption(context)
                                .copyWith(fontWeight: FontWeight.w600),
                          ),
                        ),
                        if (deltaText != null) ErpBadge(label: deltaText!, tone: deltaTone),
                      ],
                    ),
                    const SizedBox(height: ErpSpacing.sm),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(value, style: ErpTypography.metricValue(context)),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: ErpTypography.caption(context),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
