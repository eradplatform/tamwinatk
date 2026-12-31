import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'in_app_updater_platform.dart';

/// Native Android / desktop implementation backed by `dart:io` and `MethodChannel`.
class IoInAppUpdaterPlatform implements InAppUpdaterPlatform {
  static const MethodChannel _channel =
      MethodChannel('com.universalgrocery.erp/updater');

  @override
  InAppPlatformKind get platformKind {
    if (Platform.isAndroid) return InAppPlatformKind.android;
    if (Platform.isWindows) return InAppPlatformKind.windows;
    if (Platform.isLinux) return InAppPlatformKind.linux;
    if (Platform.isMacOS) return InAppPlatformKind.macos;
    return InAppPlatformKind.other;
  }

  @override
  bool get supportsDirectDownloadInstall =>
      Platform.isAndroid || Platform.isWindows;

  @override
  Future<String> getInstalledVersion() async {
    if (Platform.isAndroid) {
      try {
        final info = await _channel
            .invokeMapMethod<String, dynamic>('getInstalledVersion');
        final v = info?['versionName']?.toString().trim();
        if (v != null && v.isNotEmpty) return v;
      } catch (_) {
        // Fallback below when invoked outside Android Activity (e.g., widget tests).
      }
    }
    return '1.0.1';
  }

  @override
  Future<String> resolveDownloadPath(String fileName) async {
    final safeName = p.basename(fileName.trim().isEmpty ? 'tamwinatak-update.apk' : fileName);
    final supportDir = await getApplicationSupportDirectory();
    final updatesDir = Directory(p.join(supportDir.path, 'updates'));
    if (!await updatesDir.exists()) {
      await updatesDir.create(recursive: true);
    }
    return p.join(updatesDir.path, safeName);
  }

  @override
  Future<bool> fileExistsAndNonEmpty(String path) async {
    final file = File(path);
    if (!await file.exists()) return false;
    return (await file.length()) > 0;
  }

  @override
  Future<int> fileSize(String path) async {
    final file = File(path);
    if (!await file.exists()) return 0;
    return file.length();
  }

  @override
  Future<void> deleteFileIfExists(String path) async {
    final file = File(path);
    if (await file.exists()) {
      await file.delete();
    }
  }

  @override
  Future<bool> canRequestPackageInstalls() async {
    if (!Platform.isAndroid) return true;
    try {
      final allowed =
          await _channel.invokeMethod<bool>('canRequestPackageInstalls');
      return allowed ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> openInstallPermissionSettings() async {
    if (!Platform.isAndroid) return false;
    try {
      final opened =
          await _channel.invokeMethod<bool>('openInstallPermissionSettings');
      return opened ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> installDownloadedPackage(String filePath) async {
    if (Platform.isAndroid) {
      final started = await _channel.invokeMethod<bool>(
        'installApk',
        <String, dynamic>{'filePath': filePath},
      );
      return started ?? false;
    }
    if (Platform.isWindows) {
      // Run Inno Setup silently in background and automatically relaunch updated app.
      await Process.start(
        filePath,
        const <String>[
          '/SILENT',
          '/CLOSEAPPLICATIONS',
          '/RESTARTAPPLICATIONS',
        ],
        mode: ProcessStartMode.detached,
      );
      return true;
    }
    return false;
  }

  @override
  void reloadWebApp() {}
}

InAppUpdaterPlatform createPlatformUpdater() => IoInAppUpdaterPlatform();
