import 'package:flutter/material.dart';
import '../erp_tokens.dart';

/// RTL/LTR-aware slide-over side drawer panel for inspectors, notifications, and detail forms.
class ErpSideDrawer extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget child;
  final Widget? footer;
  final double width;

  const ErpSideDrawer({
    super.key,
    required this.title,
    this.subtitle,
    required this.child,
    this.footer,
    this.width = 420,
  });

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final resolvedWidth = screenWidth < width ? screenWidth * 0.92 : width;

    return Material(
      color: Colors.transparent,
      child: Container(
        width: resolvedWidth,
        height: double.infinity,
        decoration: BoxDecoration(
          color: ErpColors.surface(context),
          border: BorderDirectional(
            start: BorderSide(color: ErpColors.border(context)),
          ),
          boxShadow: ErpShadows.modal(context),
        ),
        child: SafeArea(
          child: Column(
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
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(ErpSpacing.md),
                  child: child,
                ),
              ),
              if (footer != null) ...[
                Divider(height: 1, color: ErpColors.border(context)),
                Padding(
                  padding: const EdgeInsets.all(ErpSpacing.md),
                  child: footer!,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Opens an RTL/LTR-aware [ErpSideDrawer] sliding smoothly from the directional end edge.
Future<T?> showErpSideDrawer<T>({
  required BuildContext context,
  required String title,
  String? subtitle,
  required WidgetBuilder builder,
  Widget? footer,
  double width = 420,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Colors.black.withValues(alpha: 0.35),
    transitionDuration: const Duration(milliseconds: 200),
    pageBuilder: (dialogCtx, _, __) => Align(
      alignment: AlignmentDirectional.centerEnd,
      child: ErpSideDrawer(
        title: title,
        subtitle: subtitle,
        footer: footer,
        width: width,
        child: builder(dialogCtx),
      ),
    ),
    transitionBuilder: (ctx, animation, _, child) {
      final isRtl = Directionality.of(ctx) == TextDirection.rtl;
      final beginOffset = Offset(isRtl ? -1.0 : 1.0, 0.0);
      return SlideTransition(
        position: Tween<Offset>(begin: beginOffset, end: Offset.zero).animate(
          CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
        ),
        child: child,
      );
    },
  );
}
