import 'dart:convert';
import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';

const String eradLeaseDomain = 'erad-offline-lease-v1';
const int currentLeaseVersion = 1;
const int clockSkewToleranceMs = 60000;

/// Ed25519 SPKI DER prefix: 30 2a 30 05 06 03 2b 65 70 03 21 00 (12 bytes) + 32-byte key.
const List<int> _ed25519SpkiPrefix = [
  0x30, 0x2a, 0x30, 0x05, 0x06, 0x03, 0x2b, 0x65, 0x70, 0x03, 0x21, 0x00,
];

class EradOfflineLeasePayload {
  final int leaseVersion;
  final String kid;
  final String customerId;
  final String subscriptionId;
  final String appSlug;
  final String deviceId;
  final String status;
  final Map<String, bool> entitlements;
  final int issuedAt;
  final int? expiresAt;
  final int gracePeriodHours;
  final int? graceUntil;
  final String nonce;

  const EradOfflineLeasePayload({
    required this.leaseVersion,
    required this.kid,
    required this.customerId,
    required this.subscriptionId,
    required this.appSlug,
    required this.deviceId,
    required this.status,
    required this.entitlements,
    required this.issuedAt,
    required this.expiresAt,
    required this.gracePeriodHours,
    required this.graceUntil,
    required this.nonce,
  });

  factory EradOfflineLeasePayload.fromJson(Map<String, dynamic> json) {
    final rawEnt = (json['entitlements'] as Map<String, dynamic>?) ?? {};
    return EradOfflineLeasePayload(
      leaseVersion: (json['leaseVersion'] as num).toInt(),
      kid: json['kid'] as String,
      customerId: json['customerId'] as String,
      subscriptionId: json['subscriptionId'] as String,
      appSlug: json['appSlug'] as String,
      deviceId: json['deviceId'] as String,
      status: json['status'] as String,
      entitlements: rawEnt.map((k, v) => MapEntry(k, v == true)),
      issuedAt: (json['issuedAt'] as num).toInt(),
      expiresAt: (json['expiresAt'] as num?)?.toInt(),
      gracePeriodHours: (json['gracePeriodHours'] as num).toInt(),
      graceUntil: (json['graceUntil'] as num?)?.toInt(),
      nonce: json['nonce'] as String,
    );
  }

  Map<String, dynamic> toJson() => {
        'leaseVersion': leaseVersion,
        'kid': kid,
        'customerId': customerId,
        'subscriptionId': subscriptionId,
        'appSlug': appSlug,
        'deviceId': deviceId,
        'status': status,
        'entitlements': entitlements,
        'issuedAt': issuedAt,
        'expiresAt': expiresAt,
        'gracePeriodHours': gracePeriodHours,
        'graceUntil': graceUntil,
        'nonce': nonce,
      };
}

class EradSignedLease {
  final EradOfflineLeasePayload lease;
  final String signature;
  final String? publicKeyPem;

  const EradSignedLease({
    required this.lease,
    required this.signature,
    this.publicKeyPem,
  });

  factory EradSignedLease.fromJson(Map<String, dynamic> json) {
    return EradSignedLease(
      lease: EradOfflineLeasePayload.fromJson(json['lease'] as Map<String, dynamic>),
      signature: json['signature'] as String,
      publicKeyPem: json['publicKeyPem'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        'lease': lease.toJson(),
        'signature': signature,
        if (publicKeyPem != null) 'publicKeyPem': publicKeyPem,
      };
}

class EradLeaseVerificationResult {
  final bool valid;
  final bool inGrace;
  final bool readOnly;
  final String? reason;

  const EradLeaseVerificationResult({
    required this.valid,
    required this.inGrace,
    required this.readOnly,
    this.reason,
  });
}

/// Produces the exact canonical message signed by ERAD `canonicalLeaseMessage`.
String canonicalEradLeaseMessage(EradOfflineLeasePayload lease) {
  final sortedKeys = lease.entitlements.keys.toList()..sort();
  final sortedEnt = <String, bool>{
    for (final k in sortedKeys) k: lease.entitlements[k] == true,
  };
  final payloadJson = jsonEncode({
    'leaseVersion': lease.leaseVersion,
    'kid': lease.kid,
    'customerId': lease.customerId,
    'subscriptionId': lease.subscriptionId,
    'appSlug': lease.appSlug,
    'deviceId': lease.deviceId,
    'status': lease.status,
    'entitlements': sortedEnt,
    'issuedAt': lease.issuedAt,
    'expiresAt': lease.expiresAt,
    'gracePeriodHours': lease.gracePeriodHours,
    'graceUntil': lease.graceUntil,
    'nonce': lease.nonce,
  });
  return '$eradLeaseDomain:$payloadJson';
}

Uint8List? extractEd25519RawPublicKey(String pem) {
  try {
    final lines = pem
        .replaceAll('\r', '')
        .split('\n')
        .where((l) => l.trim().isNotEmpty && !l.startsWith('-----'))
        .join('');
    final der = base64Decode(lines);
    if (der.length != 44) return null;
    for (var i = 0; i < _ed25519SpkiPrefix.length; i++) {
      if (der[i] != _ed25519SpkiPrefix[i]) return null;
    }
    return Uint8List.sublistView(der, 12, 44);
  } catch (_) {
    return null;
  }
}

Uint8List? _decodeBase64Url(String input) {
  try {
    final normalized = base64Url.normalize(input.trim());
    return base64Url.decode(normalized);
  } catch (_) {
    return null;
  }
}

/// Verifies an ERAD Ed25519 offline lease strictly using configured public keys.
/// Unknown `kid` fails closed.
Future<EradLeaseVerificationResult> verifyEradOfflineLease({
  required EradOfflineLeasePayload lease,
  required String signature,
  required Map<String, String> publicKeysByKid,
  String? expectedCustomerId,
  String expectedAppSlug = 'grocery',
  String? expectedDeviceId,
  int? localNowMs,
  int? lastSeenServerTimeMs,
}) async {
  if (lease.leaseVersion != currentLeaseVersion) {
    return const EradLeaseVerificationResult(
      valid: false,
      inGrace: false,
      readOnly: true,
      reason: 'UNSUPPORTED_VERSION',
    );
  }

  if ((expectedCustomerId != null && lease.customerId != expectedCustomerId) ||
      lease.appSlug != expectedAppSlug ||
      (expectedDeviceId != null && lease.deviceId != expectedDeviceId)) {
    return const EradLeaseVerificationResult(
      valid: false,
      inGrace: false,
      readOnly: true,
      reason: 'MISMATCHED_BINDING',
    );
  }

  final cleanKid = lease.kid.trim();
  final pubPem = cleanKid.isEmpty ? null : publicKeysByKid[cleanKid];
  if (pubPem == null || pubPem.trim().isEmpty) {
    return const EradLeaseVerificationResult(
      valid: false,
      inGrace: false,
      readOnly: true,
      reason: 'MISSING_PUBLIC_KEY',
    );
  }

  final rawPub = extractEd25519RawPublicKey(pubPem);
  final sigBytes = _decodeBase64Url(signature);
  if (rawPub == null || sigBytes == null || sigBytes.length != 64) {
    return const EradLeaseVerificationResult(
      valid: false,
      inGrace: false,
      readOnly: true,
      reason: 'INVALID_KEY_OR_SIGNATURE',
    );
  }

  try {
    final algo = Ed25519();
    final ok = await algo.verify(
      utf8.encode(canonicalEradLeaseMessage(lease)),
      signature: Signature(
        sigBytes,
        publicKey: SimplePublicKey(rawPub, type: KeyPairType.ed25519),
      ),
    );
    if (!ok) {
      return const EradLeaseVerificationResult(
        valid: false,
        inGrace: false,
        readOnly: true,
        reason: 'INVALID_KEY_OR_SIGNATURE',
      );
    }
  } catch (_) {
    return const EradLeaseVerificationResult(
      valid: false,
      inGrace: false,
      readOnly: true,
      reason: 'INVALID_KEY_OR_SIGNATURE',
    );
  }

  final now = localNowMs ?? DateTime.now().millisecondsSinceEpoch;
  if (lastSeenServerTimeMs != null &&
      now < lastSeenServerTimeMs - clockSkewToleranceMs) {
    return const EradLeaseVerificationResult(
      valid: false,
      inGrace: false,
      readOnly: true,
      reason: 'CLOCK_TAMPERED',
    );
  }

  if (lease.status == 'suspended' || lease.status == 'cancelled') {
    return const EradLeaseVerificationResult(
      valid: false,
      inGrace: false,
      readOnly: false,
      reason: 'SUSPENDED',
    );
  }

  if (lease.expiresAt == null || now <= lease.expiresAt!) {
    return const EradLeaseVerificationResult(
      valid: true,
      inGrace: false,
      readOnly: false,
    );
  }

  if (lease.graceUntil != null && now <= lease.graceUntil!) {
    return const EradLeaseVerificationResult(
      valid: true,
      inGrace: true,
      readOnly: false,
    );
  }

  return const EradLeaseVerificationResult(
    valid: true,
    inGrace: false,
    readOnly: true,
    reason: 'GRACE_EXPIRED_READONLY',
  );
}
