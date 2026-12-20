import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Debug-only: a launch intent can pre-seed the app so an emulator run starts
/// on a real screen instead of the onboarding. Release builds never call this,
/// and the platform channel is absent outside the app, so the guard plus the
/// catch is enough.

/// Route a debug screenshot run should open once it is past onboarding.
/// Null in every normal launch, and null in release builds even if something
/// managed to set the backing field: the getter is the only way to read it.
String? _shotRoute;

/// True when this launch carried the screenshot extras. Debug builds only: a
/// store frame may not carry an ad, and an emulator has no store to fill one.
bool _shotActive = false;
bool get debugShotActive => kDebugMode && _shotActive;
String? get debugShotRoute => kDebugMode ? _shotRoute : null;

/// True when this launch is a debug screenshot run that opens the paywall, so
/// the paywall can show placeholder plan cards without a store.
bool _shotDemoPaywall = false;
bool get debugShotDemoPaywall => kDebugMode && _shotDemoPaywall;

/// The only writer for the two values above: the launch extras set them, and
/// the first-run gate clears the route once it has followed it. Clearing the
/// route must not clear the paywall flag, or the paywall loses its placeholder
/// cards the moment it opens.
void setShotRoute(String? route) {
  _shotRoute = route;
  _shotDemoPaywall = route == '/paywall';
}

void clearShotRoute() {
  _shotRoute = null;
}
Future<void> applyShotExtras(SharedPreferences prefs) async {
  if (!kDebugMode) return;
  try {
    const channel = MethodChannel('roidnet/launch');
    final extras = await channel.invokeMapMethod<String, Object?>('extras');
    if (extras == null || extras['shot'] != true) return;
    _shotActive = true;
    final locale = (extras['shot_locale'] as String?) ?? 'en';
    setShotRoute(extras['shot_route'] as String?);
    // Merge into any progress already on the device instead of replacing it.
    // A screenshot run seeds a returning user before launch - answers, a daily
    // history, a finished mock - and overwriting the document here threw all of
    // that away, so every frame showed a first-run state: 0 of 2000 answered,
    // 0% readiness, a 0-day streak. The launch extras own only these keys.
    final existing = <String, Object?>{};
    final raw = prefs.getString('progress_v1');
    if (raw != null) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) existing.addAll(decoded.cast<String, Object?>());
      } on FormatException {
        // A corrupt document is replaced, which is what this did before.
      }
    }
    existing.addAll({
      'onboarded': true,
      'disclaimerAccepted': true,
      'welcomeShown': true,
      'firstPaywallShown': true,
      'themeCode': (extras['shot_theme'] as String?) ?? 'dark',
      'localeCode': locale,
      'dailyGoal': 20,
    });
    await prefs.setString('progress_v1', jsonEncode(existing));
  } on Exception {
    // No host channel (tests, release): nothing to seed.
  }
}
