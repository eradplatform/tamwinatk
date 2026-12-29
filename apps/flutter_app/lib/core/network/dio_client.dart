import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../features/auth/presentation/auth_provider.dart';
import '../providers/workspace_provider.dart';
import 'offline_local_db_interceptor.dart';

/// Riverpod provider configuring the shared Dio HTTP client for the NestJS REST API.
final dioProvider = Provider<Dio>((ref) {
  final dio = Dio(
    BaseOptions(
      baseUrl: const String.fromEnvironment(
        'GROCERY_API_BASE_URL',
        defaultValue: 'http://localhost:3100/api/v1',
      ),
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 15),
      headers: {'Content-Type': 'application/json'},
      extra: {'withCredentials': false},
    ),
  );

  // Attach JWT Bearer token, X-Tenant-Id, X-Branch-Id, and Idempotency-Key automatically
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
        final auth = ref.read(authProvider);
        final token = auth.accessToken;
        if (token != null && token.isNotEmpty) {
          options.headers['Authorization'] = 'Bearer $token';
        }
        final tenantId = auth.tenantId;
        if (tenantId != null && tenantId.isNotEmpty) {
          options.headers['X-Tenant-Id'] = tenantId;
        }
        final selectedBranchId = ref.read(selectedBranchIdProvider);
        if (selectedBranchId != null && selectedBranchId.isNotEmpty) {
          options.headers['X-Branch-Id'] = selectedBranchId;
        }
        if (options.method != 'GET' && !options.headers.containsKey('Idempotency-Key')) {
          options.headers['Idempotency-Key'] = const Uuid().v4();
        }
        handler.next(options);
      },
      onError: (err, handler) {
        final path = err.requestOptions.path;
        if (err.response?.statusCode == 401 &&
            !(ref.read(authProvider).accessToken?.startsWith('demo-') ?? false) &&
            !path.contains('/auth/login') &&
            !path.contains('/auth/erad-exchange') &&
            !path.contains('/auth/refresh')) {
          ref.read(authProvider.notifier).clearExpiredSession();
        }
        handler.next(err);
      },
    ),
  );

  // Route business ERP/POS calls to local Drift/KV offline database when offline or in Supabase mode
  dio.interceptors.add(OfflineLocalDbInterceptor(ref));

  return dio;
});
