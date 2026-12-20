import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:material_ui/material_ui.dart';

import '../billing/billing.dart';
import '../debug/shot_mode.dart';
import 'ad_config.dart';
import 'ads_init.dart';

/// The app's banner, directly above the bottom navigation bar.
///
/// It collapses to nothing until an ad has actually loaded, so a build with
/// ads off, no consent, no fill or no network leaves no empty box behind. Only
/// the Banner placement is used.
class BannerAdBar extends ConsumerStatefulWidget {
  const BannerAdBar({super.key});

  @override
  ConsumerState<BannerAdBar> createState() => _BannerAdBarState();
}

class _BannerAdBarState extends ConsumerState<BannerAdBar> {
  BannerAd? _ad;
  bool _loaded = false;
  bool _requested = false;
  int _retries = 0;

  Future<void> _load() async {
    if (_requested || !mounted || kIsWeb) return;
    // A screenshot run draws no ad: a store frame with a Test Ad banner in it is
    // not a picture of the app a person installs.
    if (debugShotActive) return;
    _requested = true;
    try {
      // A fixed 320x50 banner, not an anchored adaptive one. The adaptive size
      // comes from a platform call made before the request, and a device run that
      // drew no ad also logged nothing at all after ready: exactly what a call
      // that hangs or throws there looks like from the outside. A fixed size has
      // nothing to hang on.
      const chosen = AdSize.banner;
      final ad = BannerAd(
        adUnitId: AdConfig.bannerUnitId,
        size: chosen,
        request: AdRequest(nonPersonalizedAds: true),
        listener: BannerAdListener(
          onAdLoaded: (_) {
            debugPrint(
              '${AdsInit.logTag}: banner loaded ${_ad?.size.width}x${_ad?.size.height}',
            );
            if (mounted) setState(() => _loaded = true);
          },
          onAdFailedToLoad: (ad, error) {
            debugPrint(
              '${AdsInit.logTag}: banner ${error.code} ${error.message}',
            );
            ad.dispose();
            // No-fill is transient: retry a few times instead of leaving
            // the session bannerless (emulator proof hit exactly this).
            if (mounted && _retries < 20) {
              _retries++;
              _requested = false;
              Future.delayed(
                  Duration(seconds: _retries >= 6 ? 60 : 10 * _retries), () {
                if (mounted) _load();
              });
            }
          },
        ),
      );
      _ad = ad;
      debugPrint(
        '${AdsInit.logTag}: banner requesting ${AdConfig.bannerUnitId}',
      );
      await ad.load();
    } catch (e) {
      debugPrint('${AdsInit.logTag}: banner load threw $e');
    }
  }

  @override
  void dispose() {
    _ad?.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    // Awaited, not listened for: the device run showed the flag going true
    // while the banner sat at nothing, so the banner waits on a Future.
    AdsInit.whenReady().then((_) {
      if (mounted) _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    // A subscriber never sees the banner.
    if (ref.watch(billingProvider).pro) return const SizedBox.shrink();
    final ad = _ad;
    if (!_loaded || ad == null) return const SizedBox.shrink();
    // Sits directly above the bottom navigation bar (see _Shell in
    // app.dart), which owns the bottom safe-area inset; the banner only
    // centres itself on the bar's surface colour.
    return Container(
      color: Theme.of(context).colorScheme.surface,
      alignment: Alignment.center,
      height: ad.size.height.toDouble(),
      child: SizedBox(
        width: ad.size.width.toDouble(),
        height: ad.size.height.toDouble(),
        child: AdWidget(ad: ad),
      ),
    );
  }
}
