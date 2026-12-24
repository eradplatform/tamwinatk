import 'package:flutter/material.dart';
import '../erp_tokens.dart';
import 'erp_button.dart';

/// Bordered enterprise modal container with structured header, scrollable body, and footer actions.
class ErpDialog extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget child;
  final List<Widget>? actions;
  final double maxWidth;

  const ErpDialog({
    super.key,
    required this.title,
    this.subtitle,
    required this.child,
    this.actions,
    this.maxWidth = 480,
  });

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(ErpSpacing.md),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Container(
          decoration: BoxDecoration(
            color: ErpColors.surface(context),
            borderRadius: BorderRadius.circular(ErpRadius.lg),
            border: Border.all(color: ErpColors.border(context)),
            boxShadow: ErpShadows.modal(context),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  ErpSpacing.md,
                  ErpSpacing.sm,
                  ErpSpacing.xs,
                  ErpSpacing.sm,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title, style: ErpTypography.h2(context)),
                          if (subtitle != null) ...[
                            const SizedBox(height: 2),
                            Text(subtitle!, style: ErpTypography.caption(context)),
                          ],
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, size: 18),
                      tooltip: 'Close',
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: ErpColors.border(context)),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(ErpSpacing.md),
                  child: child,
                ),
              ),
              if (actions != null && actions!.isNotEmpty) ...[
                Divider(height: 1, color: ErpColors.border(context)),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: ErpSpacing.md,
                    vertical: ErpSpacing.sm,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      for (int i = 0; i < actions!.length; i++) ...[
                        if (i > 0) const SizedBox(width: ErpSpacing.xs),
                        actions![i],
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Presents an [ErpDialog] modal.
Future<T?> showErpDialog<T>({
  required BuildContext context,
  required String title,
  String? subtitle,
  required WidgetBuilder builder,
  List<Widget> Function(BuildContext dialogContext)? actionsBuilder,
  double maxWidth = 480,
}) {
  return showDialog<T>(
    context: context,
    builder: (dialogCtx) => ErpDialog(
      title: title,
      subtitle: subtitle,
      maxWidth: maxWidth,
      actions: actionsBuilder?.call(dialogCtx),
      child: builder(dialogCtx),
    ),
  );
}

/// Presents a crisp confirmation modal returning `true` when confirmed or `false` when cancelled.
Future<bool> showErpConfirmDialog({
  required BuildContext context,
  required String title,
  required String message,
  String confirmLabel = 'Confirm',
  String cancelLabel = 'Cancel',
  bool isDanger = false,
}) async {
  final result = await showErpDialog<bool>(
    context: context,
    title: title,
    maxWidth: 420,
    builder: (ctx) => Text(message, style: ErpTypography.body(ctx)),
    actionsBuilder: (ctx) => [
      ErpButton(
        label: cancelLabel,
        variant: ErpButtonVariant.secondary,
        onPressed: () => Navigator.of(ctx).pop(false),
      ),
      ErpButton(
        label: confirmLabel,
        variant: isDanger ? ErpButtonVariant.danger : ErpButtonVariant.primary,
        onPressed: () => Navigator.of(ctx).pop(true),
      ),
    ],
  );
  return result ?? false;
}
