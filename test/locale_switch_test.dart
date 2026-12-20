// Regression: switching the app language must rebuild visible pages.
// Const page instances must not keep showing the old language.
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pmpprep/features/onboarding/onboarding_page.dart';

import 'package:pmpprep/app.dart';
import 'package:pmpprep/core/state/app_state.dart';

void main() {
  testWidgets('locale switch rebuilds tab labels', (tester) async {
    SharedPreferences.setMockInitialValues({
      'progress_v1': jsonEncode({
        'onboarded': true,
        'disclaimerAccepted': true,
        'firstPaywallShown': true,
        'localeCode': 'en',
      }),
    });
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [prefsProvider.overrideWithValue(prefs)],
        child: const CdlPrepApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Board'),
      findsWidgets,
      reason: 'initial en label visible',
    );
    expect(find.text('Tablero'), findsNothing);

    final element = tester.element(find.byType(CdlPrepApp));
    final container = ProviderScope.containerOf(element);
    await container.read(progressProvider.notifier).setLocale('es');
    await tester.pumpAndSettle();

    expect(
      find.text('Tablero'),
      findsWidgets,
      reason: 'es label visible after switch',
    );
    expect(
      find.text('Board'),
      findsNothing,
      reason: 'old en label gone after switch',
    );
  });

  testWidgets('first-run gate routes to onboarding', (tester) async {
    SharedPreferences.setMockInitialValues({
      'progress_v1': jsonEncode({
        'onboarded': false,
        'disclaimerAccepted': false,
        'localeCode': 'en',
      }),
    });
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [prefsProvider.overrideWithValue(prefs)],
        child: const CdlPrepApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.byType(OnboardingPage),
      findsOneWidget,
      reason: 'first run must route to onboarding',
    );
  });
}
