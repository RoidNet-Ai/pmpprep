// Money the app derives rather than quotes.
//
// The paywall shows a per-week and per-month figure it works out itself from the
// store's price. Building that string by hand got two things wrong at once: the
// digits were always Latin, and toStringAsFixed(2) gives every currency two
// decimals, which is not true of the world. The yen has no minor unit and the
// Kuwaiti dinar has three, so a Kuwaiti buyer saw a price with the wrong number of
// decimals on the screen where they decide to pay.
//
// The decimals therefore come from the currency and the digits from the locale,
// both through intl's CLDR data, rather than from a list of special cases here.
import 'package:intl/intl.dart';

import 'digits.dart';
import '../format.dart';

/// [amount] in [currencyCode], written for [locale], with the number of decimals
/// the currency actually has.
///
/// [approximate] marks a figure the app worked out itself. A derived number is not
/// the charge, and it must not read like one: the store's own price is the price.
String formatMoney(
  double amount,
  String currencyCode,
  String locale, {
  bool approximate = false,
}) {
  // Latin digits in every language (owner rule), and the code is the store's: a
  // space keeps it apart from the amount the way the store writes it - USD 1.15,
  // not USD1.15. intl gives the right decimals; the formatter is made in
  // lib/core/format.dart, and the app's own digit rule still applies to the result.
  final text = localizeDigits(
      formatCurrency(amount, 'en',
          name: currencyCode, symbol: '$currencyCode '),
      locale.split('_').first);
  return approximate ? '\u2248 $text' : text;
}
