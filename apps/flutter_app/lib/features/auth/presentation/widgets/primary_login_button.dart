import 'package:flutter/material.dart';
import 'grocery_login_theme.dart';

/// Full-width teal pill submit button matching the 48-52px reference design,
/// preventing duplicate submissions while loading.
class PrimaryLoginButton extends StatelessWidget {
  final String label;
  final bool isLoading;
  final VoidCallback? onPressed;
  final double height;

  const PrimaryLoginButton({
    super.key,
    required this.label,
    this.isLoading = false,
    required this.onPressed,
    this.height = 48,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: height,
      child: ElevatedButton(
        onPressed: isLoading ? null : onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: GroceryLoginColors.primaryTeal,
          disabledBackgroundColor: GroceryLoginColors.primaryTeal.withValues(alpha: 0.72),
          foregroundColor: GroceryLoginColors.white,
          elevation: 0,
          shadowColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(height / 2),
          ),
        ),
        child: isLoading
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2.2,
                  color: GroceryLoginColors.white,
                ),
              )
            : Text(
                label,
                style: const TextStyle(
                  color: GroceryLoginColors.white,
                  fontSize: 15.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.2,
                ),
              ),
      ),
    );
  }
}
