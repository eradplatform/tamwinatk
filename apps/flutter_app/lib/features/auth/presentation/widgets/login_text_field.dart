import 'package:flutter/material.dart';
import 'grocery_login_theme.dart';

/// Minimalist underline-only input field matching the reference screenshot:
/// leading teal icon, no box fill, thin #08A99C bottom border, and optional password eye toggle.
class LoginTextField extends StatelessWidget {
  final TextEditingController controller;
  final String hintText;
  final IconData prefixIcon;
  final bool obscureText;
  final VoidCallback? onToggleObscure;
  final TextInputType keyboardType;
  final TextInputAction textInputAction;
  final String? Function(String?)? validator;
  final void Function(String)? onFieldSubmitted;
  final bool enabled;

  const LoginTextField({
    super.key,
    required this.controller,
    required this.hintText,
    required this.prefixIcon,
    this.obscureText = false,
    this.onToggleObscure,
    this.keyboardType = TextInputType.text,
    this.textInputAction = TextInputAction.next,
    this.validator,
    this.onFieldSubmitted,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final underlineDefault = const UnderlineInputBorder(
      borderSide: BorderSide(color: GroceryLoginColors.primaryTeal, width: 1.0),
    );
    final underlineFocused = const UnderlineInputBorder(
      borderSide: BorderSide(color: GroceryLoginColors.primaryTeal, width: 1.6),
    );
    final underlineError = const UnderlineInputBorder(
      borderSide: BorderSide(color: GroceryLoginColors.googleRed, width: 1.4),
    );

    return TextFormField(
      controller: controller,
      obscureText: obscureText,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      validator: validator,
      onFieldSubmitted: onFieldSubmitted,
      enabled: enabled,
      style: const TextStyle(
        color: GroceryLoginColors.mainText,
        fontSize: 14.5,
        fontWeight: FontWeight.w400,
      ),
      cursorColor: GroceryLoginColors.primaryTeal,
      decoration: InputDecoration(
        isDense: true,
        filled: false,
        hintText: hintText,
        hintStyle: const TextStyle(
          color: GroceryLoginColors.secondaryText,
          fontSize: 14,
          fontWeight: FontWeight.w400,
        ),
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
        prefixIconConstraints: const BoxConstraints(minWidth: 40, minHeight: 36),
        prefixIcon: Padding(
          padding: const EdgeInsetsDirectional.only(start: 8, end: 12),
          child: Icon(
            prefixIcon,
            size: 19,
            color: GroceryLoginColors.primaryTeal,
          ),
        ),
        suffixIconConstraints: const BoxConstraints(minWidth: 36, minHeight: 36),
        suffixIcon: onToggleObscure != null
            ? IconButton(
                onPressed: onToggleObscure,
                splashRadius: 18,
                tooltip: obscureText ? 'Show password' : 'Hide password',
                icon: Icon(
                  obscureText ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                  size: 18,
                  color: GroceryLoginColors.secondaryText,
                ),
              )
            : null,
        border: underlineDefault,
        enabledBorder: underlineDefault,
        focusedBorder: underlineFocused,
        errorBorder: underlineError,
        focusedErrorBorder: underlineError,
        errorStyle: const TextStyle(
          color: GroceryLoginColors.googleRed,
          fontSize: 11.5,
        ),
      ),
    );
  }
}
