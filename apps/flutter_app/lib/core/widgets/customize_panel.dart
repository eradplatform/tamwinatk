import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../design_system/design_system.dart';
import '../l10n/erp_strings.dart';
import '../network/dio_client.dart';
import '../theme/theme_provider.dart';

/// Opens the live Theme & UI Customization Studio side drawer from anywhere in the ERP.
Future<void> showCustomizePanel(BuildContext context) {
  final strings = ErpStrings.of(context);
  return showErpSideDrawer<void>(
    context: context,
    title: strings.t('Customize Studio', 'تخصيص المظهر والواجهة'),
    subtitle: strings.t(
      'Live control over colors, backgrounds, typography, layout & motion',
      'تحكم مباشر بالألوان والخلفيات وحجم الخط والشكل والحركة',
    ),
    width: 420,
    builder: (ctx) => const CustomizePanelContent(),
  );
}

/// Interactive body of the live UI & Theme Customizer Panel.
class CustomizePanelContent extends ConsumerStatefulWidget {
  const CustomizePanelContent({super.key});

  @override
  ConsumerState<CustomizePanelContent> createState() => _CustomizePanelContentState();
}

class _CustomizePanelContentState extends ConsumerState<CustomizePanelContent> {
  final _primaryHexCtrl = TextEditingController();
  final _bgHexCtrl = TextEditingController();
  bool _saving = false;

  static const _accentSwatches = <Color>[
    Color(0xFF08A99C), // Emerald Teal
    Color(0xFF2563EB), // Royal Blue
    Color(0xFF4F46E5), // Stripe Indigo
    Color(0xFF7C3AED), // Deep Violet
    Color(0xFFE11D48), // Rose Crimson
    Color(0xFFD97706), // Amber Gold
    Color(0xFF059669), // Forest Emerald
    Color(0xFF334155), // Slate Graphite
  ];

  static const _lightBgSwatches = <Color>[
    Color(0xFFF1F5F9), // Pearl Slate
    Color(0xFFFFFFFF), // Pure White
    Color(0xFFF8F5F0), // Warm Sand
    Color(0xFFECFDF5), // Cool Mint
    Color(0xFFEFF6FF), // Soft Ice
    Color(0xFFF5F3FF), // Lavender Mist
  ];

  static const _darkBgSwatches = <Color>[
    Color(0xFF070D19), // Obsidian Midnight
    Color(0xFF0B1120), // Deep Slate
    Color(0xFF09090B), // Carbon Black
    Color(0xFF041A1C), // Deep Teal Night
    Color(0xFF120E24), // Midnight Violet
  ];

  @override
  void dispose() {
    _primaryHexCtrl.dispose();
    _bgHexCtrl.dispose();
    super.dispose();
  }

  Color? _parseHex(String raw) {
    final clean = raw.trim().replaceAll('#', '');
    if (clean.length != 6) return null;
    final parsed = int.tryParse(clean, radix: 16);
    if (parsed == null) return null;
    return Color(0xFF000000 | parsed);
  }

  String _toHex(Color c) {
    final rgb = c.toARGB32() & 0xFFFFFF;
    return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }

  Future<void> _saveToServer(UiCustomizationState config, ErpStrings strings) async {
    setState(() => _saving = true);
    UiCustomizationNotifier.persistUiCustomization(config);
    try {
      await ref.read(dioProvider).patch('/settings', data: {
        'key': 'ui_theme_customization',
        'value': jsonEncode(config.toJson()),
      });
      if (mounted) {
        ErpToast.show(
          context,
          strings.t('Theme customization saved & synced', 'تم حفظ إعدادات التخصيص بنجاح'),
          tone: ErpBadgeTone.success,
        );
      }
    } catch (_) {
      if (mounted) {
        ErpToast.show(
          context,
          strings.t('Saved locally on this device', 'تم حفظ التخصيص على جهازك بنجاح'),
          tone: ErpBadgeTone.success,
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final config = ref.watch(uiCustomizationProvider);
    final notifier = ref.read(uiCustomizationProvider.notifier);
    final themeMode = ref.watch(themeModeProvider);
    final locale = ref.watch(localeProvider);
    final strings = ErpStrings.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgSwatches = isDark ? _darkBgSwatches : _lightBgSwatches;
    final currentBg = isDark ? config.effectiveDarkCanvas : config.effectiveLightCanvas;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. One-Click Theme Presets
        _SectionLabel(strings.t('QUICK PRESETS', 'قوالب سريعة')),
        const SizedBox(height: ErpSpacing.xs),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final preset in UiThemePreset.all)
              InkWell(
                borderRadius: BorderRadius.circular(ErpRadius.md),
                onTap: () => notifier.applyPreset(preset),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: ErpColors.surfaceSubtle(context),
                    borderRadius: BorderRadius.circular(ErpRadius.md),
                    border: Border.all(
                      color: config.primaryColor == preset.config.primaryColor &&
                              config.sidebarStyle == preset.config.sidebarStyle
                          ? config.primaryColor
                          : ErpColors.border(context),
                      width: 1.3,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          color: preset.config.primaryColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        strings.isArabic ? preset.nameAr : preset.name,
                        style: ErpTypography.caption(context).copyWith(
                          fontWeight: FontWeight.w600,
                          color: ErpColors.textPrimary(context),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: ErpSpacing.md),

        // 2. Theme Mode
        _SectionLabel(strings.t('THEME MODE', 'وضع السمة')),
        const SizedBox(height: ErpSpacing.xs),
        SegmentedButton<ThemeMode>(
          showSelectedIcon: false,
          segments: [
            ButtonSegment(
              value: ThemeMode.light,
              icon: const Icon(Icons.light_mode_outlined, size: 15),
              label: Text(strings.t('Light', 'فاتح')),
            ),
            ButtonSegment(
              value: ThemeMode.dark,
              icon: const Icon(Icons.dark_mode_outlined, size: 15),
              label: Text(strings.t('Dark', 'داكن')),
            ),
            ButtonSegment(
              value: ThemeMode.system,
              icon: const Icon(Icons.brightness_auto_outlined, size: 15),
              label: Text(strings.t('Auto', 'تلقائي')),
            ),
          ],
          selected: {themeMode},
          onSelectionChanged: (set) => ref.read(themeModeProvider.notifier).state = set.first,
        ),
        const SizedBox(height: ErpSpacing.md),

        // 3. Primary Brand / Accent Color
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _SectionLabel(strings.t('PRIMARY ACCENT COLOR', 'اللون الرئيسي')),
            Text(_toHex(config.primaryColor), style: ErpTypography.micro(context)),
          ],
        ),
        const SizedBox(height: ErpSpacing.xs),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final color in _accentSwatches)
              _ColorDot(
                color: color,
                selected: config.primaryColor.toARGB32() == color.toARGB32(),
                onTap: () => notifier.setPrimaryColor(color),
              ),
          ],
        ),
        const SizedBox(height: ErpSpacing.xs),
        Row(
          children: [
            Expanded(
              child: ErpTextField(
                controller: _primaryHexCtrl,
                hintText: '#08A99C',
                prefixIcon: Icons.colorize_outlined,
              ),
            ),
            const SizedBox(width: 8),
            ErpButton(
              label: strings.t('Apply', 'تطبيق'),
              variant: ErpButtonVariant.secondary,
              onPressed: () {
                final parsed = _parseHex(_primaryHexCtrl.text);
                if (parsed != null) notifier.setPrimaryColor(parsed);
              },
            ),
          ],
        ),
        const SizedBox(height: ErpSpacing.md),

        // 4. Background / Canvas Color
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _SectionLabel(strings.t('BACKGROUND COLOR', 'لون الخلفية')),
            Text(_toHex(currentBg), style: ErpTypography.micro(context)),
          ],
        ),
        const SizedBox(height: ErpSpacing.xs),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final color in bgSwatches)
              _ColorDot(
                color: color,
                selected: currentBg.toARGB32() == color.toARGB32(),
                showBorder: true,
                onTap: () => isDark ? notifier.setDarkCanvas(color) : notifier.setLightCanvas(color),
              ),
          ],
        ),
        const SizedBox(height: ErpSpacing.xs),
        Row(
          children: [
            Expanded(
              child: ErpTextField(
                controller: _bgHexCtrl,
                hintText: isDark ? '#070D19' : '#F1F5F9',
                prefixIcon: Icons.format_color_fill_outlined,
              ),
            ),
            const SizedBox(width: 8),
            ErpButton(
              label: strings.t('Apply', 'تطبيق'),
              variant: ErpButtonVariant.secondary,
              onPressed: () {
                final parsed = _parseHex(_bgHexCtrl.text);
                if (parsed != null) {
                  if (isDark) {
                    notifier.setDarkCanvas(parsed);
                  } else {
                    notifier.setLightCanvas(parsed);
                  }
                }
              },
            ),
          ],
        ),
        const SizedBox(height: ErpSpacing.md),

        // 5. Sidebar Style
        _SectionLabel(strings.t('SIDEBAR STYLE', 'نمط القائمة الجانبية')),
        const SizedBox(height: ErpSpacing.xs),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final entry in [
              (ErpSidebarStyle.darkExecutive, strings.t('Dark Executive', 'داكن تنفيذي')),
              (ErpSidebarStyle.brandTinted, strings.t('Brand Color', 'بلون النظام')),
              (ErpSidebarStyle.lightClean, strings.t('Light Clean', 'فاتح نقي')),
              (ErpSidebarStyle.midnightBlack, strings.t('Midnight Black', 'أسود ليلي')),
            ])
              ChoiceChip(
                label: Text(entry.$2, style: const TextStyle(fontSize: 12)),
                selected: config.sidebarStyle == entry.$1,
                onSelected: (_) => notifier.setSidebarStyle(entry.$1),
              ),
          ],
        ),
        const SizedBox(height: ErpSpacing.md),

        // 6. Font Size Scale
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _SectionLabel(strings.t('FONT SIZE', 'حجم الخط')),
            ErpBadge(
              label: '${(config.fontScale * 100).round()}%',
              tone: ErpBadgeTone.primary,
            ),
          ],
        ),
        Slider(
          value: config.fontScale,
          min: 0.85,
          max: 1.30,
          divisions: 9,
          activeColor: config.primaryColor,
          onChanged: notifier.setFontScale,
        ),

        // 7. Card Corner Radius
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _SectionLabel(strings.t('CORNER RADIUS', 'انحناء الحواف')),
            ErpBadge(
              label: '${config.cardRadius.round()}px',
              tone: ErpBadgeTone.neutral,
            ),
          ],
        ),
        Slider(
          value: config.cardRadius,
          min: 4,
          max: 24,
          divisions: 10,
          activeColor: config.primaryColor,
          onChanged: notifier.setCardRadius,
        ),

        // 8. Spacing Density
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _SectionLabel(strings.t('LAYOUT DENSITY', 'كثافة الواجهة')),
            ErpBadge(
              label: config.densityScale < 0.95
                  ? strings.t('Compact', 'مضغوط')
                  : config.densityScale > 1.08
                      ? strings.t('Spacious', 'واسع')
                      : strings.t('Balanced', 'متوازن'),
              tone: ErpBadgeTone.neutral,
            ),
          ],
        ),
        Slider(
          value: config.densityScale,
          min: 0.85,
          max: 1.20,
          divisions: 7,
          activeColor: config.primaryColor,
          onChanged: notifier.setDensityScale,
        ),
        const SizedBox(height: ErpSpacing.xs),

        // 9. Visual Effects & Language Toggles
        _SectionLabel(strings.t('EFFECTS & LANGUAGE', 'التأثيرات واللغة')),
        SwitchListTile.adaptive(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: Text(strings.t('Card Shadows & Depth', 'ظلال البطاقات والعمق'),
              style: ErpTypography.body(context)),
          value: config.enableShadows,
          onChanged: notifier.setEnableShadows,
        ),
        SwitchListTile.adaptive(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: Text(strings.t('Animations & Transitions', 'الحركات والانتقالات'),
              style: ErpTypography.body(context)),
          value: config.enableAnimations,
          onChanged: notifier.setEnableAnimations,
        ),
        SwitchListTile.adaptive(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: Text(strings.t('Ambient Background Glow', 'توهج الخلفية المحيطي'),
              style: ErpTypography.body(context)),
          value: config.showAmbientGlow,
          onChanged: notifier.setShowAmbientGlow,
        ),
        SwitchListTile.adaptive(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: Text(strings.t('Arabic Language (RTL)', 'اللغة العربية (RTL)'),
              style: ErpTypography.body(context)),
          value: locale.languageCode == 'ar',
          onChanged: (isAr) {
            ref.read(localeProvider.notifier).state =
                isAr ? const Locale('ar') : const Locale('en');
          },
        ),
        const SizedBox(height: ErpSpacing.md),

        // 10. Save & Reset Actions
        Row(
          children: [
            Expanded(
              child: ErpButton(
                label: strings.t('Reset Defaults', 'استعادة الافتراضي'),
                icon: Icons.restart_alt_rounded,
                variant: ErpButtonVariant.secondary,
                onPressed: notifier.resetToDefaults,
              ),
            ),
            const SizedBox(width: ErpSpacing.xs),
            Expanded(
              child: ErpButton(
                label: strings.t('Save Theme', 'حفظ المظهر'),
                icon: Icons.save_outlined,
                isLoading: _saving,
                onPressed: () => _saveToServer(config, strings),
              ),
            ),
          ],
        ),
        const SizedBox(height: ErpSpacing.sm),
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(text, style: ErpTypography.micro(context));
  }
}

class _ColorDot extends StatelessWidget {
  final Color color;
  final bool selected;
  final bool showBorder;
  final VoidCallback onTap;

  const _ColorDot({
    required this.color,
    required this.selected,
    required this.onTap,
    this.showBorder = false,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(
            color: selected
                ? ErpColors.textPrimary(context)
                : (showBorder ? ErpColors.border(context) : Colors.transparent),
            width: selected ? 2.5 : 1.2,
          ),
          boxShadow: selected ? ErpShadows.brandGlow(alpha: 0.30, color: color) : const [],
        ),
        child: selected
            ? Icon(
                Icons.check_rounded,
                size: 16,
                color: color.computeLuminance() > 0.65 ? Colors.black87 : Colors.white,
              )
            : null,
      ),
    );
  }
}
