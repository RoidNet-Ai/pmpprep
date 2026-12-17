import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/semantics.dart';
import 'package:in_app_review/in_app_review.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/ads/ads_init.dart';
import 'core/ads/fullscreen_ads.dart';
import 'core/ads/rewarded_ad.dart';
import 'core/config/app_config.dart';
import 'core/debug/shot_mode.dart';
import 'core/reminders/reminders.dart';
import 'core/state/app_state.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Accessibility tree always on: screen readers and device-proof
  // automation read the same labels a user sees.
  SemanticsBinding.instance.ensureSemantics();
  final prefs = await SharedPreferences.getInstance();
  // Debug-only: an emulator run can shorten the exam clock through the seeded
  // preferences, so the countdown and the auto-submit are provable on a device
  // without sitting the full paper. A release build never sets this.
  if (kDebugMode) {
    AppConfig.debugExamClockSec = prefs.getInt('debug_exam_clock_sec');
  }

  // Debug builds can be launched with intent extras for emulator screenshots.
  await applyShotExtras(prefs);

  // Smart review prompt: on the 2nd open, 3 seconds after launch.
  final opens = (prefs.getInt('open_count') ?? 0) + 1;
  await prefs.setInt('open_count', opens);
  if (opens == 2) {
    Future.delayed(const Duration(seconds: 3), () async {
      try {
        final r = InAppReview.instance;
        if (await r.isAvailable()) await r.requestReview();
      } catch (_) {
        // Review prompt is best-effort only.
      }
    });
  }

  // Re-apply the opt-in study reminder (follows time-zone changes). Best effort.
  try {
    await Reminders.refresh(prefs);
  } catch (_) {}

  // Consent and the ads SDK run beside the first frame, never in front of it.
  // start() awaits every step and does not throw: a build that cannot
  // initialise ads runs with them off instead of taking the app down.
  if (AppConfig.adsEnabled) {
    unawaited(AdsInit.start());
    FullScreenAds.start();
  }

  // Debug-only ad proof: an emulator run seeds flutter.debug_ad_test with
  // interstitial|appopen|rewarded and the chosen format is shown once the
  // SDK is ready, so a device run can prove each unit loads and draws.
  // A release build never reads this key.
  if (kDebugMode) {
    final adTest = prefs.getString('debug_ad_test');
    if (adTest != null) {
      AdsInit.whenReady().then((_) async {
        await Future.delayed(const Duration(seconds: 6));
        switch (adTest) {
          case 'interstitial':
            // The preload may still be in flight; retry until it shows.
            for (var i = 0; i < 12; i++) {
              FullScreenAds.maybeShowInterstitial(force: true);
              await Future.delayed(const Duration(seconds: 5));
            }
          case 'appopen':
            for (var i = 0; i < 12; i++) {
              FullScreenAds.debugShowAppOpen();
              await Future.delayed(const Duration(seconds: 5));
            }
          case 'rewarded':
            final earned = await RewardedAds.show();
            debugPrint('AdsInit: debug rewarded earned=$earned');
        }
      });
    }
  }

  runApp(ProviderScope(
    overrides: [prefsProvider.overrideWithValue(prefs)],
    child: const CdlPrepApp(),
  ));
}
