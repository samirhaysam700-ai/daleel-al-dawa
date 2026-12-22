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
  final String downloadUrl;
  final int assetSizeBytes;

  const AppUpdateInfo({
    required this.versionName,
    required this.releaseNotes,
    required this.downloadUrl,
    required this.assetSizeBytes,
  });

  String get formattedSize {
    if (assetSizeBytes <= 0) return '';
    final mb = assetSizeBytes / (1024 * 1024);
    return '${mb.toStringAsFixed(1)} MB';
  }
}

/// Checks for newer releases and installs updates directly on Android.
/// Note: Intentionally keeps all user-facing messages neutral without revealing
/// the underlying update hosting source.
class AppUpdateService extends ChangeNotifier {
  static const MethodChannel _channel =
      MethodChannel('com.samirhaysam.daleelaldawa/updater');

  bool _checking = false;
  bool _downloading = false;
  double _downloadProgress = 0;
  String? _latestVersionChecked;
  AppUpdateInfo? _availableUpdate;
  String? _statusMessage;
  String? _downloadedApkPath;

  bool get checking => _checking;
  bool get downloading => _downloading;
  double get downloadProgress => _downloadProgress;
  String? get latestVersionChecked => _latestVersionChecked;
  AppUpdateInfo? get availableUpdate => _availableUpdate;
  String? get statusMessage => _statusMessage;
  bool get hasUpdate => _availableUpdate != null;

  static int compareSemVer(String a, String b) {
    List<int> parse(String v) {
      final clean = v.replaceFirst(RegExp(r'^[vV]'), '').split('+').first.split('-').first;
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
        _statusMessage = manual ? 'تعذّر التحقق من التحديثات حاليًا، حاول لاحقًا' : null;
        return;
      }

      final data = jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
      final rawTag = (data['tag_name'] ?? '').toString().trim();
      final latestVer = rawTag.replaceFirst(RegExp(r'^[vV]'), '');
      final notes = (data['body'] ?? '').toString().trim();

      String apkUrl = '';
      int apkSize = 0;
      final assets = (data['assets'] as List?) ?? const [];
      for (final item in assets) {
        if (item is Map<String, dynamic>) {
          final name = (item['name'] ?? '').toString().toLowerCase();
          if (name.endsWith('.apk')) {
            apkUrl = (item['browser_download_url'] ?? '').toString();
            apkSize = (item['size'] as num?)?.toInt() ?? 0;
            break;
          }
        }
      }

      _latestVersionChecked = latestVer.isNotEmpty ? latestVer : AppVersion.versionName;

      if (latestVer.isNotEmpty &&
          apkUrl.isNotEmpty &&
          compareSemVer(latestVer, AppVersion.versionName) > 0) {
        _availableUpdate = AppUpdateInfo(
          versionName: latestVer,
          releaseNotes: notes,
          downloadUrl: apkUrl,
          assetSizeBytes: apkSize,
        );
        _statusMessage = 'يتوفر إصدار جديد v$latestVer';
      } else {
        _availableUpdate = null;
        _statusMessage = manual ? 'أنت تستخدم أحدث إصدار (${AppVersion.displayLabel})' : null;
      }
    } catch (_) {
      _statusMessage = manual ? 'تعذّر الاتصال بخدمة التحديثات، تحقق من الإنترنت' : null;
    } finally {
      _checking = false;
      notifyListeners();
    }
  }

  Future<void> downloadAndInstallUpdate() async {
    final update = _availableUpdate;
    if (update == null || _downloading) return;

    _downloading = true;
    _downloadProgress = 0;
    _statusMessage = 'جاري تحميل التحديث v${update.versionName}...';
    notifyListeners();

    HttpClient? client;
    IOSink? sink;
    try {
      final dir = await getTemporaryDirectory();
      final safeVer = update.versionName.replaceAll(RegExp(r'[^0-9A-Za-z._-]'), '_');
      final apkFile = File('${dir.path}/daleel_update_v$safeVer.apk');
      final tmpFile = File('${apkFile.path}.tmp');
      if (await tmpFile.exists()) await tmpFile.delete();

      client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 25)
        ..idleTimeout = const Duration(seconds: 60);

      final req = await client.getUrl(Uri.parse(update.downloadUrl));
      req.followRedirects = true;
      req.maxRedirects = 10;
      req.headers.set(HttpHeaders.userAgentHeader, 'DaleelAlDawa-Updater');
      final resp = await req.close().timeout(const Duration(seconds: 45));
      if (resp.statusCode != 200) {
        await resp.drain<void>();
        throw Exception('فشل تحميل ملف التحديث');
      }

      final total = resp.contentLength > 0 ? resp.contentLength : update.assetSizeBytes;
      sink = tmpFile.openWrite();
      int received = 0;
      DateTime lastEmit = DateTime.now();

      await for (final chunk in resp) {
        sink.add(chunk);
        received += chunk.length;
        final now = DateTime.now();
        if (total > 0 && now.difference(lastEmit).inMilliseconds >= 100) {
          lastEmit = now;
          _downloadProgress = (received / total).clamp(0.0, 1.0);
          _statusMessage = 'جاري التحميل... ${(_downloadProgress * 100).round()}%';
          notifyListeners();
        }
      }

      await sink.flush();
      await sink.close();
      sink = null;

      if (await apkFile.exists()) await apkFile.delete();
      await tmpFile.rename(apkFile.path);
      _downloadedApkPath = apkFile.path;
      _downloadProgress = 1.0;
      _statusMessage = 'جاري فتح شاشة تثبيت التحديث...';
      notifyListeners();

      final installStatus = await _channel.invokeMethod<String>('installApk', {
        'path': _downloadedApkPath,
      });

      if (installStatus == 'needs_permission') {
        _statusMessage = 'اسمح للتطبيق بتثبيت التحديثات من الإعدادات ثم اضغط التثبيت مرة أخرى';
      } else if (installStatus == 'corrupt_apk') {
        _statusMessage = 'ملف التحديث غير مكتمل، يرجى المحاولة مجددًا';
      } else {
        _statusMessage = 'أكمل تثبيت الإصدار الجديد من نافذة النظام';
      }
    } catch (_) {
      _statusMessage = 'تعذّر تحميل التحديث، حاول مرة أخرى لاحقًا';
    } finally {
      try {
        await sink?.close();
      } catch (_) {}
      try {
        client?.close(force: true);
      } catch (_) {}
      _downloading = false;
      notifyListeners();
    }
  }
}
