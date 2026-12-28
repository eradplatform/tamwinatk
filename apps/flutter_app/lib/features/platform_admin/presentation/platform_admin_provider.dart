import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/storage/local_kv_storage.dart';
import '../../../core/supabase/supabase_client_config.dart';
import '../../auth/presentation/auth_provider.dart';

const String _kBootstrapStorageKey = 'platform_admin_bootstrap_v1';
const Duration _kCacheTtl = Duration(seconds: 15);

/// Reused Dio instance for Platform Admin so TLS/HTTP keep-alive stays warm.
final Dio _adminDio = Dio(
  BaseOptions(
    baseUrl: '${SupabaseClientConfig.supabaseUrl}/functions/v1',
    connectTimeout: const Duration(seconds: 8),
    receiveTimeout: const Duration(seconds: 20),
    headers: {
      'Content-Type': 'application/json',
      'apikey': SupabaseClientConfig.publishableKey,
    },
  ),
);

class _CacheEntry {
  final dynamic data;
  final DateTime fetchedAt;
  const _CacheEntry(this.data, this.fetchedAt);
  bool get isFresh => DateTime.now().difference(fetchedAt) < _kCacheTtl;
}

final Map<String, _CacheEntry> _readCache = {};
Future<void>? _inflightBootstrap;

const Set<String> _readActions = {
  'dashboard',
  'list_registrations',
  'list_customers',
  'list_plans',
  'list_subscriptions',
  'list_devices',
  'list_licenses',
  'list_payments',
  'list_audit_logs',
  'list_admins',
};

/// Checks whether a platform admin user holds [required] permission.
bool hasPlatformPermission(List<String> perms, String? required) {
  if (required == null || required.isEmpty) return true;
  if (perms.contains('*')) return true;
  if (perms.contains(required)) return true;
  if (required.endsWith('.view')) {
    final manage = required.replaceFirst(RegExp(r'\.view$'), '.manage');
    if (perms.contains(manage)) return true;
  }
  return false;
}

String _cacheKey(String action, Map<String, dynamic> body) {
  if (body.isEmpty) return action;
  final sortedKeys = body.keys.toList()..sort();
  final normalized = {for (final k in sortedKeys) k: body[k]};
  return '$action:${jsonEncode(normalized)}';
}

void _hydrateFromBootstrap(Map<String, dynamic> boot, {bool fromDisk = false}) {
  final ts = fromDisk ? DateTime.fromMillisecondsSinceEpoch(0) : DateTime.now();
  if (boot['dashboard'] is Map) {
    _readCache['dashboard'] = _CacheEntry(
      Map<String, dynamic>.from(boot['dashboard'] as Map),
      ts,
    );
  }
  void putList(String action, String bootKey, {bool withAllStatus = false}) {
    final items = boot[bootKey] as List<dynamic>? ?? const [];
    final payload = {'items': items};
    _readCache[action] = _CacheEntry(payload, ts);
    if (withAllStatus) {
      _readCache[_cacheKey(action, {'status': 'ALL'})] = _CacheEntry(payload, ts);
    }
  }

  putList('list_registrations', 'registrations', withAllStatus: true);
  putList('list_customers', 'customers', withAllStatus: true);
  putList('list_plans', 'plans');
  putList('list_subscriptions', 'subscriptions', withAllStatus: true);
  putList('list_devices', 'devices');
  putList('list_licenses', 'licenses');
  putList('list_payments', 'payments');
  putList('list_audit_logs', 'auditLogs');
  putList('list_admins', 'admins');
}

void _tryHydrateFromDisk() {
  if (_readCache.isNotEmpty) return;
  final raw = readLocalKv(_kBootstrapStorageKey);
  if (raw == null || raw.isEmpty) return;
  try {
    final decoded = jsonDecode(raw);
    if (decoded is Map<String, dynamic>) {
      _hydrateFromBootstrap(decoded, fromDisk: true);
    }
  } catch (_) {}
}

void invalidatePlatformAdminCache() {
  _readCache.clear();
  deleteLocalKv(_kBootstrapStorageKey);
}

Future<dynamic> _postSaasAdmin(
  String? token,
  Future<String?> Function() onRefresh,
  String action,
  Map<String, dynamic> body,
) async {
  Future<Response<dynamic>> send(String? t) => _adminDio.post(
        '/saas-admin',
        data: {'action': action, ...body},
        options: Options(
          headers: {
            if (t != null && t.isNotEmpty) 'Authorization': 'Bearer $t',
          },
        ),
      );

  try {
    final res = await send(token);
    return res.data;
  } on DioException catch (e) {
    if (e.response?.statusCode == 401) {
      final freshToken = await onRefresh();
      if (freshToken != null && freshToken.isNotEmpty) {
        final retryRes = await send(freshToken);
        return retryRes.data;
      }
    }
    rethrow;
  }
}

Future<void> _runBootstrap(
  String? token,
  Future<String?> Function() onRefresh,
) {
  final existing = _inflightBootstrap;
  if (existing != null) return existing;

  final future = () async {
    try {
      final res = await _postSaasAdmin(token, onRefresh, 'bootstrap', const {});
      if (res is Map<String, dynamic>) {
        _hydrateFromBootstrap(res);
        try {
          writeLocalKv(_kBootstrapStorageKey, jsonEncode(res));
        } catch (_) {}
      }
    } finally {
      _inflightBootstrap = null;
    }
  }();
  _inflightBootstrap = future;
  return future;
}

Future<dynamic> _executeSaasAdmin(
  String? token,
  Future<String?> Function() onRefresh,
  String action,
  Map<String, dynamic> body, {
  bool forceRefresh = false,
}) async {
  final isRead = _readActions.contains(action);
  if (!isRead) {
    final result = await _postSaasAdmin(token, onRefresh, action, body);
    invalidatePlatformAdminCache();
    return result;
  }

  final key = _cacheKey(action, body);
  if (!forceRefresh) {
    _tryHydrateFromDisk();
    final cached = _readCache[key];
    if (cached != null && cached.isFresh) {
      return cached.data;
    }
    // Also serve fresh filtered slices from the bootstrapped ALL list in 0ms.
    if (body.length == 1 && body['status'] != null && body['status'] != 'ALL') {
      final allEntry = _readCache[action];
      if (allEntry != null && allEntry.isFresh && allEntry.data is Map) {
        final items = (allEntry.data['items'] as List<dynamic>? ?? const []);
        final wanted = body['status'].toString();
        final statusField = action == 'list_customers' ? 'approval_status' : 'status';
        return {
          'items': items
              .where((e) => e is Map && e[statusField]?.toString() == wanted)
              .toList(),
        };
      }
    }
  }

  // On cold cache miss (or ALL-list read), run single-roundtrip bootstrap to warm all tabs at once.
  final isDefaultList = body.isEmpty || (body.length == 1 && body['status'] == 'ALL');
  if (isDefaultList) {
    await _runBootstrap(token, onRefresh);
    final warmed = _readCache[key];
    if (warmed != null) return warmed.data;
  }

  final data = await _postSaasAdmin(token, onRefresh, action, body);
  _readCache[key] = _CacheEntry(data, DateTime.now());
  return data;
}

/// Calls the `saas-admin` Supabase Edge Function with the authenticated admin JWT.
Future<dynamic> callSaasAdmin(
  WidgetRef ref,
  String action, [
  Map<String, dynamic> body = const {},
  bool forceRefresh = false,
]) async {
  final token = ref.read(authProvider).accessToken;
  return _executeSaasAdmin(
    token,
    () => ref.read(authProvider.notifier).refreshSupabaseSession(),
    action,
    body,
    forceRefresh: forceRefresh,
  );
}

/// Calls `saas-admin` from a `Ref` inside providers.
Future<dynamic> callSaasAdminFromRef(
  Ref ref,
  String action, [
  Map<String, dynamic> body = const {},
]) async {
  final token = ref.watch(authProvider.select((s) => s.accessToken));
  return _executeSaasAdmin(
    token,
    () => ref.read(authProvider.notifier).refreshSupabaseSession(),
    action,
    body,
  );
}

String extractSaasError(Object e) {
  if (e is DioException) {
    final d = e.response?.data;
    if (d is Map && d['error'] != null) return d['error'].toString();
    return e.message ?? e.toString();
  }
  return e.toString();
}

final platformDashboardProvider = FutureProvider<Map<String, dynamic>>((ref) async {
  final data = await callSaasAdminFromRef(ref, 'dashboard');
  return data as Map<String, dynamic>;
});

final platformPlansProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final data = await callSaasAdminFromRef(ref, 'list_plans') as Map<String, dynamic>;
  return (data['items'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
});

class PlatformPageHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final List<Widget> actions;

  const PlatformPageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.actions = const [],
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 12,
      runSpacing: 8,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: ErpTypography.h1(context)),
            if (subtitle != null)
              Text(subtitle!, style: ErpTypography.caption(context)),
          ],
        ),
        if (actions.isNotEmpty)
          Wrap(spacing: 8, runSpacing: 8, children: actions),
      ],
    );
  }
}

String fmtDate(dynamic raw) {
  if (raw == null) return '—';
  final d = DateTime.tryParse(raw.toString());
  if (d == null) return raw.toString();
  return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

String fmtDateTime(dynamic raw) {
  if (raw == null) return '—';
  final d = DateTime.tryParse(raw.toString())?.toLocal();
  if (d == null) return raw.toString();
  return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}

String fmtMoney(dynamic raw) {
  final v = double.tryParse(raw?.toString() ?? '0') ?? 0;
  return v.toStringAsFixed(2);
}
