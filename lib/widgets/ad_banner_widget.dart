import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../services/ad_service.dart';
import '../theme/app_theme.dart';

/// Policy-compliant anchored adaptive banner ad widget.
/// Gracefully collapses to zero height if offline or if no ad fill is available,
/// with clear visual separation from app navigation controls.
class AdBannerWidget extends StatefulWidget {
  const AdBannerWidget({super.key});

  @override
  State<AdBannerWidget> createState() => _AdBannerWidgetState();
}

class _AdBannerWidgetState extends State<AdBannerWidget> {
  BannerAd? _bannerAd;
  bool _isLoaded = false;
  bool _loadingStarted = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loadingStarted) {
      _loadingStarted = true;
      _loadAd();
    }
  }

  Future<void> _loadAd() async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      final width = MediaQuery.of(context).size.width.truncate();
      final adaptiveSize = width > 0
          ? await AdSize.getCurrentOrientationAnchoredAdaptiveBannerAdSize(width)
          : null;
      final size = adaptiveSize ?? AdSize.banner;
      if (!mounted) return;

      final banner = BannerAd(
        adUnitId: AdService.bannerAdUnitId,
        request: const AdRequest(),
        size: size,
        listener: BannerAdListener(
          onAdLoaded: (ad) {
            if (!mounted) {
              ad.dispose();
              return;
            }
            setState(() {
              _bannerAd = ad as BannerAd;
              _isLoaded = true;
            });
          },
          onAdFailedToLoad: (ad, _) {
            ad.dispose();
            if (mounted) {
              setState(() {
                _bannerAd = null;
                _isLoaded = false;
              });
            }
          },
        ),
      );
      await banner.load();
    } catch (_) {
      // Fail silently if offline or SDK unavailable
    }
  }

  @override
  void dispose() {
    _bannerAd?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ad = _bannerAd;
    if (!_isLoaded || ad == null) return const SizedBox.shrink();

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
