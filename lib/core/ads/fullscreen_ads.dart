import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'ad_config.dart';
import 'ads_init.dart';

/// Interstitial and app-open ads: preloaded once the SDK is ready, shown
/// only at natural breaks, never to a subscriber, and never in a way that
/// can block or crash the app. Every failure is a log line and a retry
/// with backoff; free content never waits on an ad.
///
/// Rules (RoidNet ads reference):
/// - App-open: cold start (once past onboarding) and warm resume after a
///   real background stay; 4-hour expiry; 30s cooldown after any other
///   fullscreen ad closes.
/// - Interstitial: natural transition only (leaving a results screen),
///   at most once every 3 minutes, never in the first minute of a run.
/// - One fullscreen ad at a time, across all formats: [noteFullscreen]
///   is also called by the rewarded path.
class FullScreenAds with WidgetsBindingObserver {
  FullScreenAds._();
  static final FullScreenAds instance = FullScreenAds._();

  /// Set from the billing state; a subscriber loads and sees nothing.
  static bool premium = false;

  /// True only when the app is past onboarding/disclaimer and on a main
  /// tab, so an app-open ad never lands on onboarding or the paywall.
  static bool Function() canShowAppOpen = () => false;

  static bool _started = false;
  static bool _showing = false;
  static DateTime? _lastDismissed;
  static DateTime? _lastInterstitialShown;
  static DateTime _runStart = DateTime.now(); // set in start(); a lazy static final would initialise at first interstitial check

  InterstitialAd? _interstitial;
  AppOpenAd? _appOpen;
  DateTime? _appOpenLoadedAt;
  bool _loadingInterstitial = false;
  bool _loadingAppOpen = false;
  int _interstitialBackoffSec = 2;
  int _appOpenBackoffSec = 2;
  DateTime? _backgroundedAt;
  bool _coldStartShown = false;

  static bool get _eligible =>
      !kIsWeb && AdConfig.isConfigured && AdsInit.adsReady.value && !premium;

  /// Called by the rewarded path so formats never stack and the app-open
  /// cooldown runs from any fullscreen dismissal.
  static void noteFullscreen({required bool showing}) {
    _showing = showing;
    if (!showing) _lastDismissed = DateTime.now();
  }

  static bool get _cooldownOver =>
      _lastDismissed == null ||
      DateTime.now().difference(_lastDismissed!) > const Duration(seconds: 30);

  /// Starts preloading and the resume listener. Safe to call repeatedly;
  /// waits for consent/SDK readiness instead of racing it.
  static void start() {
    if (_started || kIsWeb || !AdConfig.isConfigured) return;
    _started = true;
    _runStart = DateTime.now();
    WidgetsBinding.instance.addObserver(instance);
    AdsInit.whenReady().then((_) {
      instance._loadInterstitial();
      instance._loadAppOpen();
      // Cold start: give the first screen a moment to settle, then show
      // once if the user is already past the first-run gate.
      Future.delayed(const Duration(seconds: 4), instance._maybeColdStart);
    });
  }

  void _maybeColdStart() {
    if (_coldStartShown) return;
    _coldStartShown = true;
    _showAppOpen('cold');
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _backgroundedAt = DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      final away = _backgroundedAt == null
          ? null
          : DateTime.now().difference(_backgroundedAt!);
      _backgroundedAt = null;
      // Only a real absence earns an app-open ad; a permission sheet or a
      // quick switch away and back must not.
      if (away != null && away > const Duration(seconds: 15)) {
        _showAppOpen('resume');
      }
    }
  }

  AdRequest get _request => AdRequest(nonPersonalizedAds: true);

  void _loadInterstitial() {
    if (!_eligible || _interstitial != null || _loadingInterstitial) return;
    _loadingInterstitial = true;
    try {
      InterstitialAd.load(
        adUnitId: AdConfig.interstitialUnitId,
        request: _request,
        adLoadCallback: InterstitialAdLoadCallback(
          onAdLoaded: (ad) {
            _interstitial = ad;
            _loadingInterstitial = false;
            _interstitialBackoffSec = 2;
            debugPrint('${AdsInit.logTag}: interstitial loaded');
          },
          onAdFailedToLoad: (error) {
            _loadingInterstitial = false;
            debugPrint(
              '${AdsInit.logTag}: interstitial load failed ${error.code} ${error.message}',
            );
            final wait = _interstitialBackoffSec;
            _interstitialBackoffSec = (_interstitialBackoffSec * 2).clamp(
              2,
              64,
            );
            Future.delayed(Duration(seconds: wait), _loadInterstitial);
          },
        ),
      );
    } catch (e) {
      _loadingInterstitial = false;
      debugPrint('${AdsInit.logTag}: interstitial load threw $e');
    }
  }

  void _loadAppOpen() {
    if (!_eligible || _appOpen != null || _loadingAppOpen) return;
    _loadingAppOpen = true;
    try {
      AppOpenAd.load(
        adUnitId: AdConfig.appOpenUnitId,
        request: _request,
        adLoadCallback: AppOpenAdLoadCallback(
          onAdLoaded: (ad) {
            _appOpen = ad;
            _appOpenLoadedAt = DateTime.now();
            _loadingAppOpen = false;
            _appOpenBackoffSec = 2;
            debugPrint('${AdsInit.logTag}: appopen loaded');
          },
          onAdFailedToLoad: (error) {
            _loadingAppOpen = false;
            debugPrint(
              '${AdsInit.logTag}: appopen load failed ${error.code} ${error.message}',
            );
            final wait = _appOpenBackoffSec;
            _appOpenBackoffSec = (_appOpenBackoffSec * 2).clamp(2, 64);
            Future.delayed(Duration(seconds: wait), _loadAppOpen);
          },
        ),
      );
    } catch (e) {
      _loadingAppOpen = false;
      debugPrint('${AdsInit.logTag}: appopen load threw $e');
    }
  }

  /// Shows the interstitial if every rule allows it. [force] exists only
  /// for the debug ad-proof run; release callers never pass it.
  static void maybeShowInterstitial({bool force = false}) {
    final self = instance;
    if (!_eligible || _showing || !_cooldownOver) {
      debugPrint('${AdsInit.logTag}: interstitial skipped (gate)');
      return;
    }
    if (!force) {
      if (DateTime.now().difference(_runStart) < const Duration(seconds: 60)) {
        debugPrint('${AdsInit.logTag}: interstitial skipped (first minute)');
        return;
      }
      if (_lastInterstitialShown != null &&
          DateTime.now().difference(_lastInterstitialShown!) <
              const Duration(minutes: 3)) {
        debugPrint('${AdsInit.logTag}: interstitial skipped (frequency cap)');
        return;
      }
    }
    final ad = self._interstitial;
    if (ad == null) {
      debugPrint('${AdsInit.logTag}: interstitial skipped (not loaded)');
      self._loadInterstitial();
      return;
    }
    self._interstitial = null;
    _showing = true;
    _lastInterstitialShown = DateTime.now();
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdShowedFullScreenContent: (_) =>
          debugPrint('${AdsInit.logTag}: interstitial shown'),
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        noteFullscreen(showing: false);
        debugPrint('${AdsInit.logTag}: interstitial dismissed');
        self._loadInterstitial();
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        debugPrint(
          '${AdsInit.logTag}: interstitial show failed ${error.code} ${error.message}',
        );
        ad.dispose();
        noteFullscreen(showing: false);
        self._loadInterstitial();
      },
    );
    ad.show();
  }

  /// Debug ad-proof entry: show the app-open ad now if one is loaded.
  static void debugShowAppOpen() => instance._showAppOpen('debug', force: true);

  void _showAppOpen(String why, {bool force = false}) {
    if (!_eligible || _showing || !_cooldownOver) {
      debugPrint('${AdsInit.logTag}: appopen skipped ($why gate)');
      return;
    }
    if (!force && !canShowAppOpen()) {
      debugPrint('${AdsInit.logTag}: appopen skipped ($why not on main tab)');
      return;
    }
    final ad = _appOpen;
    if (ad == null) {
      debugPrint('${AdsInit.logTag}: appopen skipped ($why not loaded)');
      _loadAppOpen();
      return;
    }
    if (_appOpenLoadedAt != null &&
        DateTime.now().difference(_appOpenLoadedAt!) >
            const Duration(hours: 4)) {
      ad.dispose();
      _appOpen = null;
      debugPrint('${AdsInit.logTag}: appopen expired, reloading');
      _loadAppOpen();
      return;
    }
    _appOpen = null;
    _showing = true;
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdShowedFullScreenContent: (_) =>
          debugPrint('${AdsInit.logTag}: appopen shown ($why)'),
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        noteFullscreen(showing: false);
        debugPrint('${AdsInit.logTag}: appopen dismissed');
        _loadAppOpen();
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        debugPrint(
          '${AdsInit.logTag}: appopen show failed ${error.code} ${error.message}',
        );
        ad.dispose();
        noteFullscreen(showing: false);
        _loadAppOpen();
      },
    );
    ad.show();
  }
}
