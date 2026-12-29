import 'in_app_updater_platform_stub.dart'
    if (dart.library.io) 'in_app_updater_platform_io.dart'
    if (dart.library.js_interop) 'in_app_updater_platform_web.dart';

/// Target operating system kind used to pick the matching ERAD release package.
enum InAppPlatformKind {
  android,
  windows,
  linux,
  macos,
  web,
  other,
}

/// Platform abstraction for in-app version lookup, local download storage,
/// Android package install permission checks, and native installer launch.
abstract class InAppUpdaterPlatform {
  InAppPlatformKind get platformKind;

  bool get supportsDirectDownloadInstall;

  Future<String> getInstalledVersion();

  Future<String> resolveDownloadPath(String fileName);

  Future<bool> fileExistsAndNonEmpty(String path);

  Future<int> fileSize(String path);

  Future<void> deleteFileIfExists(String path);

  Future<bool> canRequestPackageInstalls();

  Future<bool> openInstallPermissionSettings();

  Future<bool> installDownloadedPackage(String filePath);

  void reloadWebApp();
}

/// Creates the concrete [InAppUpdaterPlatform] implementation for the active runtime.
InAppUpdaterPlatform createInAppUpdaterPlatform() => createPlatformUpdater();
