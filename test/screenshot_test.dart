// Screenshot generator. Run with:
//   flutter test test/screenshot_test.dart --update-goldens
// Goldens land in test/screenshots/*.png and are uploaded by CI.
// NOT part of the default test run (goldens are generated, not compared).

import 'dart:convert';
import 'dart:io';

import 'package:pmpprep/features/exam/exam_page.dart';
import 'package:pmpprep/features/home/home_page.dart';
import 'package:pmpprep/features/quiz/quiz_page.dart';
import 'package:pmpprep/features/quiz/session.dart';
import 'package:pmpprep/features/stats/stats_page.dart';
import 'package:pmpprep/features/practice/practice_page.dart';
import 'package:pmpprep/features/search/search_page.dart';
import 'package:pmpprep/features/settings/settings_page.dart';
import 'package:pmpprep/core/models/question.dart';
import 'package:pmpprep/core/data/question_repository.dart';
import 'package:pmpprep/core/l10n/strings.dart';
import 'package:pmpprep/core/state/app_state.dart';
import 'package:pmpprep/core/theme/app_theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _loadFonts() async {
  Future<ByteData> b(String path) =>
      Future.value(File(path).readAsBytesSync().buffer.asByteData());
  final roboto = FontLoader('Roboto')
    ..addFont(b('test/fonts/Roboto-Regular.ttf'))
    ..addFont(b('test/fonts/Roboto-Medium.ttf'))
    ..addFont(b('test/fonts/Roboto-Bold.ttf'));
  await roboto.load();
  final naskh = FontLoader('NotoNaskh')
    ..addFont(b('test/fonts/NotoNaskhArabic-Regular.ttf'))
    ..addFont(b('test/fonts/NotoNaskhArabic-Bold.ttf'));
  await naskh.load();
  // A missing icon font is fatal, not skipped: without it every icon in every
  // frame is an empty box and the capture still passes. A set that ships boxes
  // is worse than a red run.
  final root = Platform.environment['FLUTTER_ROOT'];
  final icons = root == null || root.isEmpty
      ? null
      : File('$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (icons == null || !icons.existsSync()) {
    throw StateError('MaterialIcons font not found under FLUTTER_ROOT: $root');
  }
  final l = FontLoader('MaterialIcons')
    ..addFont(Future.value(icons.readAsBytesSync().buffer.asByteData()));
  await l.load();
}

// A widget test's default family is the engine's box-drawing test font, so any
// style that names no family renders as solid blocks - the primary button did,
// in English and in Arabic. A phone uses Roboto for exactly those styles, so
// the capture names it and the frame shows what the phone shows.
ThemeData _captureTheme(ThemeData t) {
  final family = _lang == 'ar' ? 'NotoNaskh' : 'Roboto';
  final fallback = _lang == 'ar' ? const ['Roboto'] : const ['NotoNaskh'];
  TextStyle button(TextStyle base) =>
      base.copyWith(fontFamily: family, fontFamilyFallback: fallback);
  return t.copyWith(
    textTheme: t.textTheme.apply(fontFamily: family, fontFamilyFallback: fallback),
    filledButtonTheme: FilledButtonThemeData(
      style: (t.filledButtonTheme.style ?? const ButtonStyle()).copyWith(
        textStyle: WidgetStatePropertyAll(
          button(const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: (t.outlinedButtonTheme.style ?? const ButtonStyle()).copyWith(
        textStyle: WidgetStatePropertyAll(
          button(const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        ),
      ),
    ),
  );
}

String _lang = 'en';
Brightness _bright = Brightness.light;

// Seeded repository so screenshot goldens are deterministic: an unseeded
// Random() shuffles answer choices differently every run.
final _repo = QuestionRepository(shuffleSeed: 7);

Future<void> _pumpScreen(
  WidgetTester tester,
  Widget child,
  SharedPreferences prefs,
) async {
  // Phone logical size (390x844 dp) at 3x so store-frame text reads
  // like a real phone, not a tablet.
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        prefsProvider.overrideWithValue(prefs),
        questionRepositoryProvider.overrideWithValue(_repo),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: _captureTheme(AppTheme.build(_bright)),
        locale: Locale(_lang),
        supportedLocales: const [Locale('en'), Locale('es'), Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: child,
      ),
    ),
  );
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 900)),
  );
  await tester.pumpAndSettle();
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('generate store screenshots', (tester) async {
    await _loadFonts();
    // Seed realistic progress from real bank ids so the home screenshot
    // shows a live app, including the weakest-area card.
    final today = DateTime.now().toIso8601String().substring(0, 10);
    final bank = _repo;
    final all = await tester.runAsync(() => bank.allQuestions()) ?? [];
    final catIds = <String>[];
    for (final q in all) {
      if (!catIds.contains(q.categoryId)) catIds.add(q.categoryId);
    }
    // The exam below says 42 of 50, and the app writes an attempt for every
    // question an exam asked before it writes the result. So 50 questions are
    // answered and 42 are right, spread across every category so the accuracy
    // table is a real table rather than two rows and two dashes.
    final demoAttempts = <String, int>{};
    final demoCorrect = <String, int>{};
    final demoMissed = <String, int>{};
    const answeredTotal = 50;
    const rightTotal = 42;
    // A learner who is perfect in three of four domains after fifty questions
    // is a fabricated profile. The same 42 of 50 spread unevenly: strong, then
    // weaker, which is what a stats screen is for.
    const rightPattern = [10, 11, 12, 9];
    final perCat = catIds.isEmpty ? 1 : (answeredTotal / catIds.length).floor();
    var answeredLeft = answeredTotal;
    var rightLeft = rightTotal;
    for (var c = 0; c < catIds.length; c++) {
      final qs = all.where((q) => q.categoryId == catIds[c]).toList();
      final take = c == catIds.length - 1
          ? answeredLeft
          : (perCat < answeredLeft ? perCat : answeredLeft);
      final planned = c < rightPattern.length ? rightPattern[c] : take;
      final right = c == catIds.length - 1
          ? rightLeft
          : (planned < rightLeft ? planned : rightLeft);
      for (var i = 0; i < take && i < qs.length; i++) {
        demoAttempts[qs[i].id] = 1;
        if (i < right) {
          demoCorrect[qs[i].id] = 1;
        } else {
          demoMissed[qs[i].id] = 0;
        }
      }
      answeredLeft -= take;
      rightLeft -= right;
      if (answeredLeft <= 0) break;
    }
    // The exam in the history row was taken on a past date, so it carries one.
    const examTaken = '2026-12-18';
    SharedPreferences.setMockInitialValues({
      'progress_v1': jsonEncode({
        'attempts': demoAttempts,
        'correct': demoCorrect,
        'missedStreak': demoMissed,
        'bookmarks': <String>[],
        'exams': <dynamic>[
          {
            'categoryId': 'mixed',
            'correct': 42,
            'total': 50,
            'passed': true,
            'secondsUsed': 1500,
            'dateIso': examTaken,
          },
        ],
        'daily': {today: 14},
        'themeCode': 'system',
        'dailyGoal': 20,
        'onboarded': true,
        'targetClass': 'A',
        'endorsements': <String>[],
        'disclaimerAccepted': true,
        'lastCategory': 'people',
      }),
    });
    final prefs = (await tester.runAsync(SharedPreferences.getInstance))!;

    final repo = _repo;
    final cats = (await tester.runAsync(() => repo.categories()))!;
    // Category titles come from the app's own manifest and its own localizer,
    // so a second language pass cannot pick up an English category name.
    String catTitle(String lang, String id) {
      final t = Strings(lang).t('cat_$id');
      if (t != 'cat_$id') return t;
      for (final c in cats) {
        if (c.id == id) return c.title;
      }
      throw StateError(
        'no category title for id "$id" in language "$lang": the app has no such '
        'category and no cat_$id string, so the frame would print the raw id',
      );
    }

    final general = (await tester.runAsync(() => repo.questionsFor('people')))!;
    final hazmat = (await tester.runAsync(() => repo.questionsFor('process')))!;

    Future<void> shot(String name) => expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('screenshots/$_lang/$name.png'),
    );

    Future<void> answered(List<Question> qs, String cat, bool right) async {
      final q = qs.first;
      final pick = right
          ? q.answerIndex
          : (q.answerIndex + 1) % q.choices.length;
      await tester.tap(find.text(q.choices[pick]));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(FilledButton));
      await tester.pumpAndSettle();
    }

    // Warm the question cache so the first screen renders loaded data.
    await _pumpScreen(tester, const HomePage(), prefs);
    await _pumpScreen(tester, const HomePage(), prefs);

    for (final lang in ['en', 'ar', 'es']) {
      _lang = lang;
      _bright = Brightness.light;
      await _pumpScreen(tester, const HomePage(), prefs);
      await shot('01_home');

      // Rule 1b: a pass that asked for a language must show that language on screen.
      // A pass that rendered the app default instead did not run.
      if (_lang == 'ar') {
        expect(
          find.textContaining(RegExp(r"[\u0600-\u06FF]")).evaluate().isNotEmpty,
          isTrue,
          reason: 'SHOT_LANG=ar but nothing Arabic is on screen',
        );
      }
      final qs = general.take(5).toList();
      final quiz = QuizConfig(
        title: catTitle(lang, 'people'),
        questions: qs,
        mode: QuizMode.practice,
        categoryId: 'people',
      );
      await _pumpScreen(tester, QuizPage(config: quiz), prefs);
      await answered(qs, 'people', false);
      await shot('02_quiz');
      await _pumpScreen(tester, const ExamPage(), prefs);
      await shot('04_exam');
      await _pumpScreen(tester, const StatsPage(), prefs);
      await shot('05_stats');
      await _pumpScreen(tester, const PracticePage(), prefs);
      await shot('06_practice');

      _bright = Brightness.dark;
      final hq = hazmat.take(5).toList();
      await _pumpScreen(
        tester,
        QuizPage(
          config: QuizConfig(
            title: catTitle(lang, 'process'),
            questions: hq,
            mode: QuizMode.practice,
            categoryId: 'process',
          ),
        ),
        prefs,
      );
      await answered(hq, 'process', true);
      await shot('07_dark_quiz');
      await _pumpScreen(tester, const HomePage(), prefs);
      await shot('08_dark_home');

      _bright = Brightness.light;
      await _pumpScreen(tester, const SearchPage(), prefs);
      await tester.enterText(find.byType(TextField), 'brake');
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 400)),
      );
      await tester.pumpAndSettle();
      await shot('09_search');
      await _pumpScreen(tester, const SettingsPage(), prefs);
      await shot('10_settings');

      final dq = general.skip(7).take(5).toList();
      await _pumpScreen(
        tester,
        QuizPage(
          config: QuizConfig(
            title: catTitle(lang, 'people'),
            questions: dq,
            mode: QuizMode.practice,
            categoryId: 'daily',
          ),
        ),
        prefs,
      );
      await answered(dq, 'daily', true);
      await shot('11_daily');
    }
  });
}
