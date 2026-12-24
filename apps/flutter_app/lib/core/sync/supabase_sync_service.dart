import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../licensing/offline_auth_service.dart';
import '../licensing/signed_license_service.dart';
import '../network/offline_local_db_interceptor.dart';
import '../supabase/supabase_client_config.dart';

class SupabaseActivationResult {
  final SignedOfflineLicense license;
  final Map<String, dynamic> initialData;
  const SupabaseActivationResult({required this.license, required this.initialData});
}

class SupabaseSyncService {
  SupabaseSyncService._();
  static final SupabaseSyncService instance = SupabaseSyncService._();

  Future<SupabaseActivationResult> activateDevice({
    required String activationCode,
    required String deviceName,
    required String ownerUsername,
    required String ownerPassword,
  }) async {
    final licensing = SignedLicenseService.instance;
    final deviceUid = licensing.getOrCreateDeviceUid();
    final platform = kIsWeb ? 'web' : defaultTargetPlatform.name.toLowerCase();

    final dio = SupabaseClientConfig.createFunctionDio();
    final res = await dio.post('/saas-activate', data: {
      'activationCode': activationCode.trim().toUpperCase(),
      'deviceUid': deviceUid,
      'deviceName': deviceName.trim().isEmpty ? 'POS Terminal' : deviceName.trim(),
      'platform': platform,
    });
    final data = res.data as Map<String, dynamic>;

    // Create initial local owner account(s) for offline login (both username & owner email)
    await _saveActivatedResult(
      data,
      deviceUid: deviceUid,
      ownerUsername: ownerUsername,
      ownerPassword: ownerPassword,
    );

    return SupabaseActivationResult(
      license: SignedLicenseService.instance.loadLicense()!,
      initialData: data['initialData'] as Map<String, dynamic>? ?? const {},
    );
  }

  /// Automatically downloads & installs a signed offline license for an
  /// already-approved Supabase authenticated user on this device.
  Future<SignedOfflineLicense?> autoActivateWithSession({
    required String accessToken,
    required String username,
    String? password,
  }) async {
    final licensing = SignedLicenseService.instance;
    final deviceUid = licensing.getOrCreateDeviceUid();
    final platform = kIsWeb ? 'web' : defaultTargetPlatform.name.toLowerCase();
    final dio = SupabaseClientConfig.createFunctionDio(accessToken: accessToken);
    final res = await dio.post('/saas-activate', data: {
      'autoActivate': true,
      'deviceUid': deviceUid,
      'deviceName': kIsWeb ? 'Web Browser' : 'POS Device',
      'platform': platform,
    });
    final data = res.data as Map<String, dynamic>;
    await _saveActivatedResult(
      data,
      deviceUid: deviceUid,
      ownerUsername: username,
      ownerPassword: password,
    );
    return licensing.loadLicense();
  }

  Future<void> _saveActivatedResult(
    Map<String, dynamic> data, {
    required String deviceUid,
    required String ownerUsername,
    String? ownerPassword,
  }) async {
    final licensing = SignedLicenseService.instance;
    final licJson = data['license'] as Map<String, dynamic>;
    final claims = licJson['claims'] as Map<String, dynamic>;
    final sig = licJson['signature'] as String;

    final sigOk = await licensing.verifySignature(claims, sig);
    if (!sigOk) {
      throw StateError('INVALID_SERVER_LICENSE_SIGNATURE');
    }

    final tenant = data['tenant'] as Map<String, dynamic>;
    final license = SignedOfflineLicense(
      claims: claims,
      signature: sig,
      storeName: (tenant['store_name'] ?? 'تمويناتك').toString(),
      deviceUid: deviceUid,
    );
    licensing.saveLicense(license);

    final serverTime = DateTime.tryParse((data['serverTime'] ?? '').toString());
    if (serverTime != null) licensing.updateTrustedServerTime(serverTime);

    final initialData = data['initialData'] as Map<String, dynamic>? ?? const {};
    final cursor = (initialData['cursor'] as num?)?.toInt() ?? 0;
    licensing.setSyncCursor(cursor);
    licensing.setLastSyncAt(DateTime.now().toUtc());

    await OfflineLocalDbService.instance.seedFromInitialData(
      license.tenantId,
      initialData,
    );

    if (ownerPassword != null && ownerPassword.isNotEmpty) {
      OfflineAuthService.instance.upsertLocalUser(
        tenantId: license.tenantId,
        username: ownerUsername,
        fullName: (tenant['store_name'] ?? ownerUsername).toString(),
        password: ownerPassword,
        roleCode: 'SUPER_ADMIN',
        permissions: const ['*'],
      );
      final ownerEmail = (tenant['owner_email'] ?? '').toString().trim();
      if (ownerEmail.isNotEmpty &&
          ownerEmail.toLowerCase() != ownerUsername.trim().toLowerCase()) {
        OfflineAuthService.instance.upsertLocalUser(
          tenantId: license.tenantId,
          username: ownerEmail,
          fullName: (tenant['store_name'] ?? ownerEmail).toString(),
          password: ownerPassword,
          roleCode: 'SUPER_ADMIN',
          permissions: const ['*'],
        );
      }
    }
  }

  Future<({List<String> ackedEventIds, List<Map<String, dynamic>> pulledEvents, int cursor})>
      syncWithSupabase(List<Map<String, dynamic>> pendingEvents) async {
    final licensing = SignedLicenseService.instance;
    final license = licensing.loadLicense();
    if (license == null) throw StateError('NO_LICENSE_INSTALLED');

    final dio = SupabaseClientConfig.createFunctionDio(
      deviceId: license.deviceId,
      licenseId: license.licenseId,
    );

    final ackedIds = <String>[];
    if (pendingEvents.isNotEmpty) {
      final pushRes = await dio.post('/saas-sync', data: {'events': pendingEvents});
      final pushData = pushRes.data as Map<String, dynamic>;
      final acked = pushData['acked'] as List<dynamic>? ?? const [];
      for (final item in acked) {
        if (item is Map && (item['status'] == 'ACKED' || item['status'] == 'DUPLICATE_ACKED')) {
          ackedIds.add(item['eventId'].toString());
        }
      }
      final st = DateTime.tryParse((pushData['serverTime'] ?? '').toString());
      if (st != null) licensing.updateTrustedServerTime(st);
    }

    final cursor = licensing.getSyncCursor();
    final pullRes = await dio.get('/saas-sync', queryParameters: {'cursor': '$cursor'});
    final pullData = pullRes.data as Map<String, dynamic>;
    final events = (pullData['events'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
    final nextCursor = (pullData['cursor'] as num?)?.toInt() ?? cursor;
    licensing.setSyncCursor(nextCursor);
    licensing.setLastSyncAt(DateTime.now().toUtc());
    final st = DateTime.tryParse((pullData['serverTime'] ?? '').toString());
    if (st != null) licensing.updateTrustedServerTime(st);

    return (ackedEventIds: ackedIds, pulledEvents: events, cursor: nextCursor);
  }

  /// Pushes a full backup of all local categories, products, customers, and sales
  /// for the active tenant to Supabase `saas-sync`.
  Future<int> backupAllLocalToCloud() async {
    final licensing = SignedLicenseService.instance;
    final license = licensing.loadLicense();
    if (license == null) throw StateError('NO_LICENSE_INSTALLED');

    final db = OfflineLocalDbService.instance;
    final tid = license.tenantId;
    final events = <Map<String, dynamic>>[];

    for (final c in db.readList(tid, 'categories')) {
      final id = (c['id'] ?? '').toString();
      if (id.isEmpty || id == 'cat-general') continue;
      events.add({
        'eventId': 'backup-cat-$id-${c['updatedAt'] ?? ''}',
        'entityType': 'CATEGORY_UPSERT',
        'entityId': id,
        'operation': 'UPSERT',
        'payload': c,
      });
    }
    for (final p in db.readList(tid, 'products')) {
      final id = (p['id'] ?? '').toString();
      if (id.isEmpty) continue;
      events.add({
        'eventId': 'backup-prod-$id-${p['updatedAt'] ?? ''}',
        'entityType': 'PRODUCT_UPSERT',
        'entityId': id,
        'operation': 'UPSERT',
        'payload': {...p, 'sellingPrice': p['salePrice'] ?? 0},
      });
    }
    for (final cu in db.readList(tid, 'customers')) {
      final id = (cu['id'] ?? '').toString();
      if (id.isEmpty) continue;
      events.add({
        'eventId': 'backup-cust-$id-${cu['balance'] ?? 0}',
        'entityType': 'CUSTOMER_UPSERT',
        'entityId': id,
        'operation': 'UPSERT',
        'payload': {...cu, 'currentBalance': cu['balance'] ?? 0},
      });
    }
    for (final s in db.readList(tid, 'sales')) {
      final id = (s['id'] ?? '').toString();
      if (id.isEmpty) continue;
      events.add({
        'eventId': (s['idempotencyKey'] ?? 'backup-sale-$id').toString(),
        'entityType': 'POS_SALE',
        'entityId': id,
        'operation': 'UPSERT',
        'payload': s,
      });
    }

    if (events.isEmpty) return 0;
    final res = await syncWithSupabase(events);
    return res.ackedEventIds.length;
  }

  /// Restores the complete tenant snapshot (categories, products, customers, invoices)
  /// from Supabase `saas-sync` into local offline storage at any time.
  Future<Map<String, int>> restoreAllFromCloud() async {
    final licensing = SignedLicenseService.instance;
    final license = licensing.loadLicense();
    if (license == null) throw StateError('NO_LICENSE_INSTALLED');

    final dio = SupabaseClientConfig.createFunctionDio(
      deviceId: license.deviceId,
      licenseId: license.licenseId,
    );
    final res = await dio.post('/saas-sync', data: {'action': 'full_restore'});
    final snap = res.data as Map<String, dynamic>;

    await OfflineLocalDbService.instance.seedFromInitialData(
      license.tenantId,
      snap,
    );
    final cursor = (snap['cursor'] as num?)?.toInt() ?? 0;
    licensing.setSyncCursor(cursor);
    licensing.setLastSyncAt(DateTime.now().toUtc());
    final st = DateTime.tryParse((snap['serverTime'] ?? '').toString());
    if (st != null) licensing.updateTrustedServerTime(st);

    return {
      'categories': (snap['categories'] as List<dynamic>? ?? const []).length,
      'products': (snap['products'] as List<dynamic>? ?? const []).length,
      'customers': (snap['customers'] as List<dynamic>? ?? const []).length,
      'invoices': (snap['invoices'] as List<dynamic>? ?? const []).length,
    };
  }

  Future<void> submitRenewalRequest({
    required int months,
    required String paymentMethod,
    String? referenceNo,
    double amount = 0,
    String? notes,
  }) async {
    final licensing = SignedLicenseService.instance;
    final license = licensing.loadLicense();
    if (license == null) throw StateError('NO_LICENSE_INSTALLED');

    final dio = SupabaseClientConfig.createFunctionDio(
      deviceId: license.deviceId,
      licenseId: license.licenseId,
    );
    await dio.post('/saas-sync', data: {
      'action': 'renewal_request',
      'months': months,
      'paymentMethod': paymentMethod,
      if (referenceNo != null && referenceNo.isNotEmpty) 'referenceNo': referenceNo,
      'amount': amount,
      if (notes != null && notes.isNotEmpty) 'notes': notes,
    });
  }

  String extractError(Object err) {
    if (err is DioException) {
      final d = err.response?.data;
      if (d is Map && d['error'] != null) return d['error'].toString();
      if (d is Map && d['msg'] != null) return d['msg'].toString();
      return err.message ?? err.toString();
    }
    return err.toString();
  }
}
