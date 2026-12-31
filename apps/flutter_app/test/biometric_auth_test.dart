import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_erp/core/licensing/signed_license_service.dart';
import 'package:grocery_erp/core/services/biometric_auth_service.dart';
import 'package:grocery_erp/features/auth/data/auth_session_storage.dart';
import 'package:grocery_erp/features/auth/presentation/auth_provider.dart';

class _FakeBiometricAdapter implements BiometricAdapter {
  _FakeBiometricAdapter({this.supported = true, this.authResult = true});

  bool supported;
  bool authResult;
  int authCalls = 0;

  @override
  Future<bool> isSupported() async => supported;

  @override
  Future<bool> authenticate({required String localizedReason}) async {
    authCalls++;
    return authResult;
  }
}

void main() {
  setUp(() async {
    SignedLicenseService.instance.clearLicense();
    clearStoredAuthJson();
    BiometricAuthService.instance.setBiometricEnabledSync(false);
  });

  tearDown(() async {
    clearStoredAuthJson();
    BiometricAuthService.instance.setBiometricEnabledSync(false);
  });

  test('BiometricLockNotifier enrolls, locks on startup, and unlocks after fingerprint',
      () async {
    final fake = _FakeBiometricAdapter(supported: true, authResult: true);
    BiometricAuthService.instance.setAdapterForTesting(fake);

    final container = ProviderContainer();
    addTearDown(container.dispose);

    const dummySession = AuthState(
      accessToken: 'offline-owner-1',
      tenantId: 't-1',
      username: 'owner',
      roleCode: 'OWNER',
      isPlatformAdmin: true,
    );

    final enabled = await container.read(biometricLockProvider.notifier).setEnabled(
          enable: true,
          localizedReason: 'Enable fingerprint unlock',
          currentAuthJson: jsonEncode(dummySession.toJson()),
        );
    expect(enabled, isTrue);
    expect(BiometricAuthService.instance.hasEnrolledBiometricSession(), isTrue);
    expect(fake.authCalls, 1);

    container.read(biometricLockProvider.notifier).lockIfEnrolledOnStartup();
    expect(container.read(biometricLockProvider).isLocked, isTrue);

    final unlocked = await container
        .read(biometricLockProvider.notifier)
        .verifyAndUnlock(localizedReason: 'Unlock app');
    expect(unlocked, isTrue);
    expect(container.read(biometricLockProvider).isLocked, isFalse);

    await container.read(biometricLockProvider.notifier).setEnabled(
          enable: false,
          localizedReason: 'Disable',
        );
    expect(BiometricAuthService.instance.hasEnrolledBiometricSession(), isFalse);
  });

  test('AuthNotifier.loginWithBiometric restores valid platform admin session',
      () async {
    final fake = _FakeBiometricAdapter(supported: true, authResult: true);
    BiometricAuthService.instance.setAdapterForTesting(fake);

    const saved = AuthState(
      accessToken: 'adm-tok-123',
      username: 'admin',
      fullName: 'Platform Admin',
      roleCode: 'PLATFORM_ADMIN',
      isPlatformAdmin: true,
    );
    BiometricAuthService.instance.setBiometricEnabledSync(
      true,
      currentAuthJson: jsonEncode(saved.toJson()),
    );

    final container = ProviderContainer();
    addTearDown(container.dispose);

    final ok = await container.read(authProvider.notifier).loginWithBiometric();
    expect(ok, isTrue);
    expect(container.read(authProvider).username, 'admin');
    expect(container.read(authProvider).accessToken, 'adm-tok-123');
    expect(container.read(biometricLockProvider).isLocked, isFalse);
  });

  test('AuthNotifier.loginWithBiometric refuses entry if store license is missing/expired',
      () async {
    final fake = _FakeBiometricAdapter(supported: true, authResult: true);
    BiometricAuthService.instance.setAdapterForTesting(fake);

    const expiredStoreSession = AuthState(
      accessToken: 'offline-owner-1',
      tenantId: 'tenant-1',
      username: 'owner',
      roleCode: 'OWNER',
      isPlatformAdmin: false,
    );
    BiometricAuthService.instance.setBiometricEnabledSync(
      true,
      currentAuthJson: jsonEncode(expiredStoreSession.toJson()),
    );

    final container = ProviderContainer();
    addTearDown(container.dispose);

    final ok = await container.read(authProvider.notifier).loginWithBiometric();
    expect(ok, isFalse);
    expect(container.read(authProvider).accessToken, isNull);
    expect(fake.authCalls, 0);
  });
}
