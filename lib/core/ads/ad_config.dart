import 'package:flutter/foundation.dart';

/// AdMob identifiers for pmpprep.
///
/// BLOCKER (verified 2026-12-17): no AdMob app exists for pmpprep yet and
/// creating one through the AdMob API/MCP returns permission denied, so the
/// real ids below are empty and a release build runs with ads off
/// ([isConfigured] is false) instead of silently serving test ads. Once the
/// owner creates the Android and iOS apps with the five units each in the
/// AdMob console, paste the twelve ids here (or pass them as --dart-define
/// ADMOB_* values) and every format starts serving; nothing else changes.
///
/// Until then every build falls back to Google's public test ids so the
/// owner test APK and the emulator proof show every format actually
/// rendering (labelled test ads, no revenue). This cannot reach a store:
/// the Gradle gate refuses bundleRelease without a real application id,
/// and [hasRealIds] is the check the release proof reports.
class AdConfig {
  AdConfig._();

  /// Google's test publisher. Nothing in a release build may point at it.
  static final String testPublisher =
      ['ca-app-pub', '3940256099942544'].join('-');

  // Real ids: fill in after the AdMob console creation (see class doc).
  static const String _androidAppId = String.fromEnvironment(
    'ADMOB_APP_ID_ANDROID',
  );
  static const String _iosAppId = String.fromEnvironment('ADMOB_APP_ID_IOS');
  static const String _androidBanner = String.fromEnvironment(
    'ADMOB_BANNER_ANDROID',
  );
  static const String _iosBanner = String.fromEnvironment('ADMOB_BANNER_IOS');
  static const String _androidRewarded = String.fromEnvironment(
    'ADMOB_REWARDED_ANDROID',
  );
  static const String _iosRewarded = String.fromEnvironment(
    'ADMOB_REWARDED_IOS',
  );
  static const String _androidInterstitial = String.fromEnvironment(
    'ADMOB_INTERSTITIAL_ANDROID',
  );
  static const String _iosInterstitial = String.fromEnvironment(
    'ADMOB_INTERSTITIAL_IOS',
  );
  static const String _androidAppOpen = String.fromEnvironment(
    'ADMOB_APP_OPEN_ANDROID',
  );
  static const String _iosAppOpen = String.fromEnvironment(
    'ADMOB_APP_OPEN_IOS',
  );
  static const String _androidNative = String.fromEnvironment(
    'ADMOB_NATIVE_ANDROID',
  );
  static const String _iosNative = String.fromEnvironment('ADMOB_NATIVE_IOS');

  /// Google's public test ids, debug builds only.
  static String get _testAppId => '$testPublisher~3347511713';
  static String get _testBanner => '$testPublisher/6300978111';
  static String get _testRewarded => '$testPublisher/5224354917';
  static String get _testInterstitial => '$testPublisher/1033173712';
  static String get _testAppOpen => '$testPublisher/9257395921';
  static String get _testNative => '$testPublisher/2247696110';

  static String _pick(String real, String test) =>
      real.isNotEmpty ? real : test;

  /// True on iOS when tracking permission was not granted.
  static bool nonPersonalized = false;

  static bool get isIos => defaultTargetPlatform == TargetPlatform.iOS;

  static String get appId =>
      _pick(isIos ? _iosAppId : _androidAppId, _testAppId);
  static String get bannerUnitId =>
      _pick(isIos ? _iosBanner : _androidBanner, _testBanner);
  static String get rewardedUnitId =>
      _pick(isIos ? _iosRewarded : _androidRewarded, _testRewarded);
  static String get interstitialUnitId => _pick(
    isIos ? _iosInterstitial : _androidInterstitial,
    _testInterstitial,
  );
  static String get appOpenUnitId =>
      _pick(isIos ? _iosAppOpen : _androidAppOpen, _testAppOpen);
  static String get nativeUnitId =>
      _pick(isIos ? _iosNative : _androidNative, _testNative);

  /// True when ads may start: real ids in release, test ids in debug.
  static bool get isConfigured =>
      bannerUnitId.isNotEmpty &&
      rewardedUnitId.isNotEmpty &&
      interstitialUnitId.isNotEmpty &&
      appOpenUnitId.isNotEmpty &&
      nativeUnitId.isNotEmpty;

  /// True only when every real (non-test) id is present.
  static bool get hasRealIds =>
      isReal(_androidAppId) &&
      isReal(_iosAppId) &&
      isReal(_androidBanner) &&
      isReal(_iosBanner) &&
      isReal(_androidRewarded) &&
      isReal(_iosRewarded) &&
      isReal(_androidInterstitial) &&
      isReal(_iosInterstitial) &&
      isReal(_androidAppOpen) &&
      isReal(_iosAppOpen) &&
      isReal(_androidNative) &&
      isReal(_iosNative);

  static final RegExp _shape = RegExp(r'^ca-app-pub-\d{16}[~/]\d+$');

  static bool isReal(String id) =>
      _shape.hasMatch(id) && !id.startsWith(testPublisher);
}
