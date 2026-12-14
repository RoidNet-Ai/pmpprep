// Every locale block must cover every key, with no silent EN fallback:
// a missing key would render English inside a non-English UI unnoticed.
import 'package:flutter_test/flutter_test.dart';

import 'package:pmpprep/core/l10n/strings.dart';

void main() {
  test('all locale tables cover all keys, no empty values', () {
    final table = Strings.debugTable;
    expect(table.containsKey('en'), true);
    final enKeys = table['en']!.keys.toSet();
    expect(enKeys, isNotEmpty);
    for (final entry in table.entries) {
      final keys = entry.value.keys.toSet();
      final missing = enKeys.difference(keys);
      final extra = keys.difference(enKeys);
      expect(
        missing,
        isEmpty,
        reason: "locale '${entry.key}' misses keys: $missing",
      );
      expect(
        extra,
        isEmpty,
        reason: "locale '${entry.key}' has keys EN lacks: $extra",
      );
      for (final k in keys) {
        expect(
          entry.value[k]!.trim(),
          isNotEmpty,
          reason: "locale '${entry.key}' key '$k' is blank",
        );
      }
    }
  });
}
