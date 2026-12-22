import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import 'app_version.dart';

class AppUpdateInfo {
  final String versionName;
  final String releaseNotes;
  final String fullApkUrl;
  final int fullApkSizeBytes;
  final String? deltaPatchUrl;
  final int deltaPatchSizeBytes;
  final String? targetApkSha256;

  const AppUpdateInfo({
    required this.versionName,
    required this.releaseNotes,
    required this.fullApkUrl,
    required this.fullApkSizeBytes,
    this.deltaPatchUrl,
    this.deltaPatchSizeBytes = 0,
    this.targetApkSha256,
  });

  bool get hasDeltaPatch =>
      deltaPatchUrl != null &&
      deltaPatchUrl!.isNotEmpty &&
      deltaPatchSizeBytes > 0;

  int get effectiveDownloadBytes =>
      hasDeltaPatch ? deltaPatchSizeBytes : fullApkSizeBytes;

  static String formatBytes(int bytes) {
    if (bytes <= 0) return '';
    final mb = bytes / (1024 * 1024);
    if (mb < 1.0) {
      return '${(bytes / 1024).round()} KB';
    }
    return '${mb.toStringAsFixed(1)} MB';
  }

  String get formattedSize => formatBytes(effectiveDownloadBytes);
  String get formattedFullSize => formatBytes(fullApkSizeBytes);
}

class ReadyUpdateInfo {
  final String versionName;
  final String apkPath;
  final int fileSizeBytes;
  final String releaseNotes;

  const ReadyUpdateInfo({
    required this.versionName,
    required this.apkPath,
    required this.fileSizeBytes,
    required this.releaseNotes,
  });

  String get formattedSize => AppUpdateInfo.formatBytes(fileSizeBytes);
}

/// Manages background updates and persistent local APK caching on Android:
/// - Downloads & applies Smart Binary Delta Patches inside an Android Foreground Service
///   (and periodic WorkManager checks) so updates finish even if the user leaves the app.
/// - Persists verified APKs in app-private storage so a downloaded update is NEVER
///   re-downloaded and can be installed anytime (even offline).
/// - Intentionally keeps all user-facing messages neutral without revealing the hosting source.
class AppUpdateService extends ChangeNotifier {
  static const MethodChannel _channel =
      MethodChannel('com.samirhaysam.daleelaldawa/updater');

  bool _checking = false;
  bool _downloading = false;
  bool _installing = false;
  bool _autoBackgroundDownload = false;
  double _downloadProgress = 0;
  String? _latestVersionChecked;
  AppUpdateInfo? _availableUpdate;
  ReadyUpdateInfo? _readyUpdate;
  String? _statusMessage;
  Timer? _pollTimer;
  DateTime? _lastAutoCheckAt;

  bool get checking => _checking;
  bool get downloading => _downloading;
  bool get installing => _installing;
  bool get autoBackgroundDownload => _autoBackgroundDownload;
  double get downloadProgress => _downloadProgress;
  String? get latestVersionChecked => _latestVersionChecked;
  AppUpdateInfo? get availableUpdate => _availableUpdate;
  ReadyUpdateInfo? get readyUpdate => _readyUpdate;
  String? get statusMessage => _statusMessage;

  bool get hasReadyUpdate => _readyUpdate != null;
  bool get hasUpdate => _readyUpdate != null || _availableUpdate != null;

  /// True when the latest available update (or any ready update if offline)
  /// is already downloaded & verified locally, so no download is needed.
  bool get isLatestAlreadyDownloaded {
    final ready = _readyUpdate;
    if (ready == null) return false;
    final avail = _availableUpdate;
    if (avail == null) return true;
    return compareSemVer(ready.versionName, avail.versionName) >= 0;
  }

  static int compareSemVer(String a, String b) {
    List<int> parse(String v) {
      final clean =
          v.replaceFirst(RegExp(r'^[vV]'), '').split('+').first.split('-').first;
      return clean.split('.').map((p) => int.tryParse(p) ?? 0).toList();
    }

    final pa = parse(a);
    final pb = parse(b);
    final len = pa.length > pb.length ? pa.length : pb.length;
    for (int i = 0; i < len; i++) {
      final va = i < pa.length ? pa[i] : 0;
      final vb = i < pb.length ? pb[i] : 0;
      if (va != vb) return va.compareTo(vb);
    }
    return 0;
  }

  Future<void> init() async {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onInstallFromNotification') {
        await syncNativeState();
        if (_readyUpdate != null) {
          await installReadyUpdate();
        }
      }
    });

    await syncNativeState();

    // Check if the user opened the app by tapping the "Update ready to install" notification
    try {
      final triggered =
          await _channel.invokeMethod<bool>('consumeNotificationInstallTrigger');
      if (triggered == true && _readyUpdate != null) {
        await installReadyUpdate();
        return;
      }
    } catch (_) {}

    await checkForUpdates(manual: false);
  }

  Future<void> syncNativeState() async {
    try {
      final raw = await _channel.invokeMethod<dynamic>('getUpdateState');
      if (raw is! Map) return;

      final wasDownloading = _downloading;
      _downloading = raw['isDownloading'] == true;
      _downloadProgress = (raw['progress'] as num?)?.toDouble() ?? 0.0;
      _autoBackgroundDownload = false;

      final nativeStatus = (raw['statusText'] ?? '').toString().trim();
      final nativeError = (raw['lastError'] ?? '').toString().trim();

      final readyMap = raw['readyUpdate'];
      if (readyMap is Map) {
        final ver = (readyMap['versionName'] ?? '').toString().trim();
        final path = (readyMap['apkPath'] ?? '').toString().trim();
        if (ver.isNotEmpty && path.isNotEmpty) {
          _readyUpdate = ReadyUpdateInfo(
            versionName: ver,
            apkPath: path,
            fileSizeBytes: (readyMap['fileSize'] as num?)?.toInt() ?? 0,
            releaseNotes: (readyMap['releaseNotes'] ?? '').toString().trim(),
          );
          if (_latestVersionChecked == null ||
              compareSemVer(ver, _latestVersionChecked!) > 0) {
            _latestVersionChecked = ver;
          }
        } else {
          _readyUpdate = null;
        }
      } else {
        _readyUpdate = null;
      }

      if (_downloading) {
        if (nativeStatus.isNotEmpty) _statusMessage = nativeStatus;
        _ensurePolling();
      } else {
        _stopPolling();
        if (wasDownloading) {
          if (_readyUpdate != null) {
            _statusMessage =
                'التحديث v${_readyUpdate!.versionName} محمّل وجاهز للتثبيت في أي وقت';
          } else if (nativeError.isNotEmpty) {
            _statusMessage = nativeError;
          }
        } else if (_readyUpdate != null && (_statusMessage == null || _statusMessage!.isEmpty)) {
          _statusMessage =
              'التحديث v${_readyUpdate!.versionName} محمّل وجاهز للتثبيت في أي وقت';
        }
      }

      notifyListeners();
    } catch (_) {
      // Safe fallback in unit tests or non-Android environments
    }
  }

  void _ensurePolling() {
    if (_pollTimer != null) return;
    _pollTimer = Timer.periodic(const Duration(milliseconds: 450), (_) {
      syncNativeState();
    });
  }

  void _stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  Future<void> setAutoBackgroundDownload(bool enabled) async {
    _autoBackgroundDownload = enabled;
    notifyListeners();
    try {
      await _channel.invokeMethod<dynamic>(
        'setAutoBackgroundDownload',
        {'enabled': enabled},
      );
    } catch (_) {}

    if (enabled && _availableUpdate != null && !isLatestAlreadyDownloaded && !_downloading) {
      await startBackgroundDownload();
    }
  }

  Future<void> checkForUpdates({bool manual = false}) async {
    if (_checking) return;
    await syncNativeState();
    if (_downloading) return;
    if (!manual &&
        _lastAutoCheckAt != null &&
        DateTime.now().difference(_lastAutoCheckAt!) <
            const Duration(seconds: 4)) {
      return;
    }

    _checking = true;
    if (!manual) _lastAutoCheckAt = DateTime.now();
    if (manual) _statusMessage = 'جاري التحقق من التحديثات...';
    notifyListeners();

    try {
      // Primary: rate-limit-free CDN manifest (works reliably on mobile data CGNAT)
      final handledByManifest = await _checkViaManifest(manual: manual);
      if (handledByManifest) return;

      // Fallback: release metadata endpoint
      await _checkViaReleaseApi(manual: manual);
    } catch (_) {
      if (_readyUpdate != null) {
        _statusMessage =
            'التحديث v${_readyUpdate!.versionName} محمّل وجاهز للتثبيت في أي وقت';
      } else {
        _statusMessage =
            manual ? 'تعذّر الاتصال بخدمة التحديثات، تحقق من الإنترنت' : null;
      }
    } finally {
      _checking = false;
      notifyListeners();
    }
  }

  Future<bool> _checkViaManifest({required bool manual}) async {
    try {
      final ts = DateTime.now().millisecondsSinceEpoch;
      final resp = await http.get(
        Uri.parse('${AppVersion.latestManifestEndpoint}?t=$ts'),
        headers: const {
          'Cache-Control': 'no-cache',
          'Pragma': 'no-cache',
          'User-Agent': 'DaleelAlDawa-Updater',
        },
      ).timeout(const Duration(seconds: 12));

      if (resp.statusCode != 200) return false;

      final manifest =
          jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
      final latestVer = (manifest['version'] ?? '')
          .toString()
          .trim()
          .replaceFirst(RegExp(r'^[vV]'), '');
      final targetFile = (manifest['targetFile'] ?? '').toString().trim();
      final targetSize = (manifest['targetSize'] as num?)?.toInt() ?? 0;
      final targetSha = (manifest['targetSha256'] ?? '').toString().trim();
      final notes = (manifest['releaseNotes'] ?? '').toString().trim();

      if (latestVer.isEmpty || targetFile.isEmpty) return false;

      final apkUrl = AppVersion.releaseAssetUrl(latestVer, targetFile);
      _latestVersionChecked = latestVer;

      if (compareSemVer(latestVer, AppVersion.versionName) > 0) {
        if (_readyUpdate != null &&
            compareSemVer(_readyUpdate!.versionName, latestVer) >= 0) {
          _availableUpdate = AppUpdateInfo(
            versionName: latestVer,
            releaseNotes: notes,
            fullApkUrl: apkUrl,
            fullApkSizeBytes: targetSize,
          );
          _statusMessage =
              'التحديث v${_readyUpdate!.versionName} محمّل مسبقًا وجاهز للتثبيت في أي وقت';
          return true;
        }

        String? deltaUrl;
        int deltaSize = 0;
        try {
          final installedInfo =
              await _channel.invokeMethod<dynamic>('getInstalledApkInfo');
          final localSha = installedInfo is Map
              ? (installedInfo['sha256'] ?? '').toString().trim().toLowerCase()
              : '';

          if (localSha.isNotEmpty) {
            final patches = (manifest['patches'] as List?) ?? const [];
            for (final p in patches) {
              if (p is Map<String, dynamic>) {
                final fromSha =
                    (p['fromSha256'] ?? '').toString().trim().toLowerCase();
                final patchFile = (p['patchFile'] ?? '').toString().trim();
                if (fromSha == localSha && patchFile.isNotEmpty) {
                  deltaUrl = AppVersion.releaseAssetUrl(latestVer, patchFile);
                  deltaSize = (p['patchSize'] as num?)?.toInt() ?? 0;
                  break;
                }
              }
            }
          }
        } catch (_) {
          // Fall back to full APK if installed SHA lookup fails
        }

        _availableUpdate = AppUpdateInfo(
          versionName: latestVer,
          releaseNotes: notes,
          fullApkUrl: apkUrl,
          fullApkSizeBytes: targetSize,
          deltaPatchUrl: deltaUrl,
          deltaPatchSizeBytes: deltaSize,
          targetApkSha256: targetSha.isNotEmpty ? targetSha : null,
        );

        _statusMessage = _availableUpdate!.hasDeltaPatch
            ? 'يتوفر تحديث ذكي v$latestVer (${_availableUpdate!.formattedSize} فقط بدل ${_availableUpdate!.formattedFullSize})'
            : 'يتوفر إصدار جديد v$latestVer';
      } else {
        _availableUpdate = null;
        _statusMessage =
            manual ? 'أنت تستخدم أحدث إصدار (${AppVersion.displayLabel})' : null;
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _checkViaReleaseApi({required bool manual}) async {
    final resp = await http.get(
      Uri.parse(AppVersion.latestReleaseEndpoint),
      headers: const {
        'Accept': 'application/vnd.github+json',
        'Cache-Control': 'no-cache',
        'User-Agent': 'DaleelAlDawa-Updater',
      },
    ).timeout(const Duration(seconds: 15));

    if (resp.statusCode == 404) {
      _latestVersionChecked = AppVersion.versionName;
      _availableUpdate = null;
      _statusMessage = manual ? 'أنت تستخدم أحدث إصدار من التطبيق' : null;
      return;
    }

    if (resp.statusCode != 200) {
      if (_readyUpdate != null) {
        _statusMessage =
            'التحديث v${_readyUpdate!.versionName} محمّل وجاهز للتثبيت في أي وقت';
      } else {
        _statusMessage =
            manual ? 'تعذّر التحقق من التحديثات حاليًا، حاول لاحقًا' : null;
      }
      return;
    }

    final data =
        jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
    final rawTag = (data['tag_name'] ?? '').toString().trim();
    final latestVer = rawTag.replaceFirst(RegExp(r'^[vV]'), '');
    final notes = (data['body'] ?? '').toString().trim();

    String apkUrl = '';
    int apkSize = 0;
    String manifestUrl = '';
    final assetUrlByName = <String, String>{};
    final assetSizeByName = <String, int>{};

    final assets = (data['assets'] as List?) ?? const [];
    for (final item in assets) {
      if (item is Map<String, dynamic>) {
        final name = (item['name'] ?? '').toString();
        final lower = name.toLowerCase();
        final dlUrl = (item['browser_download_url'] ?? '').toString();
        final size = (item['size'] as num?)?.toInt() ?? 0;
        if (name.isNotEmpty && dlUrl.isNotEmpty) {
          assetUrlByName[name] = dlUrl;
          assetSizeByName[name] = size;
        }
        if (lower.endsWith('.apk') && apkUrl.isEmpty) {
          apkUrl = dlUrl;
          apkSize = size;
        } else if (lower == 'daleel-delta-manifest.json') {
          manifestUrl = dlUrl;
        }
      }
    }

    _latestVersionChecked =
        latestVer.isNotEmpty ? latestVer : AppVersion.versionName;

    if (latestVer.isNotEmpty &&
        apkUrl.isNotEmpty &&
        compareSemVer(latestVer, AppVersion.versionName) > 0) {
      if (_readyUpdate != null &&
          compareSemVer(_readyUpdate!.versionName, latestVer) >= 0) {
        _availableUpdate = AppUpdateInfo(
          versionName: latestVer,
          releaseNotes: notes,
          fullApkUrl: apkUrl,
          fullApkSizeBytes: apkSize,
        );
        _statusMessage =
            'التحديث v${_readyUpdate!.versionName} محمّل مسبقًا وجاهز للتثبيت في أي وقت';
        return;
      }

      String? deltaUrl;
      int deltaSize = 0;
      String? targetSha;

      if (manifestUrl.isNotEmpty) {
        try {
          final installedInfo =
              await _channel.invokeMethod<dynamic>('getInstalledApkInfo');
          final localSha = installedInfo is Map
              ? (installedInfo['sha256'] ?? '').toString().trim().toLowerCase()
              : '';

          if (localSha.isNotEmpty) {
            final mResp = await http.get(
              Uri.parse(manifestUrl),
              headers: const {'User-Agent': 'DaleelAlDawa-Updater'},
            ).timeout(const Duration(seconds: 12));
            if (mResp.statusCode == 200) {
              final manifest = jsonDecode(utf8.decode(mResp.bodyBytes))
                  as Map<String, dynamic>;
              final mTargetSha =
                  (manifest['targetSha256'] ?? '').toString().trim();
              final patches = (manifest['patches'] as List?) ?? const [];
              for (final p in patches) {
                if (p is Map<String, dynamic>) {
                  final fromSha = (p['fromSha256'] ?? '')
                      .toString()
                      .trim()
                      .toLowerCase();
                  final patchFile = (p['patchFile'] ?? '').toString().trim();
                  if (fromSha == localSha &&
                      assetUrlByName.containsKey(patchFile)) {
                    deltaUrl = assetUrlByName[patchFile];
                    deltaSize = (p['patchSize'] as num?)?.toInt() ??
                        (assetSizeByName[patchFile] ?? 0);
                    targetSha = mTargetSha;
                    break;
                  }
                }
              }
            }
          }
        } catch (_) {
          // Silently fall back to full APK update
        }
      }

      _availableUpdate = AppUpdateInfo(
        versionName: latestVer,
        releaseNotes: notes,
        fullApkUrl: apkUrl,
        fullApkSizeBytes: apkSize,
        deltaPatchUrl: deltaUrl,
        deltaPatchSizeBytes: deltaSize,
        targetApkSha256: targetSha,
      );

      _statusMessage = _availableUpdate!.hasDeltaPatch
          ? 'يتوفر تحديث ذكي v$latestVer (${_availableUpdate!.formattedSize} فقط بدل ${_availableUpdate!.formattedFullSize})'
          : 'يتوفر إصدار جديد v$latestVer';
    } else {
      _availableUpdate = null;
      _statusMessage =
          manual ? 'أنت تستخدم أحدث إصدار (${AppVersion.displayLabel})' : null;
    }
  }

  /// Starts downloading & patching in the Android Foreground Service so the
  /// download continues reliably even if the user minimizes or closes the app.
  Future<void> startBackgroundDownload() async {
    if (_downloading) return;

    // If the latest update is already cached locally, never re-download!
    if (isLatestAlreadyDownloaded) {
      await installReadyUpdate();
      return;
    }

    final update = _availableUpdate;
    if (update == null) return;

    try {
      _downloading = true;
      _downloadProgress = 0;
      _statusMessage = 'جاري بدء التحميل في الخلفية...';
      notifyListeners();

      final res = await _channel.invokeMethod<String>('startBackgroundDownload', {
        'versionName': update.versionName,
        'releaseNotes': update.releaseNotes,
        'fullApkUrl': update.fullApkUrl,
        'fullApkSize': update.fullApkSizeBytes,
        'deltaUrl': update.deltaPatchUrl,
        'deltaSize': update.deltaPatchSizeBytes,
        'expectedSha256': update.targetApkSha256,
      });

      if (res == 'already_ready') {
        _downloading = false;
        await syncNativeState();
        return;
      }

      _ensurePolling();
    } catch (_) {
      _downloading = false;
      _statusMessage = 'تعذّر بدء التحميل في الخلفية، حاول مرة أخرى لاحقًا';
      notifyListeners();
    }
  }

  /// Installs the already-downloaded & verified APK directly without re-downloading.
  Future<void> installReadyUpdate() async {
    final ready = _readyUpdate;
    if (ready == null || _installing) return;

    _installing = true;
    _statusMessage = 'جاري فتح شاشة تثبيت الإصدار v${ready.versionName}...';
    notifyListeners();

    try {
      final installStatus = await _channel.invokeMethod<String>('installApk', {
        'path': ready.apkPath,
      });

      if (installStatus == 'needs_permission') {
        _statusMessage =
            'اسمح للتطبيق بتثبيت التحديثات من الإعدادات ثم اضغط «تثبيت التحديث الآن» مرة أخرى (الملف محفوظ ولن يُعاد تحميله)';
      } else if (installStatus == 'corrupt_apk') {
        _readyUpdate = null;
        _statusMessage = 'ملف التحديث غير مكتمل، يرجى إعادة التحميل';
      } else {
        _statusMessage = 'أكمل تثبيت الإصدار v${ready.versionName} من نافذة النظام';
      }
    } catch (_) {
      _statusMessage = 'تعذّر فتح شاشة التثبيت، يمكنك المحاولة مجددًا في أي وقت';
    } finally {
      _installing = false;
      notifyListeners();
    }
  }

  /// Convenience entry point used by action buttons: installs immediately if already
  /// downloaded, otherwise starts background download.
  Future<void> downloadOrInstallUpdate() async {
    if (isLatestAlreadyDownloaded) {
      await installReadyUpdate();
    } else {
      await startBackgroundDownload();
    }
  }

  Future<void> clearReadyUpdate() async {
    try {
      await _channel.invokeMethod<dynamic>('clearReadyUpdate');
    } catch (_) {}
    _readyUpdate = null;
    _statusMessage = 'تم حذف ملف التحديث المحفوظ';
    notifyListeners();
  }

  @override
  void dispose() {
    _stopPolling();
    super.dispose();
  }
}
