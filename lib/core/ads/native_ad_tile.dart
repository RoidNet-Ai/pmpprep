import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:material_ui/material_ui.dart';

import '../billing/billing.dart';
import 'ad_config.dart';
import 'ads_init.dart';

/// A native ad in a list, rendered by the app's own platform factory
/// ('listTile': Android ListTileNativeAdFactory with a real MediaView,
/// iOS ListTileNativeAdFactory with a real MediaView) and labelled as an
/// ad by the factory layout itself. Collapses to nothing until an ad has
/// actually loaded, and never shows to a subscriber.
class NativeAdTile extends ConsumerStatefulWidget {
  const NativeAdTile({super.key});

  @override
  ConsumerState<NativeAdTile> createState() => _NativeAdTileState();
}

class _NativeAdTileState extends ConsumerState<NativeAdTile> {
  NativeAd? _ad;
  bool _loaded = false;
  bool _requested = false;
  int _retries = 0;

  void _load() {
    if (_requested || !mounted || kIsWeb) return;
    _requested = true;
    final ad = NativeAd(
      adUnitId: AdConfig.nativeUnitId,
      factoryId: 'listTile',
      request: AdRequest(nonPersonalizedAds: true),
      listener: NativeAdListener(
        onAdLoaded: (_) {
          debugPrint('${AdsInit.logTag}: native loaded');
          if (mounted) setState(() => _loaded = true);
        },
        onAdImpression: (_) {
          debugPrint('${AdsInit.logTag}: native shown');
        },
        onAdFailedToLoad: (ad, error) {
          debugPrint(
            '${AdsInit.logTag}: native ${error.code} ${error.message}',
          );
          ad.dispose();
          if (mounted && _retries < 20) {
            _retries++;
            _requested = false;
            Future.delayed(
              Duration(seconds: _retries >= 6 ? 60 : 10 * _retries),
              () {
                if (mounted) _load();
              },
            );
          }
        },
      ),
    );
    _ad = ad;
    debugPrint('${AdsInit.logTag}: native requesting ${AdConfig.nativeUnitId}');
    ad.load();
  }

  @override
  void initState() {
    super.initState();
    AdsInit.whenReady().then((_) {
      if (mounted) _load();
    });
  }

  @override
  void dispose() {
    _ad?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (ref.watch(billingProvider).pro) return const SizedBox.shrink();
    final ad = _ad;
    if (!_loaded || ad == null) return const SizedBox.shrink();
    return Card(
      clipBehavior: Clip.antiAlias,
      child: SizedBox(height: 300, child: AdWidget(ad: ad)),
    );
  }
}
