import 'dart:io';

String? _testMemoryAuthJson;

bool get _isFlutterTest => Platform.environment.containsKey('FLUTTER_TEST');

File _sessionFile() {
  final baseDir = Platform.environment['LOCALAPPDATA'] ?? Directory.systemTemp.path;
  final dir = Directory('$baseDir${Platform.pathSeparator}grocery_erp');
  if (!dir.existsSync()) {
    dir.createSync(recursive: true);
  }
  return File('${dir.path}${Platform.pathSeparator}auth_session.json');
}

/// Native (Android / Windows / Desktop) file-backed auth session storage.
String? readStoredAuthJson() {
  if (_isFlutterTest) return _testMemoryAuthJson;
  try {
    final file = _sessionFile();
    if (!file.existsSync()) return null;
    final raw = file.readAsStringSync().trim();
    return raw.isEmpty ? null : raw;
  } catch (_) {
    return null;
  }
}

void saveStoredAuthJson(String json) {
  if (_isFlutterTest) {
    _testMemoryAuthJson = json;
    return;
  }
  try {
    _sessionFile().writeAsStringSync(json, flush: true);
  } catch (_) {}
}

void clearStoredAuthJson() {
  if (_isFlutterTest) {
    _testMemoryAuthJson = null;
    return;
  }
  try {
    final file = _sessionFile();
    if (file.existsSync()) {
      file.deleteSync();
    }
  } catch (_) {}
}
