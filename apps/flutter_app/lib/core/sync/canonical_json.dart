import 'dart:convert';
import 'package:crypto/crypto.dart';

/// Deterministic canonical JSON encoder matching Node.js / ERAD canonicalization:
/// - Map keys sorted lexicographically.
/// - Whole-number doubles (e.g. 10.0) emitted as integers (10) to match JS JSON.stringify.
/// - Arrays preserve element order.
String canonicalJsonEncode(Object? value) {
  if (value == null || value is bool || value is String) {
    return jsonEncode(value);
  }
  if (value is int) {
    return value.toString();
  }
  if (value is double) {
    if (!value.isFinite) return 'null';
    if (value == value.truncateToDouble() &&
        value >= -9007199254740991 &&
        value <= 9007199254740991) {
      return value.toInt().toString();
    }
    return jsonEncode(value);
  }
  if (value is List) {
    return '[${value.map(canonicalJsonEncode).join(',')}]';
  }
  if (value is Map) {
    final keys = value.keys.map((k) => k.toString()).toList()..sort();
    final parts = <String>[];
    for (final k in keys) {
      parts.add('${jsonEncode(k)}:${canonicalJsonEncode(value[k])}');
    }
    return '{${parts.join(',')}}';
  }
  return jsonEncode(value.toString());
}

String sha256Hex(String input) {
  return sha256.convert(utf8.encode(input)).toString();
}

String computePayloadHash(Map<String, dynamic> payload) {
  return sha256Hex(canonicalJsonEncode(payload));
}

String computeOperationHash({
  required String operationId,
  required String entityType,
  required String entityId,
  required String idempotencyKey,
  required String payloadHash,
  required String deviceId,
  required int seq,
  required String? leaseNonce,
  required String? prevOpHash,
  required String clientCreatedAt,
}) {
  return sha256Hex(
    canonicalJsonEncode({
      'operationId': operationId,
      'entityType': entityType,
      'entityId': entityId,
      'idempotencyKey': idempotencyKey,
      'payloadHash': payloadHash,
      'deviceId': deviceId,
      'seq': seq,
      'leaseNonce': leaseNonce,
      'prevOpHash': prevOpHash,
      'clientCreatedAt': clientCreatedAt,
    }),
  );
}
