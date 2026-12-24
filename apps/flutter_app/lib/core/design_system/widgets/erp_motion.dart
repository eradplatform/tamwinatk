import 'package:flutter/material.dart';
import '../erp_tokens.dart';

/// Smooth, test-safe staggered entrance animation combining opacity fade and subtle upward slide.
/// Uses a single finite [TweenAnimationBuilder] with an [Interval] curve so it always settles
/// cleanly with zero dangling timers, and respects [ErpThemeRuntime.enableAnimations].
class ErpFadeSlideIn extends StatelessWidget {
  final Widget child;
  final Duration duration;
  final double delayFactor;
  final double slideOffsetY;

  const ErpFadeSlideIn({
    super.key,
    required this.child,
    this.duration = const Duration(milliseconds: 120),
    this.delayFactor = 0.0,
    this.slideOffsetY = 8.0,
  });

  @override
  Widget build(BuildContext context) {
    if (!ErpThemeRuntime.of(context).enableAnimations) return child;
    final start = delayFactor.clamp(0.0, 0.65);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: duration,
      curve: Interval(start, 1.0, curve: Curves.easeOutCubic),
      builder: (context, value, child) {
        return Opacity(
          opacity: value,
          child: Transform.translate(
            offset: Offset(0, slideOffsetY * (1.0 - value)),
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}

/// Subtle desktop/web hover micro-interaction that lifts the child smoothly along Y
/// with GPU-accelerated [AnimatedContainer] translation.
class ErpHoverLift extends StatefulWidget {
  final Widget child;
  final double liftY;
  final Duration duration;

  const ErpHoverLift({
    super.key,
    required this.child,
    this.liftY = -2.0,
    this.duration = const Duration(milliseconds: 90),
  });

  @override
  State<ErpHoverLift> createState() => _ErpHoverLiftState();
}

class _ErpHoverLiftState extends State<ErpHoverLift> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final enabled = ErpThemeRuntime.of(context).enableAnimations;
    if (!enabled) return widget.child;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: widget.duration,
        curve: Curves.easeOutCubic,
        transform: Matrix4.translationValues(0, _hovered ? widget.liftY : 0, 0),
        child: widget.child,
      ),
    );
  }
}
