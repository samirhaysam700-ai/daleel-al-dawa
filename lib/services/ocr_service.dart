import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

class OcrTextBox {
  final double x;
  final double y;
  final double w;
  final double h;
  final String text;
  final double confidence;

  const OcrTextBox({
    required this.x,
    required this.y,
    required this.w,
    required this.h,
    required this.text,
    required this.confidence,
  });
}

class OcrResult {
  final String text;
  final int boxCount;
  final int rotationDeg;
  final List<OcrTextBox> boxes;

  const OcrResult({
    required this.text,
    required this.boxCount,
    this.rotationDeg = 0,
    required this.boxes,
  });
}

/// On-Device Offline Bilingual (Arabic + English + Digits) OCR Engine.
/// Uses the exact same PaddleOCR PP-OCRv5 Mobile ONNX models (~12.8 MB 1-time download)
/// proven in Warda Editor, running 100% locally via onnxruntime-android.
class OcrService {
  OcrService._();

  static const MethodChannel _channel =
      MethodChannel('com.samirhaysam.daleelaldawa/ocr');

  static const String _detUrl =
      'https://huggingface.co/PaddlePaddle/PP-OCRv5_mobile_det_onnx/resolve/main/inference.onnx';
  static const String _detFileName = 'ppocr_v5_mobile_det.onnx';
  static const int _detExpectedBytes = 4826518;
  static const int _detMinBytes = 4 * 1024 * 1024;

  static const String _recUrl =
      'https://huggingface.co/PaddlePaddle/arabic_PP-OCRv5_mobile_rec_onnx/resolve/main/inference.onnx';
  static const String _recFileName = 'arabic_ppocr_v5_mobile_rec.onnx';
  static const int _recExpectedBytes = 7998947;
  static const int _recMinBytes = 7 * 1024 * 1024;

  static HttpClient? _activeClient;
  static bool _cancelled = false;

  static Future<Directory> _modelsDir() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}/daleel_ocr_models');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  static Future<({File det, File rec})> _modelFiles() async {
    final dir = await _modelsDir();
    return (
      det: File('${dir.path}/$_detFileName'),
      rec: File('${dir.path}/$_recFileName'),
    );
  }

  static Future<bool> isModelsReady() async {
    try {
      final files = await _modelFiles();
      return await files.det.exists() &&
          await files.det.length() >= _detMinBytes &&
          await files.rec.exists() &&
          await files.rec.length() >= _recMinBytes;
    } catch (_) {
      return false;
    }
  }

  static Future<void> clearModels() async {
    try {
      final files = await _modelFiles();
      if (await files.det.exists()) await files.det.delete();
      if (await files.rec.exists()) await files.rec.delete();
    } catch (_) {}
  }

  static void cancelDownload() {
    _cancelled = true;
    try {
      _activeClient?.close(force: true);
    } catch (_) {}
    _activeClient = null;
  }

  static Future<({String detPath, String recPath})> ensureModelsReady({
    void Function(double progress, int receivedBytes, int totalBytes)? onProgress,
  }) async {
    final files = await _modelFiles();
    final detOk =
        await files.det.exists() && await files.det.length() >= _detMinBytes;
    final recOk =
        await files.rec.exists() && await files.rec.length() >= _recMinBytes;

    if (detOk && recOk) {
      onProgress?.call(1.0, 1, 1);
      return (detPath: files.det.path, recPath: files.rec.path);
    }

    _cancelled = false;
    final totalAll =
        (detOk ? 0 : _detExpectedBytes) + (recOk ? 0 : _recExpectedBytes);
    int doneBefore = 0;

    if (!detOk) {
      await _downloadSingleFile(
        url: _detUrl,
        target: files.det,
        minBytes: _detMinBytes,
        fallbackBytes: _detExpectedBytes,
        onProgress: (r, _) {
          if (totalAll > 0) {
            onProgress?.call(
              ((doneBefore + r) / totalAll).clamp(0.0, 1.0),
              doneBefore + r,
              totalAll,
            );
          }
        },
      );
      doneBefore += await files.det.length();
    }

    if (!recOk) {
      await _downloadSingleFile(
        url: _recUrl,
        target: files.rec,
        minBytes: _recMinBytes,
        fallbackBytes: _recExpectedBytes,
        onProgress: (r, _) {
          if (totalAll > 0) {
            onProgress?.call(
              ((doneBefore + r) / totalAll).clamp(0.0, 1.0),
              doneBefore + r,
              totalAll,
            );
          }
        },
      );
    }

    onProgress?.call(1.0, totalAll, totalAll);
    return (detPath: files.det.path, recPath: files.rec.path);
  }

  static Future<void> _downloadSingleFile({
    required String url,
    required File target,
    required int minBytes,
    required int fallbackBytes,
    required void Function(int received, int expected) onProgress,
  }) async {
    final tmpFile = File('${target.path}.tmp');
    IOSink? sink;
    HttpClient? client;
    try {
      client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 20)
        ..idleTimeout = const Duration(seconds: 45);
      _activeClient = client;

      final req = await client.getUrl(Uri.parse(url));
      req.followRedirects = true;
      req.maxRedirects = 8;
      req.headers.set(HttpHeaders.userAgentHeader, 'DaleelAlDawa-OCR/1.0');
      final resp = await req.close().timeout(const Duration(seconds: 45));
      if (resp.statusCode != 200) {
        await resp.drain<void>();
        throw Exception('تعذر تحميل نموذج قراءة النص (${resp.statusCode})');
      }

      final expected =
          resp.contentLength > 512 * 1024 ? resp.contentLength : fallbackBytes;
      if (await tmpFile.exists()) await tmpFile.delete();
      sink = tmpFile.openWrite();

      int received = 0;
      DateTime lastEmit = DateTime.now();
      await for (final chunk in resp) {
        if (_cancelled) throw Exception('تم إلغاء التحميل');
        sink.add(chunk);
        received += chunk.length;
        final now = DateTime.now();
        if (now.difference(lastEmit).inMilliseconds >= 90 ||
            received >= expected) {
          lastEmit = now;
          onProgress(received, expected);
        }
      }

      await sink.flush();
      await sink.close();
      sink = null;

      final finalLen = await tmpFile.length();
      if (finalLen < minBytes) {
        throw Exception('الملف المحمل غير مكتمل');
      }
      if (await target.exists()) await target.delete();
      await tmpFile.rename(target.path);
    } catch (e) {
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
      _activeClient = null;
    }
  }

  static Future<OcrResult> recognizeImage(
    String imagePath, {
    void Function(double progress, int receivedBytes, int totalBytes)?
        onModelDownloadProgress,
  }) async {
    final models = await ensureModelsReady(onProgress: onModelDownloadProgress);

    final raw = await _channel.invokeMethod<dynamic>('recognizeImageText', {
      'imagePath': imagePath,
      'detModelPath': models.detPath,
      'recModelPath': models.recPath,
      'applyBidi': true,
    });

    if (raw is! Map) {
      throw Exception('استجابة غير متوقعة من محرك قراءة النص');
    }

    final text = (raw['text'] ?? '').toString().trim();
    final boxCount = (raw['boxCount'] as num?)?.toInt() ?? 0;
    final rotationDeg = (raw['rotationDeg'] as num?)?.toInt() ?? 0;
    final rawBoxes = (raw['boxes'] as List?) ?? const [];
    final boxes = <OcrTextBox>[];
    for (final item in rawBoxes) {
      if (item is Map) {
        boxes.add(
          OcrTextBox(
            x: (item['x'] as num?)?.toDouble() ?? 0,
            y: (item['y'] as num?)?.toDouble() ?? 0,
            w: (item['w'] as num?)?.toDouble() ?? 0,
            h: (item['h'] as num?)?.toDouble() ?? 0,
            text: (item['text'] ?? '').toString(),
            confidence: (item['confidence'] as num?)?.toDouble() ?? 0,
          ),
        );
      }
    }

    return OcrResult(
      text: text,
      boxCount: boxCount,
      rotationDeg: rotationDeg,
      boxes: boxes,
    );
  }
}
