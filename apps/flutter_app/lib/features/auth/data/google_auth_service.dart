import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:uuid/uuid.dart';
import 'google_desktop_signin_stub.dart'
    if (dart.library.io) 'google_desktop_signin.dart' as desktop_flow;

/// Google OAuth web client ID. Pass it at build time:
/// `flutter build web --dart-define=GOOGLE_CLIENT_ID=xxxx.apps.googleusercontent.com`
const String googleWebClientId = String.fromEnvironment('GOOGLE_CLIENT_ID');

/// Google desktop OAuth client ID for the Windows EXE, which opens the browser.
/// Pass it at build time: `--dart-define=GOOGLE_DESKTOP_CLIENT_ID=...`
const String googleDesktopClientId =
    String.fromEnvironment('GOOGLE_DESKTOP_CLIENT_ID');

/// Google desktop client secret. Google treats installed-app secrets as public
/// values, and the code swap needs it. Pass it with
/// `--dart-define=GOOGLE_DESKTOP_CLIENT_SECRET=...`
const String googleDesktopClientSecret =
    String.fromEnvironment('GOOGLE_DESKTOP_CLIENT_SECRET');

/// Emits a Google ID token after the user picks an account, on every platform.
class GoogleAuthService {
  GoogleAuthService._();

  static final GoogleAuthService instance = GoogleAuthService._();

  final StreamController<String> _idTokens = StreamController<String>.broadcast();
  StreamSubscription<GoogleSignInAuthenticationEvent>? _events;
  bool _initialized = false;
  bool _initializing = false;
  String? _rawNonce;

  /// Raw nonce passed (hashed) to Google Sign-In, required by Supabase `id_token` exchange.
  String? get rawNonce => _rawNonce;

  /// Google sign-in needs the plugin (web, Android, iOS, macOS) or the desktop
  /// system-browser flow (Windows, Linux).
  bool get isSupported =>
      kIsWeb ||
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.macOS ||
      defaultTargetPlatform == TargetPlatform.windows ||
      defaultTargetPlatform == TargetPlatform.linux;

  /// True for a desktop build that signs in through the system browser.
  bool get isDesktopFlow =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.linux);

  /// True when the client ID for this build and platform was passed to the build.
  bool get isConfigured => isDesktopFlow
      ? googleDesktopClientId.isNotEmpty
      : googleWebClientId.isNotEmpty;

  /// True when the Google option can be shown on this build and platform.
  bool get available => isSupported && isConfigured;

  /// ID tokens from completed Google sign-ins.
  Stream<String> get idTokens => _idTokens.stream;

  /// Initializes the Google SDK once and listens for sign-in results.
  /// The desktop flow has no SDK to start, so it does nothing there.
  Future<void> ensureInitialized() async {
    if (_initialized ||
        _initializing ||
        isDesktopFlow ||
        !isSupported ||
        !isConfigured) {
      return;
    }
    _initializing = true;
    try {
      _rawNonce ??= const Uuid().v4();
      final hashedNonce = sha256.convert(utf8.encode(_rawNonce!)).toString();
      final signIn = GoogleSignIn.instance;
      await signIn.initialize(
        clientId: kIsWeb ? googleWebClientId : null,
        serverClientId: googleWebClientId,
        nonce: hashedNonce,
      );
      _events ??= signIn.authenticationEvents.listen(_onEvent, onError: _onError);
      _initialized = true;
    } catch (error) {
      _idTokens.addError(error);
    } finally {
      _initializing = false;
    }
  }

  /// True when the platform can show a Google account picker from app code.
  /// On web the browser requires Google's own rendered button instead.
  bool get canPrompt => isSupported && !kIsWeb;

  /// Opens the Google account picker. The result arrives on [idTokens].
  Future<void> promptSignIn() async {
    if (!available) return;

    if (isDesktopFlow) {
      await _promptDesktop();
      return;
    }

    await ensureInitialized();
    if (!canPrompt) return;
    try {
      final signIn = GoogleSignIn.instance;
      if (!signIn.supportsAuthenticate()) return;
      await signIn.authenticate();
    } on GoogleSignInException catch (error) {
      // The user closed the account picker; nothing to report.
      if (error.code == GoogleSignInExceptionCode.canceled) return;
      _idTokens.addError(error);
    } catch (error) {
      _idTokens.addError(error);
    }
  }

  /// Desktop: opens the system browser, waits for the loopback answer, and
  /// emits the ID token. No Google plugin is needed on Windows.
  Future<void> _promptDesktop() async {
    try {
      final idToken = await desktop_flow.signInWithSystemBrowser(
        clientId: googleDesktopClientId,
        clientSecret: googleDesktopClientSecret.isEmpty
            ? null
            : googleDesktopClientSecret,
      );
      if (idToken.isNotEmpty) _idTokens.add(idToken);
    } catch (error) {
      _idTokens.addError(error);
    }
  }

  void _onEvent(GoogleSignInAuthenticationEvent event) {
    if (event is! GoogleSignInAuthenticationEventSignIn) return;
    final idToken = event.user.authentication.idToken;
    if (idToken == null || idToken.isEmpty) {
      _idTokens.addError(
        StateError('Google did not return an ID token for this account'),
      );
      return;
    }
    _idTokens.add(idToken);
  }

  void _onError(Object error) {
    _idTokens.addError(error);
  }
}
