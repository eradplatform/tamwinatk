import 'package:web/web.dart' as web;

import 'in_app_updater_platform.dart';

/// Browser implementation that triggers a hard reload to apply web updates.
class WebInAppUpdaterPlatform implements InAppUpdaterPlatform {
  @override
  InAppPlatformKind get platformKind => InAppPlatformKind.web;

  @override
  bool get supportsDirectDownloadInstall => true;

  @override
  Future<String> getInstalledVersion() async => '1.0.1';

  @override
  Future<String> resolveDownloadPath(String fileName) async => fileName;

  @override
  Future<bool> fileExistsAndNonEmpty(String path) async => false;

  @override
  Future<int> fileSize(String path) async => 0;

  @override
  Future<void> deleteFileIfExists(String path) async {}

  @override
  Future<bool> canRequestPackageInstalls() async => true;

  @override
  Future<bool> openInstallPermissionSettings() async => false;

  @override
  Future<bool> installDownloadedPackage(String filePath) async {
    reloadWebApp();
    return true;
  }

  @override
  void reloadWebApp() {
    web.window.location.reload();
  }
}

InAppUpdaterPlatform createPlatformUpdater() => WebInAppUpdaterPlatform();
