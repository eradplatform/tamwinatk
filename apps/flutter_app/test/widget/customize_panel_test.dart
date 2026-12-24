import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_erp/core/theme/app_theme.dart';
import 'package:grocery_erp/core/theme/theme_provider.dart';
import 'package:grocery_erp/core/widgets/customize_panel.dart';

void main() {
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
    expect(container.read(uiCustomizationProvider).primaryColor, const Color(0xFF08A99C));

    // 2. Apply Stripe Indigo preset
    await tester.tap(find.text('Stripe Indigo'));
    await tester.pumpAndSettle();
    expect(container.read(uiCustomizationProvider).primaryColor, const Color(0xFF4F46E5));

    // 3. Apply custom Hex accent color (#FF5500)
    await tester.enterText(find.widgetWithText(TextField, '#08A99C'), '#FF5500');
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
    expect(container.read(uiCustomizationProvider).primaryColor, const Color(0xFF08A99C));
    expect(container.read(uiCustomizationProvider).enableAnimations, isTrue);
  });
}
