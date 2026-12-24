import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/supabase/supabase_client_config.dart';
import '../../auth/presentation/auth_provider.dart';

Future<dynamic> _executeSaasAdmin(
  String? token,
  Future<String?> Function() onRefresh,
  String action,
  Map<String, dynamic> body,
) async {
  Future<Response<dynamic>> send(String? t) =>
      SupabaseClientConfig.createFunctionDio(accessToken: t)
          .post('/saas-admin', data: {'action': action, ...body});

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

/// Calls the `saas-admin` Supabase Edge Function with the authenticated admin JWT.
Future<dynamic> callSaasAdmin(
  WidgetRef ref,
  String action, [
  Map<String, dynamic> body = const {},
]) async {
  final token = ref.read(authProvider).accessToken;
  return _executeSaasAdmin(
    token,
    () => ref.read(authProvider.notifier).refreshSupabaseSession(),
    action,
    body,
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

final platformDashboardProvider = FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
  final data = await callSaasAdminFromRef(ref, 'dashboard');
  return data as Map<String, dynamic>;
});

final platformPlansProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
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
