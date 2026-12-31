import 'package:flutter/material.dart';

/// Tamwinatak brand mark displaying the glossy 3D shopping cart app icon
/// (`assets/branding/app_icon_new.png`) with optional wordmark and tagline.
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
    final isDark =
        onDarkBackground || Theme.of(context).brightness == Brightness.dark;

    final symbol = SizedBox(
      width: size,
      height: size,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(size * 0.22),
        child: Image.asset(
          'assets/branding/app_icon_new.png',
          width: size,
          height: size,
          fit: BoxFit.cover,
          filterQuality: FilterQuality.high,
          errorBuilder: (_, __, ___) => Container(
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF009688), Color(0xFF16A34A)],
              ),
              borderRadius: BorderRadius.circular(size * 0.22),
            ),
            alignment: Alignment.center,
            child: Icon(
              Icons.shopping_cart_rounded,
              color: Colors.white,
              size: size * 0.58,
            ),
          ),
        ),
      ),
    );

    if (!showWordmark) return symbol;

    final titleColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final taglineColor =
        isDark ? const Color(0xFF6EE7B7) : const Color(0xFF0D9488);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        symbol,
        SizedBox(width: size * 0.25),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'تمويناتك',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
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
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: taglineColor,
                    fontSize: size * 0.22,
                    fontWeight: FontWeight.w600,
                    height: 1.25,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
