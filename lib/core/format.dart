import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

/// The only place a date, a time or a number becomes text.
///
/// The owner rule is Latin digits (0-9) in every language, with only the
/// currency symbol and the month name localized. Two things make that harder
/// than it reads: intl hands an Arabic month name AND Arabic-Indic digits
/// together, so formatting with the language and formatting with Latin digits
/// are not the same call; and MaterialLocalizations formats a time before any
/// code of ours sees the string, so wrapping our own formatters is not enough.
///
/// So: format here, and normalize the digits of whatever comes back.
///
/// A DateFormat, NumberFormat or MaterialLocalizations.formatX call anywhere
/// else in lib/ is red. roidnet-workflows runs that gate on every push, against
/// a per-repo allowlist that only shrinks - so this file is the way to format,
/// not a suggestion. A unit test that formats a date outside a widget tree has
/// to call initializeDateFormatting first, the way MaterialApp does for the app.

/// Latin digits in every language: U+0660-0669 and U+06F0-06F9 to 0-9.
String latinDigits(String text) =>
    text.replaceAllMapped(RegExp(r'[\u0660-\u0669\u06F0-\u06F9]'), (m) {
      final c = m[0]!.codeUnitAt(0);
      return '${c >= 0x6F0 ? c - 0x6F0 : c - 0x660}';
    });

/// The locale a number formatter may take: never Arabic, because its digits are
/// the thing being kept out. Other locales keep their own separators.
String _numberLocale(String languageCode) =>
    languageCode == 'ar' ? 'en' : languageCode;

/// The locale a date formatter may take. `en` becomes `en_US` because intl's
/// built-in symbols are keyed by region: DateFormat('d MMM y') works with no
/// locale at all, and DateFormat('d MMM y', 'en') throws "locale data has not
/// been initialized" in anything that has not loaded the symbols - a unit test,
/// or a report built before MaterialApp. The month name is the same either way.
String _dateLocale(String languageCode) =>
    languageCode == 'en' ? 'en_US' : languageCode;

/// A date with a localized month name and Latin digits, e.g. 23 ديسمبر 2026.
String formatDate(
  DateTime date,
  String languageCode, {
  String pattern = 'd MMM y',
}) => latinDigits(DateFormat(pattern, _dateLocale(languageCode)).format(date));

/// A date or a time in a fixed pattern, with no locale asked for at all.
///
/// For a file name, a spreadsheet cell or a PDF column: the pattern carries no
/// word of any language - only digits, a dash and a colon - so a locale would
/// add nothing except a dependency on loaded symbols. This is the one that works
/// with nothing initialized, which is what an exporter needs.
String formatFixed(DateTime date, String pattern) =>
    latinDigits(DateFormat(pattern).format(date));

/// A date and a time, both normalized.
String formatDateTime(
  DateTime date,
  String languageCode, {
  String pattern = 'd MMM y',
  String timePattern = 'HH:mm',
}) => latinDigits(
  DateFormat('$pattern $timePattern', _dateLocale(languageCode)).format(date),
);

/// A time the way Material draws it - which is where Arabic-Indic digits
/// otherwise arrive from outside this app's code.
String formatTime(BuildContext context, TimeOfDay time, String languageCode) {
  final localizations = MaterialLocalizations.of(context);
  final always24 = MediaQuery.alwaysUse24HourFormatOf(context);
  return latinDigits(
    localizations.formatTimeOfDay(time, alwaysUse24HourFormat: always24),
  );
}

/// Material's own date - the medium one, or the short one for a chart axis.
///
/// This is the second place Arabic-Indic digits arrive from outside the app's
/// code, after formatTimeOfDay: the pattern is Material's and the digits are the
/// locale's, so nothing of ours has run when the string is made. The call lives
/// here and the digits are normalized here, which is the whole point of the file.
String formatMaterialDate(
  BuildContext context,
  DateTime date, {
  bool short = false,
}) {
  final localizations = MaterialLocalizations.of(context);
  return latinDigits(
    short
        ? localizations.formatShortDate(date)
        : localizations.formatMediumDate(date),
  );
}

/// A date in one of intl's skeletons - the named constructors, which build a
/// formatter and format exactly as a literal pattern does, and which the gate
/// could not see until 26 December. The skeleton is named here rather than
/// constructed at the call site, and an unknown one throws instead of falling
/// back, so a new shape has to be added in one place.
String formatSkeleton(DateTime date, String locale, String skeleton) {
  final DateFormat formatter = switch (skeleton) {
    'yMMMd' => DateFormat.yMMMd(locale),
    'yMMMMd' => DateFormat.yMMMMd(locale),
    'MMMd' => DateFormat.MMMd(locale),
    'MMM' => DateFormat.MMM(locale),
    'E' => DateFormat.E(locale),
    'jm' => DateFormat.jm(locale),
    'yMd' => DateFormat.yMd(locale),
    _ => throw ArgumentError('skeleton not in the format module: $skeleton'),
  };
  return latinDigits(formatter.format(date));
}

/// A date and a time as one string, the way intl composes them: a skeleton with
/// another appended. The pairs are named here rather than composed at the call
/// site, for the same reason formatSkeleton names its skeletons - a new pair has
/// to be added in one place, and an unknown one throws instead of falling back.
String formatSkeletonWithTime(
  DateTime date,
  String locale,
  String skeleton,
  String timeSkeleton,
) {
  final DateFormat formatter = switch ('$skeleton+$timeSkeleton') {
    'yMMMd+Hm' => DateFormat.yMMMd(locale).add_Hm(),
    'yMMMd+jm' => DateFormat.yMMMd(locale).add_jm(),
    _ => throw ArgumentError(
      'skeleton pair not in the format module: $skeleton+$timeSkeleton',
    ),
  };
  return latinDigits(formatter.format(date));
}

/// The locale's own decimal pattern, to a fixed number of places.
String formatDecimalDigits(num value, String locale, {int decimals = 2}) =>
    latinDigits(
      NumberFormat.decimalPatternDigits(
        locale: locale,
        decimalDigits: decimals,
      ).format(value),
    );

/// The locale's own decimal pattern, as many places as the value needs.
String formatDecimalPattern(num value, String locale) =>
    latinDigits(NumberFormat.decimalPattern(locale).format(value));

/// Money where the currency is named by its code and intl supplies the symbol
/// and the placement - simpleCurrency, which is what a paywall usually wants.
String formatSimpleCurrency(
  num value,
  String locale,
  String name, {
  int? decimals,
}) => latinDigits(
  NumberFormat.simpleCurrency(
    locale: locale,
    name: name,
    decimalDigits: decimals,
  ).format(value),
);

/// Money with a currency name and a symbol, formatted the way intl formats it.
String formatCurrency(
  num value,
  String locale, {
  String? symbol,
  String? name,
  int? decimals,
}) => latinDigits(
  NumberFormat.currency(
    locale: locale,
    symbol: symbol,
    name: name,
    decimalDigits: decimals,
  ).format(value),
);

/// A number in a locale the caller chooses, for an app whose own policy is
/// narrower than this module's. savingscircle.organizer and invoice format money
/// as 'en' for Turkish and German as well as Arabic - an amount reads 1,234.50
/// everywhere - and that decision belongs to them; what does not is building the
/// formatter. The pattern and the locale come in, the Latin digits come out.
String formatNumberIn(
  num value,
  String locale, {
  String pattern = '#,##0.##',
}) => latinDigits(NumberFormat(pattern, locale).format(value));

/// Material asks the delegate for a NumberFormat, not for a string:
/// twoDigitZeroPaddedFormat is part of the contract, so an app that builds the
/// delegate has to hand one back. This is the formatter the module would use.
NumberFormat twoDigitZeroPaddedFormat() => NumberFormat('00', 'en');

/// A count or a measurement. Latin digits in every language.
String formatNumber(
  num value,
  String languageCode, {
  String pattern = '#,##0.##',
}) => NumberFormat(pattern, _numberLocale(languageCode)).format(value);

/// An amount with its symbol: the number in Latin digits, the symbol localized.
String formatMoney(
  num value,
  String languageCode,
  String symbol, {
  int decimals = 2,
}) {
  final number = NumberFormat(
    decimals == 0 ? '#,##0' : '#,##0.${'0' * decimals}',
    _numberLocale(languageCode),
  ).format(value);
  return languageCode == 'ar' ? '$number\u00A0$symbol' : '$symbol$number';
}
