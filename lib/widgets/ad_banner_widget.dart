import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../services/ad_service.dart';
import '../theme/app_theme.dart';

/// Policy-compliant anchored adaptive banner ad widget.
/// Waits for MobileAds SDK initialization, retries automatically with backoff
/// on transient fill/network errors, retries on app resume if unloaded,
/// and hides cleanly when the soft keyboard is visible.
class AdBannerWidget extends StatefulWidget {
  const AdBannerWidget({super.key});

  @override
  State<AdBannerWidget> createState() => _AdBannerWidgetState();
}

class _AdBannerWidgetState extends State<AdBannerWidget>
    with WidgetsBindingObserver {
  static const List<int> _retryDelaysSec = [10, 25, 60, 120];

  BannerAd? _bannerAd;
  bool _isLoaded = false;
  bool _isLoading = false;
  int _retryCount = 0;
  Timer? _retryTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_isLoaded && !_isLoading && _retryTimer == null) {
      _loadAd();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_isLoaded && !_isLoading) {
      _retryTimer?.cancel();
      _retryTimer = null;
      _retryCount = 0;
      _loadAd();
    }
  }

  Future<void> _loadAd() async {
    if (kIsWeb || !Platform.isAndroid || _isLoading || !mounted) return;
    _isLoading = true;
    try {
      await AdService.ensureInitialized();
      if (!mounted) {
        _isLoading = false;
        return;
      }

      final width = MediaQuery.sizeOf(context).width.truncate();
      final adaptiveSize = width > 0
          ? await AdSize.getCurrentOrientationAnchoredAdaptiveBannerAdSize(width)
          : null;
      final size = adaptiveSize ?? AdSize.banner;
      if (!mounted) {
        _isLoading = false;
        return;
      }

      final banner = BannerAd(
        adUnitId: AdService.bannerAdUnitId,
        request: const AdRequest(),
        size: size,
        listener: BannerAdListener(
          onAdLoaded: (ad) {
            _isLoading = false;
            _retryCount = 0;
            AdService.recordLoaded();
            if (!mounted) {
              ad.dispose();
              return;
            }
            setState(() {
              _bannerAd?.dispose();
              _bannerAd = ad as BannerAd;
              _isLoaded = true;
            });
          },
          onAdFailedToLoad: (ad, error) {
            _isLoading = false;
            ad.dispose();
            AdService.recordFailure(error.code, error.message);
            if (!mounted) return;
            setState(() {
              _bannerAd = null;
              _isLoaded = false;
            });
            _scheduleRetry();
          },
        ),
      );
      await banner.load();
    } catch (e) {
      _isLoading = false;
      AdService.recordFailure(-1, e.toString());
      if (mounted) _scheduleRetry();
    }
  }

  void _scheduleRetry() {
    if (_retryCount >= _retryDelaysSec.length || !mounted) return;
    final delaySec = _retryDelaysSec[_retryCount++];
    _retryTimer?.cancel();
    _retryTimer = Timer(Duration(seconds: delaySec), () {
      _retryTimer = null;
      if (mounted && !_isLoaded) {
        _loadAd();
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _retryTimer?.cancel();
    _bannerAd?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ad = _bannerAd;
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    if (!_isLoaded || ad == null || keyboardOpen) {
      return const SizedBox.shrink();
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? AppPalette.darkNavBg : AppPalette.lightNavBg;
    final border = isDark ? AppPalette.darkBorder : AppPalette.lightBorder;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: bg,
        border: Border(
          top: BorderSide(color: border, width: 1),
          bottom: BorderSide(color: border, width: 0.6),
        ),
      ),
      padding: const EdgeInsets.symmetric(vertical: 4),
      alignment: Alignment.center,
      child: SizedBox(
        width: ad.size.width.toDouble(),
        height: ad.size.height.toDouble(),
        child: AdWidget(ad: ad),
      ),
    );
  }
}
