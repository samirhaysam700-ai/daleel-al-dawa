import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

class AdService {
  AdService._();

  static const String _prodAndroidBannerUnitId =
      'ca-app-pub-9863303520488973/4217376637';

  // Official Google test banner ad unit ID used only in debug builds
  static const String _testAndroidBannerUnitId =
      'ca-app-pub-3940256099942544/6300978111';

  static Future<void>? _initFuture;
  static bool _initialized = false;
  static bool lastLoaded = false;
  static int? lastErrorCode;
  static String? lastErrorMessage;

  static String get bannerAdUnitId {
    if (kDebugMode) return _testAndroidBannerUnitId;
    return _prodAndroidBannerUnitId;
  }

  /// Starts MobileAds SDK initialization and caches the future so widgets
  /// can reliably await SDK readiness before requesting their first banner.
  static Future<void> initialize() => ensureInitialized();

  static Future<void> ensureInitialized() {
    if (_initialized || kIsWeb || !Platform.isAndroid) {
      return Future<void>.value();
    }
    return _initFuture ??= _doInitialize();
  }

  static Future<void> _doInitialize() async {
    try {
      await MobileAds.instance.initialize();
      _initialized = true;
    } catch (e) {
      _initFuture = null;
      lastErrorMessage = e.toString();
      debugPrint('[AdService] MobileAds.initialize failed: $e');
    }
  }

  static void recordLoaded() {
    lastLoaded = true;
    lastErrorCode = null;
    lastErrorMessage = null;
  }

  static void recordFailure(int code, String message) {
    lastLoaded = false;
    lastErrorCode = code;
    lastErrorMessage = message;
    debugPrint('[AdService] Banner failed to load (code=$code): $message');
  }
}
