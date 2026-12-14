import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Guard: no ad-removal claims anywhere user-visible (store text, paywall
/// bullets, strings in any locale). Play policy forbids advertising the
/// removal of ads as a paid benefit in these apps.
void main() {
  test('no ad-removal claims in lib/, store/, fastlane/ or README', () {
    final banned = RegExp(
      'adFree|ad[- ]?free|remove ads|no ads|without ads|hide the banner|'
      'sin anuncios|eliminar anuncios|quitar anuncios|'
      'reklams\u0131z|reklam yok|reklamlar\u0131 kald\u0131r|tanpa iklan|'
      '\u0625\u0632\u0627\u0644\u0629 \u0627\u0644\u0625\u0639\u0644\u0627\u0646\u0627\u062a|'
      '\u0628\u062f\u0648\u0646 \u0625\u0639\u0644\u0627\u0646\u0627\u062a|'
      '\u0644\u0627 \u0625\u0639\u0644\u0627\u0646\u0627\u062a|'
      '\u0627\u0634\u062a\u0647\u0627\u0631\u0648\u06ba \u06a9\u06d2 \u0628\u063a\u06cc\u0631|'
      '\u0935\u093f\u091c\u094d\u091e\u093e\u092a\u0928',
      caseSensitive: false,
    );
    const exts = ['.dart', '.md', '.txt', '.arb', '.yaml'];
    final files = <File>[];
    for (final root in ['lib', 'store', 'fastlane']) {
      final dir = Directory(root);
      if (!dir.existsSync()) continue;
      files.addAll(
        dir
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => exts.any(f.path.endsWith)),
      );
    }
    if (File('README.md').existsSync()) files.add(File('README.md'));
    for (final f in files) {
      final m = banned.firstMatch(f.readAsStringSync());
      expect(m, isNull, reason: '${f.path} contains "${m?.group(0)}"');
    }
  });
}
