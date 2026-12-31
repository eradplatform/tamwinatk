import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../storage/local_kv_storage.dart';
import 'in_app_updater_platform.dart';

const String kEradDownloadsPageUrl = 'https://erad.dpdns.org/systems/grocery';
const String kEradDownloadsSectionUrl =
    'https://erad.dpdns.org/systems/grocery#downloads';
const String kGithubLatestReleaseApiUrl =
    'https://api.github.com/repos/eradplatform/tamwinatk/releases/latest';
const String _kAutoUpdateEnabledKey = 'tamwinatak_auto_update_enabled';

/// Lifecycle states for the in-app ERAD / GitHub release updater.
enum InAppUpdatePhase {
  idle,
  checking,
  upToDate,
  updateAvailable,
  downloading,
  readyToInstall,
  permissionRequired,
  installing,
  installerLaunched,
  failed,
}

/// Metadata for a downloadable release discovered from ERAD or GitHub Releases.
class InAppReleaseInfo {
  const InAppReleaseInfo({
    required this.version,
    required this.tagName,
    required this.downloadUrl,
    required this.fileName,
    this.totalBytes,
    this.releaseNotes = '',
    this.sourcePageUrl = kEradDownloadsSectionUrl,
  });

  final String version;
  final String tagName;
  final String downloadUrl;
  final String fileName;
  final int? totalBytes;
  final String releaseNotes;
  final String sourcePageUrl;

  InAppReleaseInfo copyWith({
    String? version,
    String? tagName,
    String? downloadUrl,
    String? fileName,
    int? totalBytes,
    String? releaseNotes,
    String? sourcePageUrl,
  }) {
    return InAppReleaseInfo(
      version: version ?? this.version,
      tagName: tagName ?? this.tagName,
      downloadUrl: downloadUrl ?? this.downloadUrl,
      fileName: fileName ?? this.fileName,
      totalBytes: totalBytes ?? this.totalBytes,
      releaseNotes: releaseNotes ?? this.releaseNotes,
      sourcePageUrl: sourcePageUrl ?? this.sourcePageUrl,
    );
  }
}

/// Immutable UI state exposed by [inAppUpdaterProvider].
class InAppUpdateState {
  const InAppUpdateState({
    this.phase = InAppUpdatePhase.idle,
    this.platformKind = InAppPlatformKind.other,
    this.currentVersion = '1.0.1',
    this.release,
    this.downloadedBytes = 0,
    this.totalBytes = 0,
    this.downloadedFilePath,
    this.errorMessage,
    this.checkedAt,
    this.autoUpdateEnabled = true,
    this.isBackgroundTask = false,
  });

  final InAppUpdatePhase phase;
  final InAppPlatformKind platformKind;
  final String currentVersion;
  final InAppReleaseInfo? release;
  final int downloadedBytes;
  final int totalBytes;
  final String? downloadedFilePath;
  final String? errorMessage;
  final DateTime? checkedAt;
  final bool autoUpdateEnabled;
  final bool isBackgroundTask;

  bool get isBusy =>
      phase == InAppUpdatePhase.checking ||
      phase == InAppUpdatePhase.downloading ||
      phase == InAppUpdatePhase.installing;

  double? get progress {
    if (totalBytes <= 0) return null;
    return (downloadedBytes / totalBytes).clamp(0.0, 1.0);
  }

  InAppUpdateState copyWith({
    InAppUpdatePhase? phase,
    InAppPlatformKind? platformKind,
    String? currentVersion,
    InAppReleaseInfo? release,
    bool clearRelease = false,
    int? downloadedBytes,
    int? totalBytes,
    String? downloadedFilePath,
    bool clearDownloadedFilePath = false,
    String? errorMessage,
    bool clearError = false,
    DateTime? checkedAt,
    bool? autoUpdateEnabled,
    bool? isBackgroundTask,
  }) {
    return InAppUpdateState(
      phase: phase ?? this.phase,
      platformKind: platformKind ?? this.platformKind,
      currentVersion: currentVersion ?? this.currentVersion,
      release: clearRelease ? null : (release ?? this.release),
      downloadedBytes: downloadedBytes ?? this.downloadedBytes,
      totalBytes: totalBytes ?? this.totalBytes,
      downloadedFilePath: clearDownloadedFilePath
          ? null
          : (downloadedFilePath ?? this.downloadedFilePath),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      checkedAt: checkedAt ?? this.checkedAt,
      autoUpdateEnabled: autoUpdateEnabled ?? this.autoUpdateEnabled,
      isBackgroundTask: isBackgroundTask ?? this.isBackgroundTask,
    );
  }
}

/// Normalizes versions such as `v1.2.3+4` or `grocery-v1.2.3.apk` -> `1.2.3`.
String normalizeSemanticVersion(String raw) {
  final match = RegExp(r'(\d+\.\d+\.\d+)').firstMatch(raw.trim());
  if (match != null) return match.group(1)!;
  final twoPart = RegExp(r'(\d+\.\d+)').firstMatch(raw.trim());
  if (twoPart != null) return '${twoPart.group(1)!}.0';
  return '0.0.0';
}

/// Compares semantic versions numerically: `> 0` when [a] is newer than [b].
int compareSemanticVersions(String a, String b) {
  final pa = normalizeSemanticVersion(a)
      .split('.')
      .map((s) => int.tryParse(s) ?? 0)
      .toList();
  final pb = normalizeSemanticVersion(b)
      .split('.')
      .map((s) => int.tryParse(s) ?? 0)
      .toList();
  final len = pa.length > pb.length ? pa.length : pb.length;
  for (var i = 0; i < len; i++) {
    final av = i < pa.length ? pa[i] : 0;
    final bv = i < pb.length ? pb[i] : 0;
    if (av != bv) return av.compareTo(bv);
  }
  return 0;
}

bool _matchesPlatformAsset(String urlOrName, InAppPlatformKind platform) {
  final lower = urlOrName.toLowerCase();
  switch (platform) {
    case InAppPlatformKind.android:
      return lower.endsWith('.apk') || lower.contains('.apk?');
    case InAppPlatformKind.windows:
      return lower.endsWith('.exe') ||
          lower.endsWith('-windows-setup.exe') ||
          lower.contains('.exe?');
    case InAppPlatformKind.linux:
      return lower.endsWith('.tar.gz') || lower.endsWith('.appimage');
    case InAppPlatformKind.macos:
      return lower.endsWith('.dmg') || lower.endsWith('.zip');
    case InAppPlatformKind.web:
    case InAppPlatformKind.other:
      return lower.endsWith('.apk') || lower.endsWith('.exe');
  }
}

String _resolveAbsoluteUrl(String rawUrl) {
  final trimmed = rawUrl.trim();
  if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
    return trimmed;
  }
  return Uri.parse(kEradDownloadsPageUrl).resolve(trimmed).toString();
}

String _extractFileNameFromUrl(String url, String fallbackVersion) {
  try {
    final uri = Uri.parse(url);
    if (uri.pathSegments.isNotEmpty) {
      final last = uri.pathSegments.last.trim();
      if (last.isNotEmpty) return last;
    }
  } catch (_) {
    // Fallback below.
  }
  return 'grocery-v$fallbackVersion.apk';
}

/// Parses direct download URLs and release version tags from `https://erad.dpdns.org/systems/grocery`.
InAppReleaseInfo? parseEradDownloadsHtml(
  String html,
  InAppPlatformKind platform,
) {
  if (html.trim().isEmpty) return null;

  final candidates = <String>[];
  final hrefRegex = RegExp(
    r'''href\s*=\s*["']([^"']+)["']''',
    caseSensitive: false,
  );
  for (final m in hrefRegex.allMatches(html)) {
    final link = m.group(1)?.trim() ?? '';
    if (link.isNotEmpty) candidates.add(_resolveAbsoluteUrl(link));
  }

  final rawUrlRegex = RegExp(
    r'''https?://[^\s"'<>]+(?:\.apk|-windows-setup\.exe|\.exe|\.tar\.gz|\.dmg)''',
    caseSensitive: false,
  );
  for (final m in rawUrlRegex.allMatches(html)) {
    final link = m.group(0)?.trim() ?? '';
    if (link.isNotEmpty && !candidates.contains(link)) {
      candidates.add(link);
    }
  }

  String? selectedUrl;
  for (final candidate in candidates) {
    if (_matchesPlatformAsset(candidate, platform)) {
      selectedUrl = candidate;
      break;
    }
  }
  if (selectedUrl == null) return null;

  var version = normalizeSemanticVersion(selectedUrl);
  if (version == '0.0.0') {
    final pageVersionMatch =
        RegExp(r'v(\d+\.\d+\.\d+)', caseSensitive: false).firstMatch(html);
    if (pageVersionMatch != null) {
      version = pageVersionMatch.group(1)!;
    }
  }
  final tagName = version == '0.0.0' ? 'latest' : 'v$version';
  return InAppReleaseInfo(
    version: version,
    tagName: tagName,
    downloadUrl: selectedUrl,
    fileName: _extractFileNameFromUrl(selectedUrl, version),
    sourcePageUrl: kEradDownloadsSectionUrl,
  );
}

/// Parses GitHub's `/releases/latest` JSON payload for asset size, tag, and fallback URL.
InAppReleaseInfo? parseGithubLatestRelease(
  Map<String, dynamic> json,
  InAppPlatformKind platform,
) {
  final tagRaw = (json['tag_name'] ?? '').toString().trim();
  final body = (json['body'] ?? '').toString().trim();
  final assets = (json['assets'] as List<dynamic>? ?? const <dynamic>[])
      .whereType<Map>()
      .map((m) => Map<String, dynamic>.from(m))
      .toList();

  Map<String, dynamic>? matchedAsset;
  for (final asset in assets) {
    final name = (asset['name'] ?? '').toString();
    final url = (asset['browser_download_url'] ?? '').toString();
    if (_matchesPlatformAsset(name, platform) ||
        _matchesPlatformAsset(url, platform)) {
      matchedAsset = asset;
      break;
    }
  }
  if (matchedAsset == null) return null;

  final downloadUrl =
      (matchedAsset['browser_download_url'] ?? '').toString().trim();
  if (downloadUrl.isEmpty) return null;

  final rawVersionSource = tagRaw.isNotEmpty ? tagRaw : downloadUrl;
  final version = normalizeSemanticVersion(rawVersionSource);
  final sizeVal = matchedAsset['size'];
  final totalBytes =
      sizeVal is num ? sizeVal.toInt() : int.tryParse('${sizeVal ?? ''}');

  return InAppReleaseInfo(
    version: version,
    tagName: tagRaw.isNotEmpty ? tagRaw : 'v$version',
    downloadUrl: downloadUrl,
    fileName: (matchedAsset['name'] ?? '').toString().trim().isNotEmpty
        ? matchedAsset['name'].toString().trim()
        : _extractFileNameFromUrl(downloadUrl, version),
    totalBytes: totalBytes,
    releaseNotes: body,
    sourcePageUrl: kEradDownloadsSectionUrl,
  );
}

/// Formats raw byte sizes into clean human-readable strings (MB / KB).
String formatBytesShort(int bytes) {
  if (bytes <= 0) return '0 B';
  const kb = 1024.0;
  const mb = 1024.0 * 1024.0;
  if (bytes >= mb) return '${(bytes / mb).toStringAsFixed(1)} MB';
  if (bytes >= kb) return '${(bytes / kb).toStringAsFixed(0)} KB';
  return '$bytes B';
}

/// Riverpod notifier managing in-app update discovery, download, permission, and installation.
class InAppUpdaterNotifier extends Notifier<InAppUpdateState> {
  InAppUpdaterNotifier({
    InAppUpdaterPlatform? platform,
    Dio? httpClient,
  })  : _platform = platform ?? createInAppUpdaterPlatform(),
        _httpClient = httpClient ?? _buildCleanHttpClient();

  final InAppUpdaterPlatform _platform;
  final Dio _httpClient;
  CancelToken? _downloadCancelToken;

  static Dio _buildCleanHttpClient() {
    return Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 20),
        receiveTimeout: const Duration(minutes: 10),
        followRedirects: true,
        maxRedirects: 8,
        headers: const <String, dynamic>{
          'Accept': 'text/html,application/json,*/*',
          'User-Agent': 'Tamwinatak-InAppUpdater/1.0',
        },
      ),
    );
  }

  bool _silentCheckStarted = false;

  @override
  InAppUpdateState build() {
    ref.onDispose(() {
      _downloadCancelToken?.cancel('disposed');
    });
    final storedAuto = readLocalKv(_kAutoUpdateEnabledKey);
    return InAppUpdateState(
      platformKind: _platform.platformKind,
      autoUpdateEnabled: storedAuto == null ? true : storedAuto == 'true',
    );
  }

  void setAutoUpdateEnabled(bool enabled) {
    writeLocalKv(_kAutoUpdateEnabledKey, enabled ? 'true' : 'false');
    state = state.copyWith(autoUpdateEnabled: enabled);
  }

  /// Checks `https://erad.dpdns.org/systems/grocery#downloads` and GitHub Releases,
  /// selecting whichever source holds the highest semantic version.
  Future<InAppReleaseInfo?> checkForUpdates({bool silent = false}) async {
    final currentVersion =
        normalizeSemanticVersion(await _platform.getInstalledVersion());
    if (!silent) {
      state = state.copyWith(
        phase: InAppUpdatePhase.checking,
        platformKind: _platform.platformKind,
        currentVersion: currentVersion,
        isBackgroundTask: false,
        clearError: true,
      );
    }

    try {
      InAppReleaseInfo? eradRelease;
      String? eradError;
      try {
        final eradRes = await _httpClient.get<String>(
          kEradDownloadsPageUrl,
          options: Options(responseType: ResponseType.plain),
        );
        final html = eradRes.data ?? '';
        eradRelease = parseEradDownloadsHtml(html, _platform.platformKind);
      } catch (e) {
        eradError = e.toString();
      }

      InAppReleaseInfo? githubRelease;
      try {
        final ghRes = await _httpClient.get<Map<String, dynamic>>(
          kGithubLatestReleaseApiUrl,
          options: Options(
            responseType: ResponseType.json,
            sendTimeout: const Duration(seconds: 12),
            receiveTimeout: const Duration(seconds: 12),
          ),
        );
        if (ghRes.data != null) {
          githubRelease =
              parseGithubLatestRelease(ghRes.data!, _platform.platformKind);
        }
      } catch (_) {
        // Optional metadata enrichment / newer GitHub release lookup.
      }

      InAppReleaseInfo? resolved = eradRelease;
      if (resolved == null) {
        resolved = githubRelease;
      } else if (githubRelease != null) {
        final cmp = compareSemanticVersions(
          githubRelease.version,
          resolved.version,
        );
        if (cmp > 0) {
          // GitHub Releases has a newer patch/version than ERAD's cached page.
          resolved = githubRelease;
        } else if (cmp == 0) {
          resolved = resolved.copyWith(
            totalBytes: githubRelease.totalBytes ?? resolved.totalBytes,
            releaseNotes: githubRelease.releaseNotes.isNotEmpty
                ? githubRelease.releaseNotes
                : resolved.releaseNotes,
          );
        }
      }

      if (resolved == null) {
        if (!silent) {
          state = state.copyWith(
            phase: InAppUpdatePhase.failed,
            errorMessage: eradError ??
                'Could not find a release package on ERAD or GitHub.',
            checkedAt: DateTime.now(),
          );
        }
        return null;
      }

      final hasNewer =
          compareSemanticVersions(resolved.version, currentVersion) > 0;
      state = state.copyWith(
        phase: hasNewer
            ? InAppUpdatePhase.updateAvailable
            : InAppUpdatePhase.upToDate,
        currentVersion: currentVersion,
        release: resolved,
        totalBytes: resolved.totalBytes ?? 0,
        downloadedBytes: 0,
        checkedAt: DateTime.now(),
        isBackgroundTask: silent,
        clearError: true,
      );
      return resolved;
    } catch (e) {
      if (!silent) {
        state = state.copyWith(
          phase: InAppUpdatePhase.failed,
          errorMessage: _friendlyError(e),
          checkedAt: DateTime.now(),
        );
      }
      return null;
    }
  }

  /// Quietly checks for a new version on startup and downloads it in the background
  /// when [state.autoUpdateEnabled] is true.
  Future<void> silentAutoCheckAndDownload() async {
    if (_silentCheckStarted || !state.autoUpdateEnabled || state.isBusy) return;
    _silentCheckStarted = true;
    final release = await checkForUpdates(silent: true);
    if (release == null) return;
    final hasNewer =
        compareSemanticVersions(release.version, state.currentVersion) > 0;
    if (!hasNewer) return;
    if (!_platform.supportsDirectDownloadInstall ||
        _platform.platformKind == InAppPlatformKind.web) {
      return;
    }
    await downloadAndInstall(
      releaseOverride: release,
      backgroundOnly: true,
    );
  }

  /// Checks for updates (if not already fetched) and immediately downloads & installs inside the app.
  Future<void> checkAndDownloadInstall() async {
    if (state.phase == InAppUpdatePhase.readyToInstall) {
      await retryInstallDownloaded();
      return;
    }
    final release = await checkForUpdates() ?? state.release;
    if (release == null) return;
    await downloadAndInstall(releaseOverride: release);
  }

  /// Downloads [releaseOverride] or `state.release` and launches (or stages) installation.
  Future<void> downloadAndInstall({
    InAppReleaseInfo? releaseOverride,
    bool backgroundOnly = false,
  }) async {
    if (_platform.platformKind == InAppPlatformKind.web) {
      if (backgroundOnly) return;
      state = state.copyWith(phase: InAppUpdatePhase.installing, clearError: true);
      _platform.reloadWebApp();
      state = state.copyWith(phase: InAppUpdatePhase.installerLaunched);
      return;
    }

    final release = releaseOverride ?? state.release ?? await checkForUpdates();
    if (release == null) return;

    if (!_platform.supportsDirectDownloadInstall) {
      if (!backgroundOnly) {
        state = state.copyWith(
          phase: InAppUpdatePhase.failed,
          errorMessage:
              'Direct in-app installation is supported on Android and Windows.',
        );
      }
      return;
    }

    final savePath = await _platform.resolveDownloadPath(release.fileName);
    final existingSize = await _platform.fileSize(savePath);
    if (existingSize > 0 &&
        release.totalBytes != null &&
        existingSize == release.totalBytes) {
      state = state.copyWith(
        phase: InAppUpdatePhase.readyToInstall,
        release: release,
        downloadedBytes: existingSize,
        totalBytes: existingSize,
        downloadedFilePath: savePath,
        isBackgroundTask: backgroundOnly,
        clearError: true,
      );
      if (!backgroundOnly) {
        await _launchInstallerForFile(savePath);
      }
      return;
    }

    _downloadCancelToken?.cancel('superseded');
    final cancelToken = CancelToken();
    _downloadCancelToken = cancelToken;

    await _platform.deleteFileIfExists(savePath);

    state = state.copyWith(
      phase: InAppUpdatePhase.downloading,
      release: release,
      downloadedBytes: 0,
      totalBytes: release.totalBytes ?? 0,
      downloadedFilePath: savePath,
      isBackgroundTask: backgroundOnly,
      clearError: true,
    );

    try {
      var lastProgressAt = DateTime.fromMillisecondsSinceEpoch(0);
      await _httpClient.download(
        release.downloadUrl,
        savePath,
        cancelToken: cancelToken,
        deleteOnError: true,
        onReceiveProgress: (received, total) {
          if (cancelToken.isCancelled) return;
          final effectiveTotal =
              total > 0 ? total : (release.totalBytes ?? 0);
          final now = DateTime.now();
          if (now.difference(lastProgressAt).inMilliseconds >= 180 ||
              (effectiveTotal > 0 && received >= effectiveTotal)) {
            lastProgressAt = now;
            state = state.copyWith(
              phase: InAppUpdatePhase.downloading,
              downloadedBytes: received,
              totalBytes: effectiveTotal,
            );
          }
        },
      );

      final actualSize = await _platform.fileSize(savePath);
      if (actualSize <= 0) {
        throw StateError('Downloaded update package is empty.');
      }

      state = state.copyWith(
        phase: InAppUpdatePhase.readyToInstall,
        downloadedBytes: actualSize,
        totalBytes: state.totalBytes > 0 ? state.totalBytes : actualSize,
        downloadedFilePath: savePath,
        isBackgroundTask: backgroundOnly,
        clearError: true,
      );

      if (!backgroundOnly) {
        await _launchInstallerForFile(savePath);
      }
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) {
        await _platform.deleteFileIfExists(savePath);
        state = state.copyWith(
          phase: compareSemanticVersions(release.version, state.currentVersion) >
                  0
              ? InAppUpdatePhase.updateAvailable
              : InAppUpdatePhase.upToDate,
          downloadedBytes: 0,
          clearDownloadedFilePath: true,
          clearError: true,
        );
        return;
      }
      state = state.copyWith(
        phase: InAppUpdatePhase.failed,
        errorMessage: _friendlyError(e),
      );
    } catch (e) {
      state = state.copyWith(
        phase: InAppUpdatePhase.failed,
        errorMessage: _friendlyError(e),
      );
    }
  }

  /// Launches installation for an already-downloaded package (e.g. after granting Android unknown-apps permission).
  Future<void> retryInstallDownloaded() async {
    final path = state.downloadedFilePath;
    if (path == null || !await _platform.fileExistsAndNonEmpty(path)) {
      await downloadAndInstall();
      return;
    }
    await _launchInstallerForFile(path);
  }

  /// Opens Android's "Install unknown apps" permission screen for this app.
  Future<void> openInstallPermissionSettings() async {
    await _platform.openInstallPermissionSettings();
  }

  /// Cancels an active in-app download cleanly.
  void cancelDownload() {
    _downloadCancelToken?.cancel('user_cancelled');
  }

  Future<void> _launchInstallerForFile(String filePath) async {
    if (_platform.platformKind == InAppPlatformKind.android) {
      final allowed = await _platform.canRequestPackageInstalls();
      if (!allowed) {
        state = state.copyWith(
          phase: InAppUpdatePhase.permissionRequired,
          downloadedFilePath: filePath,
          clearError: true,
        );
        await _platform.openInstallPermissionSettings();
        return;
      }
    }

    state = state.copyWith(
      phase: InAppUpdatePhase.installing,
      downloadedFilePath: filePath,
      clearError: true,
    );

    final ok = await _platform.installDownloadedPackage(filePath);
    if (!ok) {
      state = state.copyWith(
        phase: InAppUpdatePhase.failed,
        errorMessage: 'Failed to launch the system package installer.',
      );
      return;
    }

    state = state.copyWith(
      phase: InAppUpdatePhase.installerLaunched,
      downloadedFilePath: filePath,
      clearError: true,
    );
  }

  String _friendlyError(Object e) {
    if (e is DioException) {
      if (e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.receiveTimeout ||
          e.type == DioExceptionType.connectionError) {
        return 'Connection failed while contacting ERAD update server. Check internet access and retry.';
      }
      return e.message ?? e.toString();
    }
    return e.toString();
  }
}

final inAppUpdaterProvider =
    NotifierProvider<InAppUpdaterNotifier, InAppUpdateState>(
  InAppUpdaterNotifier.new,
);
