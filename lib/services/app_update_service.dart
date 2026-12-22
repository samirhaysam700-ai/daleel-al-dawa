import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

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

  static String _fmtMb(int bytes) {
    if (bytes <= 0) return '';
    final mb = bytes / (1024 * 1024);
    if (mb < 1.0) {
      return '${(bytes / 1024).round()} KB';
    }
    return '${mb.toStringAsFixed(1)} MB';
  }

  String get formattedSize => _fmtMb(effectiveDownloadBytes);
  String get formattedFullSize => _fmtMb(fullApkSizeBytes);
}

/// Checks for newer releases and installs updates directly on Android using
/// Smart Binary Delta Patching (downloads only the changed bytes when installed,
/// falling back to the full APK automatically if needed).
/// Intentionally keeps all user-facing messages neutral without revealing the hosting source.
class AppUpdateService extends ChangeNotifier {
  static const MethodChannel _channel =
      MethodChannel('com.samirhaysam.daleelaldawa/updater');

  bool _checking = false;
  bool _downloading = false;
  double _downloadProgress = 0;
  String? _latestVersionChecked;
  AppUpdateInfo? _availableUpdate;
  String? _statusMessage;

  bool get checking => _checking;
  bool get downloading => _downloading;
  double get downloadProgress => _downloadProgress;
  String? get latestVersionChecked => _latestVersionChecked;
  AppUpdateInfo? get availableUpdate => _availableUpdate;
  String? get statusMessage => _statusMessage;
  bool get hasUpdate => _availableUpdate != null;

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

  Future<void> checkForUpdates({bool manual = false}) async {
    if (_checking || _downloading) return;
    _checking = true;
    if (manual) _statusMessage = 'جاري التحقق من التحديثات...';
    notifyListeners();

    try {
      final resp = await http.get(
        Uri.parse(AppVersion.latestReleaseEndpoint),
        headers: const {
          'Accept': 'application/vnd.github+json',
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
        _statusMessage =
            manual ? 'تعذّر التحقق من التحديثات حاليًا، حاول لاحقًا' : null;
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
        // Check whether a tiny binary delta patch matches our currently installed APK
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
    } catch (_) {
      _statusMessage =
          manual ? 'تعذّر الاتصال بخدمة التحديثات، تحقق من الإنترنت' : null;
    } finally {
      _checking = false;
      notifyListeners();
    }
  }

  Future<File> _downloadFile(
    String url,
    File target,
    int expectedBytes,
    String labelPrefix,
  ) async {
    final tmpFile = File('${target.path}.tmp');
    if (await tmpFile.exists()) await tmpFile.delete();

    HttpClient? client;
    IOSink? sink;
    try {
      client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 25)
        ..idleTimeout = const Duration(seconds: 60);

      final req = await client.getUrl(Uri.parse(url));
      req.followRedirects = true;
      req.maxRedirects = 10;
      req.headers.set(HttpHeaders.userAgentHeader, 'DaleelAlDawa-Updater');
      final resp = await req.close().timeout(const Duration(seconds: 45));
      if (resp.statusCode != 200) {
        await resp.drain<void>();
        throw Exception('HTTP ${resp.statusCode}');
      }

      final total = resp.contentLength > 0 ? resp.contentLength : expectedBytes;
      sink = tmpFile.openWrite();
      int received = 0;
      DateTime lastEmit = DateTime.now();

      await for (final chunk in resp) {
        sink.add(chunk);
        received += chunk.length;
        final now = DateTime.now();
        if (total > 0 && now.difference(lastEmit).inMilliseconds >= 90) {
          lastEmit = now;
          _downloadProgress = (received / total).clamp(0.0, 1.0);
          _statusMessage = '$labelPrefix ${(_downloadProgress * 100).round()}%';
          notifyListeners();
        }
      }

      await sink.flush();
      await sink.close();
      sink = null;

      if (await target.exists()) await target.delete();
      await tmpFile.rename(target.path);
      return target;
    } catch (_) {
      try {
        await sink?.close();
      } catch (_) {}
      try {
        if (await tmpFile.exists()) await tmpFile.delete();
      } catch (_) {}
      rethrow;
    } finally {
      try {
        client?.close(force: true);
      } catch (_) {}
    }
  }

  Future<void> downloadAndInstallUpdate() async {
    final update = _availableUpdate;
    if (update == null || _downloading) return;

    _downloading = true;
    _downloadProgress = 0;
    notifyListeners();

    try {
      final dir = await getTemporaryDirectory();
      final safeVer =
          update.versionName.replaceAll(RegExp(r'[^0-9A-Za-z._-]'), '_');
      final finalApkFile = File('${dir.path}/daleel_update_v$safeVer.apk');
      bool apkReady = false;

      // 1. Try Smart Binary Delta Patch first (saves 85–95% bandwidth!)
      if (update.hasDeltaPatch) {
        final patchFile = File('${dir.path}/daleel_patch_v$safeVer.wdp1');
        try {
          _statusMessage =
              'جاري تحميل التحديث الجزئي (${update.formattedSize})...';
          notifyListeners();
          await _downloadFile(
            update.deltaPatchUrl!,
            patchFile,
            update.deltaPatchSizeBytes,
            'جاري تحميل التحديث الجزئي...',
          );

          _downloadProgress = 1.0;
          _statusMessage = 'جاري دمج التحديث محليًا والتحقق من السلامة...';
          notifyListeners();

          final patchRes =
              await _channel.invokeMethod<dynamic>('applyDeltaPatch', {
            'patchPath': patchFile.path,
            'outputApkPath': finalApkFile.path,
            'expectedSha256': update.targetApkSha256 ?? '',
          });

          try {
            if (await patchFile.exists()) await patchFile.delete();
          } catch (_) {}

          if (patchRes is Map && patchRes['ok'] == true) {
            apkReady = true;
          }
        } catch (_) {
          try {
            if (await patchFile.exists()) await patchFile.delete();
          } catch (_) {}
        }
      }

      // 2. Automatic safe fallback to full APK if delta unavailable or failed
      if (!apkReady) {
        _downloadProgress = 0;
        _statusMessage = 'جاري تحميل التحديث v${update.versionName}...';
        notifyListeners();
        await _downloadFile(
          update.fullApkUrl,
          finalApkFile,
          update.fullApkSizeBytes,
          'جاري التحميل...',
        );
      }

      _downloadProgress = 1.0;
      _statusMessage = 'جاري فتح شاشة تثبيت التحديث...';
      notifyListeners();

      final installStatus = await _channel.invokeMethod<String>('installApk', {
        'path': finalApkFile.path,
      });

      if (installStatus == 'needs_permission') {
        _statusMessage =
            'اسمح للتطبيق بتثبيت التحديثات من الإعدادات ثم اضغط التثبيت مرة أخرى';
      } else if (installStatus == 'corrupt_apk') {
        _statusMessage = 'ملف التحديث غير مكتمل، يرجى المحاولة مجددًا';
      } else {
        _statusMessage = 'أكمل تثبيت الإصدار الجديد من نافذة النظام';
      }
    } catch (_) {
      _statusMessage = 'تعذّر تحميل التحديث، حاول مرة أخرى لاحقًا';
    } finally {
      _downloading = false;
      notifyListeners();
    }
  }
}
