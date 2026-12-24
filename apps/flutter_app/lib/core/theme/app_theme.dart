import 'package:flutter/material.dart';
import '../design_system/erp_tokens.dart';
import 'theme_provider.dart';

/// Material 3 light and dark theme factory configured with Universal Grocery ERP design tokens
/// and live [UiCustomizationState] runtime overrides.
class AppTheme {
  /// Builds the luminous SaaS light ThemeData reacting to [config].
  static ThemeData light([UiCustomizationState config = const UiCustomizationState()]) {
    final primary = config.primaryColor;
    final controlRadius = (config.cardRadius * 0.72).clamp(4.0, 18.0);
    final colorScheme = ColorScheme.fromSeed(
      seedColor: primary,
      brightness: Brightness.light,
      primary: primary,
      secondary: ErpColors.info,
      surface: ErpColors.surfaceLight,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: config.effectiveLightCanvas,
      extensions: [ErpThemeRuntime.fromConfig(config)],
      dividerTheme: const DividerThemeData(
        color: ErpColors.borderLight,
        thickness: 1,
        space: 1,
      ),
      tabBarTheme: TabBarThemeData(
        dividerColor: Colors.transparent,
        indicatorSize: TabBarIndicatorSize.tab,
        labelColor: config.primaryDark,
        unselectedLabelColor: ErpColors.textMutedLight,
        labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        unselectedLabelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
        indicator: BoxDecoration(
          color: primary.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(controlRadius),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: ErpColors.surfaceLight,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(controlRadius),
          borderSide: const BorderSide(color: ErpColors.borderLight),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(controlRadius),
          borderSide: const BorderSide(color: ErpColors.borderLight),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(controlRadius),
          borderSide: BorderSide(color: primary, width: 1.6),
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: ErpColors.surfaceLight,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(config.cardRadius),
          side: const BorderSide(color: ErpColors.borderLight),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: ErpColors.textPrimaryLight,
          borderRadius: BorderRadius.circular(ErpRadius.sm),
        ),
        textStyle: const TextStyle(color: Colors.white, fontSize: 11.5),
      ),
    );
  }

  /// Builds the Obsidian Midnight dark ThemeData reacting to [config].
  static ThemeData dark([UiCustomizationState config = const UiCustomizationState()]) {
    final primary = config.primaryColor;
    final controlRadius = (config.cardRadius * 0.72).clamp(4.0, 18.0);
    final colorScheme = ColorScheme.fromSeed(
      seedColor: primary,
      brightness: Brightness.dark,
      primary: config.primaryLight,
      secondary: ErpColors.info,
      surface: ErpColors.surfaceDark,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: config.effectiveDarkCanvas,
      extensions: [ErpThemeRuntime.fromConfig(config)],
      dividerTheme: const DividerThemeData(
        color: ErpColors.borderDark,
        thickness: 1,
        space: 1,
      ),
      tabBarTheme: TabBarThemeData(
        dividerColor: Colors.transparent,
        indicatorSize: TabBarIndicatorSize.tab,
        labelColor: config.primaryLight,
        unselectedLabelColor: ErpColors.textMutedDark,
        labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        unselectedLabelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
        indicator: BoxDecoration(
          color: primary.withValues(alpha: 0.22),
          borderRadius: BorderRadius.circular(controlRadius),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: ErpColors.surfaceSubtleDark,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(controlRadius),
          borderSide: const BorderSide(color: ErpColors.borderDark),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(controlRadius),
          borderSide: const BorderSide(color: ErpColors.borderDark),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(controlRadius),
          borderSide: BorderSide(color: config.primaryLight, width: 1.6),
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: ErpColors.surfaceDark,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(config.cardRadius),
          side: const BorderSide(color: ErpColors.borderDark),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: ErpColors.surfaceSubtleDark,
          borderRadius: BorderRadius.circular(ErpRadius.sm),
          border: Border.all(color: ErpColors.borderDark),
        ),
        textStyle: const TextStyle(color: ErpColors.textPrimaryDark, fontSize: 11.5),
      ),
    );
  }
}
