import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pmpprep/core/l10n/dates.dart';

/// A date a person reads goes through the app's formatter. A date field sliced
/// with substring is the machine form: fine in a key, wrong in a row someone
/// scrolls.
void main() {
  test('readableIsoDate formats in both languages', () {
    expect(readableIsoDate('2026-12-18T07:00:00.000', 'en'), '18 Dec 2026');
    expect(readableIsoDate('2026-12-18', 'ar'), '18 ديسمبر 2026');
    expect(readableIsoDate('not a date', 'en'), 'not a date');
  });

  test('no screen slices a date field into the machine form', () {
    final offenders = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i];
        if (line.trimLeft().startsWith('//')) continue;
        final slices =
            RegExp(r'[dD]ate\w*\.substring\(0,\s*10\)').hasMatch(line) ||
            RegExp(r'[dD]ate\w*\.split\(\.T\.\)').hasMatch(line);
        if (slices) offenders.add('${f.path}:${i + 1}  ${line.trim()}');
      }
    }
    expect(
      offenders,
      isEmpty,
      reason: 'use readableIsoDate:\n${offenders.join('\n')}',
    );
  });
}
