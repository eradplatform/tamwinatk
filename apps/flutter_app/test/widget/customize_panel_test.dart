import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_erp/core/theme/app_theme.dart';
import 'package:grocery_erp/core/theme/theme_provider.dart';
import 'package:grocery_erp/core/widgets/customize_panel.dart';

void main() {
  setUp(() {
    UiCustomizationNotifier.clearPersistedCustomization();
  });

  tearDown(() {
    UiCustomizationNotifier.clearPersistedCustomization();
  });

  testWidgets('CustomizePanelContent updates accent, background, sidebar, sliders & resets cleanly',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    late ProviderContainer container;

    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          localeProvider.overrideWith((ref) => const Locale('en')),
        ],
        child: Consumer(
          builder: (context, ref, _) {
            container = ProviderScope.containerOf(context);
            final uiConfig = ref.watch(uiCustomizationProvider);
            final mode = ref.watch(themeModeProvider);
            final locale = ref.watch(localeProvider);
            return MaterialApp(
              theme: AppTheme.light(uiConfig),
              darkTheme: AppTheme.dark(uiConfig),
              themeMode: mode,
              locale: locale,
              supportedLocales: const [Locale('en'), Locale('ar')],
              localizationsDelegates: const [
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              home: const Scaffold(
                body: SingleChildScrollView(
                  padding: EdgeInsets.all(16),
                  child: CustomizePanelContent(),
                ),
              ),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Default state
    expect(container.read(uiCustomizationProvider).primaryColor, const Color(0xFF0D6EFD));

    // 2. Apply Stripe Indigo preset
    await tester.tap(find.text('Stripe Indigo'));
    await tester.pumpAndSettle();
    expect(container.read(uiCustomizationProvider).primaryColor, const Color(0xFF4F46E5));

    // 3. Apply custom Hex accent color (#FF5500)
    await tester.enterText(find.byType(TextField).first, '#FF5500');
    await tester.tap(find.text('Apply').first);
    await tester.pumpAndSettle();
    expect(container.read(uiCustomizationProvider).primaryColor, const Color(0xFFFF5500));

    // 4. Switch Sidebar Style to Light Clean
    await tester.ensureVisible(find.text('Light Clean'));
    await tester.tap(find.text('Light Clean'));
    await tester.pumpAndSettle();
    expect(container.read(uiCustomizationProvider).sidebarStyle, ErpSidebarStyle.lightClean);

    // 5. Toggle Animations off & back via Reset Defaults
    await tester.ensureVisible(find.text('Animations & Transitions'));
    await tester.tap(find.text('Animations & Transitions'));
    await tester.pumpAndSettle();
    expect(container.read(uiCustomizationProvider).enableAnimations, isFalse);

    await tester.ensureVisible(find.text('Reset Defaults'));
    await tester.tap(find.text('Reset Defaults'));
    await tester.pumpAndSettle();
    expect(container.read(uiCustomizationProvider).primaryColor, const Color(0xFF0D6EFD));
    expect(container.read(uiCustomizationProvider).enableAnimations, isTrue);
  });

  test('UI customization, colors, themeMode, and locale persist across app restarts', () {
    final c1 = ProviderContainer();
    addTearDown(c1.dispose);

    final notifier1 = c1.read(uiCustomizationProvider.notifier);
    notifier1.setPrimaryColor(const Color(0xFF10B981));
    notifier1.setLightCanvas(const Color(0xFFECFDF5));
    notifier1.setDarkCanvas(const Color(0xFF041A1C));
    notifier1.setSidebarStyle(ErpSidebarStyle.brandTinted);
    notifier1.setFontScale(1.15);
    notifier1.setCardRadius(20.0);
    notifier1.setDensityScale(0.90);
    notifier1.setEnableShadows(false);
    notifier1.setEnableAnimations(false);
    notifier1.setShowAmbientGlow(false);
    c1.read(themeModeProvider.notifier).state = ThemeMode.dark;
    c1.read(localeProvider.notifier).state = const Locale('en');

    // Simulate closing the app and starting with a fresh ProviderContainer
    final c2 = ProviderContainer();
    addTearDown(c2.dispose);

    final restored = c2.read(uiCustomizationProvider);
    expect(restored.primaryColor, const Color(0xFF10B981));
    expect(restored.lightCanvasColor, const Color(0xFFECFDF5));
    expect(restored.darkCanvasColor, const Color(0xFF041A1C));
    expect(restored.sidebarStyle, ErpSidebarStyle.brandTinted);
    expect(restored.fontScale, closeTo(1.15, 0.001));
    expect(restored.cardRadius, closeTo(20.0, 0.001));
    expect(restored.densityScale, closeTo(0.90, 0.001));
    expect(restored.enableShadows, isFalse);
    expect(restored.enableAnimations, isFalse);
    expect(restored.showAmbientGlow, isFalse);
    expect(c2.read(themeModeProvider), ThemeMode.dark);
    expect(c2.read(localeProvider).languageCode, 'en');
  });
}
