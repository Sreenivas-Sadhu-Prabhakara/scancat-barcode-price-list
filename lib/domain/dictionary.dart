/// The barcode dictionary: what the app already knows about a barcode before
/// you type anything.
///
/// It fills from two places, both on the phone: every item you save teaches
/// it ("own" entries), and you can paste in a CSV or tab-separated list — a
/// distributor's product list, or an export from an open product database —
/// ("imported" entries). An import never overwrites something you named
/// yourself. There is no online lookup.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

import 'catalog.dart';
import 'gtin.dart';
import 'money.dart';

enum EntrySource { own, imported }

/// What is known about one barcode.
class DictEntry {
  const DictEntry({
    required this.gtin,
    required this.name,
    required this.source,
    this.brand = '',
    this.pack = '',
    this.category = '',
    this.mrpMinor,
    this.srpMinor,
    this.maker = '',
    this.origin = '',
  });

  final Gtin gtin;
  final String name;
  final String brand;
  final String pack;
  final String category;
  final int? mrpMinor;
  final int? srpMinor;
  final String maker;
  final String origin;
  final EntrySource source;

  String get key => gtin.key;

  factory DictEntry.fromItem(CatalogItem i) => DictEntry(
    gtin: i.gtin,
    name: i.name,
    brand: i.brand,
    pack: i.pack,
    category: i.category,
    mrpMinor: i.mrpMinor,
    srpMinor: i.srpMinor,
    maker: i.maker,
    origin: i.origin,
    source: EntrySource.own,
  );

  Map<String, Object?> toJson() => {
    'gtin': gtin.key,
    'kind': gtin.kind.name,
    'name': name,
    if (brand.isNotEmpty) 'brand': brand,
    if (pack.isNotEmpty) 'pack': pack,
    if (category.isNotEmpty) 'category': category,
    if (mrpMinor != null) 'mrp': mrpMinor,
    if (srpMinor != null) 'srp': srpMinor,
    if (maker.isNotEmpty) 'maker': maker,
    if (origin.isNotEmpty) 'origin': origin,
    'source': source.name,
  };

  static DictEntry? fromJson(Object? json) {
    if (json is! Map) return null;
    String str(String k) => json[k] is String ? json[k] as String : '';
    int? price(String k) {
      final v = json[k];
      return v is int && v >= 0 && v <= maxPriceMinor ? v : null;
    }

    final gtin = gtinFromStored(str('gtin'), str('kind'));
    if (gtin == null || str('name').trim().isEmpty) return null;
    return DictEntry(
      gtin: gtin,
      name: str('name'),
      brand: str('brand'),
      pack: str('pack'),
      category: str('category'),
      mrpMinor: price('mrp'),
      srpMinor: price('srp'),
      maker: str('maker'),
      origin: str('origin'),
      source: str('source') == 'imported'
          ? EntrySource.imported
          : EntrySource.own,
    );
  }
}

/// What an import did, row by row.
class ImportReport {
  ImportReport();

  int added = 0;
  int updated = 0;

  /// Rows that matched an entry you named yourself, which an import never
  /// overwrites.
  int keptOwn = 0;

  /// One line per refused row, e.g. `Row 14: bad check digit`. Capped at
  /// [maxProblems]; [skipped] is the true count.
  final List<String> problems = [];
  int skipped = 0;

  static const int maxProblems = 25;

  void _skip(int row, String why) {
    skipped++;
    if (problems.length < maxProblems) problems.add('Row $row: $why');
  }

  String get summary {
    final parts = <String>[
      '$added added',
      '$updated updated',
      if (keptOwn > 0) '$keptOwn kept as you named them',
      '$skipped skipped',
    ];
    return parts.join(' · ');
  }
}

/// Thrown when pasted text has no header row this app can use.
class ImportFormatException implements Exception {
  const ImportFormatException(this.message);
  final String message;

  @override
  String toString() => message;
}

class Dictionary {
  Dictionary(Iterable<DictEntry> entries)
    : _entries = {for (final e in entries) e.key: e};

  static final Dictionary empty = Dictionary(const []);

  final Map<String, DictEntry> _entries;

  int get length => _entries.length;
  int get ownCount =>
      _entries.values.where((e) => e.source == EntrySource.own).length;
  int get importedCount => length - ownCount;

  DictEntry? lookup(Gtin gtin) => _entries[gtin.key];

  /// Remembers a saved item, replacing whatever was known about it.
  Dictionary learn(CatalogItem item) =>
      Dictionary([..._entries.values, DictEntry.fromItem(item)]);

  /// Drops every imported entry and keeps your own.
  Dictionary withoutImported() =>
      Dictionary(_entries.values.where((e) => e.source == EntrySource.own));

  /// The largest number of rows one paste may carry.
  // shortcut: the dictionary lives in one key-value entry on the phone; past
  // ~50k rows move it to a database (sqflite) instead of raising this cap.
  static const int maxRows = 50000;

  /// Merges pasted CSV / TSV [text] in; see [importRows] for the columns.
  (Dictionary, ImportReport) importText(String text) =>
      importRows(parseDelimited(text));

  /// Merges [rows] (first row = header) in.
  ///
  /// A barcode column is required (`barcode`, `code`, `ean`, `gtin`, `upc`)
  /// and a name column (`name`, `product_name`, `product`, `item`,
  /// `description`). Optional: `brand`/`brands`, `pack`/`quantity`/
  /// `net_quantity`/`size`, `category`, `mrp`, `srp`, `manufacturer`/`maker`/
  /// `packer`, `country_of_origin`/`origin`. Header case, spaces and
  /// underscores do not matter; other columns are ignored.
  (Dictionary, ImportReport) importRows(List<List<String>> rows) {
    if (rows.isEmpty) {
      throw const ImportFormatException(
        'Nothing to import — the text is empty.',
      );
    }
    final header = [for (final h in rows.first) _norm(h)];
    int col(List<String> names) {
      for (final n in names) {
        final i = header.indexOf(n);
        if (i >= 0) return i;
      }
      return -1;
    }

    final cBarcode = col(['barcode', 'code', 'ean', 'ean13', 'gtin', 'upc']);
    final cName = col([
      'name',
      'productname',
      'product',
      'item',
      'itemname',
      'description',
    ]);
    if (cBarcode < 0 || cName < 0) {
      throw const ImportFormatException(
        'The first row must name the columns, with at least a barcode column '
        '(barcode, code, ean, gtin or upc) and a name column (name or '
        'product_name).',
      );
    }
    final cBrand = col(['brand', 'brands']);
    final cPack = col([
      'pack',
      'quantity',
      'netquantity',
      'netqty',
      'size',
      'netcontent',
      'netcontents',
    ]);
    final cCategory = col(['category', 'section', 'department']);
    final cMrp = col(['mrp']);
    final cSrp = col(['srp']);
    final cMaker = col(['manufacturer', 'maker', 'packer', 'importer']);
    final cOrigin = col(['countryoforigin', 'origin']);

    if (rows.length - 1 > maxRows) {
      throw ImportFormatException(
        'That is ${rows.length - 1} rows; paste at most $maxRows at a time.',
      );
    }
    final report = ImportReport();
    final next = Map<String, DictEntry>.of(_entries);
    for (var r = 1; r < rows.length; r++) {
      final row = rows[r];
      if (row.every((c) => c.trim().isEmpty)) continue;
      String cell(int c) => c >= 0 && c < row.length ? row[c].trim() : '';
      final rawCode = cell(cBarcode);
      if (RegExp(r'e\+', caseSensitive: false).hasMatch(rawCode)) {
        report._skip(
          r + 1,
          'barcode "$rawCode" was turned into a number '
          'by a spreadsheet — format that column as text and export again',
        );
        continue;
      }
      final read = readBarcode(rawCode);
      if (!read.ok) {
        report._skip(
          r + 1,
          rawCode.isEmpty
              ? 'no barcode'
              : '"$rawCode" — '
                    '${read.problem}',
        );
        continue;
      }
      final name = cell(cName);
      if (name.isEmpty) {
        report._skip(r + 1, 'no product name');
        continue;
      }
      int? price(int c) => cell(c).isEmpty ? null : parsePrice(cell(c));
      final entry = DictEntry(
        gtin: read.gtin!,
        name: name,
        brand: cell(cBrand),
        pack: cell(cPack),
        category: cell(cCategory),
        mrpMinor: price(cMrp),
        srpMinor: price(cSrp),
        maker: cell(cMaker),
        origin: cell(cOrigin),
        source: EntrySource.imported,
      );
      final existing = next[entry.key];
      if (existing != null && existing.source == EntrySource.own) {
        report.keptOwn++;
        continue;
      }
      existing == null ? report.added++ : report.updated++;
      next[entry.key] = entry;
    }
    return (Dictionary(next.values), report);
  }

  List<Object?> toJson() => [for (final e in _entries.values) e.toJson()];

  static Dictionary fromJson(Object? json) => json is List
      ? Dictionary(json.map(DictEntry.fromJson).whereType<DictEntry>())
      : Dictionary.empty;
}

String _norm(String header) =>
    header.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

/// Splits CSV or tab-separated text into rows of cells (RFC 4180 quoting:
/// `"a, b"` is one cell and `""` inside quotes is a quote).
///
/// The delimiter is read off the first line: tab if it has one, else `;` if
/// it has more semicolons than commas (European spreadsheets), else comma.
List<List<String>> parseDelimited(String text) {
  var s = text.startsWith('﻿') ? text.substring(1) : text;
  s = s.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  final firstLine = s.split('\n').first;
  final String delim;
  if (firstLine.contains('\t')) {
    delim = '\t';
  } else if (';'.allMatches(firstLine).length >
      ','.allMatches(firstLine).length) {
    delim = ';';
  } else {
    delim = ',';
  }
  final rows = <List<String>>[];
  var row = <String>[];
  final cell = StringBuffer();
  var quoted = false;
  for (var i = 0; i < s.length; i++) {
    final ch = s[i];
    if (quoted) {
      if (ch == '"') {
        if (i + 1 < s.length && s[i + 1] == '"') {
          cell.write('"');
          i++;
        } else {
          quoted = false;
        }
      } else {
        cell.write(ch);
      }
    } else if (ch == '"' && cell.isEmpty) {
      quoted = true;
    } else if (ch == delim) {
      row.add(cell.toString());
      cell.clear();
    } else if (ch == '\n') {
      row.add(cell.toString());
      cell.clear();
      rows.add(row);
      row = <String>[];
    } else {
      cell.write(ch);
    }
  }
  if (cell.isNotEmpty || row.isNotEmpty) {
    row.add(cell.toString());
    rows.add(row);
  }
  return rows.where((r) => !(r.length == 1 && r.first.trim().isEmpty)).toList();
}
