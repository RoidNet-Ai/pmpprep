// The free tier is the product's price of entry: 35% of every domain,
// capped at 100 questions per domain, deterministic (first in bank
// order), +10 per rewarded ad in a domain, Pro opens everything, and
// every failure mode is fail-closed. These tests pin the numbers the
// store copy and the paywall promise, on a synthetic bank and on the
// bank that actually ships.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pmpprep/app.dart';
import 'package:pmpprep/core/ads/rewarded_ad.dart';
import 'package:pmpprep/core/billing/billing.dart';
import 'package:pmpprep/core/billing/store.dart';
import 'package:pmpprep/core/config/app_config.dart';
import 'package:pmpprep/core/data/question_repository.dart';
import 'package:pmpprep/core/models/question.dart';
import 'package:pmpprep/core/monetization/free_tier.dart';
import 'package:pmpprep/core/state/app_state.dart';
import 'package:pmpprep/features/paywall/locked_sheet.dart';
import 'package:pmpprep/features/quiz/results_page.dart';
import 'package:pmpprep/features/quiz/session.dart';

import 'support/fake_store.dart';

Question _q(String domain, int i) => Question(
  id: '$domain-$i',
  categoryId: domain,
  question: 'Question $i?',
  choices: const ['a', 'b'],
  answerIndex: 0,
  explanation: 'x',
  source: 'test',
);

List<Question> _bank(Map<String, int> sizes) => [
  for (final e in sizes.entries)
    for (var i = 0; i < e.value; i++) _q(e.key, i),
];

class _ProStore extends FakeStore {
  const _ProStore();
  @override
  Future<bool> hasEntitlement() async => true;
}

void main() {
  group('free count math', () {
    test('35% per domain, capped at 100', () {
      expect(FreeTierGate.freeCountFor(0), 0);
      expect(FreeTierGate.freeCountFor(10), 4); // ceil(3.5)
      expect(FreeTierGate.freeCountFor(100), 35);
      expect(FreeTierGate.freeCountFor(200), 70);
      expect(FreeTierGate.freeCountFor(285), 100); // ceil(99.75)
      expect(FreeTierGate.freeCountFor(422), 100);
      expect(FreeTierGate.freeCountFor(562), 100);
      expect(AppConfig.freeCapPerDomain, 100);
      expect(AppConfig.freeFractionPerDomain, 0.35);
      expect(AppConfig.rewardedUnlockCount, 10);
    });

    test('shipped domain sizes give 400 free and 1,600 locked', () {
      final bank = _bank({
        'people': 559,
        'process': 681,
        'business': 386,
        'agile': 374,
      });
      final gate = FreeTierGate(bank: bank, pro: false);
      expect(gate.unlockedCount('people'), 100);
      expect(gate.unlockedCount('process'), 100);
      expect(
        gate.unlockedCount('business'),
        100,
      ); // cap: ceil(386 * 0.35) > 100
      expect(gate.unlockedCount('agile'), 100);
      expect(gate.totalUnlocked, 400);
      expect(gate.totalLocked, 1600);
      expect(gate.unlockedOnly(bank).length, 400);
      // Deterministic: the first ones in bank order, not a sample.
      expect(gate.isUnlocked(_q('people', 99)), isTrue);
      expect(gate.isKnownLocked(_q('people', 100)), isTrue);
      expect(gate.isKnownLocked(_q('business', 100)), isTrue);
    });

    test('the bank that ships is gated at 400 free', () {
      final bank = <Question>[];
      for (final d in ['people', 'process', 'business', 'agile']) {
        final doc = jsonDecode(
          File('assets/questions/$d.json').readAsStringSync(),
        ) as Map;
        for (final raw in doc['questions'] as List) {
          bank.add(Question.fromJson(d, Map<String, dynamic>.from(raw as Map)));
        }
      }
      expect(bank.length, 2000);
      final gate = FreeTierGate(bank: bank, pro: false);
      expect(gate.totalUnlocked, 400);
      expect(gate.totalLocked, 1600);
    });
  });

  group('rewarded unlocks and Pro', () {
    test('+10 in one domain, stackable, capped at the domain size', () {
      final bank = _bank({'d1': 422, 'd5': 337});
      var gate = FreeTierGate(
        bank: bank,
        pro: false,
        rewardedUnlocks: const {'d1': 10},
      );
      expect(gate.unlockedCount('d1'), 110);
      expect(gate.unlockedCount('d5'), 100);
      expect(gate.isUnlocked(_q('d1', 109)), isTrue);
      expect(gate.isKnownLocked(_q('d1', 110)), isTrue);
      gate = FreeTierGate(
        bank: bank,
        pro: false,
        rewardedUnlocks: const {'d1': 20},
      );
      expect(gate.unlockedCount('d1'), 120);
      gate = FreeTierGate(
        bank: bank,
        pro: false,
        rewardedUnlocks: const {'d5': 10000},
      );
      expect(gate.unlockedCount('d5'), 337);
      expect(gate.lockedCount('d5'), 0);
    });

    test('pro unlocks everything', () {
      final bank = _bank({'d1': 422, 'd2': 548});
      final gate = FreeTierGate(bank: bank, pro: true);
      expect(gate.totalLocked, 0);
      expect(gate.unlockedOnly(bank).length, bank.length);
    });
  });

  group('fail-closed billing', () {
    test('no key, unconfigured and offline all keep paid locked', () {
      expect(
        const BillingState().gating,
        isTrue,
        reason: 'no RevenueCat key must not unlock paid content',
      );
      expect(const BillingState(configured: false).gating, isTrue);
      expect(
        const BillingState(configured: true, error: 'init').gating,
        isTrue,
      );
      expect(
        const BillingState(pro: true).gating,
        isFalse,
        reason: 'a cached Pro entitlement still unlocks',
      );
      expect(const BillingState(configured: true, pro: true).gating, isFalse);
    });

    test('challenge and diagnostic never consume the free mock', () {
      final today = DateTime.now().toIso8601String();
      ExamResult r(String c) => ExamResult(
        categoryId: c,
        correct: 1,
        total: 1,
        passed: true,
        secondsUsed: 1,
        dateIso: today,
      );
      final p = ProgressData(exams: [r('challenge'), r('diagnostic')]);
      expect(p.mocksToday, 0);
      final p2 = ProgressData(exams: [r('fullmock'), r('challenge')]);
      expect(p2.mocksToday, 1);
    });
  });

  group('paywall shows at most once after onboarding', () {
    Future<SharedPreferences> boot(
      WidgetTester tester,
      StoreGateway store, {
      bool proCached = false,
    }) async {
      tester.view.physicalSize = const Size(900, 3600);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({
        'progress_v1': jsonEncode({
          'onboarded': true,
          'disclaimerAccepted': false,
          'firstPaywallShown': false,
          'localeCode': 'en',
        }),
        'pro_cached': proCached,
      });
      final prefs = await SharedPreferences.getInstance();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            prefsProvider.overrideWithValue(prefs),
            storeGatewayProvider.overrideWithValue(store),
          ],
          child: const CdlPrepApp(),
        ),
      );
      await tester.pumpAndSettle();
      return prefs;
    }

    testWidgets('free user sees it once; closing chains the discount offer', (
      tester,
    ) async {
      final prefs = await boot(tester, const FakeStore());
      await tester.tap(find.text('I understand'));
      await tester.pumpAndSettle();
      expect(find.text('Unlock everything for your test'), findsOneWidget);
      // Close: the discount offer (welcome offering) follows, per owner rule.
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      expect(find.text('Special discount offer'), findsOneWidget);
      expect(find.text(r'$44.99'), findsOneWidget);
      // Closing the discount offer goes home: no paywall left.
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      expect(find.text('Unlock everything for your test'), findsNothing);
      expect(find.text('Special discount offer'), findsNothing);
      final saved = jsonDecode(prefs.getString('progress_v1')!) as Map;
      expect(saved['firstPaywallShown'], isTrue);
    });

    testWidgets('a subscriber never sees it', (tester) async {
      await boot(tester, const _ProStore(), proCached: true);
      await tester.tap(find.text('I understand'));
      await tester.pumpAndSettle();
      expect(find.text('Unlock everything for your test'), findsNothing);
    });

    testWidgets('no paywall after a result', (tester) async {
      SharedPreferences.setMockInitialValues({
        'progress_v1': jsonEncode({'localeCode': 'en'}),
      });
      final prefs = await SharedPreferences.getInstance();
      final outcome = QuizOutcome(
        config: QuizConfig(
          title: 'Practice',
          questions: [_q('d1', 0)],
          mode: QuizMode.practice,
          categoryId: 'd1',
        ),
        answers: const {0: 0},
        secondsUsed: 5,
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [prefsProvider.overrideWithValue(prefs)],
          child: MaterialApp(home: ResultsPage(outcome: outcome)),
        ),
      );
      await tester.pump(const Duration(seconds: 3));
      expect(find.text('Unlock everything for your test'), findsNothing);
      expect(find.text('Ready for the next mock exam?'), findsNothing);
    });
  });

  testWidgets('locked sheet: rewarded ad unlocks 10 in the domain', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 3600);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({
      'progress_v1': jsonEncode({'localeCode': 'en'}),
    });
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          prefsProvider.overrideWithValue(prefs),
          rewardedAdRunnerProvider.overrideWithValue(() async => true),
          // A synthetic 422-question domain in bank order: the sheet reads
          // its counts from this, without waiting on the asset bundle.
          categoryQuestionsProvider.overrideWith(
            (ref, id) async => [for (var i = 0; i < 422; i++) _q('d1', i)],
          ),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: FilledButton(
                  onPressed: () => showLockedSheet(context, domainId: 'd1'),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    // 422-question domain: 100 open, 322 locked.
    expect(find.textContaining('100 of 422'), findsOneWidget);
    expect(find.textContaining('322 are locked'), findsOneWidget);
    await tester.tap(find.textContaining('Watch an ad'));
    await tester.pumpAndSettle();
    expect(find.textContaining('110 of 422'), findsOneWidget);
    final saved = jsonDecode(prefs.getString('progress_v1')!) as Map;
    expect((saved['rewardedUnlocks'] as Map)['d1'], 10);
  });
}
