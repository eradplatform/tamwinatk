import 'package:flutter/material.dart';
import '../../../../core/widgets/tamwinatak_brand_mark.dart';
import 'grocery_login_theme.dart';

/// Circular white store badge with Tamwinatak vector cart mark and editable Arabic wordmark,
/// overlapping the organic boundary between the turquoise header wave and white canvas.
class GroceryLogo extends StatelessWidget {
  final double size;
  final bool isArabic;

  const GroceryLogo({
    super.key,
    this.size = 98,
    this.isArabic = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: GroceryLoginColors.white,
        shape: BoxShape.circle,
        border: Border.all(
          color: GroceryLoginColors.primaryTeal,
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: GroceryLoginColors.primaryTeal.withValues(alpha: 0.16),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TamwinatakBrandMark.symbol(
            size: size * 0.42,
            showBadge: false,
            onDarkBackground: false,
          ),
          SizedBox(height: size * 0.03),
          Text(
            'تمويناتك',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: GroceryLoginColors.secondaryTeal,
              fontSize: size * 0.16,
              fontWeight: FontWeight.w800,
              height: 1.1,
            ),
          ),
        ],
      ),
    );
  }
}
