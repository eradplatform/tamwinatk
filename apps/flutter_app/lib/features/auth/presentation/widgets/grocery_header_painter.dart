import 'package:flutter/material.dart';
import 'grocery_login_theme.dart';

/// CustomPainter rendering the organic turquoise header wave matching the
/// 350x818 Grocery Store reference layout, with automatic horizontal mirroring for RTL.
class GroceryHeaderPainter extends CustomPainter {
  final Color color;
  final bool isRtl;

  const GroceryHeaderPainter({
    this.color = GroceryLoginColors.primaryTeal,
    this.isRtl = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    if (isRtl) {
      canvas.save();
      canvas.translate(w, 0);
      canvas.scale(-1, 1);
    }

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    // Reference header canvas is ~350 wide x 330 high inside an 818px tall screen (~40.3% height).
    // Coordinates are expressed proportionally so the wave scales seamlessly across mobile/tablet/panel sizes.
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(w, 0)
      ..lineTo(w, h * 0.735)
      // Broad smooth valley sweeping beneath the boy's waist/basket on the right
      ..cubicTo(
        w * 0.90,
        h * 0.895,
        w * 0.76,
        h * 0.905,
        w * 0.64,
        h * 0.765,
      )
      // Prominent organic white arch rising between the circular logo and the boy
      ..cubicTo(
        w * 0.53,
        h * 0.630,
        w * 0.43,
        h * 0.515,
        w * 0.28,
        h * 0.610,
      )
      // Smooth wave descending slightly behind the circular Grocery Store logo
      ..cubicTo(
        w * 0.17,
        h * 0.680,
        w * 0.07,
        h * 0.695,
        0,
        h * 0.655,
      )
      ..close();

    canvas.drawPath(path, paint);

    if (isRtl) {
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant GroceryHeaderPainter oldDelegate) {
    return oldDelegate.color != color || oldDelegate.isRtl != isRtl;
  }
}

/// CustomPainter rendering the vertical organic turquoise-to-white S-wave along
/// the inner edge of the hero pane on landscape mobile and desktop/web split layouts.
class GrocerySplitWavePainter extends CustomPainter {
  final Color color;
  final bool isRtl;

  const GrocerySplitWavePainter({
    this.color = GroceryLoginColors.primaryTeal,
    this.isRtl = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    if (isRtl) {
      canvas.save();
      canvas.translate(w, 0);
      canvas.scale(-1, 1);
    }

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(w * 0.86, 0)
      // Gentle convex teal bulge near upper hero area behind boy's upper body
      ..cubicTo(
        w * 0.99,
        h * 0.20,
        w * 0.98,
        h * 0.42,
        w * 0.82,
        h * 0.60,
      )
      // Smooth S-curve sweeping inward toward bottom edge, leaving a clean white pocket for sneakers/basket
      ..cubicTo(
        w * 0.68,
        h * 0.76,
        w * 0.72,
        h * 0.90,
        w * 0.86,
        h,
      )
      ..lineTo(0, h)
      ..close();

    canvas.drawPath(path, paint);

    if (isRtl) {
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant GrocerySplitWavePainter oldDelegate) {
    return oldDelegate.color != color || oldDelegate.isRtl != isRtl;
  }
}
