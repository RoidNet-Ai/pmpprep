// Guards against longest-answer bias: the correct choice must not be the
// longest option in most questions, or a test-taker can game the quiz by
// always picking the longest one. Generated for all factory quiz apps.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('correct choice is the longest option in at most 45% of questions', () {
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
    var longest = 0;
    final perFile = <String, double>{};
    for (final f in files) {
      final d = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
      final qs = (d['questions'] as List).cast<Map<String, dynamic>>();
      var fTotal = 0;
      var fLongest = 0;
      for (final q in qs) {
        final choices = (q['choices'] as List).cast<String>();
        final a = q['answer'] as int;
        // Strictly longest: a tie gives no exploitable signal, so only a
        // correct choice longer than every distractor counts as biased.
        final cl = choices[a].length;
        var strictlyLongest = true;
        for (var i = 0; i < choices.length; i++) {
          if (i != a && choices[i].length >= cl) strictlyLongest = false;
        }
        total++;
        fTotal++;
        if (strictlyLongest) {
          longest++;
          fLongest++;
        }
      }
      perFile[f.path] = fLongest / fTotal;
    }
    for (final e in perFile.entries) {
      expect(
        e.value,
        lessThanOrEqualTo(0.45),
        reason:
            '${e.key}: correct choice is longest in ${(e.value * 100).round()}% of questions',
      );
    }
    expect(
      longest / total,
      lessThanOrEqualTo(0.45),
      reason:
          'overall: correct choice is longest in ${(100 * longest / total).round()}% of $total questions',
    );
  });
}
