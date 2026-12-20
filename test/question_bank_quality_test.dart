// Guards the shipped PMP bank: exact domain sizes, no duplicate stems,
// balanced answer slots, and per-option rationales on the newest items.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('bank is 2000 questions with balanced, explained answers', () {
    const expected = {
      'people': 559,
      'process': 681,
      'business': 386,
      'agile': 374,
    };
    final stems = <String>{};
    final ids = <String>{};
    var total = 0;
    var withWhy = 0;
    for (final entry in expected.entries) {
      final doc = jsonDecode(
        File('assets/questions/${entry.key}.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      final questions = (doc['questions'] as List).cast<Map<String, dynamic>>();
      expect(questions.length, entry.value, reason: entry.key);
      final slots = <int, int>{};
      for (final q in questions) {
        total++;
        expect(ids.add(q['id'] as String), isTrue, reason: 'dup id ${q['id']}');
        final stem = (q['q'] as String).toLowerCase().trim();
        expect(stems.add(stem), isTrue, reason: 'dup stem ${q['id']}');
        final choices = (q['choices'] as List).cast<String>();
        expect(choices.length, 4, reason: q['id'] as String);
        expect(choices.toSet().length, 4, reason: 'dup choice ${q['id']}');
        final answer = q['answer'] as int;
        expect(answer, inInclusiveRange(0, 3), reason: q['id'] as String);
        slots[answer] = (slots[answer] ?? 0) + 1;
        expect(
          (q['explanation'] as String).length,
          greaterThan(30),
          reason: q['id'] as String,
        );
        expect((q['source'] as String), isNotEmpty, reason: q['id'] as String);
        final why = q['why'] as List<dynamic>?;
        if (why != null) {
          withWhy++;
          expect(why.length, 4, reason: q['id'] as String);
          for (final reason in why) {
            expect(
              (reason as String).length,
              greaterThan(10),
              reason: q['id'] as String,
            );
          }
          expect(
            (why[answer] as String).startsWith('Best:'),
            isTrue,
            reason: 'why must mark best option ${q['id']}',
          );
        }
      }
      // No answer slot may dominate a domain.
      for (final count in slots.values) {
        expect(
          count / questions.length,
          lessThan(0.35),
          reason: '${entry.key} slot balance $slots',
        );
      }
    }
    expect(total, 2000);
    expect(withWhy, greaterThanOrEqualTo(513));
  });
}
