import 'package:flutter/material.dart';
import '../erp_tokens.dart';
import 'erp_button.dart';
import 'erp_card.dart';

/// Shared loading placeholder state for ERP screens and analytics panels.
class ErpLoadingState extends StatelessWidget {
  final String? message;
  const ErpLoadingState({super.key, this.message});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(ErpSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            ),
            if (message != null) ...[
              const SizedBox(height: ErpSpacing.sm),
              Text(message!, style: ErpTypography.caption(context)),
            ],
          ],
        ),
      ),
    );
  }
}

/// Shared empty state view with icon, message, and optional action button.
class ErpEmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? action;

  const ErpEmptyState({
    super.key,
    this.icon = Icons.inbox_outlined,
    required this.title,
    this.subtitle,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(ErpSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: ErpColors.surfaceSubtle(context),
                borderRadius: BorderRadius.circular(ErpRadius.lg),
              ),
              child: Icon(icon, size: 24, color: ErpColors.textMuted(context)),
            ),
            const SizedBox(height: ErpSpacing.sm),
            Text(title, style: ErpTypography.h3(context), textAlign: TextAlign.center),
            if (subtitle != null) ...[
              const SizedBox(height: 4),
              Text(subtitle!, style: ErpTypography.caption(context), textAlign: TextAlign.center),
            ],
            if (action != null) ...[
              const SizedBox(height: ErpSpacing.md),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}

/// Shared error state view with retry button.
class ErpErrorState extends StatelessWidget {
  final String title;
  final String message;
  final VoidCallback? onRetry;
  final String retryLabel;

  const ErpErrorState({
    super.key,
    required this.title,
    required this.message,
    this.onRetry,
    this.retryLabel = 'Retry',
  });

  @override
  Widget build(BuildContext context) {
    return ErpCard(
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: ErpColors.dangerSoftLight,
              borderRadius: BorderRadius.circular(ErpRadius.md),
            ),
            child: const Icon(Icons.error_outline, color: ErpColors.danger, size: 20),
          ),
          const SizedBox(width: ErpSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, style: ErpTypography.h3(context)),
                const SizedBox(height: 2),
                Text(message, style: ErpTypography.caption(context)),
              ],
            ),
          ),
          if (onRetry != null) ...[
            const SizedBox(width: ErpSpacing.sm),
            ErpButton(
              label: retryLabel,
              variant: ErpButtonVariant.secondary,
              icon: Icons.refresh,
              onPressed: onRetry,
            ),
          ],
        ],
      ),
    );
  }
}
