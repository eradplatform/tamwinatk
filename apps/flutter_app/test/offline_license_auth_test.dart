import 'dart:convert';
import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_erp/core/licensing/offline_auth_service.dart';
import 'package:grocery_erp/core/licensing/signed_license_service.dart';
import 'package:grocery_erp/core/sync/canonical_json.dart';

void main() {
  test('SignedLicenseService verifies ephemeral Ed25519 signature, expiration, and clock rollback', () async {
    final keyPair = await Ed25519().newKeyPair();
    final pubKey = await keyPair.extractPublicKey();
    final pubSpkiB64 = base64Encode([
      0x30, 0x2a, 0x30, 0x05, 0x06, 0x03, 0x2b, 0x65, 0x70, 0x03, 0x21, 0x00,
      ...pubKey.bytes,
    ]);

    Future<String> signClaims(Map<String, dynamic> claims) async {
      final msg = utf8.encode('tamwinatak-offline-license-v1:${canonicalJsonEncode(claims)}');
      final sig = await Ed25519().sign(Uint8List.fromList(msg), keyPair: keyPair);
      return base64Encode(sig.bytes);
    }

    final svc = SignedLicenseService.instance;
    final deviceUid = svc.getOrCreateDeviceUid();

    final validClaims = {
      'license_id': 'lic-1',
      'tenant_id': 'ten-1',
      'device_id': 'dev-1',
      'plan_id': 'plan-1',
      'issued_at': DateTime.now().toUtc().toIso8601String(),
      'expires_at': DateTime.now().toUtc().add(const Duration(days: 30)).toIso8601String(),
      'allowed_features': {'pos': true, 'inventory': true},
      'device_limit': 2,
      'license_version': 1,
    };
    final validSig = await signClaims(validClaims);

    svc.saveLicense(SignedOfflineLicense(
      claims: validClaims,
      signature: validSig,
      storeName: 'تمويناتك',
      deviceUid: deviceUid,
    ));

    final okRes = await svc.verifyLocalLicense(publicKeySpkiB64Override: pubSpkiB64);
    expect(okRes.valid, isTrue);

    // Tampered claims must fail signature verification
    final tampered = Map<String, dynamic>.from(validClaims)..['device_limit'] = 999;
    svc.saveLicense(SignedOfflineLicense(
      claims: tampered,
      signature: validSig,
      storeName: 'تمويناتك',
      deviceUid: deviceUid,
    ));
    final badSig = await svc.verifyLocalLicense(publicKeySpkiB64Override: pubSpkiB64);
    expect(badSig.valid, isFalse);
    expect(badSig.reason, 'INVALID_LICENSE_SIGNATURE');

    // Clock rollback detection: trusted server time ahead of device clock
    svc.saveLicense(SignedOfflineLicense(
      claims: validClaims,
      signature: validSig,
      storeName: 'تمويناتك',
      deviceUid: deviceUid,
    ));
    svc.updateTrustedServerTime(DateTime.now().toUtc().add(const Duration(hours: 2)));
    final rollback = await svc.verifyLocalLicense(publicKeySpkiB64Override: pubSpkiB64);
    expect(rollback.valid, isFalse);
    expect(rollback.clockRollbackDetected, isTrue);
    expect(rollback.reason, 'CLOCK_ROLLBACK_DETECTED');
  });

  test('OfflineAuthService hashes and verifies local owner/employee credentials', () {
    final auth = OfflineAuthService.instance;
    auth.upsertLocalUser(
      tenantId: 'ten-1',
      username: 'cashier_1',
      fullName: 'أحمد الكاشير',
      password: 'SecretPin#1',
      roleCode: 'CASHIER',
      permissions: const ['pos.checkout'],
    );

    final ok = auth.authenticateOffline('cashier_1', 'SecretPin#1');
    expect(ok, isNotNull);
    expect(ok!.roleCode, 'CASHIER');
    expect(auth.authenticateOffline('cashier_1', 'WrongPass'), isNull);
  });
}
