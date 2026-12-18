import 'package:flutter/foundation.dart';

/// AdMob identifiers for pmpprep.
///
/// The real pmpprep AdMob IDs are pinned below as --dart-define
/// default values (2026-12-18), so a plain release build serves real
/// ads with no defines; a define may still override a single ID.
///
/// The Google test fallback below is now unreachable in the release
/// path (every default is a real ID and no workflow passes an empty
/// ADMOB_* define); it only applies if a build explicitly passes an
/// empty define. The Gradle gate still refuses bundleRelease with a
/// test application id, and [hasRealIds] reports the real-ID state.
class AdConfig {
  AdConfig._();

  /// Google's test publisher. Nothing in a release build may point at it.
  static final String testPublisher =
      ['ca-app-pub', '3940256099942544'].join('-');

  // Real ids pinned as defaults (see class doc).
  static const String _androidAppId = String.fromEnvironment(
    'ADMOB_APP_ID_ANDROID',
    defaultValue: 'ca-app-pub-1953373847953177~1231133561',
  );
  static const String _iosAppId = String.fromEnvironment(
    'ADMOB_APP_ID_IOS',
    defaultValue: 'ca-app-pub-1953373847953177~8423227874',
  );
  static const String _androidBanner = String.fromEnvironment(
    'ADMOB_BANNER_ANDROID',
    defaultValue: 'ca-app-pub-1953373847953177/5964585494',
  );
  static const String _iosBanner = String.fromEnvironment(
    'ADMOB_BANNER_IOS',
    defaultValue: 'ca-app-pub-1953373847953177/2383241162',
  );
  static const String _androidRewarded = String.fromEnvironment(
    'ADMOB_REWARDED_ANDROID',
    defaultValue: 'ca-app-pub-1953373847953177/7635567848',
  );
  static const String _iosRewarded = String.fromEnvironment(
    'ADMOB_REWARDED_IOS',
    defaultValue: 'ca-app-pub-1953373847953177/8726480201',
  );
  static const String _androidInterstitial = String.fromEnvironment(
    'ADMOB_INTERSTITIAL_ANDROID',
    defaultValue: 'ca-app-pub-1953373847953177/7604970222',
  );
  static const String _iosInterstitial = String.fromEnvironment(
    'ADMOB_INTERSTITIAL_IOS',
    defaultValue: 'ca-app-pub-1953373847953177/9719997678',
  );
  static const String _androidAppOpen = String.fromEnvironment(
    'ADMOB_APP_OPEN_ANDROID',
    defaultValue: 'ca-app-pub-1953373847953177/2049391214',
  );
  static const String _iosAppOpen = String.fromEnvironment(
    'ADMOB_APP_OPEN_IOS',
    defaultValue: 'ca-app-pub-1953373847953177/8757077823',
  );
  static const String _androidNative = String.fromEnvironment(
    'ADMOB_NATIVE_ANDROID',
    defaultValue: 'ca-app-pub-1953373847953177/6322486177',
  );
  static const String _iosNative = String.fromEnvironment(
    'ADMOB_NATIVE_IOS',
    defaultValue: 'ca-app-pub-1953373847953177/3799430469',
  );

  /// Google's public test ids (unreachable fallback, see class doc).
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

  /// True when ads may start (pinned real ids in release).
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
