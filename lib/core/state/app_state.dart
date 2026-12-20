import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/app_config.dart';

final prefsProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('override in main'),
);

/// Per-category (answered, correct) question tallies from the per-question
/// counters. [questionCategory] maps question id -> category id.
Map<String, (int, int)> categoryTallies(
  Map<String, int> attempts,
  Map<String, int> correct,
  Map<String, String> questionCategory,
) {
  final out = <String, (int, int)>{};
  attempts.forEach((qid, a) {
    final cat = questionCategory[qid];
    if (cat == null || a <= 0) return;
    final prev = out[cat] ?? (0, 0);
    out[cat] = (prev.$1 + 1, prev.$2 + ((correct[qid] ?? 0) > 0 ? 1 : 0));
  });
  return out;
}

/// Weakest area: the category with the lowest accuracy among those where the
/// user answered at least [minAnswered] questions. Null when none qualifies.
String? weakestCategoryId(
  Map<String, int> attempts,
  Map<String, int> correct,
  Map<String, String> questionCategory, {
  int minAnswered = 5,
}) {
  String? weakest;
  var weakestAcc = 2.0;
  categoryTallies(attempts, correct, questionCategory).forEach((cat, t) {
    if (t.$1 < minAnswered) return;
    final acc = t.$2 / t.$1;
    if (acc < weakestAcc) {
      weakestAcc = acc;
      weakest = cat;
    }
  });
  return weakest;
}

/// One finished exam record.
class ExamResult {
  const ExamResult({
    required this.categoryId,
    required this.correct,
    required this.total,
    required this.passed,
    required this.secondsUsed,
    required this.dateIso,
  });

  final String categoryId;
  final int correct;
  final int total;
  final bool passed;
  final int secondsUsed;
  final String dateIso;

  Map<String, dynamic> toJson() => {
    'categoryId': categoryId,
    'correct': correct,
    'total': total,
    'passed': passed,
    'secondsUsed': secondsUsed,
    'dateIso': dateIso,
  };

  factory ExamResult.fromJson(Map<String, dynamic> j) => ExamResult(
    categoryId: j['categoryId'] as String,
    correct: j['correct'] as int,
    total: j['total'] as int,
    passed: j['passed'] as bool,
    secondsUsed: j['secondsUsed'] as int,
    dateIso: j['dateIso'] as String,
  );
}

class ProgressData {
  const ProgressData({
    this.attempts = const {},
    this.correct = const {},
    this.missedStreak = const {},
    this.bookmarks = const {},
    this.exams = const [],
    this.daily = const {},
    this.themeCode = 'system',
    this.dailyGoal = AppConfig.defaultDailyGoal,
    this.onboarded = false,
    this.targetClass = 'A',
    this.endorsements = const {},
    this.disclaimerAccepted = false,
    this.lastCategory = '',
    this.localeCode = 'system',
    this.testWindow = '',
    this.firstPaywallShown = false,
    this.resultPaywallShown = false,
    this.welcomeShown = false,
    this.rewardedUnlocks = const {},
  });

  /// questionId -> attempts
  final Map<String, int> attempts;

  /// questionId -> correct answers
  final Map<String, int> correct;

  /// questionId -> consecutive correct since last miss (queue exits at 2)
  final Map<String, int> missedStreak;

  final Set<String> bookmarks;
  final List<ExamResult> exams;

  /// 'yyyy-MM-dd' -> answered count
  final Map<String, int> daily;

  final String themeCode;
  final int dailyGoal;
  final bool onboarded;
  final String targetClass;
  final Set<String> endorsements;
  final bool disclaimerAccepted;
  final String lastCategory;

  /// 'system', 'en', 'es' or 'ar'.
  final String localeCode;

  /// Planned test date window: '' (not asked), 'soon' (within 2 weeks),
  /// 'month' (within a month), 'later', 'none'.
  final String testWindow;
  final bool firstPaywallShown;
  final bool resultPaywallShown;
  final bool welcomeShown;

  /// domainId -> extra questions unlocked by rewarded ads in that domain.
  /// Stackable; the gate caps the total at the domain size.
  final Map<String, int> rewardedUnlocks;

  Set<String> get missed => missedStreak.keys.toSet();

  int get answeredCount => attempts.length;

  int get totalCorrect {
    var n = 0;
    for (final v in correct.values) {
      n += v;
    }
    return n;
  }

  int get totalAttempts {
    var n = 0;
    for (final v in attempts.values) {
      n += v;
    }
    return n;
  }

  double get accuracy => totalAttempts == 0 ? 0 : totalCorrect / totalAttempts;

  /// Accuracy over the questions the card beside it counts.
  ///
  /// `accuracy` is correct answers over attempts, which answers "are my retries
  /// improving" - a different question from the one a reader asks when the two
  /// figures sit side by side. Printed next to a count of unique questions it
  /// read "50 answered, 81%" when 42 of those 50 were right, because two
  /// questions had been answered twice. Both numbers were true; the pair was
  /// not. This one is over the same set as the count.
  double get accuracyOverAnswered =>
      answeredCount == 0 ? 0 : correct.length / answeredCount;

  static String _today() {
    final d = DateTime.now();
    return '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
  }

  /// Finished exam-mode sessions today (local date), every kind.
  int get examsToday {
    final t = _today();
    return exams.where((e) => e.dateIso.startsWith(t)).length;
  }

  /// Finished FREE-tier mock exams today: the full mock, the mixed paper
  /// and per-domain papers. Challenge and diagnostic are Pro modes and
  /// never consume the free mock, so they are not counted here.
  int get mocksToday {
    final t = _today();
    return exams
        .where(
          (e) =>
              e.dateIso.startsWith(t) &&
              e.categoryId != 'challenge' &&
              e.categoryId != 'diagnostic',
        )
        .length;
  }

  int get todayCount => daily[_today()] ?? 0;

  int get streak {
    var n = 0;
    var day = DateTime.now();
    if ((daily[_today()] ?? 0) == 0) {
      day = day.subtract(const Duration(days: 1));
    }
    while (true) {
      final key =
          '${day.year.toString().padLeft(4, '0')}-'
          '${day.month.toString().padLeft(2, '0')}-'
          '${day.day.toString().padLeft(2, '0')}';
      if ((daily[key] ?? 0) > 0) {
        n++;
        day = day.subtract(const Duration(days: 1));
      } else {
        break;
      }
    }
    return n;
  }

  ProgressData copyWith({
    Map<String, int>? attempts,
    Map<String, int>? correct,
    Map<String, int>? missedStreak,
    Set<String>? bookmarks,
    List<ExamResult>? exams,
    Map<String, int>? daily,
    String? themeCode,
    int? dailyGoal,
    bool? onboarded,
    String? targetClass,
    Set<String>? endorsements,
    bool? disclaimerAccepted,
    String? lastCategory,
    String? localeCode,
    String? testWindow,
    bool? firstPaywallShown,
    bool? resultPaywallShown,
    bool? welcomeShown,
    Map<String, int>? rewardedUnlocks,
  }) {
    return ProgressData(
      attempts: attempts ?? this.attempts,
      correct: correct ?? this.correct,
      missedStreak: missedStreak ?? this.missedStreak,
      bookmarks: bookmarks ?? this.bookmarks,
      exams: exams ?? this.exams,
      daily: daily ?? this.daily,
      themeCode: themeCode ?? this.themeCode,
      dailyGoal: dailyGoal ?? this.dailyGoal,
      onboarded: onboarded ?? this.onboarded,
      targetClass: targetClass ?? this.targetClass,
      endorsements: endorsements ?? this.endorsements,
      disclaimerAccepted: disclaimerAccepted ?? this.disclaimerAccepted,
      lastCategory: lastCategory ?? this.lastCategory,
      localeCode: localeCode ?? this.localeCode,
      testWindow: testWindow ?? this.testWindow,
      firstPaywallShown: firstPaywallShown ?? this.firstPaywallShown,
      resultPaywallShown: resultPaywallShown ?? this.resultPaywallShown,
      welcomeShown: welcomeShown ?? this.welcomeShown,
      rewardedUnlocks: rewardedUnlocks ?? this.rewardedUnlocks,
    );
  }
}

class ProgressNotifier extends Notifier<ProgressData> {
  static const _key = 'progress_v1';

  @override
  ProgressData build() {
    final prefs = ref.watch(prefsProvider);
    try {
      final raw = prefs.getString(_key);
      if (raw == null) return const ProgressData();
      final j = jsonDecode(raw) as Map<String, dynamic>;
      Map<String, int> mapOf(String k) =>
          ((j[k] as Map<String, dynamic>?) ?? {}).map(
            (key, value) => MapEntry(key, (value as num).toInt()),
          );
      return ProgressData(
        attempts: mapOf('attempts'),
        correct: mapOf('correct'),
        missedStreak: mapOf('missedStreak'),
        bookmarks: ((j['bookmarks'] as List<dynamic>?) ?? [])
            .cast<String>()
            .toSet(),
        exams: ((j['exams'] as List<dynamic>?) ?? [])
            .map((e) => ExamResult.fromJson(e as Map<String, dynamic>))
            .toList(),
        daily: mapOf('daily'),
        themeCode: j['themeCode'] as String? ?? 'system',
        dailyGoal: j['dailyGoal'] as int? ?? AppConfig.defaultDailyGoal,
        onboarded: j['onboarded'] as bool? ?? false,
        targetClass: j['targetClass'] as String? ?? 'A',
        endorsements: ((j['endorsements'] as List<dynamic>?) ?? [])
            .cast<String>()
            .toSet(),
        disclaimerAccepted: j['disclaimerAccepted'] as bool? ?? false,
        lastCategory: j['lastCategory'] as String? ?? '',
        localeCode: j['localeCode'] as String? ?? 'system',
        testWindow: j['testWindow'] as String? ?? '',
        firstPaywallShown: j['firstPaywallShown'] as bool? ?? false,
        resultPaywallShown: j['resultPaywallShown'] as bool? ?? false,
        welcomeShown: j['welcomeShown'] as bool? ?? false,
        rewardedUnlocks: mapOf('rewardedUnlocks'),
      );
    } catch (_) {
      // Any corrupt or mistyped stored value (TypeError included, which
      // 'on Exception' misses) falls back to a fresh state instead of
      // crashing every launch after the first.
      return const ProgressData();
    }
  }

  Future<void> _save() async {
    final prefs = ref.read(prefsProvider);
    final s = state;
    await prefs.setString(
      ProgressNotifier._key,
      jsonEncode({
        'attempts': s.attempts,
        'correct': s.correct,
        'missedStreak': s.missedStreak,
        'bookmarks': s.bookmarks.toList(),
        'exams': s.exams.map((e) => e.toJson()).toList(),
        'daily': s.daily,
        'themeCode': s.themeCode,
        'dailyGoal': s.dailyGoal,
        'onboarded': s.onboarded,
        'targetClass': s.targetClass,
        'endorsements': s.endorsements.toList(),
        'disclaimerAccepted': s.disclaimerAccepted,
        'lastCategory': s.lastCategory,
        'localeCode': s.localeCode,
        'testWindow': s.testWindow,
        'firstPaywallShown': s.firstPaywallShown,
        'resultPaywallShown': s.resultPaywallShown,
        'welcomeShown': s.welcomeShown,
        'rewardedUnlocks': s.rewardedUnlocks,
      }),
    );
  }

  /// Record one answered question. Returns nothing; updates stats,
  /// missed queue and daily activity.
  Future<void> recordAnswer(String questionId, bool isCorrect) async {
    final s = state;
    final attempts = Map<String, int>.from(s.attempts)
      ..[questionId] = (s.attempts[questionId] ?? 0) + 1;
    final correct = Map<String, int>.from(s.correct);
    final missed = Map<String, int>.from(s.missedStreak);
    if (isCorrect) {
      correct[questionId] = (s.correct[questionId] ?? 0) + 1;
      if (missed.containsKey(questionId)) {
        final n = missed[questionId]! + 1;
        if (n >= 2) {
          missed.remove(questionId);
        } else {
          missed[questionId] = n;
        }
      }
    } else {
      missed[questionId] = 0;
    }
    final today = ProgressData._today();
    final daily = Map<String, int>.from(s.daily)
      ..[today] = (s.daily[today] ?? 0) + 1;
    state = s.copyWith(
      attempts: attempts,
      correct: correct,
      missedStreak: missed,
      daily: daily,
    );
    await _save();
  }

  Future<void> toggleBookmark(String questionId) async {
    final b = Set<String>.from(state.bookmarks);
    if (!b.remove(questionId)) b.add(questionId);
    state = state.copyWith(bookmarks: b);
    await _save();
  }

  Future<void> recordExam(ExamResult result) async {
    state = state.copyWith(exams: [...state.exams, result]);
    await _save();
  }

  Future<void> setTheme(String code) async {
    state = state.copyWith(themeCode: code);
    await _save();
  }

  Future<void> setLocale(String code) async {
    state = state.copyWith(localeCode: code);
    await _save();
  }

  Future<void> setTestWindow(String w) async {
    state = state.copyWith(testWindow: w);
    await _save();
  }

  Future<void> markPaywall({bool? first, bool? result, bool? welcome}) async {
    state = state.copyWith(
      firstPaywallShown: first,
      resultPaywallShown: result,
      welcomeShown: welcome,
    );
    await _save();
  }

  /// A rewarded ad was earned: unlock [count] more questions in
  /// [domainId], on top of any earlier rewarded unlocks there.
  Future<void> addRewardedUnlock(String domainId, int count) async {
    if (count <= 0) return;
    final unlocks = Map<String, int>.from(state.rewardedUnlocks)
      ..[domainId] = (state.rewardedUnlocks[domainId] ?? 0) + count;
    state = state.copyWith(rewardedUnlocks: unlocks);
    await _save();
  }

  Future<void> setDailyGoal(int goal) async {
    state = state.copyWith(dailyGoal: goal);
    await _save();
  }

  Future<void> completeOnboarding(
    String targetClass,
    Set<String> endors,
  ) async {
    state = state.copyWith(
      onboarded: true,
      targetClass: targetClass,
      endorsements: endors,
    );
    await _save();
  }

  Future<void> acceptDisclaimer() async {
    state = state.copyWith(disclaimerAccepted: true);
    await _save();
  }

  Future<void> setLastCategory(String id) async {
    state = state.copyWith(lastCategory: id);
    await _save();
  }

  Future<void> resetAll() async {
    state = const ProgressData();
    await _save();
  }
}

final progressProvider = NotifierProvider<ProgressNotifier, ProgressData>(
  ProgressNotifier.new,
);
