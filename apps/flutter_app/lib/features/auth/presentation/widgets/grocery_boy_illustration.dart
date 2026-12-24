import 'package:flutter/material.dart';
import 'grocery_login_theme.dart';

/// Transparent 3D cartoon grocery boy illustration positioned on the upper-right
/// overlapping the turquoise wave and white canvas, complete with a soft ground shadow.
class GroceryBoyIllustration extends StatelessWidget {
  final double height;
  final bool isRtl;

  const GroceryBoyIllustration({
    super.key,
    this.height = 300,
    this.isRtl = false,
  });

  @override
  Widget build(BuildContext context) {
    Widget art = SizedBox(
      height: height,
      child: Stack(
        alignment: Alignment.bottomCenter,
        clipBehavior: Clip.none,
        children: [
          // Soft wide elliptical radial shadow beneath both sneakers
          Positioned(
            bottom: 0,
            child: Transform(
              transform: Matrix4.diagonal3Values(2.4, 0.42, 1.0),
              alignment: Alignment.center,
              child: Container(
                width: height * 0.16,
                height: height * 0.14,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      Colors.black.withValues(alpha: 0.16),
                      Colors.black.withValues(alpha: 0.05),
                      Colors.transparent,
                    ],
                    stops: const [0.0, 0.55, 1.0],
                  ),
                ),
              ),
            ),
          ),
          Image.asset(
            'assets/images/grocery_boy.png',
            height: height,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.high,
            errorBuilder: (_, __, ___) => SizedBox(
              height: height,
              width: height * 0.43,
              child: const Center(
                child: Icon(
                  Icons.shopping_basket_outlined,
                  size: 48,
                  color: GroceryLoginColors.primaryTeal,
                ),
              ),
            ),
          ),
        ],
      ),
    );

    if (isRtl) {
      art = Transform.flip(flipX: true, child: art);
    }
    return art;
  }
}
