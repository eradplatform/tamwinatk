import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_erp/features/auth/presentation/auth_provider.dart';

void main() {
  test('AuthState serializes and restores full session state cleanly for page reload', () {
    const original = AuthState(
      accessToken: 'jwt-access-123',
      refreshToken: 'jwt-refresh-456',
      sessionId: 'sess-1',
      tenantId: 'ten-1',
      username: 'admin',
      fullName: 'System Admin',
      fullNameAr: 'مدير النظام',
      role: 'SuperAdmin',
      roleCode: 'SUPER_ADMIN',
      companyId: 'comp-1',
      branchId: 'br-1',
      mustChangePassword: false,
      permissions: ['products.write', 'sales.read'],
      entitlements: {'pos': true, 'accounting': true},
    );

    final encoded = jsonEncode(original.toJson());
    final restored = AuthState.fromJson(jsonDecode(encoded) as Map<String, dynamic>);

    expect(restored.accessToken, original.accessToken);
    expect(restored.refreshToken, original.refreshToken);
    expect(restored.sessionId, original.sessionId);
    expect(restored.tenantId, original.tenantId);
    expect(restored.username, original.username);
    expect(restored.fullName, original.fullName);
    expect(restored.fullNameAr, original.fullNameAr);
    expect(restored.role, original.role);
    expect(restored.roleCode, original.roleCode);
    expect(restored.companyId, original.companyId);
    expect(restored.branchId, original.branchId);
    expect(restored.mustChangePassword, false);
    expect(restored.permissions, ['products.write', 'sales.read']);
    expect(restored.entitlements, {'pos': true, 'accounting': true});
    expect(restored.hasPermission('products.write'), true);
    expect(restored.hasEntitlement('pos'), true);
  });
}
