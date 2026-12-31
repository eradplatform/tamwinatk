import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../storage/local_kv_storage.dart';

const String _kUiCustomizationStorageKey = 'ui_theme_customization_v1';
const String _kThemeModeStorageKey = 'ui_theme_mode_v1';
const String _kLocaleStorageKey = 'ui_locale_v1';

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

  /// Reconstructs [UiCustomizationState] safely from persisted JSON storage.
  factory UiCustomizationState.fromJson(Map<String, dynamic> json) {
    Color? parseColor(dynamic raw) {
      if (raw is int) return Color(raw);
      if (raw is String) {
        final parsed = int.tryParse(raw);
        if (parsed != null) return Color(parsed);
      }
      return null;
    }

    final styleName = json['sidebarStyle']?.toString();
    final parsedStyle = ErpSidebarStyle.values.firstWhere(
      (s) => s.name == styleName,
      orElse: () => ErpSidebarStyle.darkExecutive,
    );

    return UiCustomizationState(
      primaryColor: parseColor(json['primaryColor']) ?? const Color(0xFF0D6EFD),
      lightCanvasColor: parseColor(json['lightCanvasColor']),
      darkCanvasColor: parseColor(json['darkCanvasColor']),
      sidebarStyle: parsedStyle,
      fontScale: ((json['fontScale'] as num?)?.toDouble() ?? 1.0).clamp(0.85, 1.30),
      cardRadius: ((json['cardRadius'] as num?)?.toDouble() ?? 14.0).clamp(4.0, 24.0),
      densityScale: ((json['densityScale'] as num?)?.toDouble() ?? 1.0).clamp(0.85, 1.20),
      enableShadows: json['enableShadows'] as bool? ?? true,
      enableAnimations: json['enableAnimations'] as bool? ?? true,
      showAmbientGlow: json['showAmbientGlow'] as bool? ?? true,
    );
  }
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

/// Riverpod Notifier managing all live UI & theme customization settings
/// with automatic local persistence across app restarts.
class UiCustomizationNotifier extends Notifier<UiCustomizationState> {
  @override
  UiCustomizationState build() {
    final initial = loadPersistedUiCustomization();
    listenSelf((_, next) => persistUiCustomization(next));
    return initial;
  }

  /// Loads persisted [UiCustomizationState] or falls back to defaults.
  static UiCustomizationState loadPersistedUiCustomization() {
    try {
      final raw = readLocalKv(_kUiCustomizationStorageKey);
      if (raw == null || raw.isEmpty) return const UiCustomizationState();
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return UiCustomizationState.fromJson(decoded);
      }
      if (decoded is Map) {
        return UiCustomizationState.fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {}
    return const UiCustomizationState();
  }

  /// Writes [config] immediately to local persistent KV storage.
  static void persistUiCustomization(UiCustomizationState config) {
    try {
      writeLocalKv(_kUiCustomizationStorageKey, jsonEncode(config.toJson()));
    } catch (_) {}
  }

  /// Clears saved UI customization, theme mode, and locale back to defaults.
  static void clearPersistedCustomization() {
    deleteLocalKv(_kUiCustomizationStorageKey);
    deleteLocalKv(_kThemeModeStorageKey);
    deleteLocalKv(_kLocaleStorageKey);
  }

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
    persistUiCustomization(state);
  }
}

ThemeMode _loadSavedThemeMode() {
  try {
    final raw = readLocalKv(_kThemeModeStorageKey)?.trim();
    if (raw != null && raw.isNotEmpty) {
      return ThemeMode.values.firstWhere(
        (m) => m.name == raw,
        orElse: () => ThemeMode.system,
      );
    }
  } catch (_) {}
  return ThemeMode.system;
}

void _saveThemeMode(ThemeMode mode) {
  try {
    writeLocalKv(_kThemeModeStorageKey, mode.name);
  } catch (_) {}
}

Locale _loadSavedLocale() {
  try {
    final raw = readLocalKv(_kLocaleStorageKey)?.trim();
    if (raw == 'en' || raw == 'ar') {
      return Locale(raw!);
    }
  } catch (_) {}
  return const Locale('ar');
}

void _saveLocale(Locale locale) {
  try {
    writeLocalKv(_kLocaleStorageKey, locale.languageCode);
  } catch (_) {}
}

/// Riverpod provider holding the active application ThemeMode, persisted locally.
final themeModeProvider = StateProvider<ThemeMode>((ref) {
  final saved = _loadSavedThemeMode();
  // ignore: deprecated_member_use
  ref.listenSelf((_, next) => _saveThemeMode(next));
  return saved;
});

/// Riverpod provider holding the active Locale ('ar' RTL default or 'en' LTR), persisted locally.
final localeProvider = StateProvider<Locale>((ref) {
  final saved = _loadSavedLocale();
  // ignore: deprecated_member_use
  ref.listenSelf((_, next) => _saveLocale(next));
  return saved;
});

/// Global Riverpod provider holding live UI & theme customization parameters.
final uiCustomizationProvider =
    NotifierProvider<UiCustomizationNotifier, UiCustomizationState>(
  UiCustomizationNotifier.new,
);
