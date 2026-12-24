import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Visual style choices for the application navigation sidebar.
enum ErpSidebarStyle { darkExecutive, brandTinted, lightClean, midnightBlack }

/// Complete live UI & Theme customization state controlling colors, backgrounds,
/// typography scale, corner radius, density, sidebar style, shadows, and animations.
class UiCustomizationState {
  final Color primaryColor;
  final Color? lightCanvasColor;
  final Color? darkCanvasColor;
  final ErpSidebarStyle sidebarStyle;
  final double fontScale;
  final double cardRadius;
  final double densityScale;
  final bool enableShadows;
  final bool enableAnimations;
  final bool showAmbientGlow;

  const UiCustomizationState({
    this.primaryColor = const Color(0xFF0D6EFD),
    this.lightCanvasColor,
    this.darkCanvasColor,
    this.sidebarStyle = ErpSidebarStyle.darkExecutive,
    this.fontScale = 1.0,
    this.cardRadius = 14.0,
    this.densityScale = 1.0,
    this.enableShadows = true,
    this.enableAnimations = true,
    this.showAmbientGlow = true,
  });

  /// Darker shade derived from [primaryColor] for gradients, hover states, and badges.
  Color get primaryDark =>
      HSLColor.fromColor(primaryColor).withLightness(
        (HSLColor.fromColor(primaryColor).lightness - 0.10).clamp(0.12, 0.85),
      ).toColor();

  /// Luminous lighter shade derived from [primaryColor] for dark-mode icons and indicators.
  Color get primaryLight =>
      HSLColor.fromColor(primaryColor).withLightness(
        (HSLColor.fromColor(primaryColor).lightness + 0.18).clamp(0.25, 0.85),
      ).toColor();

  Color get effectiveLightCanvas => lightCanvasColor ?? const Color(0xFFF1F5F9);
  Color get effectiveDarkCanvas => darkCanvasColor ?? const Color(0xFF070D19);

  UiCustomizationState copyWith({
    Color? primaryColor,
    Color? lightCanvasColor,
    Color? darkCanvasColor,
    bool clearLightCanvas = false,
    bool clearDarkCanvas = false,
    ErpSidebarStyle? sidebarStyle,
    double? fontScale,
    double? cardRadius,
    double? densityScale,
    bool? enableShadows,
    bool? enableAnimations,
    bool? showAmbientGlow,
  }) {
    return UiCustomizationState(
      primaryColor: primaryColor ?? this.primaryColor,
      lightCanvasColor: clearLightCanvas ? null : (lightCanvasColor ?? this.lightCanvasColor),
      darkCanvasColor: clearDarkCanvas ? null : (darkCanvasColor ?? this.darkCanvasColor),
      sidebarStyle: sidebarStyle ?? this.sidebarStyle,
      fontScale: fontScale ?? this.fontScale,
      cardRadius: cardRadius ?? this.cardRadius,
      densityScale: densityScale ?? this.densityScale,
      enableShadows: enableShadows ?? this.enableShadows,
      enableAnimations: enableAnimations ?? this.enableAnimations,
      showAmbientGlow: showAmbientGlow ?? this.showAmbientGlow,
    );
  }

  Map<String, dynamic> toJson() => {
        'primaryColor': primaryColor.toARGB32(),
        'lightCanvasColor': lightCanvasColor?.toARGB32(),
        'darkCanvasColor': darkCanvasColor?.toARGB32(),
        'sidebarStyle': sidebarStyle.name,
        'fontScale': fontScale,
        'cardRadius': cardRadius,
        'densityScale': densityScale,
        'enableShadows': enableShadows,
        'enableAnimations': enableAnimations,
        'showAmbientGlow': showAmbientGlow,
      };
}

/// Curated one-click theme presets.
class UiThemePreset {
  final String name;
  final String nameAr;
  final UiCustomizationState config;
  final ThemeMode? recommendedMode;

  const UiThemePreset({
    required this.name,
    required this.nameAr,
    required this.config,
    this.recommendedMode,
  });

  static const List<UiThemePreset> all = [
    UiThemePreset(
      name: 'Grocery Emerald',
      nameAr: 'زمردي أصلي',
      config: UiCustomizationState(),
      recommendedMode: ThemeMode.light,
    ),
    UiThemePreset(
      name: 'Stripe Indigo',
      nameAr: 'نيلي احترافي',
      config: UiCustomizationState(
        primaryColor: Color(0xFF4F46E5),
        lightCanvasColor: Color(0xFFF5F7FF),
        sidebarStyle: ErpSidebarStyle.darkExecutive,
        cardRadius: 14,
      ),
      recommendedMode: ThemeMode.light,
    ),
    UiThemePreset(
      name: 'Royal Sapphire',
      nameAr: 'أزرق ملكي',
      config: UiCustomizationState(
        primaryColor: Color(0xFF2563EB),
        lightCanvasColor: Color(0xFFEFF6FF),
        sidebarStyle: ErpSidebarStyle.brandTinted,
        cardRadius: 16,
      ),
      recommendedMode: ThemeMode.light,
    ),
    UiThemePreset(
      name: 'Midnight Gold',
      nameAr: 'ليلي ذهبي',
      config: UiCustomizationState(
        primaryColor: Color(0xFFD97706),
        darkCanvasColor: Color(0xFF09090B),
        sidebarStyle: ErpSidebarStyle.midnightBlack,
        cardRadius: 12,
      ),
      recommendedMode: ThemeMode.dark,
    ),
    UiThemePreset(
      name: 'Rose Luxury',
      nameAr: 'وردي فاخر',
      config: UiCustomizationState(
        primaryColor: Color(0xFFE11D48),
        lightCanvasColor: Color(0xFFFFF5F7),
        sidebarStyle: ErpSidebarStyle.darkExecutive,
        cardRadius: 18,
      ),
      recommendedMode: ThemeMode.light,
    ),
    UiThemePreset(
      name: 'Nordic Minimal',
      nameAr: 'بسيط فاتح',
      config: UiCustomizationState(
        primaryColor: Color(0xFF0F766E),
        lightCanvasColor: Color(0xFFFFFFFF),
        sidebarStyle: ErpSidebarStyle.lightClean,
        cardRadius: 8,
        enableShadows: false,
      ),
      recommendedMode: ThemeMode.light,
    ),
  ];
}

/// Riverpod Notifier managing all live UI & theme customization settings.
class UiCustomizationNotifier extends Notifier<UiCustomizationState> {
  @override
  UiCustomizationState build() => const UiCustomizationState();

  void setPrimaryColor(Color color) => state = state.copyWith(primaryColor: color);

  void setLightCanvas(Color color) => state = state.copyWith(lightCanvasColor: color);

  void setDarkCanvas(Color color) => state = state.copyWith(darkCanvasColor: color);

  void setSidebarStyle(ErpSidebarStyle style) => state = state.copyWith(sidebarStyle: style);

  void setFontScale(double scale) => state = state.copyWith(fontScale: scale.clamp(0.85, 1.30));

  void setCardRadius(double radius) => state = state.copyWith(cardRadius: radius.clamp(4.0, 24.0));

  void setDensityScale(double scale) => state = state.copyWith(densityScale: scale.clamp(0.85, 1.20));

  void setEnableShadows(bool enabled) => state = state.copyWith(enableShadows: enabled);

  void setEnableAnimations(bool enabled) => state = state.copyWith(enableAnimations: enabled);

  void setShowAmbientGlow(bool enabled) => state = state.copyWith(showAmbientGlow: enabled);

  void applyPreset(UiThemePreset preset) {
    state = preset.config;
    if (preset.recommendedMode != null) {
      ref.read(themeModeProvider.notifier).state = preset.recommendedMode!;
    }
  }

  void resetToDefaults() {
    state = const UiCustomizationState();
    ref.read(themeModeProvider.notifier).state = ThemeMode.light;
  }
}

/// Riverpod provider holding the active application ThemeMode (defaults to system preference).
final themeModeProvider = StateProvider<ThemeMode>((ref) => ThemeMode.system);

/// Riverpod provider holding the active Locale ('ar' RTL default or 'en' LTR).
final localeProvider = StateProvider<Locale>((ref) => const Locale('ar'));

/// Global Riverpod provider holding live UI & theme customization parameters.
final uiCustomizationProvider =
    NotifierProvider<UiCustomizationNotifier, UiCustomizationState>(
  UiCustomizationNotifier.new,
);
