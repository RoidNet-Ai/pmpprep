// Store captures from the real app running on an emulator: real navigation,
// a real 20-question session answered through the UI, real stats/review.
// Driven by flutter drive; screenshots land via the driver callback.
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pmpprep/app.dart';
import 'package:pmpprep/core/data/question_repository.dart';
import 'package:pmpprep/core/state/app_state.dart';

const _lang = String.fromEnvironment('LANG', defaultValue: 'en');
const _px = String.fromEnvironment('PX', defaultValue: '1080x1920');

const _labels = <String, Map<String, String>>{
  'en': {
    'random': 'Random 20',
    'check': 'Check',
    'next': 'Next',
    'finish': 'Finish',
    'guide': 'People',
    'stats': 'Stats',
    'review': 'Review',
    'home': 'Back to home',
  },
  'es': {
    'random': 'Aleatorio 20',
    'check': 'Comprobar',
    'next': 'Siguiente',
    'finish': 'Terminar',
    'guide': 'Personas',
    'stats': 'Datos',
    'review': 'Repaso',
    'home': 'Volver al inicio',
  },
  'ar': {
    'random': 'عشوائي 20',
    'check': 'تحقق',
    'next': 'التالي',
    'finish': 'إنهاء',
    'guide': 'الاشخاص',
    'stats': 'الإحصاءات',
    'review': 'المراجعة',
    'home': 'العودة إلى الرئيسية',
  },
};

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('store shots $_lang $_px', (tester) async {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'progress_v1',
      jsonEncode({
        'onboarded': true,
        'disclaimerAccepted': true,
        'welcomeShown': true,
        'firstPaywallShown': true,
        'resultPaywallShown': true,
        'themeCode': 'light',
        'localeCode': _lang,
        'dailyGoal': 20,
      }),
    );
    final repo = QuestionRepository(shuffleSeed: 7);
    final all = await repo.allQuestions();
    final correctByStem = <String, String>{
      for (final q in all) q.question: q.choices[q.answerIndex],
    };
    final wrongByStem = <String, String>{
      for (final q in all)
        q.question: q.choices.firstWhere(
          (c) => c != q.choices[q.answerIndex],
          orElse: () => q.choices.first,
        ),
    };

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          prefsProvider.overrideWithValue(prefs),
          questionRepositoryProvider.overrideWithValue(repo),
        ],
        child: const CdlPrepApp(),
      ),
    );

    Future<void> settle([int ms = 1200]) async {
      await tester.pump(Duration(milliseconds: ms));
      await tester.pump(const Duration(milliseconds: 400));
    }

    Future<void> shot(String name) async {
      await settle(600);
      await tester.pump(const Duration(milliseconds: 300));
      final bytes = await binding.takeScreenshot('${_lang}_${_px}_$name');
      final b64 = base64Encode(bytes);
      const chunk = 8000;
      final parts = (b64.length / chunk).ceil();
      for (var i = 0; i < parts; i++) {
        final end = (i + 1) * chunk > b64.length ? b64.length : (i + 1) * chunk;
        // ignore: avoid_print
        print(
          'SHOTCHUNK ${_lang}_${_px}_$name $i/$parts ${b64.substring(i * chunk, end)}',
        );
      }
      await tester.pump(const Duration(milliseconds: 300));
      // ignore: avoid_print
      print('SHOT ${_lang}_${_px}_$name');
    }

    Future<void> go(String route) async {
      appRouter.go(route);
      await settle(1500);
    }

    Future<void> tapText(String text) async {
      final finder = find.text(text);
      await tester.ensureVisible(finder.first);
      await settle(400);
      await tester.tap(finder.first);
      await settle(900);
    }

    await binding.convertFlutterSurfaceToImage();
    final L = _labels[_lang]!;
    await settle(2500);

    await go('/onboarding');
    await tester.drag(find.byType(ListView).first, const Offset(0, -320));
    await settle(700);
    await shot('onboarding');
    await go('/exam');
    await shot('exam');
    await go('/practice');
    // Rest on whole domain cards, not a clipped next card.
    final list = find.byType(ListView).first;
    await tester.drag(list, const Offset(0, -1600));
    await settle(700);
    await tester.drag(list, const Offset(0, -1600));
    await settle(700);
    await shot('practice');
    await go('/guides');
    await shot('guides');
    await tapText(L['guide']!);
    await shot('guides_detail');
    appRouter.pop();
    await settle(900);

    // Real session: 20 questions answered through the UI.
    await go('/practice');
    await tapText(L['random']!);
    await settle(2000);
    await shot('session_question');

    for (var i = 1; i <= 20; i++) {
      if (i > 1) {
        await tester.drag(find.byType(ListView).first, const Offset(0, 1600));
        await settle(600);
      }
      // Current stem: the longest visible Text that is in the bank.
      String? stem;
      for (final e in find.byType(Text).evaluate()) {
        final data = (e.widget as Text).data;
        if (data != null && correctByStem.containsKey(data)) {
          stem = data;
          break;
        }
      }
      expect(stem, isNotNull, reason: 'question $i stem not found');
      final wrong = i % 4 == 1;
      final choice = wrong ? wrongByStem[stem]! : correctByStem[stem]!;
      final choiceFinder = find.text(choice);
      for (var k = 0; k < 5 && choiceFinder.evaluate().isEmpty; k++) {
        await tester.drag(find.byType(ListView).first, const Offset(0, -800));
        await settle(500);
      }
      await tester.ensureVisible(choiceFinder.first);
      await settle(350);
      await tester.tap(choiceFinder.first);
      await settle(500);
      await tapText(L['check']!);
      if (i == 1) {
        await tester.drag(find.byType(ListView).first, const Offset(0, 1400));
        await settle(700);
        await shot('session_answered');
        await tester.drag(find.byType(ListView).first, const Offset(0, -1400));
        await settle(700);
      }
      final next = find.text(L['next']!);
      final finish = find.text(L['finish']!);
      if (next.evaluate().isNotEmpty) {
        await tester.ensureVisible(next.first);
        await settle(350);
        await tester.tap(next.first);
        await settle(900);
      } else if (finish.evaluate().isNotEmpty) {
        await tester.ensureVisible(finish.first);
        await settle(350);
        await tester.tap(finish.first);
        await settle(1800);
      } else {
        // Next may be below the fold: scroll the quiz list down.
        await tester.drag(find.byType(ListView).first, const Offset(0, -1200));
        await settle(600);
        final n2 = find.text(L['next']!);
        final f2 = find.text(L['finish']!);
        if (n2.evaluate().isNotEmpty) {
          await tester.tap(n2.first);
        } else {
          await tester.tap(f2.first);
        }
        await settle(1200);
      }
      // ignore: avoid_print
      print('ANSWERED $i wrong=$wrong');
    }

    await shot('session_results');
    await go('/home');
    await settle(1500);
    // Stats via its tooltip icon on the board.
    final statsIcon = find.byTooltip(L['stats']!);
    expect(statsIcon, findsWidgets, reason: 'stats icon');
    await tester.tap(statsIcon.first);
    await settle(1500);
    await shot('session_stats');
    appRouter.pop();
    await settle(900);
    await tapText(L['review']!);
    await shot('session_review');
  });
}
