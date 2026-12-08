/// Retail barcodes: EAN-13, EAN-8, UPC-A, UPC-E and GTIN-14.
///
/// All of them are GS1 Global Trade Item Numbers (GTINs) with the same mod-10
/// check digit. A UPC-A `012345000065`, its EAN-13 form `0012345000065` and
/// its UPC-E short form `01234565` are one product, so every barcode is
/// reduced to one 14-digit [Gtin.key] before it is looked up or stored.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

/// The symbol a number was read as (or typed as).
enum GtinKind {
  ean13('EAN-13'),
  ean8('EAN-8'),
  upcA('UPC-A'),
  upcE('UPC-E'),
  gtin14('GTIN-14');

  const GtinKind(this.label);
  final String label;
}

/// What the GS1 prefix of a number says about it.
enum PrefixClass {
  /// A normal trade item number from a GS1 member organisation.
  trade,

  /// A restricted-circulation number (prefix 02, 04, 20–29; EAN-8 0 or 2):
  /// assigned inside one store or company, often a weighed item with the
  /// price or weight inside the code. Not the same product in another shop.
  restricted,

  /// A book (978/979, ISBN) or serial (977, ISSN).
  publication,

  /// A coupon or refund number (99x, 981–984), not a product.
  coupon,
}

/// A validated barcode.
class Gtin {
  const Gtin._(this.key, this.kind);

  /// The number as 14 digits, zero-padded on the left. Lookup key.
  final String key;

  /// How it was read.
  final GtinKind kind;

  /// The number the way people write it for its kind: 8 digits for EAN-8,
  /// 12 for UPC-A/UPC-E (shown expanded), 13 for EAN-13, 14 for GTIN-14.
  String get display => switch (kind) {
    GtinKind.ean8 => key.substring(6),
    GtinKind.upcA || GtinKind.upcE => key.substring(2),
    GtinKind.ean13 => key.substring(1),
    GtinKind.gtin14 => key,
  };

  /// The GS1 prefix class (see [PrefixClass]).
  PrefixClass get prefixClass => classifyPrefix(key, kind);

  /// Which GS1 member organisation issued the prefix, when it is one of the
  /// few this app names; otherwise a generic phrase. This is **who licensed
  /// the number, not where the product was made**.
  String get issuer => describePrefix(key, kind);

  @override
  bool operator ==(Object other) => other is Gtin && other.key == key;

  @override
  int get hashCode => key.hashCode;

  @override
  String toString() => '${kind.label} $display';
}

/// The GS1 mod-10 check digit for [body] (all digits except the check).
///
/// From the right, digits are weighted 3, 1, 3, 1, …; the check digit brings
/// the weighted sum up to a multiple of ten.
int gs1CheckDigit(String body) {
  var sum = 0;
  for (var i = 0; i < body.length; i++) {
    final d = body.codeUnitAt(body.length - 1 - i) - 48;
    sum += i.isEven ? d * 3 : d;
  }
  return (10 - sum % 10) % 10;
}

bool _checks(String digits) =>
    gs1CheckDigit(digits.substring(0, digits.length - 1)) ==
    digits.codeUnitAt(digits.length - 1) - 48;

/// Expands an 8-digit UPC-E (number system, six digits, check) to its
/// 12-digit UPC-A, or returns null if it is not a valid UPC-E.
String? expandUpcE(String upcE) {
  if (!RegExp(r'^[01]\d{7}$').hasMatch(upcE)) return null;
  final ns = upcE[0];
  final d = upcE.substring(1, 7);
  final check = upcE[7];
  final last = d.codeUnitAt(5) - 48;
  final String body;
  if (last <= 2) {
    body = '$ns${d.substring(0, 2)}${d[5]}0000${d.substring(2, 5)}';
  } else if (last == 3) {
    body = '$ns${d.substring(0, 3)}00000${d.substring(3, 5)}';
  } else if (last == 4) {
    body = '$ns${d.substring(0, 4)}00000${d[4]}';
  } else {
    body = '$ns${d.substring(0, 5)}0000${d[5]}';
  }
  final upcA = '$body$check';
  return _checks(upcA) ? upcA : null;
}

/// Outcome of reading a scanned or typed barcode.
class BarcodeRead {
  const BarcodeRead._(this.gtin, this.problem);

  final Gtin? gtin;

  /// Why it was refused, in a sentence a shopkeeper can act on.
  final String? problem;

  bool get ok => gtin != null;
}

/// Reads [raw] as a retail barcode.
///
/// Spaces and hyphens are ignored. 8 digits is EAN-8, or UPC-E if it only
/// checks as UPC-E (pass [hint] when the scanner already knows which); 12 is
/// UPC-A; 13 is EAN-13; 14 is GTIN-14. A wrong check digit is refused: it
/// almost always means a mis-read or a typo, and storing it would attach a
/// price to a product that does not exist.
BarcodeRead readBarcode(String raw, {GtinKind? hint}) {
  final s = raw.replaceAll(RegExp(r'[\s-]'), '');
  if (s.isEmpty) return const BarcodeRead._(null, 'Scan or type a barcode.');
  if (!RegExp(r'^\d+$').hasMatch(s)) {
    return const BarcodeRead._(
      null,
      'That is not a product barcode — EAN and UPC codes are digits only.',
    );
  }
  Gtin pad(GtinKind kind, String digits) =>
      Gtin._(digits.padLeft(14, '0'), kind);
  const badCheck = BarcodeRead._(
    null,
    'The last digit does not check out — the code was mis-read or mistyped. '
    'Scan it again.',
  );
  switch (s.length) {
    case 8:
      if (hint != GtinKind.upcE && _checks(s)) {
        return BarcodeRead._(pad(GtinKind.ean8, s), null);
      }
      final upcA = expandUpcE(s);
      if (upcA != null) return BarcodeRead._(pad(GtinKind.upcE, upcA), null);
      return badCheck;
    case 12:
      return _checks(s) ? BarcodeRead._(pad(GtinKind.upcA, s), null) : badCheck;
    case 13:
      return _checks(s)
          ? BarcodeRead._(pad(GtinKind.ean13, s), null)
          : badCheck;
    case 14:
      return _checks(s)
          ? BarcodeRead._(pad(GtinKind.gtin14, s), null)
          : badCheck;
    default:
      return BarcodeRead._(
        null,
        '${s.length} digits is not an EAN or UPC length (8, 12, 13 or 14).',
      );
  }
}

/// Rebuilds a [Gtin] from a stored 14-digit key and kind name. Returns null
/// for anything that does not check, so a hand-edited file cannot smuggle a
/// bad number in.
Gtin? gtinFromStored(String key, String kindName) {
  if (!RegExp(r'^\d{14}$').hasMatch(key) || !_checks(key)) return null;
  final kind = GtinKind.values.where((k) => k.name == kindName).firstOrNull;
  return Gtin._(key, kind ?? GtinKind.ean13);
}

/// The 13-digit form's first three digits, which is where GS1 prefixes live
/// for EAN-13 and UPC-A; GTIN-14 adds an indicator digit in front.
String _prefix3(String key) => key.substring(1, 4);

/// See [PrefixClass].
PrefixClass classifyPrefix(String key, GtinKind kind) {
  if (kind == GtinKind.ean8) {
    final first = key[6];
    return first == '0' || first == '2'
        ? PrefixClass.restricted
        : PrefixClass.trade;
  }
  final p = int.parse(_prefix3(key));
  if ((p >= 20 && p <= 29) || (p >= 40 && p <= 49) || (p >= 200 && p <= 299)) {
    return PrefixClass.restricted;
  }
  if (p >= 977 && p <= 979) return PrefixClass.publication;
  if ((p >= 981 && p <= 984) || p >= 990) return PrefixClass.coupon;
  return PrefixClass.trade;
}

/// See [Gtin.issuer]. Only the prefixes the app's two markets care about are
/// named; the rest of the GS1 table changes over time and is not guessed at.
String describePrefix(String key, GtinKind kind) {
  switch (classifyPrefix(key, kind)) {
    case PrefixClass.restricted:
      return 'In-store / internal code — valid only inside the shop or '
          'company that printed it';
    case PrefixClass.publication:
      return int.parse(_prefix3(key)) == 977
          ? 'ISSN (periodical)'
          : 'ISBN (book)';
    case PrefixClass.coupon:
      return 'Coupon or refund code — not a product';
    case PrefixClass.trade:
      break;
  }
  final p = kind == GtinKind.ean8
      ? int.parse(key.substring(6, 9))
      : int.parse(_prefix3(key));
  if (p == 890) return 'Number issued through GS1 India';
  if (p == 480) return 'Number issued through GS1 Philippines';
  if (kind != GtinKind.ean8 && p <= 139) {
    return 'Number issued through GS1 US (UPC range)';
  }
  return 'Number issued through another GS1 member organisation';
}
