/// The finished catalog, out of the phone: a CSV for a spreadsheet, a
/// storefront or a marketplace upload, and a plain-text price list for a
/// chat. Producing the text is pure; handing it to the share sheet is the
/// UI's job.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

import 'catalog.dart';
import 'money.dart';

/// Quotes a CSV field when it holds a comma, quote or line break (RFC 4180),
/// and neutralises a leading `= + - @` so a spreadsheet does not run a typed
/// product name as a formula.
String csvEscape(String field) {
  var f = field;
  if (f.isNotEmpty && '=+-@\t\r'.contains(f[0])) f = "'$f";
  final quote =
      f.contains(',') ||
      f.contains('"') ||
      f.contains('\n') ||
      f.contains('\r');
  return quote ? '"${f.replaceAll('"', '""')}"' : f;
}

String _money(int? minor) => minor == null ? '' : minorToDecimalString(minor);

/// Column names of [exportCsv]. Prices are plain decimals (no symbol, no
/// grouping) so a spreadsheet reads them as numbers; the currency is its own
/// column. The barcode is written as printed on the pack (8, 12, 13 or 14
/// digits); open it in a spreadsheet as text, not a number, or it loses its
/// leading zeros.
const List<String> csvColumns = [
  'gtin',
  'barcode_type',
  'name',
  'brand',
  'category',
  'net_quantity',
  'net_unit',
  'pack_as_written',
  'currency',
  'selling_price',
  'mrp',
  'srp',
  'unit_price',
  'unit_price_per',
  'manufacturer_packer_importer',
  'country_of_origin',
  'complete',
  'gaps',
];

/// The whole catalog, one row per item, in shelf order.
String exportCsv(Catalog catalog, Settings settings) {
  final m = settings.market;
  final lines = [csvColumns.join(',')];
  for (final i in catalog.items) {
    final q = i.netQuantity;
    final (qty, unit) = q == null ? ('', '') : q.standard;
    final up = i.unitPrice(settings.unitPriceBasis);
    final gaps = gapsFor(i, m);
    lines.add(
      [
        i.gtin.display,
        i.gtin.kind.label,
        i.name,
        i.brand,
        i.category,
        qty,
        unit,
        i.pack,
        m.currency.code,
        _money(i.priceMinor),
        _money(i.mrpMinor),
        _money(i.srpMinor),
        up == null ? '' : minorToDecimalString(up.minor),
        up?.per ?? '',
        i.maker,
        i.origin,
        gaps.every((g) => g.level == GapLevel.note) ? 'yes' : 'no',
        gaps.join('; '),
      ].map(csvEscape).join(','),
    );
  }
  return '${lines.join('\n')}\n';
}

/// A price list to paste into a chat: grouped by category, one line per
/// priced item, unit price where the pack is known. Unpriced items are left
/// out and counted at the bottom, so a customer never sees a blank price.
String exportPriceList(Catalog catalog, Settings settings, {DateTime? asOf}) {
  final m = settings.market;
  final out = <String>[];
  final shop = settings.shopName.trim();
  out.add(shop.isEmpty ? 'Price list' : '$shop — price list');
  if (asOf != null) {
    final d = asOf;
    out.add(
      'As of ${d.day.toString().padLeft(2, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-${d.year}',
    );
  }
  String? section;
  var unpriced = 0;
  for (final i in catalog.items) {
    final price = i.priceMinor;
    if (price == null) {
      unpriced++;
      continue;
    }
    final cat = i.category.trim().isEmpty ? 'Other' : i.category.trim();
    if (cat != section) {
      out
        ..add('')
        ..add(cat.toUpperCase());
      section = cat;
    }
    final q = i.netQuantity;
    final pack = q?.label ?? i.pack.trim();
    final up = i.unitPrice(settings.unitPriceBasis);
    final extra = <String>[
      if (m == Market.india && i.mrpMinor != null && i.mrpMinor! > price)
        'MRP ${m.money(i.mrpMinor!)}',
      if (up != null && q != null && q.milli != up.perMilli)
        up.format(m.currency),
    ];
    out.add(
      '${i.title}${pack.isEmpty ? '' : ' $pack'} — ${m.money(price)}'
      '${extra.isEmpty ? '' : ' (${extra.join(', ')})'}',
    );
  }
  if (out.length <= 2 && unpriced == 0) out.add('\nNo items yet.');
  if (unpriced > 0) {
    out
      ..add('')
      ..add('($unpriced item${unpriced == 1 ? '' : 's'} not priced yet)');
  }
  return '${out.join('\n')}\n';
}
