import 'package:flutter/material.dart';
import '../../hardware/voice/voice_mic_button.dart';
import '../erp_tokens.dart';

/// Compact enterprise text input with consistent label, border, helper, and error styling.
class ErpTextField extends StatelessWidget {
  final String? label;
  final String? hintText;
  final String? helperText;
  final String? errorText;
  final IconData? prefixIcon;
  final Widget? suffixIcon;
  final bool obscureText;
  final TextEditingController? controller;
  final String? Function(String?)? validator;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final bool enabled;
  final int maxLines;
  final TextInputType? keyboardType;
  final bool autofocus;

  const ErpTextField({
    super.key,
    this.label,
    this.hintText,
    this.helperText,
    this.errorText,
    this.prefixIcon,
    this.suffixIcon,
    this.obscureText = false,
    this.controller,
    this.validator,
    this.onChanged,
    this.onSubmitted,
    this.enabled = true,
    this.maxLines = 1,
    this.keyboardType,
    this.autofocus = false,
  });

  bool get _isNumeric =>
      keyboardType != null && keyboardType!.index == TextInputType.number.index;

  static final _zeroOnlyPattern = RegExp(r'^0+(\.0+)?$');
  static final _leadingZeroIntPattern = RegExp(r'^0+([0-9]+)$');

  @override
  Widget build(BuildContext context) {
    Widget field = TextFormField(
      controller: controller,
      validator: validator,
      onChanged: (val) {
        if (_isNumeric && controller != null) {
          final match = _leadingZeroIntPattern.firstMatch(val);
          if (match != null) {
            final cleaned = match.group(1)!;
            controller!.value = TextEditingValue(
              text: cleaned,
              selection: TextSelection.collapsed(offset: cleaned.length),
            );
            onChanged?.call(cleaned);
            return;
          }
        }
        onChanged?.call(val);
      },
      onFieldSubmitted: onSubmitted,
      obscureText: obscureText,
      enabled: enabled,
      maxLines: maxLines,
      keyboardType: keyboardType,
      autofocus: autofocus,
      style: ErpTypography.body(context),
      decoration: InputDecoration(
        hintText: hintText,
        helperText: helperText,
        errorText: errorText,
        hintStyle: ErpTypography.caption(context),
        prefixIcon: prefixIcon != null ? Icon(prefixIcon, size: 17) : null,
        suffixIcon: (enabled && !obscureText)
            ? mergeSuffixWithMic(
                existingSuffix: suffixIcon,
                micButton: VoiceMicButton(
                  controller: controller,
                  onTextRecognized: onChanged,
                  enabled: enabled,
                ),
              )
            : suffixIcon,
      ),
    );

    if (controller != null) {
      field = Focus(
        onFocusChange: (hasFocus) {
          if (hasFocus && _zeroOnlyPattern.hasMatch(controller!.text.trim())) {
            controller!.selection = TextSelection(
              baseOffset: 0,
              extentOffset: controller!.text.length,
            );
          }
        },
        child: field,
      );
    }

    if (label == null) return field;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label!,
          style: ErpTypography.caption(context).copyWith(
            fontWeight: FontWeight.w600,
            color: ErpColors.textSecondary(context),
          ),
        ),
        const SizedBox(height: 6),
        field,
      ],
    );
  }
}

/// Compact enterprise dropdown matching [ErpTextField] height, radius, and border tokens.
class ErpDropdown<T> extends StatelessWidget {
  final String? label;
  final T? value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;
  final String? hint;
  final bool isExpanded;

  const ErpDropdown({
    super.key,
    this.label,
    required this.value,
    required this.items,
    required this.onChanged,
    this.hint,
    this.isExpanded = true,
  });

  @override
  Widget build(BuildContext context) {
    final dropdown = Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: ErpColors.surface(context),
        borderRadius: BorderRadius.circular(ErpRadius.md),
        border: Border.all(color: ErpColors.border(context)),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          items: items,
          onChanged: onChanged,
          isExpanded: isExpanded,
          isDense: true,
          style: ErpTypography.body(context),
          hint: hint != null ? Text(hint!, style: ErpTypography.caption(context)) : null,
          icon: const Icon(Icons.keyboard_arrow_down, size: 18),
        ),
      ),
    );

    if (label == null) return dropdown;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label!,
          style: ErpTypography.caption(context).copyWith(
            fontWeight: FontWeight.w600,
            color: ErpColors.textSecondary(context),
          ),
        ),
        const SizedBox(height: 6),
        dropdown,
      ],
    );
  }
}
