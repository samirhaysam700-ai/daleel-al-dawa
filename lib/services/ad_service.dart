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

  static bool _initialized = false;

  static String get bannerAdUnitId {
    if (kDebugMode) return _testAndroidBannerUnitId;
    return _prodAndroidBannerUnitId;
  }

  static Future<void> initialize() async {
    if (_initialized || kIsWeb || !Platform.isAndroid) return;
    try {
      await MobileAds.instance.initialize();
      _initialized = true;
    } catch (_) {
      // Never block or crash app startup if ads SDK fails to initialize offline
    }
  }
}
