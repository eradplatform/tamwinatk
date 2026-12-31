import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/design_system/design_system.dart';
import 'core/l10n/erp_strings.dart';
import 'core/router/app_router.dart';
import 'core/services/biometric_auth_service.dart';
import 'core/services/in_app_updater_service.dart';
import 'core/sync/sync_engine.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_provider.dart';
import 'core/widgets/tamwinatak_brand_mark.dart';
import 'features/auth/presentation/auth_provider.dart';

/// Root Material 3 application widget wiring GoRouter, live customizable light/dark themes,
/// global font scaling, English/Arabic (LTR/RTL) localization delegates, biometric unlock
/// gate, silent background update checks, and durable offline outbox sync.
class GroceryErpApp extends ConsumerStatefulWidget {
  const GroceryErpApp({super.key});

  @override
  ConsumerState<GroceryErpApp> createState() => _GroceryErpAppState();
}

/// State that restores the persisted outbox on start and drains it when the network returns.
class _GroceryErpAppState extends ConsumerState<GroceryErpApp>
    with WidgetsBindingObserver {
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;
  bool _autoPromptedBiometric = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Future.microtask(() async {
      await ref.read(authProvider.notifier).verifyActiveLicenseOrLogout();
      if (!mounted) return;
      final hasSession = ref.read(authProvider).accessToken != null;
      if (hasSession) {
        ref.read(biometricLockProvider.notifier).lockIfEnrolledOnStartup();
      }
      ref.read(inAppUpdaterProvider.notifier).silentAutoCheckAndDownload();
    });
    // Restore queued mutations from Drift and replay due ones once the app is up
    ref.read(syncStatusProvider.notifier).initialize();
    // Flip the sync state and drain the queue whenever connectivity returns
    _connectivitySubscription = Connectivity().onConnectivityChanged.listen((results) {
      final isOnline = results.any((result) => result != ConnectivityResult.none);
      final notifier = ref.read(syncStatusProvider.notifier);
      notifier.setConnectionState(
        isOnline ? SyncConnectionState.online : SyncConnectionState.offline,
      );
      if (isOnline) {
        notifier.triggerManualSync();
        ref.read(inAppUpdaterProvider.notifier).silentAutoCheckAndDownload();
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(authProvider.notifier).verifyActiveLicenseOrLogout();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    // Stop listening to platform connectivity events
    _connectivitySubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);
    final themeMode = ref.watch(themeModeProvider);
    final locale = ref.watch(localeProvider);
    final uiConfig = ref.watch(uiCustomizationProvider);
    final auth = ref.watch(authProvider);
    final biometric = ref.watch(biometricLockProvider);

    final showBiometricGate =
        auth.accessToken != null && biometric.enabled && biometric.isLocked;

    if (showBiometricGate && !_autoPromptedBiometric) {
      _autoPromptedBiometric = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ref.read(biometricLockProvider.notifier).verifyAndUnlock(
                localizedReason: 'ضع بصمتك لفتح نظام تمويناتك',
              );
        }
      });
    } else if (!showBiometricGate) {
      _autoPromptedBiometric = false;
    }

    return MaterialApp.router(
      title: 'تمويناتك',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(uiConfig),
      darkTheme: AppTheme.dark(uiConfig),
      themeMode: themeMode,
      locale: locale,
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(
            textScaler: TextScaler.linear(uiConfig.fontScale),
          ),
          child: Stack(
            children: [
              child ?? const SizedBox.shrink(),
              if (showBiometricGate)
                Positioned.fill(
                  child: _BiometricLockOverlay(
                    biometric: biometric,
                    onUnlockTap: () =>
                        ref.read(biometricLockProvider.notifier).verifyAndUnlock(
                              localizedReason: 'ضع بصمتك لفتح نظام تمويناتك',
                            ),
                    onUsePassword: () =>
                        ref.read(authProvider.notifier).logout(),
                  ),
                ),
            ],
          ),
        );
      },
      routerConfig: router,
    );
  }
}

class _BiometricLockOverlay extends StatelessWidget {
  const _BiometricLockOverlay({
    required this.biometric,
    required this.onUnlockTap,
    required this.onUsePassword,
  });

  final BiometricLockState biometric;
  final VoidCallback onUnlockTap;
  final VoidCallback onUsePassword;

  @override
  Widget build(BuildContext context) {
    final strings = ErpStrings.of(context);
    return Material(
      color: ErpColors.canvas(context),
      child: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: ErpCard(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const TamwinatakBrandMark(
                      size: 64,
                      showWordmark: true,
                      showTagline: true,
                    ),
                    const SizedBox(height: 24),
                    Container(
                      width: 76,
                      height: 76,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: ErpColors.primaryOf(context).withValues(alpha: 0.12),
                        border: Border.all(
                          color: ErpColors.primaryOf(context).withValues(alpha: 0.4),
                          width: 2,
                        ),
                      ),
                      child: Icon(
                        Icons.fingerprint_rounded,
                        size: 44,
                        color: ErpColors.primaryOf(context),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      strings.t('Biometric Lock', 'النظام مقفل بالبصمة'),
                      style: ErpTypography.h2(context),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      strings.t(
                        'Verify your fingerprint or Face ID to open Tamwinatak.',
                        'تحقق من بصمتك أو بصمة الوجه لفتح نظام تمويناتك.',
                      ),
                      style: ErpTypography.caption(context),
                      textAlign: TextAlign.center,
                    ),
                    if (biometric.errorMessage != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        biometric.errorMessage!,
                        style: ErpTypography.caption(context)
                            .copyWith(color: ErpColors.danger),
                        textAlign: TextAlign.center,
                      ),
                    ],
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      child: ErpButton(
                        label: strings.t('Unlock with Fingerprint', 'فتح بالبصمة'),
                        icon: Icons.fingerprint_rounded,
                        isLoading: biometric.isAuthenticating,
                        onPressed: biometric.isAuthenticating ? null : onUnlockTap,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: onUsePassword,
                      child: Text(
                        strings.t(
                          'Sign in with Password instead',
                          'تسجيل الدخول بكلمة المرور بدلاً من ذلك',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
