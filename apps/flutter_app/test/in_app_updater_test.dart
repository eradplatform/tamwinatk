import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_erp/core/services/in_app_updater_platform.dart';
import 'package:grocery_erp/core/services/in_app_updater_service.dart';

class _FakeUpdaterPlatform implements InAppUpdaterPlatform {
  _FakeUpdaterPlatform({
    this.platformKind = InAppPlatformKind.android,
    this.installedVersion = '1.0.0',
    this.canInstall = true,
    required Directory tempDir,
  }) : _tempDir = tempDir;

  final Directory _tempDir;
  @override
  final InAppPlatformKind platformKind;
  String installedVersion;
  bool canInstall;
  int permissionSettingsOpened = 0;
  final List<String> installedPaths = <String>[];
  bool webReloaded = false;

  @override
  bool get supportsDirectDownloadInstall =>
      platformKind == InAppPlatformKind.android ||
      platformKind == InAppPlatformKind.windows;

  @override
  Future<String> getInstalledVersion() async => installedVersion;

  @override
  Future<String> resolveDownloadPath(String fileName) async =>
      '${_tempDir.path}${Platform.pathSeparator}$fileName';

  @override
  Future<bool> fileExistsAndNonEmpty(String path) async {
    final f = File(path);
    return await f.exists() && (await f.length()) > 0;
  }

  @override
  Future<int> fileSize(String path) async {
    final f = File(path);
    return await f.exists() ? f.length() : 0;
  }

  @override
  Future<void> deleteFileIfExists(String path) async {
    final f = File(path);
    if (await f.exists()) await f.delete();
  }

  @override
  Future<bool> canRequestPackageInstalls() async => canInstall;

  @override
  Future<bool> openInstallPermissionSettings() async {
    permissionSettingsOpened++;
    return true;
  }

  @override
  Future<bool> installDownloadedPackage(String filePath) async {
    installedPaths.add(filePath);
    return true;
  }

  @override
  void reloadWebApp() {
    webReloaded = true;
  }
}

class _StubAdapter implements HttpClientAdapter {
  _StubAdapter(this.handler);

  final Future<ResponseBody> Function(RequestOptions options) handler;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) =>
      handler(options);
}

void main() {
  group('ERAD & GitHub release parsers', () {
    const sampleEradHtml = '''
      <section id="downloads">
        <a href="https://github.com/eradplatform/tamwinatk/releases/download/v1.2.0/grocery-v1.2.0.apk">Android APK</a>
        <a href="https://github.com/eradplatform/tamwinatk/releases/download/v1.2.0/grocery-v1.2.0-windows-setup.exe">Windows EXE</a>
        <a href="/downloads/grocery-v1.2.0-linux-x64.tar.gz">Linux Archive</a>
      </section>
    ''';

    test('extracts Android APK URL and semantic version from ERAD HTML', () {
      final info =
          parseEradDownloadsHtml(sampleEradHtml, InAppPlatformKind.android);
      expect(info, isNotNull);
      expect(info!.version, '1.2.0');
      expect(info.tagName, 'v1.2.0');
      expect(info.fileName, 'grocery-v1.2.0.apk');
      expect(
        info.downloadUrl,
        'https://github.com/eradplatform/tamwinatk/releases/download/v1.2.0/grocery-v1.2.0.apk',
      );
    });

    test('extracts Windows installer and resolves relative Linux archive URL',
        () {
      final win =
          parseEradDownloadsHtml(sampleEradHtml, InAppPlatformKind.windows);
      expect(win?.fileName, 'grocery-v1.2.0-windows-setup.exe');

      final linux =
          parseEradDownloadsHtml(sampleEradHtml, InAppPlatformKind.linux);
      expect(
        linux?.downloadUrl,
        'https://erad.dpdns.org/downloads/grocery-v1.2.0-linux-x64.tar.gz',
      );
    });

    test('parses GitHub Releases JSON metadata accurately', () {
      final jsonMap = <String, dynamic>{
        'tag_name': 'v1.0.14',
        'body': 'Added in-app ERAD auto-updater.',
        'assets': [
          {
            'name': 'grocery-v1.0.14.apk',
            'size': 52428800,
            'browser_download_url':
                'https://github.com/eradplatform/tamwinatk/releases/download/v1.0.14/grocery-v1.0.14.apk',
          },
        ],
      };
      final parsed =
          parseGithubLatestRelease(jsonMap, InAppPlatformKind.android);
      expect(parsed, isNotNull);
      expect(parsed!.version, '1.0.14');
      expect(parsed.totalBytes, 52428800);
      expect(parsed.releaseNotes, 'Added in-app ERAD auto-updater.');
    });

    test('compares semantic versions numerically', () {
      expect(compareSemanticVersions('1.0.14', '1.0.2'), greaterThan(0));
      expect(compareSemanticVersions('1.0.0', '1.0.0'), 0);
      expect(compareSemanticVersions('1.0.0+9', 'v1.0.0'), 0);
      expect(compareSemanticVersions('1.0.0', '1.1.0'), lessThan(0));
    });
  });

  group('InAppUpdaterNotifier lifecycle', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('tamwinatak_updater_');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    Dio createMockDio({
      String apkVersion = '1.2.0',
      List<int> apkBytes = const <int>[1, 2, 3, 4, 5, 6, 7, 8],
    }) {
      final dio = Dio();
      dio.httpClientAdapter = _StubAdapter((options) async {
        final uri = options.uri.toString();
        if (uri == kEradDownloadsPageUrl) {
          final html =
              '<a href="https://github.com/eradplatform/tamwinatk/releases/download/v$apkVersion/grocery-v$apkVersion.apk">APK</a>';
          return ResponseBody.fromString(
            html,
            200,
            headers: {
              Headers.contentTypeHeader: ['text/html'],
            },
          );
        }
        if (uri == kGithubLatestReleaseApiUrl) {
          return ResponseBody.fromString(
            jsonEncode({
              'tag_name': 'v$apkVersion',
              'body': 'Release v$apkVersion',
              'assets': [
                {
                  'name': 'grocery-v$apkVersion.apk',
                  'size': apkBytes.length,
                  'browser_download_url':
                      'https://github.com/eradplatform/tamwinatk/releases/download/v$apkVersion/grocery-v$apkVersion.apk',
                }
              ],
            }),
            200,
            headers: {
              Headers.contentTypeHeader: ['application/json'],
            },
          );
        }
        if (uri.endsWith('.apk')) {
          return ResponseBody.fromBytes(
            apkBytes,
            200,
            headers: {
              Headers.contentLengthHeader: ['${apkBytes.length}'],
            },
          );
        }
        return ResponseBody.fromString('not found', 404);
      });
      return dio;
    }

    test('transitions from idle -> updateAvailable -> permissionRequired -> installerLaunched',
        () async {
      final platform = _FakeUpdaterPlatform(
        tempDir: tempDir,
        installedVersion: '1.0.0',
        canInstall: false,
      );
      final dio = createMockDio(apkVersion: '1.2.0');

      final container = ProviderContainer(
        overrides: [
          inAppUpdaterProvider.overrideWith(
            () => InAppUpdaterNotifier(platform: platform, httpClient: dio),
          ),
        ],
      );
      addTearDown(container.dispose);

      final release =
          await container.read(inAppUpdaterProvider.notifier).checkForUpdates();
      expect(release?.version, '1.2.0');
      expect(
        container.read(inAppUpdaterProvider).phase,
        InAppUpdatePhase.updateAvailable,
      );

      await container.read(inAppUpdaterProvider.notifier).downloadAndInstall();
      expect(
        container.read(inAppUpdaterProvider).phase,
        InAppUpdatePhase.permissionRequired,
      );
      expect(platform.permissionSettingsOpened, 1);
      expect(platform.installedPaths, isEmpty);

      // Simulate user returning from Android "Install unknown apps" toggle.
      platform.canInstall = true;
      await container
          .read(inAppUpdaterProvider.notifier)
          .retryInstallDownloaded();

      expect(
        container.read(inAppUpdaterProvider).phase,
        InAppUpdatePhase.installerLaunched,
      );
      expect(platform.installedPaths.length, 1);
      expect(platform.installedPaths.first, endsWith('grocery-v1.2.0.apk'));
    });

    test('reports upToDate when installed version matches ERAD latest',
        () async {
      final platform = _FakeUpdaterPlatform(
        tempDir: tempDir,
        installedVersion: '1.0.0',
      );
      final dio = createMockDio(apkVersion: '1.0.0');

      final container = ProviderContainer(
        overrides: [
          inAppUpdaterProvider.overrideWith(
            () => InAppUpdaterNotifier(platform: platform, httpClient: dio),
          ),
        ],
      );
      addTearDown(container.dispose);

      await container.read(inAppUpdaterProvider.notifier).checkForUpdates();
      final state = container.read(inAppUpdaterProvider);
      expect(state.phase, InAppUpdatePhase.upToDate);
      expect(state.release?.version, '1.0.0');
      expect(state.downloadedBytes, 0);
    });

    test('triggers web reload on Web platform without APK download', () async {
      final platform = _FakeUpdaterPlatform(
        platformKind: InAppPlatformKind.web,
        tempDir: tempDir,
      );
      final dio = createMockDio(apkVersion: '1.0.0');
      final container = ProviderContainer(
        overrides: [
          inAppUpdaterProvider.overrideWith(
            () => InAppUpdaterNotifier(platform: platform, httpClient: dio),
          ),
        ],
      );
      addTearDown(container.dispose);

      await container.read(inAppUpdaterProvider.notifier).downloadAndInstall();
      expect(platform.webReloaded, isTrue);
      expect(
        container.read(inAppUpdaterProvider).phase,
        InAppUpdatePhase.installerLaunched,
      );
    });

    test('prefers newer GitHub Release version when ERAD page serves an older cached tag',
        () async {
      final platform = _FakeUpdaterPlatform(
        tempDir: tempDir,
        installedVersion: '1.0.0',
      );
      final dio = Dio();
      dio.httpClientAdapter = _StubAdapter((options) async {
        final uri = options.uri.toString();
        if (uri == kEradDownloadsPageUrl) {
          return ResponseBody.fromString(
            '<a href="https://github.com/eradplatform/tamwinatk/releases/download/v1.0.0/grocery-v1.0.0.apk">APK</a>',
            200,
            headers: {
              Headers.contentTypeHeader: ['text/html'],
            },
          );
        }
        if (uri == kGithubLatestReleaseApiUrl) {
          return ResponseBody.fromString(
            jsonEncode({
              'tag_name': 'v1.0.1',
              'body': 'Patch 1.0.1 with biometric unlock',
              'assets': [
                {
                  'name': 'grocery-v1.0.1.apk',
                  'size': 8,
                  'browser_download_url':
                      'https://github.com/eradplatform/tamwinatk/releases/download/v1.0.1/grocery-v1.0.1.apk',
                }
              ],
            }),
            200,
            headers: {
              Headers.contentTypeHeader: ['application/json'],
            },
          );
        }
        if (uri.endsWith('grocery-v1.0.1.apk')) {
          return ResponseBody.fromBytes(
            const <int>[1, 2, 3, 4, 5, 6, 7, 8],
            200,
            headers: {
              Headers.contentLengthHeader: ['8'],
            },
          );
        }
        return ResponseBody.fromString('not found', 404);
      });

      final container = ProviderContainer(
        overrides: [
          inAppUpdaterProvider.overrideWith(
            () => InAppUpdaterNotifier(platform: platform, httpClient: dio),
          ),
        ],
      );
      addTearDown(container.dispose);

      await container
          .read(inAppUpdaterProvider.notifier)
          .silentAutoCheckAndDownload();

      final st = container.read(inAppUpdaterProvider);
      expect(st.release?.version, '1.0.1');
      expect(st.phase, InAppUpdatePhase.readyToInstall);
      expect(platform.installedPaths, isEmpty);

      await container
          .read(inAppUpdaterProvider.notifier)
          .retryInstallDownloaded();
      expect(platform.installedPaths.length, 1);
      expect(platform.installedPaths.first, endsWith('grocery-v1.0.1.apk'));
    });
  });
}
