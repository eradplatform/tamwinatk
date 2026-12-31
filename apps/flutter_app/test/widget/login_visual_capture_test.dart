import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_erp/core/theme/app_theme.dart';
import 'package:grocery_erp/core/theme/theme_provider.dart';
import 'package:grocery_erp/features/auth/presentation/auth_provider.dart';
import 'package:grocery_erp/features/auth/presentation/login_screen.dart';
import 'package:grocery_erp/features/auth/presentation/register_screen.dart';

class _TestAuthNotifier extends AuthNotifier {
  @override
  AuthState build() => const AuthState();
}

Widget _wrapLogin(Widget child, {Locale initialLocale = const Locale('en')}) {
  return ProviderScope(
    key: UniqueKey(),
    overrides: [
      authProvider.overrideWith(() => _TestAuthNotifier()),
      localeProvider.overrideWith((ref) => initialLocale),
    ],
    child: Consumer(
      builder: (context, ref, _) {
        final locale = ref.watch(localeProvider);
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          locale: locale,
          supportedLocales: const [Locale('en'), Locale('ar')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: child,
        );
      },
    ),
  );
}

Future<void> _pumpAndPrecache(WidgetTester tester, Widget child, Size size,
    {Locale locale = const Locale('en')}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  await tester.pumpWidget(_wrapLogin(child, initialLocale: locale));
  await tester.runAsync(() async {
    final ctx = tester.element(find.byType(child.runtimeType));
    await precacheImage(const AssetImage('assets/images/grocery_boy.png'), ctx);
    await precacheImage(const AssetImage('assets/branding/app_icon_new.png'), ctx);
  });
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('LoginScreen matches 350x818 mobile & 1366x768 desktop split layouts',
      (tester) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    // 1. Mobile Reference Portrait: 350 x 818
    await _pumpAndPrecache(tester, const LoginScreen(), const Size(350, 818));
    expect(find.text('Hello,\nSign in!'), findsOneWidget);
    expect(find.text('Enter your Email'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.text('Remember me'), findsOneWidget);
    expect(find.text('Forgot Password?'), findsOneWidget);
    expect(find.text('Sign In'), findsOneWidget);
    // The Google section only renders when GOOGLE_CLIENT_ID is set at build time.
    expect(find.text("Don't have account? "), findsOneWidget);
    expect(find.text('Sign up'), findsOneWidget);

    if (Platform.isWindows) {
      await expectLater(
        find.byType(LoginScreen),
        matchesGoldenFile('goldens/login_350x818.png'),
      );
    }

    // 2. Desktop / Web Split Screen: 1366 x 768
    await _pumpAndPrecache(tester, const LoginScreen(), const Size(1366, 768));
    expect(find.text('Hello,\nSign in!'), findsOneWidget);
    expect(find.text('Sign In'), findsOneWidget);

    if (Platform.isWindows) {
      await expectLater(
        find.byType(LoginScreen),
        matchesGoldenFile('goldens/login_desktop_1366x768.png'),
      );
    }
  });

  testWidgets('LoginScreen & RegisterScreen render cleanly across small mobile, landscape, tablet, desktop & RTL',
      (tester) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    // Validation & Remember me check on mobile 350x818
    await _pumpAndPrecache(tester, const LoginScreen(), const Size(350, 818));
    await tester.tap(find.text('Remember me'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign In'));
    await tester.pumpAndSettle();
    expect(find.text('Please enter your email or username'), findsOneWidget);
    expect(find.text('Please enter your password'), findsOneWidget);

    // Small Mobile: 320 x 568 (no RenderFlex overflow)
    await _pumpAndPrecache(tester, const LoginScreen(), const Size(320, 568));
    expect(find.text('Sign In'), findsOneWidget);

    // Mobile Landscape Split: 812 x 375
    await _pumpAndPrecache(tester, const LoginScreen(), const Size(812, 375));
    expect(find.text('Sign In'), findsOneWidget);

    // Windows 150%-scaled PC / Split Desktop (853 x 540) -> full-width split layout
    await _pumpAndPrecache(tester, const LoginScreen(), const Size(853, 540));
    expect(find.text('Sign In'), findsOneWidget);

    // Tablet Portrait Wide (768 x 1024) -> full-width split layout (>= 700px)
    await _pumpAndPrecache(tester, const LoginScreen(), const Size(768, 1024));
    expect(find.text('Hello,\nSign in!'), findsOneWidget);
    expect(find.text('Sign In'), findsOneWidget);

    // Arabic RTL Mobile 350x818 & Desktop 1440x900
    await _pumpAndPrecache(tester, const LoginScreen(), const Size(350, 818),
        locale: const Locale('ar'));
    expect(find.text('تسجيل الدخول'), findsOneWidget);

    await _pumpAndPrecache(tester, const LoginScreen(), const Size(1440, 900),
        locale: const Locale('ar'));
    expect(find.text('مرحباً،\nسجل الدخول!'), findsOneWidget);

    // RegisterScreen Desktop Split 1440x900 & Mobile 350x818
    await _pumpAndPrecache(tester, const RegisterScreen(), const Size(1440, 900));
    expect(find.text('Create Your Account'), findsOneWidget);
    expect(find.text('Sign up'), findsOneWidget);

    await _pumpAndPrecache(tester, const RegisterScreen(), const Size(350, 818));
    expect(find.text('Create Your Account'), findsOneWidget);
  });
}
