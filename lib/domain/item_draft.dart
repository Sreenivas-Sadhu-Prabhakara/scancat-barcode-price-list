/// The item form: text the shopkeeper has typed (or the dictionary filled
/// in), checked before it becomes a [CatalogItem].
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

import 'catalog.dart';
import 'dictionary.dart';
import 'gtin.dart';
import 'money.dart';

/// Where the form's starting values came from, shown above the form so the
/// shopkeeper knows what to check.
enum DraftOrigin {
  /// Already on your price list; you are editing it.
  catalog,

  /// Known from the dictionary; name and pack filled in for you.
  dictionary,

  /// Never seen before; type the details.
  unknown,
}

class ItemDraft {
  ItemDraft({
    required this.gtin,
    required this.origin,
    this.name = '',
    this.brand = '',
    this.category = '',
    this.pack = '',
    this.price = '',
    this.mrp = '',
    this.srp = '',
    this.maker = '',
    this.originCountry = '',
  });

  /// The form for a scanned [gtin]: the catalog item if it is on the list,
  /// else what the dictionary knows, else blank.
  ///
  /// In India a dictionary hit with an MRP starts the price at the MRP, the
  /// price most kirana shops sell at; it is still only a suggestion until
  /// Save is pressed.
  factory ItemDraft.forScan(
    Gtin gtin, {
    required Catalog catalog,
    required Dictionary dictionary,
    required Market market,
  }) {
    final item = catalog[gtin.key];
    if (item != null) return ItemDraft.fromItem(item);
    final e = dictionary.lookup(gtin);
    if (e == null) return ItemDraft(gtin: gtin, origin: DraftOrigin.unknown);
    String money(int? m) => m == null ? '' : minorToInputString(m);
    return ItemDraft(
      gtin: gtin,
      origin: DraftOrigin.dictionary,
      name: e.name,
      brand: e.brand,
      category: e.category,
      pack: e.pack,
      price: market == Market.india ? money(e.mrpMinor) : '',
      mrp: money(e.mrpMinor),
      srp: money(e.srpMinor),
      maker: e.maker,
      originCountry: e.origin,
    );
  }

  factory ItemDraft.fromItem(CatalogItem i) {
    String money(int? m) => m == null ? '' : minorToInputString(m);
    return ItemDraft(
      gtin: i.gtin,
      origin: DraftOrigin.catalog,
      name: i.name,
      brand: i.brand,
      category: i.category,
      pack: i.pack,
      price: money(i.priceMinor),
      mrp: money(i.mrpMinor),
      srp: money(i.srpMinor),
      maker: i.maker,
      originCountry: i.origin,
    );
  }

  final Gtin gtin;
  final DraftOrigin origin;
  String name;
  String brand;
  String category;
  String pack;
  String price;
  String mrp;
  String srp;
  String maker;
  String originCountry;

  static const String badPrice = 'Write it like 45 or 45.50';

  /// Null when [text] is blank or not a price; see [priceError].
  static int? money(String text) =>
      text.trim().isEmpty ? null : parsePrice(text);

  /// The message for a price field, or null when it is blank or fine.
  static String? priceError(String text) =>
      text.trim().isEmpty || parsePrice(text) != null ? null : badPrice;

  /// What stops Save. A missing price or pack does not — an unpriced item is
  /// still worth keeping and shows up as a gap — but an unreadable number
  /// does, because saving it would silently drop what was typed.
  List<String> get problems => [
    if (name.trim().isEmpty) 'Add the product name.',
    if (priceError(price) != null) 'Selling price: $badPrice.',
    if (priceError(mrp) != null) 'MRP: $badPrice.',
    if (priceError(srp) != null) 'SRP: $badPrice.',
  ];

  /// The item to save, or null while [problems] is not empty.
  CatalogItem? toItem(DateTime now) {
    if (problems.isNotEmpty) return null;
    return CatalogItem(
      gtin: gtin,
      name: _clean(name),
      brand: _clean(brand),
      category: _clean(category),
      pack: _clean(pack),
      priceMinor: money(price),
      mrpMinor: money(mrp),
      srpMinor: money(srp),
      maker: _clean(maker),
      origin: _clean(originCountry),
      updatedAt: now,
    );
  }
}

/// Trims and collapses runs of whitespace (a pasted name often has both).
String _clean(String s) => s.trim().replaceAll(RegExp(r'\s+'), ' ');
