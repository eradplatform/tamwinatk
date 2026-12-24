import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_erp/core/theme/app_theme.dart';
import 'package:grocery_erp/features/admin/presentation/users_roles_screen.dart';
import 'package:grocery_erp/features/settings/presentation/settings_screen.dart';

void main() {
  testWidgets('UsersRolesScreen and SettingsScreen render Phase 10 data & tabs',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    Widget wrap(Widget child) => ProviderScope(
          key: UniqueKey(),
          overrides: [
            adminUsersProvider.overrideWith(
              (ref) async => [
                {
                  'id': 'u-1',
                  'username': 'admin',
                  'fullName': 'System Admin',
                  'status': 'ACTIVE',
                  'role': {'name': 'SuperAdmin'},
                },
              ],
            ),
            adminRolesProvider.overrideWith(
              (ref) async => [
                {
                  'id': 'r-1',
                  'code': 'SUPER_ADMIN',
                  'name': 'SuperAdmin',
                  'isSystem': true,
                  'permissions': [
                    {'permission': {'code': '*'}}
                  ],
                },
              ],
            ),
            adminPermissionsProvider.overrideWith((ref) async => const []),
            adminAuditLogsProvider.overrideWith(
              (ref) async => [
                {
                  'id': 'log-1',
                  'action': 'BACKUP_CREATED',
                  'entityType': 'BACKUP',
                  'entityId': 'b-1',
                  'ipAddress': '127.0.0.1',
                  'createdAt': '2026-12-06T10:00:00.000Z',
                  'user': {'username': 'admin', 'fullName': 'System Admin'},
                },
              ],
            ),
            systemSettingsProvider.overrideWith(
              (ref) async => [
                {'key': 'tax_rate_percent', 'value': '15'},
              ],
            ),
            backupsListProvider.overrideWith(
              (ref) async => [
                {
                  'id': 'grocery_erp_2026.sql',
                  'fileName': 'grocery_erp_2026.sql',
                  'sizeBytes': 128,
                  'createdAt': '2026-12-06T10:00:00.000Z',
                },
              ],
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(body: child),
          ),
        );

    // 1. UsersRolesScreen (Users, Roles & Audit Logs tabs)
    await tester.pumpWidget(wrap(const UsersRolesScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Users, Roles & Audit Logs'), findsOneWidget);
    expect(find.text('System Admin'), findsOneWidget);

    await tester.tap(find.text('Roles & Permissions'));
    await tester.pumpAndSettle();
    expect(find.text('SUPER_ADMIN'), findsOneWidget);

    await tester.tap(find.text('Audit Logs'));
    await tester.pumpAndSettle();
    expect(find.text('BACKUP_CREATED'), findsOneWidget);

    // 2. SettingsScreen (Appearance & Alerts, Store Configuration, Database Backups)
    await tester.pumpWidget(wrap(const SettingsScreen()));
    await tester.pumpAndSettle();
    expect(find.text('System Settings & Administration'), findsOneWidget);
    expect(find.text('Automated Condition Alert Engine'), findsOneWidget);

    await tester.tap(find.text('Store Configuration'));
    await tester.pumpAndSettle();
    expect(find.text('tax_rate_percent'), findsOneWidget);

    await tester.tap(find.text('Database Backups'));
    await tester.pumpAndSettle();
    expect(find.text('grocery_erp_2026.sql'), findsOneWidget);
  });
}
