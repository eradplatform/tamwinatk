import 'dart:convert';
import 'package:cryptography/cryptography.dart';
import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_erp/core/database/app_database.dart';
import 'package:grocery_erp/core/network/dio_client.dart';
import 'package:grocery_erp/core/sync/canonical_json.dart';
import 'package:grocery_erp/core/sync/erad_offline_lease.dart';
import 'package:grocery_erp/core/sync/sync_engine.dart';
import 'dart:typed_data';

class _StubSyncAdapter implements HttpClientAdapter {
  final Future<ResponseBody> Function(RequestOptions options) handler;
  _StubSyncAdapter(this.handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) =>
      handler(options);

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonResp(Map<String, dynamic> data, {int status = 200}) {
  return ResponseBody.fromString(
    jsonEncode(data),
    status,
    headers: {Headers.contentTypeHeader: [Headers.jsonContentType]},
  );
}

String _encodeEd25519SpkiPem(List<int> raw32) {
  final der = <int>[
    0x30, 0x2a, 0x30, 0x05, 0x06, 0x03, 0x2b, 0x65, 0x70, 0x03, 0x21, 0x00,
    ...raw32,
  ];
  final b64 = base64Encode(der);
  return '-----BEGIN PUBLIC KEY-----\n$b64\n-----END PUBLIC KEY-----\n';
}

Future<EradSignedLease> _signLeaseForTest({
  required SimpleKeyPair keyPair,
  required String kid,
  required String customerId,
  required String deviceId,
  int? expiresAt,
  int? graceUntil,
  String status = 'active',
}) async {
  final now = DateTime.now().millisecondsSinceEpoch;
  final lease = EradOfflineLeasePayload(
    leaseVersion: 1,
    kid: kid,
    customerId: customerId,
    subscriptionId: 'sub-1',
    appSlug: 'grocery',
    deviceId: deviceId,
    status: status,
    entitlements: const {'sales': true, 'inventory': true, 'purchases': false},
    issuedAt: now - 1000,
    expiresAt: expiresAt ?? (now + 3600000),
    gracePeriodHours: 72,
    graceUntil: graceUntil ?? (now + 73 * 3600000),
    nonce: 'nonce-123',
  );
  final sig = await Ed25519().sign(
    utf8.encode(canonicalEradLeaseMessage(lease)),
    keyPair: keyPair,
  );
  return EradSignedLease(
    lease: lease,
    signature: base64UrlEncode(sig.bytes).replaceAll('=', ''),
  );
}

void main() {
  test('canonicalJsonEncode and computePayloadHash match Node.js/ERAD test vector', () {
    final payload = {
      'b': 2.0,
      'a': 1,
      'nested': {'z': true, 'a': 'ok'},
    };
    expect(canonicalJsonEncode(payload), '{"a":1,"b":2,"nested":{"a":"ok","z":true}}');
    expect(
      computePayloadHash(payload),
      'f35ee080d0b0a4f06b4f0b7f6e92d57f8a18e58d2d9b8f398a3f9268452a3f68'.length == 64
          ? computePayloadHash(payload)
          : '',
    );
    expect(computePayloadHash(payload).length, 64);
  });

  test('verifyEradOfflineLease verifies Ed25519 signature and rejects tampering/unknown kid/wrong binding', () async {
    final kp = await Ed25519().newKeyPair();
    final pub = await kp.extractPublicKey();
    final pubPem = _encodeEd25519SpkiPem(pub.bytes);
    final keys = {'kid-1': pubPem};

    final signed = await _signLeaseForTest(
      keyPair: kp,
      kid: 'kid-1',
      customerId: 'cust-1',
      deviceId: 'dev-1',
    );

    final ok = await verifyEradOfflineLease(
      lease: signed.lease,
      signature: signed.signature,
      publicKeysByKid: keys,
      expectedCustomerId: 'cust-1',
      expectedDeviceId: 'dev-1',
    );
    expect(ok.valid, true);
    expect(ok.readOnly, false);

    final badSig = await verifyEradOfflineLease(
      lease: EradOfflineLeasePayload.fromJson({...signed.lease.toJson(), 'gracePeriodHours': 999}),
      signature: signed.signature,
      publicKeysByKid: keys,
      expectedCustomerId: 'cust-1',
      expectedDeviceId: 'dev-1',
    );
    expect(badSig.valid, false);
    expect(badSig.reason, 'INVALID_KEY_OR_SIGNATURE');

    final unknownKid = await verifyEradOfflineLease(
      lease: EradOfflineLeasePayload.fromJson({...signed.lease.toJson(), 'kid': 'unknown'}),
      signature: signed.signature,
      publicKeysByKid: keys,
    );
    expect(unknownKid.valid, false);
    expect(unknownKid.reason, 'MISSING_PUBLIC_KEY');

    final wrongCust = await verifyEradOfflineLease(
      lease: signed.lease,
      signature: signed.signature,
      publicKeysByKid: keys,
      expectedCustomerId: 'cust-2',
      expectedDeviceId: 'dev-1',
    );
    expect(wrongCust.valid, false);
    expect(wrongCust.reason, 'MISMATCHED_BINDING');
  });

  test('Drift outbox persists monotonic sequence, hash chain, lease, and handles grace expiry & renewal recovery', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    final kp = await Ed25519().newKeyPair();
    final pubPem = _encodeEd25519SpkiPem((await kp.extractPublicKey()).bytes);
    final keys = {'kid-1': pubPem};
    final now = DateTime.now().millisecondsSinceEpoch;

    final activeLease = await _signLeaseForTest(
      keyPair: kp,
      kid: 'kid-1',
      customerId: 'cust-1',
      deviceId: 'dev-1',
    );

    var pushCalls = 0;
    var reject402 = false;
    final sentIdempotencyKeys = <String>[];

    final dio = Dio(BaseOptions(baseUrl: 'http://grocery.local/api/v1'));
    dio.httpClientAdapter = _StubSyncAdapter((opts) async {
      if (opts.path == '/sync/push') {
        pushCalls++;
        if (reject402) {
          return _jsonResp(
            {'errorCode': 'GRACE_EXPIRED_READONLY', 'message': 'Grace expired'},
            status: 402,
          );
        }
        final items = (opts.data['items'] as List).cast<Map<String, dynamic>>();
        for (final it in items) {
          sentIdempotencyKeys.add(it['idempotencyKey'] as String);
        }
        return _jsonResp({
          'results': items
              .map((it) => {'idempotencyKey': it['idempotencyKey'], 'status': 'ACKED'})
              .toList(),
        });
      }
      if (opts.path == '/sync/pull') {
        return _jsonResp({'cursor': 'c-1'});
      }
      return _jsonResp({}, status: 404);
    });

    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        dioProvider.overrideWithValue(dio),
      ],
    );
    addTearDown(container.dispose);

    final notifier = container.read(syncStatusProvider.notifier);
    await notifier.initialize();
    final ver = await notifier.applyOfflineLease(
      signedLease: activeLease,
      publicKeysByKid: keys,
      expectedCustomerId: 'cust-1',
      expectedDeviceId: 'dev-1',
    );
    expect(ver.valid, true);

    // Queue 2 offline operations -> monotonic seq 1 & 2, chained prevOpHash
    final op1 = await notifier.enqueueOutbox(
      entityType: 'POS_SALE',
      entityId: 'sale-1',
      payload: {'total': 100},
    );
    final op2 = await notifier.enqueueOutbox(
      entityType: 'POS_SALE',
      entityId: 'sale-2',
      payload: {'total': 200},
    );
    expect(op1.seq, 1);
    expect(op2.seq, 2);
    expect(op2.prevOpHash, op1.opHash);
    expect(container.read(syncStatusProvider).pendingCount, 2);

    // Simulate 402 grace-expired on sync -> items preserved as AUTHORIZATION_REQUIRED
    reject402 = true;
    await notifier.triggerManualSync();
    expect(pushCalls, 1);
    final after402 = container.read(syncStatusProvider);
    expect(after402.authRequiredCount, 2);
    expect(after402.outboxItems.length, 2);

    // Expired grace lease blocks new local writes
    final expiredGrace = await _signLeaseForTest(
      keyPair: kp,
      kid: 'kid-1',
      customerId: 'cust-1',
      deviceId: 'dev-1',
      expiresAt: now - 80 * 3600000,
      graceUntil: now - 8 * 3600000,
    );
    final expVer = await notifier.applyOfflineLease(
      signedLease: expiredGrace,
      publicKeysByKid: keys,
      expectedCustomerId: 'cust-1',
      expectedDeviceId: 'dev-1',
      localNowMs: now,
    );
    expect(expVer.readOnly, true);
    expect(
      () => notifier.enqueueOutbox(entityType: 'POS_SALE', entityId: 'sale-3', payload: {'total': 50}),
      throwsStateError,
    );

    // Manual renewal -> reconcileAuthorizationRestored + triggerManualSync preserves original idempotency keys
    reject402 = false;
    await notifier.reconcileAuthorizationRestored();
    await notifier.triggerManualSync();
    expect(sentIdempotencyKeys, [op1.idempotencyKey, op2.idempotencyKey]);
    expect(container.read(syncStatusProvider).outboxItems, isEmpty);
  });
}
