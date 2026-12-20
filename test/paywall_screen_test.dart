// The purchase screen has to be reachable and show real plan cards even on a
// device with no store: the emulator screenshot run opens it through the debug
// shot route, and that path is what these tests cover.
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pmpprep/app.dart';
import 'package:pmpprep/core/debug/shot_mode.dart';
import 'package:pmpprep/core/billing/billing.dart';
import 'package:pmpprep/core/state/app_state.dart';

import 'support/fake_store.dart';

Future<void> _boot(WidgetTester tester, String locale) async {
  // The default test surface is 800x600, which puts the paywall's button and
  // terms below the fold; a lazy ListView never builds them there. Use a phone.
  tester.view.physicalSize = const Size(900, 3600);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({
    'progress_v1': jsonEncode({
      'onboarded': true,
      'disclaimerAccepted': true,
      'welcomeShown': true,
      'firstPaywallShown': true,
      'localeCode': locale,
    }),
  });
  final prefs = await SharedPreferences.getInstance();
  setShotRoute('/paywall');
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        prefsProvider.overrideWithValue(prefs),
        storeGatewayProvider.overrideWithValue(const FakeStore()),
      ],
      child: const CdlPrepApp(),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  tearDown(() {
    setShotRoute(null);
  });

  testWidgets('shot route opens the paywall with plan cards', (tester) async {
    await _boot(tester, 'en');
    expect(find.text('Weekly'), findsOneWidget);
    expect(find.text('Yearly'), findsOneWidget);
    expect(find.text('Lifetime'), findsOneWidget);
    expect(find.text('Continue'), findsOneWidget);
    expect(
      find.text('\$59.99'),
      findsOneWidget,
      reason: 'yearly card shows a price',
    );
    expect(
      find.text(
        'Plans could not be loaded. Check your connection and try again.',
      ),
      findsNothing,
      reason: 'the empty state must not show when cards are rendered',
    );
    expect(
      find.text('Restore purchases'),
      findsOneWidget,
      reason: 'the store is configured here, so restoring is a real action',
    );
    expect(
      find.textContaining('renew automatically at the price'),
      findsOneWidget,
      reason: 'the terms describe the plan actually selected',
    );
  });

  testWidgets('closing the first paywall shows the discount offer', (
    tester,
  ) async {
    await _boot(tester, 'en');
    expect(find.text(r'$7.99'), findsOneWidget);
    expect(find.text(r'$14.99'), findsOneWidget);
    expect(find.text(r'$89.99'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(find.text('Special discount offer'), findsOneWidget);
    expect(find.text(r'$44.99'), findsOneWidget);
    expect(find.text(r'$64.99'), findsOneWidget);
  });

  testWidgets('paywall prices use Latin digits in Arabic', (tester) async {
    await _boot(tester, 'ar');
    expect(
      find.text('\$59.99'),
      findsOneWidget,
      reason: 'yearly price in Latin digits',
    );
  });
}
