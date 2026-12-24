import 'package:flutter/material.dart';
import '../../../../core/hardware/voice/voice_mic_button.dart';

/// Palette and visual primitives matching the Blue Gradient Wave Auth design.
class BlueAuthPalette {
  static const Color cyanBright = Color(0xFF00C2FF);
  static const Color blueMid = Color(0xFF0D6EFD);
  static const Color blueDeep = Color(0xFF003B99);
  static const Color lightCanvas = Color(0xFFE9EFF7);
  static const Color fieldTextDark = Color(0xFF1F2A3C);
  static const Color fieldHintDark = Color(0xFF6B7A90);
}

/// Top organic flowing blue wave matching the Sign-In reference screen.
class BlueTopWavePainter extends CustomPainter {
  final bool isRtl;
  const BlueTopWavePainter({this.isRtl = false});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final paint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color(0xFF0072E5),
          Color(0xFF00B4FF),
        ],
      ).createShader(rect);

    if (isRtl) {
      canvas.save();
      canvas.translate(size.width, 0);
      canvas.scale(-1, 1);
    }

    final path = Path()
      ..lineTo(0, size.height * 0.88)
      ..cubicTo(
        size.width * 0.24,
        size.height * 0.68,
        size.width * 0.44,
        size.height * 1.0,
        size.width * 0.70,
        size.height * 0.82,
      )
      ..cubicTo(
        size.width * 0.86,
        size.height * 0.70,
        size.width * 0.94,
        size.height * 0.52,
        size.width,
        size.height * 0.42,
      )
      ..lineTo(size.width, 0)
      ..close();

    canvas.drawPath(path, paint);
    if (isRtl) {
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant BlueTopWavePainter oldDelegate) =>
      oldDelegate.isRtl != isRtl;
}

/// Bottom organic flowing blue wave matching the Sign-In reference screen.
class BlueBottomWavePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final paint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color(0xFF00C2FF),
          Color(0xFF0B62E6),
          Color(0xFF003B99),
        ],
      ).createShader(rect);

    final path = Path()
      ..moveTo(0, size.height)
      ..lineTo(0, size.height * 0.62)
      ..cubicTo(
        size.width * 0.18,
        size.height * 0.36,
        size.width * 0.38,
        size.height * 0.05,
        size.width * 0.62,
        size.height * 0.32,
      )
      ..cubicTo(
        size.width * 0.82,
        size.height * 0.54,
        size.width * 0.92,
        size.height * 0.38,
        size.width,
        size.height * 0.25,
      )
      ..lineTo(size.width, size.height)
      ..close();

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Full-bleed deep-to-bright blue gradient backdrop with subtle diagonal geometry.
class BlueGradientBackdrop extends StatelessWidget {
  final Widget child;
  const BlueGradientBackdrop({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [
            Color(0xFF00B8FF),
            Color(0xFF0D6EFD),
            Color(0xFF0043B3),
          ],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            top: -80,
            right: -60,
            child: Transform.rotate(
              angle: 0.45,
              child: Container(
                width: 260,
                height: 260,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(36),
                ),
              ),
            ),
          ),
          Positioned(
            bottom: -90,
            left: -50,
            child: Transform.rotate(
              angle: -0.35,
              child: Container(
                width: 240,
                height: 240,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(36),
                ),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

/// Pill-shaped cyan-to-blue gradient CTA button matching the reference UI.
class BluePillButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool isLoading;
  final double height;
  final double? minWidth;

  const BluePillButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.isLoading = false,
    this.height = 46,
    this.minWidth,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      constraints: BoxConstraints(minWidth: minWidth ?? 136),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(height / 2),
        gradient: const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            Color(0xFF00C6FF),
            Color(0xFF0072FF),
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0072FF).withValues(alpha: 0.35),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(height / 2),
          onTap: isLoading ? null : onPressed,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Center(
              child: isLoading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    )
                  : Text(
                      label,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Minimalist underline-only input field matching the reference auth screens.
class BlueUnderlineField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final IconData? prefixIcon;
  final bool obscureText;
  final VoidCallback? onToggleObscure;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final bool enabled;
  final bool darkSurface;
  final String? Function(String?)? validator;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onFieldSubmitted;

  const BlueUnderlineField({
    super.key,
    required this.controller,
    required this.label,
    this.prefixIcon,
    this.obscureText = false,
    this.onToggleObscure,
    this.keyboardType,
    this.textInputAction,
    this.enabled = true,
    this.darkSurface = false,
    this.validator,
    this.onChanged,
    this.onFieldSubmitted,
  });

  @override
  Widget build(BuildContext context) {
    final textColor =
        darkSurface ? Colors.white : BlueAuthPalette.fieldTextDark;
    final hintColor = darkSurface
        ? Colors.white.withValues(alpha: 0.78)
        : BlueAuthPalette.fieldHintDark;
    final lineColor = darkSurface
        ? Colors.white.withValues(alpha: 0.55)
        : const Color(0xFF9FB0C7);

    return TextFormField(
      controller: controller,
      obscureText: obscureText,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      enabled: enabled,
      validator: validator,
      onChanged: onChanged,
      onFieldSubmitted: onFieldSubmitted,
      style: TextStyle(
        color: textColor,
        fontSize: 14.5,
        fontWeight: FontWeight.w500,
      ),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(color: hintColor, fontSize: 13.5),
        floatingLabelStyle: TextStyle(
          color: darkSurface ? Colors.white : BlueAuthPalette.blueMid,
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
        ),
        prefixIcon: prefixIcon != null
            ? Icon(prefixIcon, size: 19, color: hintColor)
            : null,
        suffixIcon: onToggleObscure != null
            ? IconButton(
                icon: Icon(
                  obscureText
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  size: 19,
                  color: hintColor,
                ),
                onPressed: onToggleObscure,
              )
            : (enabled && !obscureText
                ? VoiceMicButton(
                    controller: controller,
                    onTextRecognized: onChanged,
                    enabled: enabled,
                  )
                : null),
        filled: false,
        contentPadding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
        enabledBorder: UnderlineInputBorder(
          borderSide: BorderSide(color: lineColor, width: 1.2),
        ),
        focusedBorder: UnderlineInputBorder(
          borderSide: BorderSide(
            color: darkSurface ? Colors.white : BlueAuthPalette.blueMid,
            width: 2,
          ),
        ),
        errorBorder: UnderlineInputBorder(
          borderSide: BorderSide(
            color: darkSurface ? const Color(0xFFFFD5D5) : Colors.redAccent,
            width: 1.3,
          ),
        ),
        focusedErrorBorder: UnderlineInputBorder(
          borderSide: BorderSide(
            color: darkSurface ? const Color(0xFFFFD5D5) : Colors.redAccent,
            width: 2,
          ),
        ),
        errorStyle: TextStyle(
          color: darkSurface ? const Color(0xFFFFE0E0) : Colors.redAccent,
          fontSize: 11.5,
        ),
      ),
    );
  }
}
