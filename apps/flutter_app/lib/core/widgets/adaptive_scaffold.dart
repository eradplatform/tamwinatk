import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../theme/theme_provider.dart';
import 'sync_status_badge.dart';

/// Cross-platform responsive application shell adapting navigation between
/// Desktop extended rail, Tablet compact rail, and Mobile bottom NavigationBar.
class AdaptiveScaffold extends ConsumerWidget {
  /// Active GoRouter path used to highlight the selected navigation item
  final String currentLocation;
  /// Active feature screen rendered inside the shell body
  final Widget child;

  /// Creates an AdaptiveScaffold wrapping the active route child.
  const AdaptiveScaffold({
    super.key,
    required this.currentLocation,
    required this.child,
  });

  /// Ordered list of (route, icon, label) tuples driving rail and bottom bar destinations
  static const _destinations = [
    ('/dashboard', Icons.dashboard_outlined, 'Dashboard'),
    ('/pos', Icons.point_of_sale_outlined, 'POS'),
    ('/products', Icons.inventory_2_outlined, 'Products'),
    ('/inventory', Icons.warehouse_outlined, 'Inventory'),
    ('/purchasing', Icons.shopping_cart_outlined, 'Purchasing'),
    ('/accounting', Icons.account_balance_outlined, 'Accounting'),
    ('/sync', Icons.sync_outlined, 'Sync'),
    ('/settings', Icons.settings_outlined, 'Settings'),
  ];

  /// Computes the active destination index matching [currentLocation], defaulting to 0.
  int get _selectedIndex {
    // Match current URI prefix against configured destinations
    final idx = _destinations.indexWhere((d) => currentLocation.startsWith(d.$1));
    return idx >= 0 ? idx : 0;
  }

  /// Builds the responsive Scaffold with AppBar actions, NavigationRail, and optional bottom bar.
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Read current viewport width to determine responsive breakpoint
    final width = MediaQuery.sizeOf(context).width;
    // Desktop / wide Web breakpoint (>= 1024px)
    final isDesktop = width >= 1024;
    // Tablet breakpoint (600px - 1023px)
    final isTablet = width >= 600 && width < 1024;
    // Read active locale for language toggle button
    final locale = ref.watch(localeProvider);

    // Return responsive Material Scaffold
    return Scaffold(
      appBar: AppBar(
        title: const Text('تمويناتك'),
        actions: [
          // Live online/offline/pending sync indicator chip
          const SyncStatusBadge(),
          const SizedBox(width: 8),
          // Quick toggle between English (LTR) and Arabic (RTL)
          IconButton(
            tooltip: 'Toggle Language (AR/EN)',
            icon: const Icon(Icons.language),
            onPressed: () {
              ref.read(localeProvider.notifier).state =
                  locale.languageCode == 'en' ? const Locale('ar') : const Locale('en');
            },
          ),
          // Quick toggle between Light and Dark Material 3 themes
          IconButton(
            tooltip: 'Toggle Theme',
            icon: const Icon(Icons.brightness_6_outlined),
            onPressed: () {
              final current = ref.read(themeModeProvider);
              ref.read(themeModeProvider.notifier).state =
                  current == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Row(
        children: [
          // Show side NavigationRail on Desktop (extended) and Tablet (compact)
          if (isDesktop || isTablet)
            NavigationRail(
              extended: isDesktop,
              selectedIndex: _selectedIndex,
              onDestinationSelected: (index) => context.go(_destinations[index].$1),
              destinations: _destinations
                  .map(
                    (d) => NavigationRailDestination(
                      icon: Icon(d.$2),
                      label: Text(d.$3),
                    ),
                  )
                  .toList(),
            ),
          // Render active route content filling remaining width
          Expanded(child: child),
        ],
      ),
      // Show bottom NavigationBar with top 4 primary modules on narrow Mobile viewports
      bottomNavigationBar: (!isDesktop && !isTablet)
          ? NavigationBar(
              selectedIndex: _selectedIndex.clamp(0, 3),
              onDestinationSelected: (index) => context.go(_destinations[index].$1),
              destinations: _destinations
                  .take(4)
                  .map(
                    (d) => NavigationDestination(
                      icon: Icon(d.$2),
                      label: d.$3,
                    ),
                  )
                  .toList(),
            )
          : null,
    );
  }
}
