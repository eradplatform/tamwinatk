import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/licensing/offline_auth_service.dart';
import '../../../core/licensing/signed_license_service.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/services/biometric_auth_service.dart';
import '../../../core/supabase/supabase_client_config.dart';
import '../../../core/sync/supabase_sync_service.dart';
import '../data/auth_session_storage.dart';
import '../data/google_auth_service.dart';

/// Immutable authentication session state holding JWT token, identity, tenant context,
/// RBAC permissions, and active subscription entitlements.
class AuthState {
  final String? accessToken;
  final String? refreshToken;
  final String? sessionId;
  final String? tenantId;
  final String? username;
  final String? fullName;
  final String? fullNameAr;
  final String? phone;
  final String? role;
  final String? roleCode;
  final String? companyId;
  final String? branchId;
  final bool mustChangePassword;
  final bool needsOfflineSetup;
  final bool isPlatformAdmin;
  final String? pendingApprovalNotice;
  final List<String> permissions;
  final Map<String, bool> entitlements;
  final bool isEradManaged;
  final String? eradSubscriptionStatus;
  final bool eradReadOnly;
  final String? eradExpiresAt;
  final int eradGracePeriodHours;
  final bool isLoading;
  final String? error;

  const AuthState({
    this.accessToken,
    this.refreshToken,
    this.sessionId,
    this.tenantId,
    this.username,
    this.fullName,
    this.fullNameAr,
    this.phone,
    this.role,
    this.roleCode,
    this.companyId,
    this.branchId,
    this.mustChangePassword = false,
    this.needsOfflineSetup = false,
    this.isPlatformAdmin = false,
    this.pendingApprovalNotice,
    this.permissions = const [],
    this.entitlements = const {},
    this.isEradManaged = false,
    this.eradSubscriptionStatus,
    this.eradReadOnly = false,
    this.eradExpiresAt,
    this.eradGracePeriodHours = 72,
    this.isLoading = false,
    this.error,
  });

  /// Checks whether the user holds a specific RBAC permission (or SuperAdmin wildcard).
  bool hasPermission(String? code) {
    if (code == null || code.isEmpty) return true;
    if (permissions.contains('*') || role == 'SuperAdmin' || roleCode == 'SUPER_ADMIN') {
      return true;
    }
    if (permissions.contains(code)) return true;
    if (code.endsWith('.view')) {
      final manage = code.replaceFirst(RegExp(r'\.view$'), '.manage');
      if (permissions.contains(manage)) return true;
    }
    return false;
  }

  /// Checks whether the active subscription enables a specific feature flag.
  /// Unknown or missing feature keys default-deny.
  bool hasEntitlement(String? flag) {
    if (flag == null || flag.isEmpty) return true;
    if (eradSubscriptionStatus == 'suspended' || eradSubscriptionStatus == 'cancelled') {
      return false;
    }
    return entitlements[flag] == true;
  }

  AuthState copyWith({
    String? accessToken,
    String? refreshToken,
    String? sessionId,
    String? tenantId,
    String? username,
    String? fullName,
    String? fullNameAr,
    String? phone,
    String? role,
    String? roleCode,
    String? companyId,
    String? branchId,
    bool? mustChangePassword,
    bool? needsOfflineSetup,
    bool? isPlatformAdmin,
    String? pendingApprovalNotice,
    List<String>? permissions,
    Map<String, bool>? entitlements,
    bool? isEradManaged,
    String? eradSubscriptionStatus,
    bool? eradReadOnly,
    String? eradExpiresAt,
    int? eradGracePeriodHours,
    bool? isLoading,
    String? error,
  }) {
    return AuthState(
      accessToken: accessToken ?? this.accessToken,
      refreshToken: refreshToken ?? this.refreshToken,
      sessionId: sessionId ?? this.sessionId,
      tenantId: tenantId ?? this.tenantId,
      username: username ?? this.username,
      fullName: fullName ?? this.fullName,
      fullNameAr: fullNameAr ?? this.fullNameAr,
      phone: phone ?? this.phone,
      role: role ?? this.role,
      roleCode: roleCode ?? this.roleCode,
      companyId: companyId ?? this.companyId,
      branchId: branchId ?? this.branchId,
      mustChangePassword: mustChangePassword ?? this.mustChangePassword,
      needsOfflineSetup: needsOfflineSetup ?? this.needsOfflineSetup,
      isPlatformAdmin: isPlatformAdmin ?? this.isPlatformAdmin,
      pendingApprovalNotice: pendingApprovalNotice,
      permissions: permissions ?? this.permissions,
      entitlements: entitlements ?? this.entitlements,
      isEradManaged: isEradManaged ?? this.isEradManaged,
      eradSubscriptionStatus: eradSubscriptionStatus ?? this.eradSubscriptionStatus,
      eradReadOnly: eradReadOnly ?? this.eradReadOnly,
      eradExpiresAt: eradExpiresAt ?? this.eradExpiresAt,
      eradGracePeriodHours: eradGracePeriodHours ?? this.eradGracePeriodHours,
      isLoading: isLoading ?? this.isLoading,
      error: error,
    );
  }

  Map<String, dynamic> toJson() => {
        'accessToken': accessToken,
        'refreshToken': refreshToken,
        'sessionId': sessionId,
        'tenantId': tenantId,
        'username': username,
        'fullName': fullName,
        'fullNameAr': fullNameAr,
        'phone': phone,
        'role': role,
        'roleCode': roleCode,
        'companyId': companyId,
        'branchId': branchId,
        'mustChangePassword': mustChangePassword,
        'needsOfflineSetup': needsOfflineSetup,
        'isPlatformAdmin': isPlatformAdmin,
        'permissions': permissions,
        'entitlements': entitlements,
        'isEradManaged': isEradManaged,
        'eradSubscriptionStatus': eradSubscriptionStatus,
        'eradReadOnly': eradReadOnly,
        'eradExpiresAt': eradExpiresAt,
        'eradGracePeriodHours': eradGracePeriodHours,
      };

  factory AuthState.fromJson(Map<String, dynamic> json) {
    final rawPerms = json['permissions'] as List<dynamic>? ?? const [];
    final rawEnts = json['entitlements'] as Map<String, dynamic>? ?? const {};
    return AuthState(
      accessToken: json['accessToken'] as String?,
      refreshToken: json['refreshToken'] as String?,
      sessionId: json['sessionId'] as String?,
      tenantId: json['tenantId'] as String?,
      username: json['username'] as String?,
      fullName: json['fullName'] as String?,
      fullNameAr: json['fullNameAr'] as String?,
      phone: json['phone'] as String?,
      role: json['role'] as String?,
      roleCode: json['roleCode'] as String?,
      companyId: json['companyId'] as String?,
      branchId: json['branchId'] as String?,
      mustChangePassword: json['mustChangePassword'] == true,
      needsOfflineSetup: json['needsOfflineSetup'] == true,
      isPlatformAdmin: json['isPlatformAdmin'] == true,
      permissions: rawPerms.map((e) => e.toString()).toList(),
      entitlements: rawEnts.map((k, v) => MapEntry(k, v == true)),
      isEradManaged: json['isEradManaged'] == true,
      eradSubscriptionStatus: json['eradSubscriptionStatus'] as String?,
      eradReadOnly: json['eradReadOnly'] == true,
      eradExpiresAt: json['eradExpiresAt'] as String?,
      eradGracePeriodHours: (json['eradGracePeriodHours'] as num?)?.toInt() ?? 72,
    );
  }
}

/// Riverpod Notifier handling user sign-in, logout, session security, and password lifecycle.
class AuthNotifier extends Notifier<AuthState> {
  @override
  AuthState build() {
    final raw = readStoredAuthJson();
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          final restored = AuthState.fromJson(decoded);
          if (restored.accessToken != null && restored.accessToken!.isNotEmpty) {
            if (restored.accessToken!.startsWith('demo-')) {
              return restored;
            }
            // Non-admin store sessions MUST have a valid, non-expired license.
            final requiresLicense = !restored.isPlatformAdmin &&
                restored.roleCode != 'PENDING_APPROVAL' &&
                restored.roleCode != 'NEEDS_ACTIVATION';
            if (requiresLicense) {
              final lic = SignedLicenseService.instance.loadLicense();
              final nowUtc = DateTime.now().toUtc();
              final trusted = SignedLicenseService.instance.getLastTrustedServerTime();
              final effectiveNow = (trusted != null && trusted.isAfter(nowUtc)) ? trusted : nowUtc;
              final clockTampered = trusted != null &&
                  nowUtc.isBefore(trusted.subtract(const Duration(minutes: 2)));
              final exp = lic?.expiresAt;
              if (lic == null || exp == null || !effectiveNow.isBefore(exp) || clockTampered) {
                SignedLicenseService.instance.clearLicense();
                clearStoredAuthJson();
                return const AuthState();
              }
              Future.microtask(verifyActiveLicenseOrLogout);
            }
            return restored;
          }
        }
      } catch (_) {
        clearStoredAuthJson();
      }
    }
    return const AuthState();
  }

  /// Verifies the local signed license for active store sessions and logs out
  /// immediately (erasing the expired token) if it is missing, tampered, or expired.
  Future<void> verifyActiveLicenseOrLogout() async {
    if (state.accessToken == null ||
        state.accessToken!.startsWith('demo-') ||
        state.isPlatformAdmin ||
        state.roleCode == 'PENDING_APPROVAL' ||
        state.roleCode == 'NEEDS_ACTIVATION') {
      return;
    }
    final check = await SignedLicenseService.instance.verifyLocalLicense();
    if (!check.valid) {
      if (check.expired ||
          check.reason == 'LICENSE_EXPIRED' ||
          check.reason == 'INVALID_LICENSE_SIGNATURE' ||
          check.reason == 'DEVICE_MISMATCH') {
        SignedLicenseService.instance.clearLicense();
      }
      clearStoredAuthJson();
      state = const AuthState(
        error: 'انتهت صلاحية الاشتراك / التوكن. يرجى الاشتراك وتفعيل الجهاز مرة أخرى.',
      );
    }
  }

  String _extractError(Object error, String fallback) {
    if (error is DioException) {
      final data = error.response?.data;
      if (data is Map) {
        final msg = data['message'] ?? data['msg'] ?? data['error_description'] ?? data['error'];
        if (msg != null) {
          if (msg is List) return msg.join(', ');
          return msg.toString();
        }
      }
    }
    return fallback;
  }

  void _persistAuthSession() {
    final encoded = jsonEncode(state.toJson());
    saveStoredAuthJson(encoded);
    ref.read(biometricLockProvider.notifier).markUnlockedAfterSignIn(encoded);
  }

  /// Restores the enrolled session after OS fingerprint / Face ID verification
  /// while still enforcing non-expired store licenses.
  Future<bool> loginWithBiometric() async {
    state = state.copyWith(isLoading: true, error: null);
    final raw = BiometricAuthService.instance.readEnrolledSessionJson();
    if (raw == null || raw.isEmpty) {
      state = state.copyWith(
        isLoading: false,
        error: 'لم يتم تفعيل الدخول بالبصمة على هذا الجهاز بعد. سجل الدخول بكلمة المرور ثم فعّل البصمة من الإعدادات.',
      );
      return false;
    }

    AuthState? restored;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        restored = AuthState.fromJson(decoded);
      }
    } catch (_) {}

    if (restored == null ||
        restored.accessToken == null ||
        restored.accessToken!.isEmpty) {
      BiometricAuthService.instance.clearEnrolledSession();
      state = state.copyWith(
        isLoading: false,
        error: 'انتهت جلسة البصمة المحفوظة. يرجى تسجيل الدخول بكلمة المرور.',
      );
      return false;
    }

    final requiresLicense = !restored.isPlatformAdmin &&
        !restored.accessToken!.startsWith('demo-') &&
        restored.roleCode != 'PENDING_APPROVAL' &&
        restored.roleCode != 'NEEDS_ACTIVATION';
    if (requiresLicense) {
      final licCheck = await SignedLicenseService.instance.verifyLocalLicense();
      if (!licCheck.valid) {
        if (licCheck.expired ||
            licCheck.reason == 'LICENSE_EXPIRED' ||
            licCheck.reason == 'INVALID_LICENSE_SIGNATURE' ||
            licCheck.reason == 'DEVICE_MISMATCH') {
          SignedLicenseService.instance.clearLicense();
        }
        BiometricAuthService.instance.clearEnrolledSession();
        clearStoredAuthJson();
        state = const AuthState(
          isLoading: false,
          error: 'انتهت صلاحية الاشتراك / التوكن. يرجى الاشتراك وتفعيل الجهاز مرة أخرى.',
        );
        return false;
      }
    }

    final ok = await BiometricAuthService.instance.authenticate(
      localizedReason: 'ضع بصمتك أو تحقق من الهوية للدخول إلى تمويناتك',
    );
    if (!ok) {
      state = state.copyWith(
        isLoading: false,
        error: 'تعذر التحقق من البصمة.',
      );
      return false;
    }

    state = restored.copyWith(isLoading: false, error: null);
    _persistAuthSession();
    return true;
  }

  /// Authenticates with email/username and password across Supabase Auth + Offline License DB.
  Future<bool> login(String username, String password, {bool rememberMe = false}) async {
    state = state.copyWith(isLoading: true, error: null);
    final trimmed = username.trim();
    if (kIsWeb && trimmed.toLowerCase() == 'demo' && password == 'demo123') {
      state = const AuthState(
        accessToken: 'demo-web-session',
        tenantId: 'demo-grocery-tenant',
        username: 'demo',
        fullName: 'Demo Store Owner',
        role: 'OWNER',
        roleCode: 'OWNER',
        permissions: ['*'],
        entitlements: {
          'POS': true,
          'INVENTORY': true,
          'PRODUCTS': true,
          'SALES': true,
          'PURCHASES': true,
          'CUSTOMERS': true,
          'SUPPLIERS': true,
          'ACCOUNTING': true,
          'REPORTS': true,
          'EXPENSES': true,
          'BRANCHES': true,
          'AI_AGENT': true,
          'SYNC': true,
        },
        isLoading: false,
      );
      _persistAuthSession();
      return true;
    }
    try {
      // Fast-path: if this device already has a valid offline license and matching
      // local credentials, authenticate locally in < 5ms without blocking on network.
      final localMatch = OfflineAuthService.instance.authenticateOffline(trimmed, password);
      if (localMatch != null) {
        final licCheck = await SignedLicenseService.instance.verifyLocalLicense();
        if (licCheck.valid) {
          final license = SignedLicenseService.instance.loadLicense()!;
          state = AuthState(
            accessToken: 'offline-${localMatch.id}',
            tenantId: localMatch.tenantId,
            username: localMatch.username,
            fullName: localMatch.fullName,
            role: localMatch.roleCode,
            roleCode: localMatch.roleCode,
            permissions: localMatch.permissions,
            entitlements: license.allowedFeatures,
            isLoading: false,
          );
          _persistAuthSession();
          return true;
        }
        if (licCheck.expired || licCheck.reason == 'LICENSE_EXPIRED') {
          SignedLicenseService.instance.clearLicense();
          clearStoredAuthJson();
        }
      }

      final dio = ref.read(dioProvider);
      if (dio.options.baseUrl.toLowerCase().contains('supabase.co')) {
        if (trimmed.contains('@')) {
          final okSupabase = await _loginWithSupabasePassword(trimmed, password);
          if (okSupabase) return true;
          if (state.error != null && state.error!.isNotEmpty) {
            return false;
          }
        }
        final okOffline = await loginOffline(trimmed, password);
        if (okOffline) return true;
        state = state.copyWith(
          isLoading: false,
          error: state.error ?? 'Invalid email/username or password',
        );
        return false;
      }

      final response = await dio.post(
        '/auth/login',
        data: {'username': trimmed, 'password': password, 'rememberMe': rememberMe},
      );
      final data = response.data as Map<String, dynamic>;
      if (data['pendingApproval'] == true) {
        state = state.copyWith(
          isLoading: false,
          pendingApprovalNotice: data['message']?.toString() ??
              'Registration submitted and pending platform administrator approval',
        );
        return true;
      }
      _applySession(data);
      return true;
    } on DioException catch (e) {
      if (trimmed.contains('@')) {
        final okSupabase = await _loginWithSupabasePassword(trimmed, password);
        if (okSupabase) return true;
      }
      final okOffline = await loginOffline(trimmed, password);
      if (okOffline) return true;
      state = state.copyWith(
        isLoading: false,
        error: _extractError(e, 'Invalid credentials or network unreachable'),
      );
      return false;
    } catch (e) {
      final okOffline = await loginOffline(trimmed, password);
      if (okOffline) return true;
      state = state.copyWith(
        isLoading: false,
        error: _extractError(e, 'Invalid credentials or network unreachable'),
      );
      return false;
    }
  }

  /// Authenticates locally without Internet using Ed25519-verified offline license
  /// and salted local user credentials.
  Future<bool> loginOffline(String username, String password) async {
    final licCheck = await SignedLicenseService.instance.verifyLocalLicense();
    if (!licCheck.valid) {
      if (licCheck.expired ||
          licCheck.reason == 'LICENSE_EXPIRED' ||
          licCheck.reason == 'INVALID_LICENSE_SIGNATURE') {
        SignedLicenseService.instance.clearLicense();
        clearStoredAuthJson();
      }
      final msg = switch (licCheck.reason) {
        'NO_LICENSE_INSTALLED' =>
          'لا يوجد ترخيص صالح على هذا الجهاز. يرجى الاشتراك وتفعيل الجهاز برمز جديد.',
        'LICENSE_EXPIRED' || 'OFFLINE_LICENSE_EXPIRED' =>
          'انتهت صلاحية الاشتراك / التوكن وتم مسحه. يرجى التجديد وإعادة التفعيل برمز جديد.',
        'CLOCK_ROLLBACK_DETECTED' =>
          'تم اكتشاف تغيير في ساعة الجهاز. يرجى ضبط التاريخ والوقت والاتصال بالإنترنت.',
        _ => licCheck.reason ?? 'OFFLINE_LICENSE_INVALID',
      };
      state = state.copyWith(isLoading: false, error: msg);
      return false;
    }
    final localUser = OfflineAuthService.instance.authenticateOffline(username, password);
    if (localUser == null) {
      state = state.copyWith(
        isLoading: false,
        error: 'Invalid offline credentials',
      );
      return false;
    }
    final license = SignedLicenseService.instance.loadLicense()!;
    state = AuthState(
      accessToken: 'offline-${localUser.id}',
      tenantId: localUser.tenantId,
      username: localUser.username,
      fullName: localUser.fullName,
      role: localUser.roleCode,
      roleCode: localUser.roleCode,
      permissions: localUser.permissions,
      entitlements: license.allowedFeatures,
      isLoading: false,
    );
    _persistAuthSession();
    return true;
  }

  /// Authenticates through ERAD (`POST /api/v1/public/signin`), requests a
  /// short-lived Ed25519 Gateway Assertion (`POST /api/v1/customer/gateway`),
  /// and exchanges it with Grocery (`POST /auth/erad-exchange`) without
  /// persisting the temporary assertion.
  Dio _createEradDio() {
    return Dio(
      BaseOptions(
        baseUrl: const String.fromEnvironment('ERAD_BASE_URL', defaultValue: ''),
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 15),
        headers: {'Content-Type': 'application/json'},
        extra: {'withCredentials': kIsWeb},
      ),
    );
  }

  /// Authenticates against ERAD, obtains a short-lived Ed25519 Gateway Assertion,
  /// and exchanges it with Grocery NestJS for a tenant-scoped session without
  /// persisting the temporary assertion.
  Future<bool> loginWithErad(
    String identifier,
    String password, {
    bool rememberMe = false,
    Dio? eradDioOverride,
  }) async {
    // Clear previous customer credentials before starting a new account sign-in.
    clearStoredAuthJson();
    state = const AuthState(isLoading: true);
    try {
      final eradDio = eradDioOverride ?? _createEradDio();

      final signInRes = await eradDio.post(
        '/api/v1/public/signin',
        data: {'identifier': identifier, 'password': password},
      );

      final setCookies = signInRes.headers.map['set-cookie'] ?? const <String>[];
      final cookieHeader = setCookies
          .map((c) => c.split(';').first.trim())
          .where((c) => c.isNotEmpty)
          .join('; ');

      final gatewayRes = await eradDio.post(
        '/api/v1/customer/gateway',
        data: {'appSlug': 'grocery'},
        options: Options(
          headers: !kIsWeb && cookieHeader.isNotEmpty ? {'Cookie': cookieHeader} : null,
          extra: {'withCredentials': kIsWeb},
        ),
      );

      final gatewayData = (gatewayRes.data as Map<String, dynamic>)['data'] as Map<String, dynamic>;
      final assertion = gatewayData['assertion'] as String;

      final exchangeRes = await ref.read(dioProvider).post(
        '/auth/erad-exchange',
        data: {'assertion': assertion, 'rememberMe': rememberMe},
      );

      _applySession(exchangeRes.data as Map<String, dynamic>);
      return true;
    } catch (e) {
      state = AuthState(
        isLoading: false,
        error: _extractError(e, 'ERAD authentication failed'),
      );
      return false;
    }
  }

  /// Refreshes ERAD subscription status and feature entitlements via a fresh
  /// short-lived Gateway Assertion relayed to POST /auth/erad-sync-entitlements.
  Future<bool> refreshEradEntitlements({Dio? eradDioOverride}) async {
    if (!state.isEradManaged || state.accessToken == null) return false;
    try {
      final eradDio = eradDioOverride ?? _createEradDio();
      final gatewayRes = await eradDio.post(
        '/api/v1/customer/gateway',
        data: {'appSlug': 'grocery'},
        options: Options(extra: {'withCredentials': kIsWeb}),
      );
      final gatewayData = (gatewayRes.data as Map<String, dynamic>)['data'] as Map<String, dynamic>;
      final assertion = gatewayData['assertion'] as String;

      final syncRes = await ref.read(dioProvider).post(
        '/auth/erad-sync-entitlements',
        data: {'assertion': assertion},
      );
      final synced = syncRes.data as Map<String, dynamic>;
      final rawEntitlements = (synced['entitlements'] as Map<String, dynamic>?) ?? {};
      state = state.copyWith(
        eradSubscriptionStatus: synced['status'] as String?,
        eradReadOnly: synced['readOnly'] == true,
        eradExpiresAt: synced['expiresAt'] as String?,
        eradGracePeriodHours: (synced['gracePeriodHours'] as num?)?.toInt() ?? state.eradGracePeriodHours,
        entitlements: rawEntitlements.map((k, v) => MapEntry(k, v == true)),
      );
      _persistAuthSession();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Stores a server session response (access token, refresh token, and user claims).
  void _applySession(Map<String, dynamic> data) {
    final user = data['user'] as Map<String, dynamic>?;
    final eradSub = data['eradSubscription'] as Map<String, dynamic>?;
    final perms = (user?['permissions'] as List<dynamic>? ?? [])
        .map((e) => e.toString())
        .toList();
    final rawEntitlements =
        (eradSub?['entitlements'] as Map<String, dynamic>?) ??
        (user?['entitlements'] as Map<String, dynamic>?) ??
        {};
    final entitlements = rawEntitlements.map((k, v) => MapEntry(k, v == true));

    state = AuthState(
      accessToken: data['accessToken'] as String?,
      refreshToken: data['refreshToken'] as String?,
      sessionId: data['sessionId'] as String?,
      tenantId: user?['tenantId'] as String?,
      username: user?['username'] as String?,
      fullName: user?['fullName'] as String?,
      fullNameAr: user?['fullNameAr'] as String?,
      role: user?['role'] as String?,
      roleCode: user?['roleCode'] as String?,
      companyId: user?['companyId'] as String?,
      branchId: user?['branchId'] as String?,
      mustChangePassword: data['mustChangePassword'] == true,
      isPlatformAdmin: user?['isPlatformAdmin'] == true,
      permissions: perms,
      entitlements: entitlements,
      isEradManaged: eradSub != null,
      eradSubscriptionStatus: eradSub?['status'] as String?,
      eradReadOnly: eradSub?['readOnly'] == true,
      eradExpiresAt: eradSub?['expiresAt'] as String?,
      eradGracePeriodHours: (eradSub?['gracePeriodHours'] as num?)?.toInt() ?? 72,
      isLoading: false,
    );
    _persistAuthSession();
  }

  /// Authenticates via Supabase Auth password grant (e.g., platform admin or online SaaS owner).
  Future<bool> _loginWithSupabasePassword(String email, String password) async {
    try {
      final authDio = SupabaseClientConfig.createAuthDio();
      final res = await authDio.post(
        '/token?grant_type=password',
        data: {'email': email.trim(), 'password': password},
      );
      final data = res.data as Map<String, dynamic>;
      final token = data['access_token']?.toString();
      final refresh = data['refresh_token']?.toString();
      final user = data['user'] as Map<String, dynamic>?;
      if (token == null || token.isEmpty) return false;
      final ok = await _resolveSupabaseSession(
        accessToken: token,
        refreshToken: refresh,
        user: user,
      );
      if (ok && !state.isPlatformAdmin && state.roleCode == 'SUPER_ADMIN' && (state.tenantId ?? '').isNotEmpty) {
        OfflineAuthService.instance.upsertLocalUser(
          tenantId: state.tenantId!,
          username: email.trim(),
          fullName: state.fullName ?? email.trim(),
          password: password,
          roleCode: 'SUPER_ADMIN',
          permissions: const ['*'],
        );
      }
      return ok;
    } catch (_) {
      return false;
    }
  }

  /// Resolves platform-admin role, pending registration, or approved license state
  /// from the `saas-register` Edge Function after Supabase Auth succeeds.
  Future<bool> _resolveSupabaseSession({
    required String accessToken,
    String? refreshToken,
    Map<String, dynamic>? user,
    String? storeNameOnMissing,
    String? phoneOnMissing,
  }) async {
    final fnDio = SupabaseClientConfig.createFunctionDio(accessToken: accessToken);
    final statusRes = await fnDio.get('/saas-register');
    final statusData = statusRes.data as Map<String, dynamic>;
    final isAdmin = statusData['isPlatformAdmin'] == true;
    final email = (user?['email'] ?? '').toString();
    final meta = user?['user_metadata'] as Map<String, dynamic>? ?? const {};
    final fullName = (meta['full_name'] ?? meta['name'] ?? email).toString();

    if (isAdmin) {
      final adminInfo = statusData['platformAdmin'] as Map<String, dynamic>?;
      final adminPerms = (adminInfo?['permissions'] as List<dynamic>? ?? const ['*'])
          .map((e) => e.toString())
          .toList();
      final adminName = (adminInfo?['fullName']?.toString().trim().isNotEmpty == true)
          ? adminInfo!['fullName'].toString()
          : fullName;
      final adminRole = (adminInfo?['roleName'] ?? 'SUPER_ADMIN').toString();
      state = AuthState(
        accessToken: accessToken,
        refreshToken: refreshToken,
        username: email,
        fullName: adminName,
        role: adminRole,
        roleCode: 'PLATFORM_ADMIN',
        isPlatformAdmin: true,
        permissions: adminPerms.isEmpty ? const ['*'] : adminPerms,
        entitlements: const {'pos': true, 'inventory': true, 'reports': true},
        isLoading: false,
      );
      _persistAuthSession();
      return true;
    }

    var reg = statusData['registration'] as Map<String, dynamic>?;
    final cleanPhone = phoneOnMissing?.trim() ?? '';
    if (reg == null) {
      final createRes = await fnDio.post('/saas-register', data: {
        'fullName': fullName,
        if (storeNameOnMissing != null && storeNameOnMissing.trim().isNotEmpty)
          'storeName': storeNameOnMissing.trim(),
        if (cleanPhone.isNotEmpty) 'phone': cleanPhone,
      });
      final createData = createRes.data as Map<String, dynamic>;
      reg = createData['registration'] as Map<String, dynamic>?;
    } else if (cleanPhone.isNotEmpty &&
        (reg['phone'] == null || reg['phone'].toString().trim().isEmpty)) {
      try {
        final updRes = await fnDio.post('/saas-register', data: {
          'action': 'update_phone',
          'phone': cleanPhone,
        });
        final updData = updRes.data as Map<String, dynamic>;
        if (updData['registration'] is Map<String, dynamic>) {
          reg = updData['registration'] as Map<String, dynamic>;
        }
      } catch (_) {}
    }

    final regPhone = reg?['phone']?.toString().trim();
    final regStatus = (reg?['status'] ?? 'PENDING_APPROVAL').toString();
    if (regStatus == 'PENDING_APPROVAL') {
      state = AuthState(
        accessToken: accessToken,
        refreshToken: refreshToken,
        username: email,
        fullName: fullName,
        phone: regPhone,
        role: 'PendingOwner',
        roleCode: 'PENDING_APPROVAL',
        pendingApprovalNotice: 'PENDING_APPROVAL',
        isLoading: false,
      );
      _persistAuthSession();
      return true;
    }

    if (regStatus == 'REJECTED') {
      state = state.copyWith(
        isLoading: false,
        error: reg?['rejection_reason']?.toString() ?? 'Registration rejected by administrator',
      );
      return false;
    }

    final tenant = statusData['tenant'] as Map<String, dynamic>?;
    if (tenant?['approval_status'] == 'SUSPENDED') {
      state = state.copyWith(
        isLoading: false,
        error: 'Tenant account is suspended',
      );
      return false;
    }

    final sub = statusData['subscription'] as Map<String, dynamic>?;
    if (sub != null) {
      final subStatus = (sub['status'] ?? '').toString().toUpperCase();
      final subExp = DateTime.tryParse((sub['expires_at'] ?? '').toString())?.toUtc();
      if (subStatus == 'EXPIRED' ||
          subStatus == 'CANCELLED' ||
          subStatus == 'SUSPENDED' ||
          (subExp != null && !DateTime.now().toUtc().isBefore(subExp))) {
        SignedLicenseService.instance.clearLicense();
        clearStoredAuthJson();
        state = state.copyWith(
          isLoading: false,
          error: 'انتهت صلاحية اشتراكك. يرجى التجديد لدى الإدارة للحصول على رمز تفعيل جديد.',
        );
        return false;
      }
    }

    var licCheck = await SignedLicenseService.instance.verifyLocalLicense();
    final wasExpired = licCheck.expired || licCheck.reason == 'LICENSE_EXPIRED';
    if (wasExpired) {
      SignedLicenseService.instance.clearLicense();
      clearStoredAuthJson();
    }
    var lic = SignedLicenseService.instance.loadLicense();
    if (!licCheck.valid) {
      try {
        lic = await SupabaseSyncService.instance.autoActivateWithSession(
          accessToken: accessToken,
          username: email,
        );
        if (lic != null) {
          licCheck = await SignedLicenseService.instance.verifyLocalLicense();
        }
      } catch (e) {
        final errText = _extractError(e, '').toUpperCase();
        if (errText.contains('EXPIRED') ||
            errText.contains('SUBSCRIPTION') ||
            errText.contains('SUSPENDED') ||
            wasExpired) {
          SignedLicenseService.instance.clearLicense();
          clearStoredAuthJson();
          state = state.copyWith(
            isLoading: false,
            error: 'انتهت صلاحية الاشتراك / التوكن. يرجى التجديد وإعادة التفعيل برمز جديد.',
          );
          return false;
        }
      }
    }
    if (!licCheck.valid && wasExpired) {
      SignedLicenseService.instance.clearLicense();
      clearStoredAuthJson();
      state = state.copyWith(
        isLoading: false,
        error: 'انتهت صلاحية الاشتراك / التوكن. يرجى التجديد وإعادة التفعيل برمز جديد.',
      );
      return false;
    }
    final resolvedTenantId =
        tenant?['id']?.toString() ?? reg?['tenant_id']?.toString() ?? lic?.tenantId ?? '';
    final needsSetup = licCheck.valid &&
        resolvedTenantId.isNotEmpty &&
        !OfflineAuthService.instance.hasUserForTenant(resolvedTenantId);

    state = AuthState(
      accessToken: accessToken,
      refreshToken: refreshToken,
      tenantId: resolvedTenantId,
      username: email,
      fullName: fullName,
      phone: regPhone,
      role: 'Owner',
      roleCode: licCheck.valid ? 'SUPER_ADMIN' : 'NEEDS_ACTIVATION',
      needsOfflineSetup: needsSetup,
      permissions: licCheck.valid ? const ['*'] : const [],
      entitlements: licCheck.valid ? (lic?.allowedFeatures ?? const {}) : const {},
      isLoading: false,
    );
    _persistAuthSession();
    return true;
  }

  /// Creates the local offline username + password for the activated tenant so
  /// all future logins work 100% offline without internet.
  void completeOfflineSetup({
    required String username,
    required String password,
  }) {
    final tid = state.tenantId ?? SignedLicenseService.instance.loadLicense()?.tenantId ?? '';
    if (tid.isEmpty) return;
    OfflineAuthService.instance.upsertLocalUser(
      tenantId: tid,
      username: username.trim(),
      fullName: state.fullName ?? username.trim(),
      password: password,
      roleCode: 'SUPER_ADMIN',
      permissions: const ['*'],
    );
    state = state.copyWith(needsOfflineSetup: false, error: null);
    _persistAuthSession();
  }

  /// Refreshes approval status for a signed-in Supabase user on `/pending-approval`.
  Future<String?> refreshPendingApprovalStatus() async {
    final token = state.accessToken;
    if (token == null || token.isEmpty) return null;
    try {
      await _resolveSupabaseSession(
        accessToken: token,
        refreshToken: state.refreshToken,
        user: {'email': state.username, 'user_metadata': {'full_name': state.fullName}},
      );
      return state.roleCode;
    } catch (_) {
      return null;
    }
  }

  /// Saves or updates the customer's phone number on a pending Supabase registration.
  Future<bool> submitPendingRegistrationPhone(String phone) async {
    final token = state.accessToken;
    final cleanPhone = phone.trim();
    if (token == null || token.isEmpty || cleanPhone.isEmpty) return false;
    try {
      final fnDio = SupabaseClientConfig.createFunctionDio(accessToken: token);
      final res = await fnDio.post('/saas-register', data: {
        'action': 'update_phone',
        'phone': cleanPhone,
      });
      final data = res.data as Map<String, dynamic>? ?? const {};
      final reg = data['registration'] as Map<String, dynamic>?;
      final savedPhone = reg?['phone']?.toString().trim() ?? cleanPhone;
      state = state.copyWith(phone: savedPhone, error: null);
      _persistAuthSession();
      return true;
    } catch (e) {
      state = state.copyWith(
        error: _extractError(e, 'تعذر حفظ رقم الهاتف. يرجى المحاولة مرة أخرى.'),
      );
      return false;
    }
  }

  /// Signs in an existing store user or platform admin with a Google ID token via Supabase Auth.
  Future<bool> loginWithGoogle(String idToken, {bool rememberMe = false, String? phone}) async {
    return _signInWithGoogleSupabase(idToken, phone: phone);
  }

  /// Registers or signs in a store owner with a Google ID token via Supabase Auth + `saas-register`.
  Future<bool> registerWithGoogle(String idToken, {String? storeName, String? phone}) async {
    return _signInWithGoogleSupabase(idToken, storeName: storeName, phone: phone);
  }

  Future<bool> _signInWithGoogleSupabase(
    String idToken, {
    String? storeName,
    String? phone,
  }) async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final authDio = SupabaseClientConfig.createAuthDio();
      bool hasNonceInToken = false;
      try {
        final parts = idToken.split('.');
        if (parts.length == 3) {
          final normalized = base64Url.normalize(parts[1]);
          final claims = jsonDecode(utf8.decode(base64Url.decode(normalized))) as Map<String, dynamic>;
          hasNonceInToken = claims['nonce'] != null && claims['nonce'].toString().isNotEmpty;
        }
      } catch (_) {}
      final rawNonce = GoogleAuthService.instance.rawNonce;
      final res = await authDio.post(
        '/token?grant_type=id_token',
        data: {
          'provider': 'google',
          'id_token': idToken,
          if (hasNonceInToken && rawNonce != null && rawNonce.isNotEmpty) 'nonce': rawNonce,
        },
      );
      final data = res.data as Map<String, dynamic>;
      final token = data['access_token']?.toString();
      final refresh = data['refresh_token']?.toString();
      final user = data['user'] as Map<String, dynamic>?;
      if (token == null || token.isEmpty) {
        throw StateError('Supabase Auth did not return an access token');
      }
      return await _resolveSupabaseSession(
        accessToken: token,
        refreshToken: refresh,
        user: user,
        storeNameOnMissing: storeName,
        phoneOnMissing: phone,
      );
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        error: _extractError(e, 'Google authentication failed'),
      );
      return false;
    }
  }

  /// Updates the authenticated user's password via POST /auth/change-password.
  Future<bool> changePassword(String currentPassword, String newPassword) async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final dio = ref.read(dioProvider);
      await dio.post(
        '/auth/change-password',
        data: {'currentPassword': currentPassword, 'newPassword': newPassword},
      );
      state = state.copyWith(isLoading: false, mustChangePassword: false, error: null);
      _persistAuthSession();
      return true;
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        error: _extractError(e, 'Unable to change password'),
      );
      return false;
    }
  }

  /// Initiates forgot-password reset flow via Supabase Auth POST /auth/v1/recover.
  Future<Map<String, dynamic>?> forgotPassword(String identity) async {
    final email = identity.trim();
    if (email.isEmpty || !email.contains('@')) {
      state = state.copyWith(
        error: 'Please enter a valid email address / يرجى إدخال بريد إلكتروني صحيح',
      );
      return null;
    }
    try {
      final authDio = SupabaseClientConfig.createAuthDio();
      await authDio.post('/recover', data: {'email': email});
      return {
        'sent': true,
        'email': email,
        'message': 'Password reset code sent to $email',
      };
    } catch (e) {
      state = state.copyWith(error: _extractError(e, 'Failed to send password reset email'));
      return null;
    }
  }

  /// Completes password reset using Supabase Auth recovery OTP/token + new password.
  Future<bool> resetPassword(String token, String newPassword, {String? email}) async {
    try {
      final authDio = SupabaseClientConfig.createAuthDio();
      final trimmedToken = token.trim();
      final verifyRes = await authDio.post(
        '/verify',
        data: {
          'type': 'recovery',
          if (trimmedToken.length > 16) 'token_hash': trimmedToken else 'token': trimmedToken,
          if (email != null && email.trim().isNotEmpty && trimmedToken.length <= 16)
            'email': email.trim(),
        },
      );
      final data = verifyRes.data as Map<String, dynamic>? ?? const {};
      final recoveryToken = data['access_token']?.toString();
      if (recoveryToken == null || recoveryToken.isEmpty) {
        state = state.copyWith(error: 'Invalid or expired reset code');
        return false;
      }
      await authDio.put(
        '/user',
        data: {'password': newPassword},
        options: Options(headers: {'Authorization': 'Bearer $recoveryToken'}),
      );
      return true;
    } catch (e) {
      state = state.copyWith(error: _extractError(e, 'Invalid or expired reset token'));
      return false;
    }
  }

  /// Provisions a new SaaS Tenant, Company, Branch & SuperAdmin via POST /tenants/register
  /// and automatically signs in on success.
  Future<bool> registerTenant({
    required String slug,
    required String companyName,
    required String adminFullName,
    required String adminUsername,
    required String adminEmail,
    required String adminPassword,
    String? phone,
  }) async {
    state = state.copyWith(isLoading: true, error: null);
    final cleanPhone = phone?.trim();
    try {
      final dio = ref.read(dioProvider);
      if (dio.options.baseUrl.toLowerCase().contains('supabase.co')) {
        final fnDio = SupabaseClientConfig.createFunctionDio();
        final regRes = await fnDio.post(
          '/saas-register',
          data: {
            'action': 'signup',
            'email': adminEmail.trim(),
            'password': adminPassword,
            'fullName': adminFullName.trim(),
            'username': adminUsername.trim(),
            'storeName': companyName.trim(),
            if (cleanPhone != null && cleanPhone.isNotEmpty) 'phone': cleanPhone,
          },
        );
        final regData = regRes.data as Map<String, dynamic>? ?? const {};
        if (regData['pendingApproval'] == true) {
          state = state.copyWith(
            isLoading: false,
            phone: cleanPhone,
            pendingApprovalNotice:
                'Your registration has been submitted and is pending platform administrator approval.',
          );
          return true;
        }
        return await _loginWithSupabasePassword(adminEmail.trim(), adminPassword);
      }

      final res = await dio.post(
        '/tenants/register',
        data: {
          'slug': slug,
          'tenantName': companyName,
          'companyName': companyName,
          'adminUsername': adminUsername,
          'adminEmail': adminEmail,
          'adminFullName': adminFullName,
          'adminPassword': adminPassword,
          if (cleanPhone != null && cleanPhone.isNotEmpty) 'phone': cleanPhone,
        },
      );
      final data = res.data as Map<String, dynamic>;
      if (data['pendingApproval'] == true) {
        state = state.copyWith(
          isLoading: false,
          pendingApprovalNotice:
              'Your registration is pending platform administrator approval.',
        );
        return true;
      }
      return await login(adminUsername, adminPassword, rememberMe: false);
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        error: _extractError(e, 'Unable to register store account'),
      );
      return false;
    }
  }

  /// Refreshes the expired Supabase access token using the stored refresh token.
  /// Clears the session if refresh fails so the user is cleanly redirected to /login.
  Future<String?> refreshSupabaseSession() async {
    final refresh = state.refreshToken;
    if (refresh == null || refresh.isEmpty) {
      clearExpiredSession();
      return null;
    }
    try {
      final authDio = SupabaseClientConfig.createAuthDio();
      final res = await authDio.post(
        '/token?grant_type=refresh_token',
        data: {'refresh_token': refresh},
      );
      final data = res.data as Map<String, dynamic>? ?? const {};
      final nextToken = data['access_token']?.toString();
      final nextRefresh = data['refresh_token']?.toString() ?? refresh;
      if (nextToken == null || nextToken.isEmpty) {
        clearExpiredSession();
        return null;
      }
      state = state.copyWith(
        accessToken: nextToken,
        refreshToken: nextRefresh,
        error: null,
      );
      _persistAuthSession();
      return nextToken;
    } catch (_) {
      clearExpiredSession();
      return null;
    }
  }

  /// Clears local session state when the server rejects an expired or revoked token.
  void clearExpiredSession() {
    clearStoredAuthJson();
    state = const AuthState();
  }

  /// Revokes server sessions best-effort (Grocery + ERAD) and clears active tokens locally.
  Future<void> logout({Dio? eradDioOverride}) async {
    final token = state.accessToken;
    final wasEradManaged = state.isEradManaged;
    clearStoredAuthJson();
    ref.read(biometricLockProvider.notifier).forceUnlockForLogout();
    state = const AuthState();
    if (token != null && token.isNotEmpty) {
      try {
        final dio = ref.read(dioProvider);
        await dio.post(
          '/auth/logout',
          options: Options(headers: {'Authorization': 'Bearer $token'}),
        );
      } catch (_) {
        // Best-effort server revocation; local state already cleared
      }
    }
    if (wasEradManaged) {
      try {
        final eradDio = eradDioOverride ?? _createEradDio();
        await eradDio.post(
          '/api/auth/sign-out',
          data: const <String, dynamic>{},
          options: Options(extra: {'withCredentials': kIsWeb}),
        );
      } catch (_) {
        // Best-effort ERAD session revocation
      }
    }
  }
}

/// Global Riverpod provider exposing reactive authentication state and auth lifecycle actions.
final authProvider = NotifierProvider<AuthNotifier, AuthState>(
  AuthNotifier.new,
);
