import 'in_app_updater_platform.dart';

/// Fallback stub used when neither `dart:io` nor browser JS interop is available.
class StubInAppUpdaterPlatform implements InAppUpdaterPlatform {
  @override
  InAppPlatformKind get platformKind => InAppPlatformKind.other;

  @override
  bool get supportsDirectDownloadInstall => false;

  @override
  Future<String> getInstalledVersion() async => '1.0.0';

  @override
  Future<String> resolveDownloadPath(String fileName) async => fileName;

  @override
  Future<bool> fileExistsAndNonEmpty(String path) async => false;

  @override
  Future<int> fileSize(String path) async => 0;

  @override
  Future<void> deleteFileIfExists(String path) async {}

  @override
  Future<bool> canRequestPackageInstalls() async => false;

  @override
  Future<bool> openInstallPermissionSettings() async => false;

  @override
  Future<bool> installDownloadedPackage(String filePath) async => false;

  @override
  void reloadWebApp() {}
}

InAppUpdaterPlatform createPlatformUpdater() => StubInAppUpdaterPlatform();
