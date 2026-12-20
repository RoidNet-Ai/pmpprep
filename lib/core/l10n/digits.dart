/// Latin digits everywhere (owner rule, 2026-12-15): every numeral a user
/// reads is 0-9 in every language, Arabic included. Arabic-Indic digits
/// that arrive from a store price, a locale formatter or old content are
/// converted back to Latin; nothing converts the other way.
const _arabicIndic = '٠١٢٣٤٥٦٧٨٩';

/// [s] with any Arabic-Indic digits, decimal separator and percent sign
/// written in Latin form. Everything else is untouched.
String toLatinDigits(String s) {
  final buf = StringBuffer();
  for (final c in s.split('')) {
    final i = _arabicIndic.indexOf(c);
    if (i >= 0) {
      buf.write(i);
    } else if (c == '٫') {
      buf.write('.');
    } else if (c == '٪') {
      buf.write('%');
    } else {
      buf.write(c);
    }
  }
  return buf.toString();
}

/// Legacy name kept for the call sites that grew up with it. It now does
/// the opposite of what the name says: the fleet rule changed to Latin
/// digits in every language. New code uses [toLatinDigits].
String toArabicDigits(String s) => toLatinDigits(s);

/// Digits for the current language: Latin, in Arabic too.
String localizeDigits(String s, String languageCode) => toLatinDigits(s);

final _latinRun = RegExp(
  r'[A-Za-z0-9][A-Za-z0-9\-._/+]*([ \t]+[A-Za-z0-9][A-Za-z0-9\-._/+]*)*',
);
final _hasLetter = RegExp(r'[A-Za-z]');
final _technicalLiteral = RegExp(r'\d{1,3}(\.\d{1,3}){3}(/\d{1,2})?');

bool _isProtected(String run) =>
    _hasLetter.hasMatch(run) || _technicalLiteral.hasMatch(run);

/// [s] with every Latin name (SHA-256, TLS 1.2, an IP address) removed, so
/// a test can look at the prose numerals on their own.
String withoutLatinNames(String s) => s.replaceAllMapped(
  _latinRun,
  (m) => _isProtected(m.group(0)!) ? '' : m.group(0)!,
);
