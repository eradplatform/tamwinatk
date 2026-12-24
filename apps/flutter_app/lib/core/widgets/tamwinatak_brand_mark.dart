import 'package:flutter/material.dart';

/// Vector-drawn Tamwinatak shopping cart mark with fresh-green produce accent,
/// supporting light/dark surfaces, badge mode, and full wordmark + tagline mode.
class TamwinatakBrandMark extends StatelessWidget {
  final double size;
  final bool showWordmark;
  final bool showTagline;
  final bool onDarkBackground;
  final bool showBadge;

  const TamwinatakBrandMark({
    super.key,
    this.size = 40,
    this.showWordmark = false,
    this.showTagline = false,
    this.onDarkBackground = false,
    this.showBadge = true,
  });

  const TamwinatakBrandMark.symbol({
    super.key,
    this.size = 34,
    this.onDarkBackground = false,
    this.showBadge = true,
  })  : showWordmark = false,
        showTagline = false;

  @override
  Widget build(BuildContext context) {
    final isDark = onDarkBackground || Theme.of(context).brightness == Brightness.dark;
    final symbol = showBadge
        ? Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF0D9488), Color(0xFF14B8A6)],
              ),
              borderRadius: BorderRadius.circular(size * 0.24),
            ),
            padding: EdgeInsets.all(size * 0.14),
            child: const CustomPaint(
              painter: _TamwinatakCartPainter(
                cartColor: Colors.white,
                greenColor: Color(0xFF4ADE80),
                innerColor: Color(0xFF0D9488),
              ),
            ),
          )
        : SizedBox(
            width: size,
            height: size,
            child: CustomPaint(
              painter: _TamwinatakCartPainter(
                cartColor: isDark ? Colors.white : const Color(0xFF0D9488),
                greenColor: const Color(0xFF22C55E),
                innerColor: isDark ? const Color(0xFF0D9488) : Colors.white,
              ),
            ),
          );

    if (!showWordmark) return symbol;

    final titleColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final taglineColor = isDark ? const Color(0xFF5EEAD4) : const Color(0xFF0D9488);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        symbol,
        SizedBox(width: size * 0.25),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'تمويناتك',
              style: TextStyle(
                color: titleColor,
                fontSize: size * 0.44,
                fontWeight: FontWeight.w800,
                height: 1.1,
              ),
            ),
            if (showTagline)
              Text(
                'كل احتياجاتك .. في مكان واحد',
                style: TextStyle(
                  color: taglineColor,
                  fontSize: size * 0.22,
                  fontWeight: FontWeight.w600,
                  height: 1.25,
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _TamwinatakCartPainter extends CustomPainter {
  final Color cartColor;
  final Color greenColor;
  final Color innerColor;

  const _TamwinatakCartPainter({
    required this.cartColor,
    required this.greenColor,
    required this.innerColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 100.0;
    Offset p(double x, double y) => Offset(x * s, y * s);

    // Fresh green leaf accent
    final leafPaint = Paint()..color = greenColor..style = PaintingStyle.fill;
    final leafPath = Path()
      ..moveTo(42 * s, 40 * s)
      ..cubicTo(34 * s, 22 * s, 44 * s, 10 * s, 56 * s, 14 * s)
      ..cubicTo(64 * s, 18 * s, 60 * s, 32 * s, 48 * s, 40 * s)
      ..close();
    canvas.drawPath(leafPath, leafPaint);
    canvas.drawCircle(p(63, 27), 7 * s, leafPaint);

    // Basket body
    final cartFill = Paint()..color = cartColor..style = PaintingStyle.fill;
    final basket = Path()
      ..moveTo(27 * s, 38 * s)
      ..lineTo(84 * s, 38 * s)
      ..lineTo(75 * s, 62 * s)
      ..lineTo(35 * s, 62 * s)
      ..close();
    canvas.drawPath(basket, cartFill);

    // Handle & frame
    final stroke = Paint()
      ..color = cartColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6 * s
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawLine(p(14, 24), p(25, 24), stroke);
    canvas.drawLine(p(25, 24), p(35, 62), stroke);
    canvas.drawLine(p(35, 69), p(75, 69), stroke);
    canvas.drawPath(basket, stroke);

    // Inner basket ribs
    final rib = Paint()
      ..color = innerColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3 * s
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(p(42, 44), p(45, 56), rib);
    canvas.drawLine(p(54, 44), p(54, 56), rib);
    canvas.drawLine(p(66, 44), p(63, 56), rib);

    // Wheels
    canvas.drawCircle(p(39, 80), 6.5 * s, cartFill);
    canvas.drawCircle(p(69, 80), 6.5 * s, cartFill);
    canvas.drawCircle(p(39, 80), 2.4 * s, leafPaint);
    canvas.drawCircle(p(69, 80), 2.4 * s, leafPaint);
  }

  @override
  bool shouldRepaint(covariant _TamwinatakCartPainter oldDelegate) =>
      cartColor != oldDelegate.cartColor ||
      greenColor != oldDelegate.greenColor ||
      innerColor != oldDelegate.innerColor;
}
