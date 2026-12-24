import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../data/google_auth_service.dart';
import 'google_auth_button_stub.dart'
    if (dart.library.js_interop) 'google_auth_button_web.dart' as web_button;
import 'grocery_login_theme.dart';

/// Google sign-in entry point for the login and register screens.
/// Web uses the official Google button. Android/iOS/Windows use this button;
/// on Windows it opens the system browser for the Google account.
class GoogleAuthButton extends StatefulWidget {
  /// Button text on Android and iOS.
  final String label;

  /// Use 'signup' so the web button says "Sign up with Google".
  final String? webText;

  const GoogleAuthButton({super.key, required this.label, this.webText});

  @override
  State<GoogleAuthButton> createState() => _GoogleAuthButtonState();
}

class _GoogleAuthButtonState extends State<GoogleAuthButton> {
  late final Future<void> _ready = GoogleAuthService.instance.ensureInitialized();

  /// True while the desktop flow waits for the browser answer.
  bool _busy = false;

  Future<void> _start() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await GoogleAuthService.instance.promptSignIn();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final service = GoogleAuthService.instance;
    if (!service.isSupported || !service.isConfigured) {
      return const SizedBox.shrink();
    }

    if (kIsWeb) {
      final language = Localizations.localeOf(context).languageCode;
      return FutureBuilder<void>(
        future: _ready,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const SizedBox(height: 44);
          }
          return SizedBox(
            height: 44,
            child: Center(
              child: web_button.buildWebGoogleButton(
                locale: language,
                text: widget.webText,
              ),
            ),
          );
        },
      );
    }

    return Semantics(
      button: true,
      label: widget.label,
      child: SizedBox(
        height: 44,
        child: OutlinedButton(
          onPressed: _busy ? null : _start,
          style: OutlinedButton.styleFrom(
            backgroundColor: GroceryLoginColors.white,
            padding: EdgeInsets.zero,
            side: const BorderSide(color: GroceryLoginColors.googleRed, width: 1.0),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (_busy)
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: GroceryLoginColors.googleRed,
                  ),
                )
              else
                const CustomPaint(
                  size: Size(16, 16),
                  painter: _GoogleLogoPainter(GroceryLoginColors.googleRed),
                ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  widget.label,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: GroceryLoginColors.mainText,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GoogleLogoPainter extends CustomPainter {
  final Color color;
  const _GoogleLogoPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.width * 0.42;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;

    canvas.drawArc(Rect.fromCircle(center: c, radius: r), 0.08, 5.45, false, stroke);
    canvas.drawLine(Offset(c.dx, c.dy), Offset(c.dx + r, c.dy), stroke);
  }

  @override
  bool shouldRepaint(covariant _GoogleLogoPainter oldDelegate) => oldDelegate.color != color;
}
