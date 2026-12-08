/// Money for the price list.
///
/// Every price is a whole number of **minor units** in an `int` — paise for
/// Indian rupees, centavos for Philippine pesos — so no price, and no unit
/// price worked out from one, ever drifts by a fraction of a paisa.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

/// How a currency groups the digits left of the decimal point.
enum DigitGrouping {
  /// Last three digits, then groups of two: `12,34,567`.
  indian,

  /// Groups of three: `1,234,567`.
  western,
}

/// The two currencies the app prices in. Both have 100 minor units.
enum Currency {
  inr('INR', '₹', DigitGrouping.indian),
  php('PHP', '₱', DigitGrouping.western);

  const Currency(this.code, this.symbol, this.grouping);

  /// ISO 4217 code.
  final String code;
  final String symbol;
  final DigitGrouping grouping;

  static const int minorUnitsPerMajor = 100;
}

/// Groups [digits] (only `0`-`9`) according to [grouping].
String groupDigits(String digits, DigitGrouping grouping) {
  if (digits.length <= 3) return digits;
  switch (grouping) {
    case DigitGrouping.western:
      return _groupFromRight(digits, 3);
    case DigitGrouping.indian:
      final last3 = digits.substring(digits.length - 3);
      final rest = digits.substring(0, digits.length - 3);
      return '${_groupFromRight(rest, 2)},$last3';
  }
}

String _groupFromRight(String digits, int size) {
  final out = <String>[];
  var end = digits.length;
  while (end > size) {
    out.insert(0, digits.substring(end - size, end));
    end -= size;
  }
  out.insert(0, digits.substring(0, end));
  return out.join(',');
}

/// `₹1,200`, `₹45.50`, `₱1,234.00` — a price list shows paise / centavos
/// only when there are some, except in the Philippines where price tags
/// conventionally carry two decimals ([alwaysCents]).
String formatMoney(
  int minor,
  Currency currency, {
  bool withSymbol = true,
  bool alwaysCents = false,
}) {
  final negative = minor < 0;
  final abs = negative ? -minor : minor;
  final major = abs ~/ Currency.minorUnitsPerMajor;
  final frac = abs % Currency.minorUnitsPerMajor;
  final body = StringBuffer(groupDigits('$major', currency.grouping));
  if (frac != 0 || alwaysCents) {
    body.write('.${frac.toString().padLeft(2, '0')}');
  }
  return '${negative ? '-' : ''}${withSymbol ? currency.symbol : ''}$body';
}

/// `200` or `200.50`: what goes back into a text field to be edited.
String minorToInputString(int minor) {
  final major = minor ~/ Currency.minorUnitsPerMajor;
  final frac = minor % Currency.minorUnitsPerMajor;
  return frac == 0 ? '$major' : '$major.${frac.toString().padLeft(2, '0')}';
}

/// `200.00`: a plain decimal a spreadsheet reads back as a number.
String minorToDecimalString(int minor) {
  final major = minor ~/ Currency.minorUnitsPerMajor;
  final frac = (minor % Currency.minorUnitsPerMajor).toString().padLeft(2, '0');
  return '$major.$frac';
}

/// The largest price one item may carry: 1,00,00,000 (one crore / ten
/// million) in major units. Anything bigger is a slipped finger, and the cap
/// keeps unit-price arithmetic far from `int` overflow.
const int maxPriceMinor = 1000000000;

/// Reads a typed price into minor units, or `null` if it is not a price.
///
/// Accepts `45`, `45.5`, `45.50`, `1,200`, `₹45`, `Rs 45`, `₱45.75`, `P45`,
/// `45/-`. More than two decimals is refused rather than silently rounded,
/// and so is anything over [maxPriceMinor] or below zero.
int? parsePrice(String raw) {
  var s = raw.trim().toLowerCase();
  for (final marker in const ['₹', '₱', 'rs.', 'rs', 'inr', 'php', 'p']) {
    if (s.startsWith(marker)) {
      s = s.substring(marker.length);
      break;
    }
  }
  if (s.endsWith('/-')) s = s.substring(0, s.length - 2);
  s = s.replaceAll(',', '').trim();
  final m = RegExp(r'^(\d{1,9})(?:\.(\d{1,2}))?$').firstMatch(s);
  if (m == null) return null;
  final major = int.parse(m.group(1)!);
  final frac = m.group(2) == null ? 0 : int.parse(m.group(2)!.padRight(2, '0'));
  final minor = major * Currency.minorUnitsPerMajor + frac;
  return minor > maxPriceMinor ? null : minor;
}

/// `numerator / denominator` rounded half up, for non-negative operands.
int divRoundHalfUp(int numerator, int denominator) =>
    (2 * numerator + denominator) ~/ (2 * denominator);
