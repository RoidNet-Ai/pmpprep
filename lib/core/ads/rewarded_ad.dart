import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'ad_config.dart';
import 'ads_init.dart';
import 'fullscreen_ads.dart';

/// Shows one rewarded ad and resolves true only when the reward was
/// earned. Never throws: no consent, no fill, no network or a dismissed
/// ad all resolve false, and nothing is unlocked.
typedef RewardedAdRunner = Future<bool> Function();

/// Overridden with a fake in tests so the unlock path can run without
/// the ads SDK.
final rewardedAdRunnerProvider = Provider<RewardedAdRunner>(
  (ref) => RewardedAds.show,
);

class RewardedAds {
  RewardedAds._();

  static Future<bool> show() async {
    if (kIsWeb || !AdConfig.isConfigured) return false;
    if (!AdsInit.adsReady.value) {
      // Consent/ATT/init may still be running at first tap; give it a
      // short window, then fail closed rather than hanging the sheet.
      try {
        await AdsInit.whenReady().timeout(const Duration(seconds: 10));
      } catch (_) {
        return false;
      }
      if (!AdsInit.adsReady.value) return false;
    }
    final done = Completer<bool>();
    var earned = false;
    void finish(bool value) {
      if (!done.isCompleted) done.complete(value);
    }

    try {
      await RewardedAd.load(
        adUnitId: AdConfig.rewardedUnitId,
        request: AdRequest(nonPersonalizedAds: true),
        rewardedAdLoadCallback: RewardedAdLoadCallback(
          onAdLoaded: (ad) {
            debugPrint('${AdsInit.logTag}: rewarded loaded');
            FullScreenAds.noteFullscreen(showing: true);
            ad.fullScreenContentCallback = FullScreenContentCallback(
              onAdShowedFullScreenContent: (_) =>
                  debugPrint('${AdsInit.logTag}: rewarded shown'),
              onAdDismissedFullScreenContent: (ad) {
                ad.dispose();
                FullScreenAds.noteFullscreen(showing: false);
                debugPrint(
                  '${AdsInit.logTag}: rewarded dismissed earned=$earned',
                );
                finish(earned);
              },
              onAdFailedToShowFullScreenContent: (ad, error) {
                debugPrint(
                  '${AdsInit.logTag}: rewarded show failed ${error.code} ${error.message}',
                );
                ad.dispose();
                FullScreenAds.noteFullscreen(showing: false);
                finish(false);
              },
            );
            ad.show(
              onUserEarnedReward: (_, _) {
                earned = true;
                debugPrint('${AdsInit.logTag}: rewarded earned');
              },
            );
          },
          onAdFailedToLoad: (error) {
            debugPrint(
              '${AdsInit.logTag}: rewarded load failed ${error.code} ${error.message}',
            );
            finish(false);
          },
        ),
      );
    } catch (e) {
      debugPrint('${AdsInit.logTag}: rewarded threw $e');
      finish(false);
    }
    return done.future;
  }
}
