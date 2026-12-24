import 'package:flutter/material.dart';
import 'grocery_login_theme.dart';

/// Horizontal Remember Me checkbox (left) and Forgot Password? link (right) row.
class RememberMeRow extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;
  final VoidCallback onForgotPassword;
  final String rememberLabel;
  final String forgotPasswordLabel;

  const RememberMeRow({
    super.key,
    required this.value,
    required this.onChanged,
    required this.onForgotPassword,
    this.rememberLabel = 'Remember me',
    this.forgotPasswordLabel = 'Forgot Password?',
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: InkWell(
            onTap: () => onChanged(!value),
            borderRadius: BorderRadius.circular(4),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 140),
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      color: value
                          ? GroceryLoginColors.primaryTeal
                          : GroceryLoginColors.white,
                      borderRadius: BorderRadius.circular(3),
                      border: Border.all(
                        color: value
                            ? GroceryLoginColors.primaryTeal
                            : GroceryLoginColors.checkboxBorder,
                        width: 1.2,
                      ),
                    ),
                    child: value
                        ? const Icon(
                            Icons.check,
                            size: 13,
                            color: GroceryLoginColors.white,
                          )
                        : null,
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      rememberLabel,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: GroceryLoginColors.mainText,
                        fontSize: 13,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        TextButton(
          onPressed: onForgotPassword,
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            foregroundColor: GroceryLoginColors.primaryTeal,
          ),
          child: Text(
            forgotPasswordLabel,
            style: const TextStyle(
              color: GroceryLoginColors.primaryTeal,
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }
}
