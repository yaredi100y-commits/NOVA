import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../services/google_mobile_ads_service.dart';

/// Consent-gated banner using Google's official sample ad unit IDs only.
///
/// This widget is intentionally a development/test integration. Replace the
/// sample IDs only through a separately reviewed production configuration
/// after the publisher account, native App IDs, and consent setup are ready.
class NovaGoogleTestBanner extends StatelessWidget {
  const NovaGoogleTestBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final service = GoogleMobileAdsService.instance;

    if (!service.isEnabled) return const SizedBox.shrink();

    return FutureBuilder<bool>(
      future: service.prepare(),
      builder: (context, snapshot) {
        if (snapshot.data != true || !service.isInitialized) {
          return const SizedBox.shrink();
        }

        if (kIsWeb ||
            (defaultTargetPlatform != TargetPlatform.android &&
                defaultTargetPlatform != TargetPlatform.iOS)) {
          return const SizedBox.shrink();
        }

        return const _LoadedGoogleTestBanner();
      },
    );
  }
}

class _LoadedGoogleTestBanner extends StatefulWidget {
  const _LoadedGoogleTestBanner();

  @override
  State<_LoadedGoogleTestBanner> createState() =>
      _LoadedGoogleTestBannerState();
}

class _LoadedGoogleTestBannerState extends State<_LoadedGoogleTestBanner> {
  static const _androidTestBannerId =
      'ca-app-pub-3940256099942544/6300978111';
  static const _iosTestBannerId =
      'ca-app-pub-3940256099942544/2934735716';

  BannerAd? _banner;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    final adUnitId = defaultTargetPlatform == TargetPlatform.iOS
        ? _iosTestBannerId
        : _androidTestBannerId;

    final banner = BannerAd(
      adUnitId: adUnitId,
      size: AdSize.banner,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (ad) {
          if (!mounted) {
            ad.dispose();
            return;
          }
          setState(() => _loaded = true);
        },
        onAdFailedToLoad: (ad, error) {
          debugPrint(
            'NOVA Google test banner failed: ${error.code} '
            '${error.message}',
          );
          ad.dispose();
          if (mounted) setState(() => _loaded = false);
        },
      ),
    );

    _banner = banner;
    banner.load();
  }

  @override
  void dispose() {
    _banner?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final banner = _banner;
    if (!_loaded || banner == null) return const SizedBox.shrink();

    return SizedBox(
      width: banner.size.width.toDouble(),
      height: banner.size.height.toDouble(),
      child: AdWidget(ad: banner),
    );
  }
}
