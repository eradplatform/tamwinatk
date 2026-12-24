import 'dart:convert';
import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';
import 'package:uuid/uuid.dart';
import '../storage/local_kv_storage.dart';
import '../supabase/supabase_client_config.dart';
import '../sync/canonical_json.dart';

const String _licenseDomain = 'tamwinatak-offline-license-v1';
const List<int> _ed25519SpkiPrefix = [
  0x30, 0x2a, 0x30, 0x05, 0x06, 0x03, 0x2b, 0x65, 0x70, 0x03, 0x21, 0x00,
];

class SignedOfflineLicense {
  final Map<String, dynamic> claims;
  final String signature;
  final String storeName;
  final String deviceUid;

  const SignedOfflineLicense({
    required this.claims,
    required this.signature,
    required this.storeName,
    required this.deviceUid,
  });

  String get licenseId => (claims['license_id'] ?? '').toString();
  String get tenantId => (claims['tenant_id'] ?? '').toString();
  String get deviceId => (claims['device_id'] ?? '').toString();
  String get planId => (claims['plan_id'] ?? '').toString();
  int get deviceLimit => (claims['device_limit'] as num?)?.toInt() ?? 1;
  DateTime? get expiresAt => DateTime.tryParse((claims['expires_at'] ?? '').toString())?.toUtc();
  Map<String, bool> get allowedFeatures {
    final raw = claims['allowed_features'] as Map<String, dynamic>? ?? const {};
    return raw.map((k, v) => MapEntry(k, v == true));
  }

  Map<String, dynamic> toJson() => {
        'claims': claims,
        'signature': signature,
        'storeName': storeName,
        'deviceUid': deviceUid,
      };

  factory SignedOfflineLicense.fromJson(Map<String, dynamic> json) => SignedOfflineLicense(
        claims: (json['claims'] as Map<String, dynamic>?) ?? const {},
        signature: (json['signature'] ?? '').toString(),
        storeName: (json['storeName'] ?? 'تمويناتك').toString(),
        deviceUid: (json['deviceUid'] ?? '').toString(),
      );
}

class LicenseCheckResult {
  final bool valid;
  final bool expired;
  final bool clockRollbackDetected;
  final String? reason;
  final DateTime? expiresAt;

  const LicenseCheckResult({
    required this.valid,
    this.expired = false,
    this.clockRollbackDetected = false,
    this.reason,
    this.expiresAt,
  });
}

class SignedLicenseService {
  SignedLicenseService._();
  static final SignedLicenseService instance = SignedLicenseService._();

  static const _kLicenseKey = 'signed_offline_license';
  static const _kDeviceUidKey = 'device_uid';
  static const _kTrustedTimeKey = 'last_trusted_server_time';
  static const _kLastSyncCursorKey = 'supabase_sync_cursor';
  static const _kLastSyncAtKey = 'supabase_last_sync_at';

  String getOrCreateDeviceUid() {
    final existing = readLocalKv(_kDeviceUidKey);
    if (existing != null && existing.isNotEmpty) return existing;
    final created = const Uuid().v4();
    writeLocalKv(_kDeviceUidKey, created);
    return created;
  }

  void updateTrustedServerTime(DateTime serverTimeUtc) {
    final current = getLastTrustedServerTime();
    if (current == null || serverTimeUtc.isAfter(current)) {
      writeLocalKv(_kTrustedTimeKey, serverTimeUtc.toUtc().toIso8601String());
    }
  }

  DateTime? getLastTrustedServerTime() {
    final raw = readLocalKv(_kTrustedTimeKey);
    if (raw == null || raw.isEmpty) return null;
    return DateTime.tryParse(raw)?.toUtc();
  }

  int getSyncCursor() => int.tryParse(readLocalKv(_kLastSyncCursorKey) ?? '0') ?? 0;
  void setSyncCursor(int cursor) => writeLocalKv(_kLastSyncCursorKey, '$cursor');

  DateTime? getLastSyncAt() {
    final raw = readLocalKv(_kLastSyncAtKey);
    return raw != null ? DateTime.tryParse(raw) : null;
  }

  void setLastSyncAt(DateTime dt) => writeLocalKv(_kLastSyncAtKey, dt.toUtc().toIso8601String());

  SignedOfflineLicense? loadLicense() {
    final raw = readLocalKv(_kLicenseKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      return SignedOfflineLicense.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  void saveLicense(SignedOfflineLicense license) {
    writeLocalKv(_kLicenseKey, jsonEncode(license.toJson()));
  }

  void clearLicense() => deleteLocalKv(_kLicenseKey);

  List<int> _decodeEd25519PublicKey([String? publicKeySpkiB64Override]) {
    final b64 = publicKeySpkiB64Override ?? SupabaseClientConfig.licensePublicKeySpkiB64;
    final der = base64Decode(b64);
    if (der.length == 44) {
      return der.sublist(_ed25519SpkiPrefix.length);
    }
    return der;
  }

  Future<bool> verifySignature(
    Map<String, dynamic> claims,
    String signatureB64, {
    String? publicKeySpkiB64Override,
  }) async {
    try {
      final rawPub = _decodeEd25519PublicKey(publicKeySpkiB64Override);
      final pubKey = SimplePublicKey(rawPub, type: KeyPairType.ed25519);
      final sigBytes = base64Decode(signatureB64);
      final message = utf8.encode('$_licenseDomain:${canonicalJsonEncode(claims)}');
      return await Ed25519().verify(
        Uint8List.fromList(message),
        signature: Signature(sigBytes, publicKey: pubKey),
      );
    } catch (_) {
      return false;
    }
  }

  Future<LicenseCheckResult> verifyLocalLicense({String? publicKeySpkiB64Override}) async {
    final license = loadLicense();
    if (license == null) {
      return const LicenseCheckResult(valid: false, reason: 'NO_LICENSE_INSTALLED');
    }

    final sigOk = await verifySignature(
      license.claims,
      license.signature,
      publicKeySpkiB64Override: publicKeySpkiB64Override,
    );
    if (!sigOk) {
      return const LicenseCheckResult(valid: false, reason: 'INVALID_LICENSE_SIGNATURE');
    }

    final deviceUid = getOrCreateDeviceUid();
    if (license.deviceUid.isNotEmpty && license.deviceUid != deviceUid) {
      return const LicenseCheckResult(valid: false, reason: 'DEVICE_MISMATCH');
    }

    final nowUtc = DateTime.now().toUtc();
    final trusted = getLastTrustedServerTime();
    if (trusted != null && nowUtc.isBefore(trusted.subtract(const Duration(minutes: 2)))) {
      return LicenseCheckResult(
        valid: false,
        clockRollbackDetected: true,
        reason: 'CLOCK_ROLLBACK_DETECTED',
        expiresAt: license.expiresAt,
      );
    }

    final effectiveNow = (trusted != null && trusted.isAfter(nowUtc)) ? trusted : nowUtc;
    final exp = license.expiresAt;
    if (exp == null || !effectiveNow.isBefore(exp)) {
      return LicenseCheckResult(
        valid: false,
        expired: true,
        reason: 'LICENSE_EXPIRED',
        expiresAt: exp,
      );
    }

    return LicenseCheckResult(valid: true, expiresAt: exp);
  }
}
