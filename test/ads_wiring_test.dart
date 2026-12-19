import 'dart:io';

import 'package:pmpprep/core/ads/ad_config.dart';
import 'package:pmpprep/core/ads/ads_init.dart';
import 'package:flutter_test/flutter_test.dart';

/// The ads path is only real if the identifiers are, and the fleet has 49 apps
/// where the SDK never initialised and nothing failed. These tests fail when an
/// id is absent, is Google's test publisher, or is wired into one place and not
/// the others, and they drive the bootstrap through a refusal and a success.
void main() {
  group('identifiers: test fallback until the AdMob app exists', () {
    // Verified 2026-12-17: no AdMob app for pmpprep and API/MCP creation
    // is permission-denied, so formats run on Google test ids for the
    // owner test build. The store bundle gate refuses test ids; when the
    // real ids land in AdConfig this group must be flipped to isReal.
    test('every format has an id and ads are configured', () {
      for (final id in [
        AdConfig.appId,
        AdConfig.bannerUnitId,
        AdConfig.rewardedUnitId,
        AdConfig.interstitialUnitId,
        AdConfig.appOpenUnitId,
        AdConfig.nativeUnitId,
      ]) {
        expect(id, isNotEmpty);
      }
      expect(AdConfig.isConfigured, isTrue);
    });

    test('an absent, malformed or test id is not real', () {
      expect(AdConfig.isReal(''), isFalse);
      expect(
        AdConfig.isReal('ca-app-pub-3940256099942544/6300978111'),
        isFalse,
      );
      expect(AdConfig.isReal('not-an-id'), isFalse);
    });

    test('store bundle refuses a test application id', () {
      final gradle = File('android/app/build.gradle.kts').readAsStringSync();
      expect(gradle, contains('ADMOB_APP_ID_ANDROID'));
      expect(
        gradle,
        contains('bundleRelease'),
        reason: 'the gate must guard the store bundle',
      );
      expect(
        gradle,
        contains('3940256099942544'),
        reason: 'the gate must refuse the test publisher',
      );
      final manifest = File('android/app/src/main/AndroidManifest.xml')
          .readAsStringSync();
      expect(manifest, contains('com.google.android.gms.ads.APPLICATION_ID'));
      expect(manifest, contains(r'android:value="${admobAppId}"'));
    });

    test('native ads render the main asset in MediaView, labelled', () {
      final kt = File(
        'android/app/src/main/kotlin/com/roidnet/pmpprep/ListTileNativeAdFactory.kt',
      ).readAsStringSync();
      expect(kt, contains('MediaView'));
      expect(kt, contains('adView.mediaView = mediaView'));
      final swift = File('ios/Runner/AppDelegate.swift').readAsStringSync();
      expect(swift, contains('MediaView()'));
      expect(swift, contains('mediaContent'));
      final tile = File('lib/core/ads/native_ad_tile.dart').readAsStringSync();
      expect(tile, contains('NativeAd'));
    });
  });

  // ATT was removed fleet-wide: no AppTrackingTransparency, no prompt, no
  // NSUserTrackingUsageDescription. This test used to demand all three, so it went red
  // the moment they went; asserting the absence instead means a build that quietly
  // puts ATT back fails here rather than shipping a prompt nobody asked for.
  test('the ads SDK initialises without asking for tracking permission', () {
    final src = File('lib/core/ads/ads_init.dart').readAsStringSync();
    expect(src, isNot(contains('AppTrackingTransparency')));
    expect(
      src,
      isNot(contains('requestTrackingAuthorization')),
      reason: 'no ATT prompt: ads are non-personalised and no tracking is asked for',
    );
    final plist = File('ios/Runner/Info.plist').readAsStringSync();
    expect(plist, contains('SKAdNetworkItems'));
    expect(
      plist,
      contains('cstr6suwn9.skadnetwork'),
      reason: 'Google SKAdNetwork id present',
    );
    expect(
      plist,
      isNot(contains('NSUserTrackingUsageDescription')),
      reason:
          'a usage description with no prompt behind it is a review liability',
    );
  });

  group('the bootstrap refuses instead of erroring', () {
    setUp(() {
      AdsInit.adsReady.value = false;
      AdsInit.error = null;
    });

    test(
      'an unconfigured build turns ads off and never touches the SDK',
      () async {
        var asked = false;
        var initialised = false;
        final state = await AdsInit.start(
          configured: false,
          askConsent: () async {
            asked = true;
            return true;
          },
          initialize: () async {
            initialised = true;
          },
        );
        expect(state, AdsState.unconfigured);
        expect(asked, isFalse);
        expect(initialised, isFalse);
        expect(AdsInit.adsReady.value, isFalse);
      },
    );

    test('an initialize that fails leaves ads off and records why', () async {
      final state = await AdsInit.start(
        configured: true,
        askConsent: () async => true,
        initialize: () async => throw StateError('Missing application ID'),
      );
      expect(state, AdsState.initFailed);
      expect(AdsInit.adsReady.value, isFalse);
      expect(AdsInit.error, contains('Missing application ID'));
      expect(AdsInit.logLine, contains('initFailed'));
    });

    test('consent refused keeps ads off', () async {
      final state = await AdsInit.start(
        configured: true,
        askConsent: () async => false,
        initialize: () async {},
      );
      expect(state, AdsState.consentDenied);
      expect(AdsInit.adsReady.value, isFalse);
    });

    test(
      'a consent call that throws and holds no stored consent keeps ads off',
      () async {
        final state = await AdsInit.start(
          configured: true,
          askConsent: () async => throw StateError('no network'),
          canRequestAds: () async => false,
          initialize: () async {},
        );
        expect(state, AdsState.consentDenied);
        expect(AdsInit.error, contains('no network'));
        expect(AdsInit.adsReady.value, isFalse);
      },
    );

    test(
      'a consent update that errors still serves when the SDK holds consent',
      () async {
        var initialised = false;
        final state = await AdsInit.start(
          configured: true,
          askConsent: () async => throw StateError('consent 3: timeout'),
          canRequestAds: () async => true,
          initialize: () async {
            initialised = true;
          },
        );
        expect(
          state,
          AdsState.ready,
          reason:
              'Google says to check canRequestAds() when consent gathering '
              'errors, not to assume no consent',
        );
        expect(initialised, isTrue);
        expect(AdsInit.adsReady.value, isTrue);
        expect(AdsInit.error, contains('consent 3'));
      },
    );

    test('banner sits above the bottom navigation bar, never under it', () {
      final app = File('lib/app.dart').readAsStringSync();
      final banner = app.indexOf('const BannerAdBar()');
      final nav = app.indexOf('NavigationBar(');
      expect(banner, greaterThan(0), reason: 'banner is placed in the shell');
      expect(
        banner,
        lessThan(nav),
        reason:
            'banner must come before (above) the NavigationBar in '
            'the bottomNavigationBar column',
      );
      expect(app.contains('bottomNavigationBar: Column('), isTrue);
    });

    test('interstitial and app-open are shown, not just wired', () {
      final fs = File('lib/core/ads/fullscreen_ads.dart').readAsStringSync();
      expect(fs, contains('InterstitialAd.load'));
      expect(fs, contains('AppOpenAd.load'));
      expect(fs, contains('AdConfig.interstitialUnitId'));
      expect(fs, contains('AdConfig.appOpenUnitId'));
      final results = File('lib/features/quiz/results_page.dart')
          .readAsStringSync();
      expect(
        results,
        contains('maybeShowInterstitial'),
        reason: 'interstitial needs a natural-break trigger',
      );
      final main = File('lib/main.dart').readAsStringSync();
      expect(main, contains('FullScreenAds.start()'));
    });

    test('telegram apk filename identifies app and version', () {
      final wf = File('.github/workflows/release_proof.yml').readAsStringSync();
      expect(wf, contains('SEND_PATH='));
      expect(wf, contains('pmpprep-v'));
    });

    test('consent then a successful initialize turns ads on', () async {
      final state = await AdsInit.start(
        configured: true,
        askConsent: () async => true,
        initialize: () async {},
      );
      expect(state, AdsState.ready);
      expect(AdsInit.adsReady.value, isTrue);
      expect(AdsInit.logLine, 'AdsInit: ready');
    });
  });
}
