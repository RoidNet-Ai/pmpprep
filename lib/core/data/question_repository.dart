import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/question.dart';

/// Loads the offline question bank from bundled JSON assets.
class QuestionRepository {
  QuestionRepository({int? shuffleSeed}) : _rng = Random(shuffleSeed);

  static const String _manifestPath = 'assets/questions/manifest.json';
  static String _categoryPath(String id) => 'assets/questions/$id.json';

  List<QuizCategory>? _categories;
  final Map<String, List<Question>> _cache = {};
  final Random _rng;

  /// Categories with fewer questions than this are hidden everywhere until
  /// they are filled, so users never see a nearly empty endorsement test.
  static const int minQuestionsToShow = 10;

  Future<List<QuizCategory>> categories() async {
    if (_categories != null) return _categories!;
    final raw = await rootBundle.loadString(_manifestPath);
    final json = jsonDecode(raw) as Map<String, dynamic>;
    final all = (json['categories'] as List<dynamic>)
        .map((e) => QuizCategory.fromJson(e as Map<String, dynamic>))
        .toList();
    final shown = <QuizCategory>[];
    for (final c in all) {
      if ((await questionsFor(c.id)).length >= minQuestionsToShow) {
        shown.add(c);
      }
    }
    _categories = shown;
    return shown;
  }

  /// Questions of one category. A missing asset means the category has
  /// not shipped yet and returns an empty list.
  Future<List<Question>> questionsFor(String categoryId) async {
    if (_cache.containsKey(categoryId)) return _cache[categoryId]!;
    try {
      final raw = await rootBundle.loadString(_categoryPath(categoryId));
      final json = jsonDecode(raw) as Map<String, dynamic>;
      final list = (json['questions'] as List<dynamic>)
          .map((e) => Question.fromJson(categoryId, e as Map<String, dynamic>))
          .map((q) => q.shuffled(_rng))
          .toList();
      _cache[categoryId] = list;
      return list;
    } on Exception {
      _cache[categoryId] = const [];
      return const [];
    }
  }

  Future<List<Question>> allQuestions() async {
    final cats = await categories();
    final out = <Question>[];
    for (final c in cats) {
      out.addAll(await questionsFor(c.id));
    }
    return out;
  }

  Future<int> totalCount() async => (await allQuestions()).length;

  Future<List<Question>> search(String query) async {
    final q = query.trim().toLowerCase();
    if (q.length < 2) return const [];
    return (await allQuestions())
        .where(
          (x) =>
              x.question.toLowerCase().contains(q) ||
              x.choices.any((c) => c.toLowerCase().contains(q)) ||
              x.explanation.toLowerCase().contains(q),
        )
        .toList();
  }
}

final questionRepositoryProvider = Provider<QuestionRepository>(
  (ref) => QuestionRepository(),
);

final categoriesProvider = FutureProvider<List<QuizCategory>>(
  (ref) => ref.watch(questionRepositoryProvider).categories(),
);

final categoryQuestionsProvider = FutureProvider.family<List<Question>, String>(
  (ref, id) => ref.watch(questionRepositoryProvider).questionsFor(id),
);

final allQuestionsProvider = FutureProvider<List<Question>>(
  (ref) => ref.watch(questionRepositoryProvider).allQuestions(),
);
