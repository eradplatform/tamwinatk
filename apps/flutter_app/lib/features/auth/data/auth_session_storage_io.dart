import 'dart:io';

import '../../../core/storage/local_kv_storage.dart';

const String _kAuthSessionKey = 'auth_session';
String? _testMemoryAuthJson;

bool get _isFlutterTest => Platform.environment.containsKey('FLUTTER_TEST');

File? _legacyDesktopSessionFile() {
  final envDir = Platform.environment['LOCALAPPDATA'];
  if (envDir == null || envDir.isEmpty) return null;
  return File('$envDir${Platform.pathSeparator}grocery_erp${Platform.pathSeparator}auth_session.json');
}

/// Native (Android / iOS / Windows / Linux / macOS) permanent file-backed auth session storage.
/// Uses [local_kv_storage] (permanent ApplicationSupportDirectory on mobile, LOCALAPPDATA on Windows)
/// so Android sessions are never lost in systemTemp cache.
String? readStoredAuthJson() {
  if (_isFlutterTest) return _testMemoryAuthJson;
  try {
    final stored = readLocalKv(_kAuthSessionKey);
    if (stored != null && stored.isNotEmpty) return stored;
    // One-time migration from legacy Windows path so existing desktop installs stay signed in.
    final legacy = _legacyDesktopSessionFile();
    if (legacy != null && legacy.existsSync()) {
      final raw = legacy.readAsStringSync().trim();
      if (raw.isNotEmpty) {
        writeLocalKv(_kAuthSessionKey, raw);
        return raw;
      }
    }
    return null;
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
    writeLocalKv(_kAuthSessionKey, json);
  } catch (_) {}
}

void clearStoredAuthJson() {
  if (_isFlutterTest) {
    _testMemoryAuthJson = null;
    return;
  }
  try {
    deleteLocalKv(_kAuthSessionKey);
    final legacy = _legacyDesktopSessionFile();
    if (legacy != null && legacy.existsSync()) {
      legacy.deleteSync();
    }
  } catch (_) {}
}
