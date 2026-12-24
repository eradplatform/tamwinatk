import 'package:dio/dio.dart';

/// Public Supabase configuration for Auth, SaaS Control Plane, and Bidirectional Sync.
/// NEVER embed service_role or private signing keys in client code.
class SupabaseClientConfig {
  static const String supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://lqaakzygqqzxitqpcdgm.supabase.co',
  );

  static const String publishableKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: 'sb_publishable_EXRoOsU_Y7g6f7PSIwqKYg_98YP0sXk',
  );

  /// Ed25519 SPKI public key (Base64) used strictly for offline license signature verification.
  static const String licensePublicKeySpkiB64 = String.fromEnvironment(
    'SAAS_LICENSE_PUBLIC_KEY_SPKI_B64',
    defaultValue: 'MCowBQYDK2VwAyEAbDaKWQPZrmBGt+eshCCPXNgb5W2Rv0RhEzXeUlt+xLI=',
  );

  static Dio createFunctionDio({String? accessToken, String? deviceId, String? licenseId}) {
    return Dio(
      BaseOptions(
        baseUrl: '$supabaseUrl/functions/v1',
        connectTimeout: const Duration(seconds: 5),
        receiveTimeout: const Duration(seconds: 10),
        headers: {
          'Content-Type': 'application/json',
          'apikey': publishableKey,
          if (accessToken != null && accessToken.isNotEmpty)
            'Authorization': 'Bearer $accessToken',
          if (deviceId != null && deviceId.isNotEmpty) 'x-device-id': deviceId,
          if (licenseId != null && licenseId.isNotEmpty) 'x-license-id': licenseId,
        },
      ),
    );
  }

  static Dio createAuthDio() {
    return Dio(
      BaseOptions(
        baseUrl: '$supabaseUrl/auth/v1',
        connectTimeout: const Duration(seconds: 5),
        receiveTimeout: const Duration(seconds: 10),
        headers: {
          'Content-Type': 'application/json',
          'apikey': publishableKey,
        },
      ),
    );
  }
}
