import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';
import '../storage/local_kv_storage.dart';

const String _kBiometricEnabledKey = 'tamwinatak_biometric_enabled';
const String _kBiometricSessionKey = 'tamwinatak_biometric_session_v1';

/// Abstraction around OS biometric hardware so tests can mock authentication safely.
abstract class BiometricAdapter {
  Future<bool> isSupported();
  Future<bool> authenticate({required String localizedReason});
}

class LocalAuthBiometricAdapter implements BiometricAdapter {
  LocalAuthentication? _client;

  LocalAuthentication get _auth => _client ??= LocalAuthentication();

  @override
  Future<bool> isSupported() async {
    if (kIsWeb) return false;
    try {
      final supported = await _auth.isDeviceSupported();
      if (supported) return true;
      final canCheck = await _auth.canCheckBiometrics;
      return canCheck;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> authenticate({required String localizedReason}) async {
    if (kIsWeb) return false;
    try {
      return await _auth.authenticate(
        localizedReason: localizedReason,
        options: const AuthenticationOptions(
          biometricOnly: false,
          stickyAuth: true,
          useErrorDialogs: true,
        ),
      );
    } catch (_) {
      return false;
    }
  }
}

/// Manages persistent biometric opt-in preference and quick-unlock enrolled session.
class BiometricAuthService {
  BiometricAuthService({BiometricAdapter? adapter})
      : _adapter = adapter ?? LocalAuthBiometricAdapter();

  static final BiometricAuthService instance = BiometricAuthService();

  BiometricAdapter _adapter;

  void setAdapterForTesting(BiometricAdapter adapter) {
    _adapter = adapter;
  }

  bool isBiometricEnabled() => readLocalKv(_kBiometricEnabledKey) == 'true';

  bool hasEnrolledBiometricSession() {
    if (!isBiometricEnabled()) return false;
    final raw = readLocalKv(_kBiometricSessionKey);
    return raw != null && raw.trim().isNotEmpty;
  }

  void saveEnrolledSessionJson(String authJson) {
    if (!isBiometricEnabled()) return;
    if (authJson.trim().isEmpty) return;
    writeLocalKv(_kBiometricSessionKey, authJson);
  }

  String? readEnrolledSessionJson() {
    if (!isBiometricEnabled()) return null;
    final raw = readLocalKv(_kBiometricSessionKey);
    if (raw == null || raw.trim().isEmpty) return null;
    return raw;
  }

  void clearEnrolledSession() {
    writeLocalKv(_kBiometricSessionKey, '');
  }

  void setBiometricEnabledSync(bool enabled, {String? currentAuthJson}) {
    writeLocalKv(_kBiometricEnabledKey, enabled ? 'true' : 'false');
    if (enabled) {
      if (currentAuthJson != null && currentAuthJson.trim().isNotEmpty) {
        writeLocalKv(_kBiometricSessionKey, currentAuthJson);
      }
    } else {
      clearEnrolledSession();
    }
  }

  Future<bool> isHardwareSupported() => _adapter.isSupported();

  Future<bool> authenticate({required String localizedReason}) =>
      _adapter.authenticate(localizedReason: localizedReason);
}

/// State backing app-launch lock gate & settings toggle.
class BiometricLockState {
  const BiometricLockState({
    this.enabled = false,
    this.isLocked = false,
    this.isAuthenticating = false,
    this.hardwareChecked = false,
    this.hardwareSupported = false,
    this.errorMessage,
  });

  final bool enabled;
  final bool isLocked;
  final bool isAuthenticating;
  final bool hardwareChecked;
  final bool hardwareSupported;
  final String? errorMessage;

  BiometricLockState copyWith({
    bool? enabled,
    bool? isLocked,
    bool? isAuthenticating,
    bool? hardwareChecked,
    bool? hardwareSupported,
    String? errorMessage,
    bool clearError = false,
  }) {
    return BiometricLockState(
      enabled: enabled ?? this.enabled,
      isLocked: isLocked ?? this.isLocked,
      isAuthenticating: isAuthenticating ?? this.isAuthenticating,
      hardwareChecked: hardwareChecked ?? this.hardwareChecked,
      hardwareSupported: hardwareSupported ?? this.hardwareSupported,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class BiometricLockNotifier extends Notifier<BiometricLockState> {
  BiometricAuthService get _service => BiometricAuthService.instance;

  @override
  BiometricLockState build() {
    final enabled = _service.isBiometricEnabled();
    Future.microtask(refreshHardwareSupport);
    return BiometricLockState(
      enabled: enabled,
      isLocked: false,
    );
  }

  Future<void> refreshHardwareSupport() async {
    final supported = await _service.isHardwareSupported();
    state = state.copyWith(
      hardwareChecked: true,
      hardwareSupported: supported,
    );
  }

  /// Called at cold startup when a persisted session is restored.
  void lockIfEnrolledOnStartup() {
    if (_service.isBiometricEnabled()) {
      state = state.copyWith(
        enabled: true,
        isLocked: true,
        clearError: true,
      );
    }
  }

  /// Called after successful explicit sign-in (password, Google, offline, fingerprint).
  void markUnlockedAfterSignIn(String? authJson) {
    if (_service.isBiometricEnabled() && authJson != null && authJson.isNotEmpty) {
      _service.saveEnrolledSessionJson(authJson);
    }
    state = state.copyWith(isLocked: false, clearError: true);
  }

  /// Prompts OS fingerprint / Face ID verification to unlock the app gate.
  Future<bool> verifyAndUnlock({required String localizedReason}) async {
    if (state.isAuthenticating) return false;
    state = state.copyWith(isAuthenticating: true, clearError: true);
    final ok = await _service.authenticate(localizedReason: localizedReason);
    if (ok) {
      state = state.copyWith(
        isAuthenticating: false,
        isLocked: false,
        clearError: true,
      );
      return true;
    }
    state = state.copyWith(
      isAuthenticating: false,
      errorMessage: 'لم يتم التحقق من البصمة. حاول مرة أخرى أو استخدم كلمة المرور.',
    );
    return false;
  }

  /// Enables or disables biometric app unlock in Settings after confirming fingerprint.
  Future<bool> setEnabled({
    required bool enable,
    required String localizedReason,
    String? currentAuthJson,
  }) async {
    if (!enable) {
      _service.setBiometricEnabledSync(false);
      state = state.copyWith(
        enabled: false,
        isLocked: false,
        clearError: true,
      );
      return true;
    }

    final supported = await _service.isHardwareSupported();
    state = state.copyWith(hardwareChecked: true, hardwareSupported: supported);
    if (!supported) {
      state = state.copyWith(
        errorMessage: 'هذا الجهاز لا يدعم البصمة أو لم يتم إعداد قفل الشاشة الحيوي.',
      );
      return false;
    }

    final verified = await _service.authenticate(localizedReason: localizedReason);
    if (!verified) {
      state = state.copyWith(
        errorMessage: 'تعذر تأكيد البصمة لتفعيل القفل الحيوي.',
      );
      return false;
    }

    _service.setBiometricEnabledSync(true, currentAuthJson: currentAuthJson);
    state = state.copyWith(
      enabled: true,
      isLocked: false,
      clearError: true,
    );
    return true;
  }

  void forceUnlockForLogout() {
    state = state.copyWith(isLocked: false, clearError: true);
  }
}

final biometricLockProvider =
    NotifierProvider<BiometricLockNotifier, BiometricLockState>(
  BiometricLockNotifier.new,
);
