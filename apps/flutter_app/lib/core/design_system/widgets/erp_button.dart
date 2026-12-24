import 'package:flutter/material.dart';
import '../erp_tokens.dart';

/// Button visual hierarchy variants.
enum ErpButtonVariant { primary, secondary, ghost, danger }

/// Tactile enterprise button with crisp 38px height, icon support, and loading state.
class ErpButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final ErpButtonVariant variant;
  final IconData? icon;
  final bool isLoading;

  const ErpButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = ErpButtonVariant.primary,
    this.icon,
    this.isLoading = false,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveOnPressed = isLoading ? null : onPressed;
    final child = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (isLoading) ...[
          const SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 8),
        ] else if (icon != null) ...[
          Icon(icon, size: 16),
          const SizedBox(width: 6),
        ],
        Text(
          label,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
      ],
    );

    final rt = ErpThemeRuntime.of(context);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(ErpRadius.controlOf(context)),
    );
    final minSize = Size(0, (38 * rt.densityScale).clamp(32.0, 44.0));
    final padding = EdgeInsets.symmetric(
      horizontal: (15 * rt.densityScale).clamp(11.0, 20.0),
      vertical: 8,
    );

    return switch (variant) {
      ErpButtonVariant.primary => FilledButton(
          onPressed: effectiveOnPressed,
          style: FilledButton.styleFrom(
            backgroundColor: rt.primaryColor,
            foregroundColor: Colors.white,
            minimumSize: minSize,
            padding: padding,
            elevation: 0,
            shape: shape,
          ),
          child: child,
        ),
      ErpButtonVariant.secondary => OutlinedButton(
          onPressed: effectiveOnPressed,
          style: OutlinedButton.styleFrom(
            backgroundColor: ErpColors.surface(context),
            foregroundColor: ErpColors.textPrimary(context),
            side: BorderSide(color: ErpColors.border(context)),
            minimumSize: minSize,
            padding: padding,
            shape: shape,
          ),
          child: child,
        ),
      ErpButtonVariant.ghost => TextButton(
          onPressed: effectiveOnPressed,
          style: TextButton.styleFrom(
            foregroundColor: ErpColors.textSecondary(context),
            minimumSize: minSize,
            padding: padding,
            shape: shape,
          ),
          child: child,
        ),
      ErpButtonVariant.danger => FilledButton(
          onPressed: effectiveOnPressed,
          style: FilledButton.styleFrom(
            backgroundColor: ErpColors.danger,
            foregroundColor: Colors.white,
            minimumSize: minSize,
            padding: padding,
            elevation: 0,
            shape: shape,
          ),
          child: child,
        ),
    };
  }
}
