import 'package:flutter/material.dart';
import '../erp_tokens.dart';

/// Shared enterprise card surface with subtle border, layered ambient elevation, and smooth hover.
class ErpCard extends StatefulWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final Color? backgroundColor;
  final VoidCallback? onTap;

  const ErpCard({
    super.key,
    required this.child,
    this.padding,
    this.backgroundColor,
    this.onTap,
  });

  @override
  State<ErpCard> createState() => _ErpCardState();
}

class _ErpCardState extends State<ErpCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final rt = ErpThemeRuntime.of(context);
    final isInteractive = widget.onTap != null;
    final card = AnimatedContainer(
      duration: rt.enableAnimations ? const Duration(milliseconds: 170) : Duration.zero,
      curve: Curves.easeOutCubic,
      transform: Matrix4.translationValues(
        0,
        (_hovered && isInteractive && rt.enableAnimations) ? -2.5 : 0,
        0,
      ),
      padding: widget.padding ?? EdgeInsets.all(ErpSpacing.md * rt.densityScale),
      decoration: BoxDecoration(
        color: widget.backgroundColor ?? ErpColors.surface(context),
        borderRadius: BorderRadius.circular(rt.cardRadius),
        border: Border.all(
          color: (_hovered && isInteractive)
              ? rt.primaryColor.withValues(alpha: 0.45)
              : ErpColors.border(context),
        ),
        boxShadow: !rt.enableShadows
            ? const []
            : ((_hovered && isInteractive)
                ? ErpShadows.popover(context)
                : ErpShadows.card(context)),
      ),
      child: widget.child,
    );

    if (!isInteractive) return card;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: card,
      ),
    );
  }
}

/// Consistent section header used inside cards and analytical panels.
class ErpSectionHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? trailing;

  const ErpSectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final headerText = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: ErpTypography.h2(context)),
        if (subtitle != null) ...[
          const SizedBox(height: 2),
          Text(subtitle!, style: ErpTypography.caption(context)),
        ],
      ],
    );

    if (trailing == null) return headerText;

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 600) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              headerText,
              const SizedBox(height: ErpSpacing.xs),
              trailing!,
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: headerText),
            const SizedBox(width: ErpSpacing.sm),
            trailing!,
          ],
        );
      },
    );
  }
}
