// Guards the answer-slot distribution: the correct choice must not sit in the
// same position for every question. Generated for all factory quiz apps.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('answer slot distribution is spread across choices', () {
    final dir = Directory('assets/questions');
    expect(dir.existsSync(), true, reason: 'assets/questions must exist');
    final files = dir
        .listSync()
        .whereType<File>()
        .where(
          (f) => f.path.endsWith('.json') && !f.path.endsWith('manifest.json'),
        )
        .toList();
    expect(files, isNotEmpty);
    var total = 0;
    final globalDist = <int, int>{};
    for (final f in files) {
      final d = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
      final qs = (d['questions'] as List).cast<Map<String, dynamic>>();
      final dist = <int, int>{};
      for (final q in qs) {
        final a = q['answer'] as int;
        dist[a] = (dist[a] ?? 0) + 1;
        globalDist[a] = (globalDist[a] ?? 0) + 1;
        expect(
          q['choices'][a],
          isNotEmpty,
          reason: 'correct choice text must exist (${q['id']})',
        );
      }
      total += qs.length;
      if (qs.length >= 16) {
        for (final e in dist.entries) {
          expect(
            e.value / qs.length,
            lessThanOrEqualTo(0.6),
            reason:
                '${f.path}: slot ${e.key} holds ${e.value}/${qs.length} answers',
          );
        }
      }
    }
    // Global: at least 3 distinct slots used overall.
    expect(
      globalDist.keys.length,
      greaterThanOrEqualTo(3),
      reason: 'answers must use at least 3 different slots ($globalDist)',
    );
    expect(total, greaterThan(0));
  });
}
