import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:url_launcher/url_launcher.dart';

/// Google endpoints for the installed-app (desktop) flow.
const String _authorizationEndpoint = 'https://accounts.google.com/o/oauth2/v2/auth';
const String _tokenEndpoint = 'https://oauth2.googleapis.com/token';

/// Signs in with a Google account from a desktop build.
///
/// The default Google plugin has no Windows support, so this opens the system
/// browser with a Google OAuth request. Google sends the answer back to a local
/// address on this computer (loopback), and the app swaps the code for an ID
/// token. The caller sends that ID token to the same backend endpoints as the
/// web and Android builds.
Future<String> signInWithSystemBrowser({
  required String clientId,
  String? clientSecret,
  Duration timeout = const Duration(minutes: 5),
}) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final redirectUri = 'http://127.0.0.1:${server.port}/oauth2/callback';
  final state = _randomToken(24);
  final verifier = _randomToken(48);
  final challenge = _base64UrlNoPad(
    sha256.convert(utf8.encode(verifier)).bytes,
  );

  final authorizeUri = Uri.parse(_authorizationEndpoint).replace(
    queryParameters: {
      'client_id': clientId,
      'redirect_uri': redirectUri,
      'response_type': 'code',
      'scope': 'openid email profile',
      'state': state,
      'code_challenge': challenge,
      'code_challenge_method': 'S256',
      'prompt': 'select_account',
    },
  );

  try {
    final opened = await launchUrl(
      authorizeUri,
      mode: LaunchMode.externalApplication,
    );
    if (!opened) {
      throw StateError('Could not open the web browser for Google sign-in');
    }

    final code = await _waitForCode(server, state).timeout(
      timeout,
      onTimeout: () => throw TimeoutException(
        'Google sign-in did not finish in time',
      ),
    );

    return await _exchangeCode(
      code: code,
      redirectUri: redirectUri,
      clientId: clientId,
      clientSecret: clientSecret,
      verifier: verifier,
    );
  } finally {
    await server.close(force: true);
  }
}

/// Waits for the browser to call back, checks the state value, and returns the code.
Future<String> _waitForCode(HttpServer server, String expectedState) async {
  await for (final request in server) {
    if (request.uri.path != '/oauth2/callback') {
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
      continue;
    }

    final params = request.uri.queryParameters;
    final error = params['error'];
    if (error != null) {
      await _reply(request.response, false);
      throw StateError(
        error == 'access_denied'
            ? 'Google sign-in was cancelled'
            : 'Google sign-in failed: $error',
      );
    }

    final code = params['code'];
    if (params['state'] != expectedState || code == null || code.isEmpty) {
      await _reply(request.response, false);
      throw StateError('Google sign-in answer was not valid. Please try again.');
    }

    await _reply(request.response, true);
    return code;
  }
  throw StateError('The local sign-in listener stopped');
}

/// Shows a small page in the browser so the user knows to return to the app.
Future<void> _reply(HttpResponse response, bool ok) async {
  final title = ok ? 'Google sign-in complete' : 'Google sign-in failed';
  final body = ok
      ? 'You can close this window and return to the app.'
      : 'Close this window and try again in the app.';
  response.headers.contentType = ContentType.html;
  response.write(
    '<!doctype html><html><head><meta charset="utf-8"><title>$title</title>'
    '<style>body{font-family:Segoe UI,Arial,sans-serif;margin:0;display:flex;'
    'align-items:center;justify-content:center;height:100vh;background:#f6f7f9;}'
    'div{background:#fff;padding:32px 40px;border-radius:12px;'
    'box-shadow:0 8px 24px rgba(0,0,0,.08);text-align:center;color:#1f2937;}'
    'h1{font-size:18px;margin:0 0 8px;}p{font-size:14px;margin:0;color:#4b5563;}'
    '</style></head><body><div><h1>$title</h1><p>$body</p></div></body></html>',
  );
  await response.close();
}

/// Swaps the authorization code for an ID token.
Future<String> _exchangeCode({
  required String code,
  required String redirectUri,
  required String clientId,
  required String verifier,
  String? clientSecret,
}) async {
  final response = await Dio().post<Map<String, dynamic>>(
    _tokenEndpoint,
    data: {
      'code': code,
      'client_id': clientId,
      if (clientSecret != null && clientSecret.isNotEmpty)
        'client_secret': clientSecret,
      'redirect_uri': redirectUri,
      'grant_type': 'authorization_code',
      'code_verifier': verifier,
    },
    options: Options(contentType: Headers.formUrlEncodedContentType),
  );

  final data = response.data ?? const <String, dynamic>{};
  final idToken = data['id_token'];
  if (idToken is String && idToken.isNotEmpty) return idToken;

  final description = data['error_description'] ?? data['error'];
  throw StateError(
    description is String && description.isNotEmpty
        ? 'Google sign-in failed: $description'
        : 'Google did not return an ID token',
  );
}

/// Random URL-safe string for the state value and the PKCE verifier.
String _randomToken(int byteLength) {
  final random = Random.secure();
  final bytes = List<int>.generate(byteLength, (_) => random.nextInt(256));
  return _base64UrlNoPad(bytes);
}

String _base64UrlNoPad(List<int> bytes) =>
    base64Url.encode(bytes).replaceAll('=', '');
