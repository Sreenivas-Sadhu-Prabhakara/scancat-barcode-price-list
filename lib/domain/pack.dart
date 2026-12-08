/// Net quantity: reading "500 g", "1.5 L", "6 x 200 ml" or "10 N" into an
/// exact amount, writing it back in standard units, and the unit price.
///
/// Quantities are held as an integer number of **thousandths** of the base
/// unit (gram, millilitre, centimetre, piece), so "1.255 kg", "7.5 ml" and
/// "2.25 L" are all exact and nothing is a binary float.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

import 'money.dart';

/// What is being measured, and its base unit.
enum Dimension {
  mass('g'),
  volume('ml'),
  length('cm'),
  count('pc');

  const Dimension(this.baseUnit);
  final String baseUnit;
}

/// Every unit spelling accepted, with its dimension and its size in
/// thousandths of the base unit.
const Map<String, (Dimension, int)> _units = {
  'mg': (Dimension.mass, 1),
  'g': (Dimension.mass, 1000),
  'gm': (Dimension.mass, 1000),
  'gms': (Dimension.mass, 1000),
  'gram': (Dimension.mass, 1000),
  'grams': (Dimension.mass, 1000),
  'gr': (Dimension.mass, 1000),
  'kg': (Dimension.mass, 1000000),
  'kgs': (Dimension.mass, 1000000),
  'kilo': (Dimension.mass, 1000000),
  'ml': (Dimension.volume, 1000),
  'mL': (Dimension.volume, 1000),
  'cc': (Dimension.volume, 1000),
  'cl': (Dimension.volume, 10000),
  'l': (Dimension.volume, 1000000),
  'lt': (Dimension.volume, 1000000),
  'ltr': (Dimension.volume, 1000000),
  'litre': (Dimension.volume, 1000000),
  'liter': (Dimension.volume, 1000000),
  'litres': (Dimension.volume, 1000000),
  'liters': (Dimension.volume, 1000000),
  'mm': (Dimension.length, 100),
  'cm': (Dimension.length, 1000),
  'm': (Dimension.length, 100000),
  'n': (Dimension.count, 1000),
  'no': (Dimension.count, 1000),
  'nos': (Dimension.count, 1000),
  'pc': (Dimension.count, 1000),
  'pcs': (Dimension.count, 1000),
  'piece': (Dimension.count, 1000),
  'pieces': (Dimension.count, 1000),
  'u': (Dimension.count, 1000),
  'unit': (Dimension.count, 1000),
  'units': (Dimension.count, 1000),
  's': (Dimension.count, 1000), // "10s", as on blister and sachet strips
};

/// One package's net quantity.
class NetQuantity {
  const NetQuantity(this.dimension, this.milli, {this.packs = 1});

  final Dimension dimension;

  /// Total net quantity in thousandths of [Dimension.baseUnit].
  final int milli;

  /// How many inner packs make it up ("6 x 200 ml" has 6). Display only.
  final int packs;

  /// Quantity of one inner pack.
  int get perPackMilli => milli ~/ packs;

  /// In standard units: `500 g`, `1.5 kg`, `200 ml`, `1 L`, `2 m`, `10 N`;
  /// for a multipack `6 x 200 ml (1.2 L)`.
  String get label {
    final total = formatQuantity(dimension, milli);
    if (packs <= 1) return total;
    return '$packs x ${formatQuantity(dimension, perPackMilli)} ($total)';
  }

  /// Total in the export's unit columns: value and unit, e.g. `1.5`, `kg`.
  (String, String) get standard => _standardParts(dimension, milli);

  @override
  bool operator ==(Object other) =>
      other is NetQuantity &&
      other.dimension == dimension &&
      other.milli == milli &&
      other.packs == packs;

  @override
  int get hashCode => Object.hash(dimension, milli, packs);

  @override
  String toString() => label;
}

/// `1500` thousandths → `1.5`, without trailing zeros.
String _decimal(int value, int scale) {
  final whole = value ~/ scale;
  var frac = (value % scale).toString().padLeft('$scale'.length - 1, '0');
  frac = frac.replaceFirst(RegExp(r'0+$'), '');
  return frac.isEmpty ? '$whole' : '$whole.$frac';
}

(String, String) _standardParts(Dimension d, int milli) {
  switch (d) {
    case Dimension.mass:
      if (milli >= 1000000) return (_decimal(milli, 1000000), 'kg');
      if (milli < 1000) return (_decimal(milli, 1), 'mg');
      return (_decimal(milli, 1000), 'g');
    case Dimension.volume:
      if (milli >= 1000000) return (_decimal(milli, 1000000), 'L');
      return (_decimal(milli, 1000), 'ml');
    case Dimension.length:
      if (milli >= 100000) return (_decimal(milli, 100000), 'm');
      return (_decimal(milli, 1000), 'cm');
    case Dimension.count:
      return (_decimal(milli, 1000), 'N');
  }
}

/// [milli] thousandths of [d]'s base unit in its standard unit.
String formatQuantity(Dimension d, int milli) {
  final (value, unit) = _standardParts(d, milli);
  return '$value $unit';
}

/// Parses a decimal like `1.255` into thousandths × [unitMilli] exactly, or
/// null if that would need a fraction of a thousandth.
int? _scale(String number, int unitMilli) {
  final parts = number.split('.');
  final whole = int.tryParse(parts[0].isEmpty ? '0' : parts[0]);
  if (whole == null) return null;
  var value = whole * unitMilli;
  if (parts.length == 2) {
    final f = parts[1];
    if (f.length > 6) return null;
    final fracValue = int.parse(f) * unitMilli;
    var denom = 1;
    for (var i = 0; i < f.length; i++) {
      denom *= 10;
    }
    if (fracValue % denom != 0) return null;
    value += fracValue ~/ denom;
  }
  return value;
}

/// The largest net quantity accepted: 10,000 kg / L / pieces. Bigger is a
/// typo, and the cap keeps unit-price arithmetic inside an `int`.
const int maxQuantityMilli = 10000 * 1000000;

/// Reads a pack description into a [NetQuantity], or null if it cannot be
/// read with certainty.
///
/// Accepts `500 g`, `500g`, `1.5 kg`, `1,000 ml`, `1 L`, `6 x 200 ml`,
/// `200 ml x 6`, `6x200ml`, `10 N`, `10 pcs`, `10s`. A blank or unreadable
/// pack is null — the shopkeeper types it rather than the app guessing.
NetQuantity? parsePack(String raw) {
  var s = raw.trim().replaceAll(',', '').replaceAll('×', 'x');
  if (s.isEmpty) return null;
  const numRe = r'(\d+(?:\.\d+)?|\.\d+)';
  const unit = r'([a-zA-Z]+)';
  int packs = 1;
  String number;
  String unitText;
  final multi1 = RegExp(
    '^(\\d+)\\s*x\\s*$numRe\\s*$unit\$',
    caseSensitive: false,
  ).firstMatch(s);
  final multi2 = RegExp(
    '^$numRe\\s*$unit\\s*x\\s*(\\d+)\$',
    caseSensitive: false,
  ).firstMatch(s);
  final single = RegExp('^$numRe\\s*$unit\\.?\$').firstMatch(s);
  if (multi1 != null) {
    packs = int.parse(multi1.group(1)!);
    number = multi1.group(2)!;
    unitText = multi1.group(3)!;
  } else if (multi2 != null) {
    number = multi2.group(1)!;
    unitText = multi2.group(2)!;
    packs = int.parse(multi2.group(3)!);
  } else if (single != null) {
    number = single.group(1)!;
    unitText = single.group(2)!;
  } else {
    return null;
  }
  final u = _units[unitText] ?? _units[unitText.toLowerCase()];
  if (u == null || packs < 1 || packs > 1000) return null;
  final each = _scale(number, u.$2);
  if (each == null || each <= 0) return null;
  final total = each * packs;
  if (total > maxQuantityMilli) return null;
  return NetQuantity(u.$1, total, packs: packs);
}

/// Which quantity a unit price is quoted per.
enum UnitPriceBasis {
  /// Per kilogram, litre, metre, or piece.
  perStandardUnit,

  /// Per 100 g, 100 ml, or metre / piece (no "100 pieces").
  per100,
}

/// The unit a unit price is quoted per, and its size in thousandths of the
/// base unit.
(String, int) unitPriceUnit(Dimension d, UnitPriceBasis basis) {
  final hundred = basis == UnitPriceBasis.per100;
  return switch (d) {
    Dimension.mass => hundred ? ('100 g', 100000) : ('kg', 1000000),
    Dimension.volume => hundred ? ('100 ml', 100000) : ('L', 1000000),
    Dimension.length => ('m', 100000),
    Dimension.count => ('N', 1000),
  };
}

/// A price per kg / L / m / piece (or per 100 g / 100 ml), in minor units,
/// rounded half up to the paisa or centavo.
class UnitPrice {
  const UnitPrice(this.minor, this.per, this.perMilli);
  final int minor;

  /// Size of [per] in thousandths of the base unit.
  final int perMilli;

  /// `kg`, `100 g`, `L`, `100 ml`, `m`, `N`.
  final String per;

  String format(Currency c) => '${formatMoney(minor, c)}/$per';
}

/// The unit price of a pack of [qty] selling at [priceMinor].
UnitPrice unitPriceOf(int priceMinor, NetQuantity qty, UnitPriceBasis basis) {
  final (per, perMilli) = unitPriceUnit(qty.dimension, basis);
  // priceMinor <= 1e9 and perMilli <= 1e6, so the product fits in an int.
  return UnitPrice(
    divRoundHalfUp(priceMinor * perMilli, qty.milli),
    per,
    perMilli,
  );
}
