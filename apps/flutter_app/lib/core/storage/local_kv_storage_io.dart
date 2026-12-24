import 'dart:io';
import 'package:path_provider/path_provider.dart';

bool get _isTest => Platform.environment.containsKey('FLUTTER_TEST');
final Map<String, String> _testMem = {};
String? _permanentBaseDir;

/// Initializes permanent local storage directory (fixes Android using systemTemp)
/// and migrates any legacy files from systemTemp/tamwinatak_erp.
Future<void> initLocalKvStorage() async {
  if (_isTest) return;
  try {
    final envDir = Platform.environment['LOCALAPPDATA'];
    if (envDir != null && envDir.isNotEmpty) {
      _permanentBaseDir = envDir;
      return;
    }
    final appDir = await getApplicationSupportDirectory();
    _permanentBaseDir = appDir.path;
    final permDir = Directory('${appDir.path}${Platform.pathSeparator}tamwinatak_erp');
    final tempDir = Directory('${Directory.systemTemp.path}${Platform.pathSeparator}tamwinatak_erp');
    if (tempDir.existsSync()) {
      if (!permDir.existsSync()) permDir.createSync(recursive: true);
      for (final entity in tempDir.listSync()) {
        if (entity is File && entity.path.endsWith('.json')) {
          final name = entity.uri.pathSegments.last;
          final target = File('${permDir.path}${Platform.pathSeparator}$name');
          if (!target.existsSync()) {
            entity.copySync(target.path);
          }
        }
      }
    }
  } catch (_) {}
}

File _fileFor(String key) {
  final baseDir = _permanentBaseDir ?? Platform.environment['LOCALAPPDATA'] ?? Directory.systemTemp.path;
  final dir = Directory('$baseDir${Platform.pathSeparator}tamwinatak_erp');
  if (!dir.existsSync()) dir.createSync(recursive: true);
  final safe = key.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
  return File('${dir.path}${Platform.pathSeparator}$safe.json');
}

String? readLocalKv(String key) {
  if (_isTest) return _testMem[key];
  try {
    final f = _fileFor(key);
    if (!f.existsSync()) return null;
    final raw = f.readAsStringSync().trim();
    return raw.isEmpty ? null : raw;
  } catch (_) {
    return null;
  }
}

void writeLocalKv(String key, String value) {
  if (_isTest) {
    _testMem[key] = value;
    return;
  }
  try {
    _fileFor(key).writeAsStringSync(value);
  } catch (_) {}
}

void deleteLocalKv(String key) {
  if (_isTest) {
    _testMem.remove(key);
    return;
  }
  try {
    final f = _fileFor(key);
    if (f.existsSync()) f.deleteSync();
  } catch (_) {}
}
