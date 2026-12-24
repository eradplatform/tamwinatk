import 'package:flutter/material.dart';
import 'grocery_login_theme.dart';

/// Centered 2-line footer prompting registration and navigating to `/register`.
class RegistrationFooter extends StatelessWidget {
  final VoidCallback onRegisterTap;
  final String promptText;
  final String actionText;

  const RegistrationFooter({
    super.key,
    required this.onRegisterTap,
    this.promptText = "Don't have an account?",
    this.actionText = 'Register Now',
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          promptText,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: GroceryLoginColors.mainText,
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 5),
        InkWell(
          onTap: onRegisterTap,
          borderRadius: BorderRadius.circular(4),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            child: Text(
              actionText,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: GroceryLoginColors.registerLinkBlue,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
