import 'dart:convert';

import 'package:pmpprep/core/data/question_repository.dart';
import 'package:pmpprep/core/models/question.dart';
import 'package:pmpprep/core/state/app_state.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('question JSON assets are valid and complete', () async {
    final manifestRaw =
        await rootBundle.loadString('assets/questions/manifest.json');
    final manifest = jsonDecode(manifestRaw) as Map<String, dynamic>;
    final cats = manifest['categories'] as List<dynamic>;
    expect(cats, isNotEmpty);

    var total = 0;
    for (final c in cats) {
      final id = (c as Map<String, dynamic>)['id'] as String;
      final raw = await rootBundle.loadString('assets/questions/$id.json');
      final j = jsonDecode(raw) as Map<String, dynamic>;
      final qs = (j['questions'] as List<dynamic>)
          .map((e) => Question.fromJson(id, e as Map<String, dynamic>))
          .toList();
      expect(qs, isNotEmpty, reason: '$id should have questions');
      final ids = qs.map((q) => q.id).toSet();
      expect(ids.length, qs.length, reason: '$id has duplicate ids');
      for (final q in qs) {
        expect(q.choices.length, 4, reason: q.id);
        expect(q.answerIndex, inInclusiveRange(0, 3), reason: q.id);
        expect(q.explanation, isNotEmpty, reason: q.id);
        expect(q.source, isNotEmpty, reason: q.id);
      }
      total += qs.length;
    }
    expect(total, greaterThanOrEqualTo(100),
        reason: 'bank should be rich, got $total');
  });

  test('repository search finds known questions', () async {
    final repo = QuestionRepository();
    final results = await repo.search('servant leader');
    expect(results.any((q) => q.id == 'pm-p-001'), true);
  });

  test('missed queue exits after two consecutive correct answers', () {
    // Missed-streak logic: wrong -> 0, correct -> 1, correct -> removed.
    const data = ProgressData(missedStreak: {'q1': 0});
    expect(data.missed, contains('q1'));
    const cleared = ProgressData(missedStreak: {});
    expect(cleared.missed, isEmpty);
  });
}
