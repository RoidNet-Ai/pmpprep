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
import 'package:pmpprep/features/review/review_page.dart';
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
      : File(
          '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
        );
  if (icons == null || !icons.existsSync()) {
    throw StateError('MaterialIcons font not found under FLUTTER_ROOT: $root');
  }
  final l = FontLoader('MaterialIcons')
    ..addFont(Future.value(icons.readAsBytesSync().buffer.asByteData()));
  await l.load();
}

ThemeData _withArabic(ThemeData t) => t.copyWith(
  textTheme: t.textTheme.apply(fontFamilyFallback: const ['NotoNaskh']),
);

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
        theme: _withArabic(AppTheme.build(_bright)),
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
    // The seed is the shipped store set's own numbers, read off its cards:
    // stats says 27/2000 answered at 56% accuracy, People 79% and Process 31%,
    // Business Environment and Agile & Hybrid untouched, and the exam history
    // row says 42/50 passed on 2026-12-18. 14 answered with 11 right is 79%,
    // 13 answered with 4 right is 31%, and 27 answered with 15 right is 56% -
    // so the four figures agree with each other and with the exam row.
    //
    // The exam row is a record, not 50 more attempts: the shipped card shows a
    // 42/50 exam beside 27 answered questions, which only holds if the exam did
    // not write attempts. Seeding 50 attempts instead would print 50/2000 and
    // 84%, which is a different app than the one in the store.
    final demoAttempts = <String, int>{};
    final demoCorrect = <String, int>{};
    final demoMissed = <String, int>{};
    // answered, right, per category, in bank order.
    const seedPlan = [
      [14, 11], // People    - 79%
      [13, 4], //  Process   - 31%
      [0, 0], //   Business Environment - no answers, the card prints a dash
      [0, 0], //   Agile & Hybrid       - no answers
    ];
    for (var c = 0; c < catIds.length; c++) {
      final qs = all.where((q) => q.categoryId == catIds[c]).toList();
      final take = c < seedPlan.length ? seedPlan[c][0] : 0;
      final right = c < seedPlan.length ? seedPlan[c][1] : 0;
      for (var i = 0; i < take && i < qs.length; i++) {
        demoAttempts[qs[i].id] = 1;
        if (i < right) {
          demoCorrect[qs[i].id] = 1;
        }
      }
    }
    // The review card shows "Missed questions (3)" beside "Bookmarked (0)". The
    // missed queue is missedStreak.keys, and a question leaves it after two
    // correct answers, so three of the twelve wrong answers are still queued and
    // nine were cleared. Seeding all twelve would print (12).
    var queued = 0;
    for (final q in all) {
      if (queued >= 3) break;
      if (demoAttempts.containsKey(q.id) && !demoCorrect.containsKey(q.id)) {
        demoMissed[q.id] = 0;
        queued++;
      }
    }
    // The exam in the history row was taken on a past date, so it carries one.
    const examTaken = '2026-12-18';
    SharedPreferences.setMockInitialValues({
      'progress_v1': jsonEncode({
        'attempts': demoAttempts,
        'correct': demoCorrect,
        'missedStreak': demoMissed,
        // The shipped review card reads "Bookmarked (6)", so six questions are
        // saved. They are not on the missed tab, which is the one the card shows.
        'bookmarks': all.take(6).map((q) => q.id).toList(),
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

      // The home board below the fold: the weakest-area card and the work
      // packages. The shipped store card for "Find your weakest area" shows
      // this state, and no capture reached it before.
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -610));
      await tester.pumpAndSettle();
      await shot('12_weak');
      await _pumpScreen(tester, const HomePage(), prefs);
      // The review queue, captured here rather than after the quiz: answering a
      // question wrongly adds it to the missed queue, so a capture later in the
      // run shows one more than the seed and the frame stops matching the card.
      await _pumpScreen(tester, const ReviewPage(), prefs);
      await shot('13_review');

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
      // The shipped "See why an answer works" card is the answered question
      // scrolled down to its explanation - the question text is cut off at the
      // top of the card and the per-option reasoning fills the rest. Captured
      // unscrolled it is the same screen with the explanation below the fold,
      // which is why this frame read as the wrong state rather than the wrong
      // content.
      // The shipped card is a specific question, so the capture names it rather
      // than taking whichever one a category happens to yield first: the id is
      // pm-r-051, "Execution is about to start, but stakeholders disagree on
      // objectives, roles and communication." A capture that takes the first of
      // a category is not reproducible by construction.
      const pinnedId = 'pm-r-051';
      final hq2 = <Question>[
        ...hazmat.where((q) => q.id == pinnedId).take(1),
        ...hazmat.where((q) => q.id != pinnedId).take(4),
      ];
      await _pumpScreen(
        tester,
        QuizPage(
          config: QuizConfig(
            title: catTitle(lang, 'process'),
            questions: hq2,
            mode: QuizMode.practice,
            categoryId: 'process',
          ),
        ),
        prefs,
      );
      // Tap the choice but not the button: the button advances to the next
      // question, and the explanation belongs to this one. Tapping the choice
      // is what reveals it; it is below the fold until the page is scrolled.
      final q2 = hq2.first;
      final pick2 = (q2.answerIndex + 1) % q2.choices.length;
      await tester.tap(find.text(q2.choices[pick2]));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -520));
      await tester.pumpAndSettle();
      await shot('14_explanation');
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
      // The shipped card shows "Start practice (184)", a count the page loads
      // after the query. At 400ms the button was still a skeleton of grey bars,
      // which is a picture of the app mid-load rather than of the app.
      await tester.enterText(find.byType(TextField), 'project');
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 1200)),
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
