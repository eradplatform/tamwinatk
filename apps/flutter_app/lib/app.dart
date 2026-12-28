import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/router/app_router.dart';
import 'core/sync/sync_engine.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_provider.dart';
import 'features/auth/presentation/auth_provider.dart';

/// Root Material 3 application widget wiring GoRouter, live customizable light/dark themes,
/// global font scaling, English/Arabic (LTR/RTL) localization delegates, and the
/// durable offline outbox drain on connectivity return.
class GroceryErpApp extends ConsumerStatefulWidget {
  const GroceryErpApp({super.key});

  @override
  ConsumerState<GroceryErpApp> createState() => _GroceryErpAppState();
}

/// State that restores the persisted outbox on start and drains it when the network returns.
class _GroceryErpAppState extends ConsumerState<GroceryErpApp>
    with WidgetsBindingObserver {
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Future.microtask(() => ref.read(authProvider.notifier).verifyActiveLicenseOrLogout());
    // Restore queued mutations from Drift and replay due ones once the app is up
    ref.read(syncStatusProvider.notifier).initialize();
    // Flip the sync state and drain the queue whenever connectivity returns
    _connectivitySubscription = Connectivity().onConnectivityChanged.listen((results) {
      final isOnline = results.any((result) => result != ConnectivityResult.none);
      final notifier = ref.read(syncStatusProvider.notifier);
      notifier.setConnectionState(
        isOnline ? SyncConnectionState.online : SyncConnectionState.offline,
      );
      if (isOnline) notifier.triggerManualSync();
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
          child: child ?? const SizedBox.shrink(),
        );
      },
      routerConfig: router,
    );
  }
}
