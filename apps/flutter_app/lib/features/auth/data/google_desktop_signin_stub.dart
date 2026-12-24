/// Non-desktop builds cannot open a loopback sign-in server.
Future<String> signInWithSystemBrowser({
  required String clientId,
  String? clientSecret,
  Duration timeout = const Duration(minutes: 5),
}) async {
  throw UnsupportedError(
    'System browser Google sign-in is only available on desktop builds',
  );
}
