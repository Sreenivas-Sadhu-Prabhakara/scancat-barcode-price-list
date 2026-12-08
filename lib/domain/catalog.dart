/// The shop's catalog: one priced item per barcode, plus the settings that
/// decide which market's label rules it is checked against.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

import 'gtin.dart';
import 'money.dart';
import 'pack.dart';

/// Where the shop sells, which sets the currency and the label fields the
/// catalog is checked for.
enum Market {
  india('IN', 'India', Currency.inr),
  philippines('PH', 'Philippines', Currency.php);

  const Market(this.code, this.label, this.currency);
  final String code;
  final String label;
  final Currency currency;

  /// Philippine price tags conventionally show centavos; Indian price lists
  /// show paise only when there are some.
  bool get alwaysCents => this == Market.philippines;

  String money(int minor) =>
      formatMoney(minor, currency, alwaysCents: alwaysCents);

  static Market fromCode(Object? code) =>
      Market.values.where((m) => m.code == code).firstOrNull ?? Market.india;
}

class Settings {
  const Settings({
    this.market = Market.india,
    this.shopName = '',
    this.unitPriceBasis = UnitPriceBasis.perStandardUnit,
  });

  final Market market;
  final String shopName;

  /// Check current rules: which quantity a unit price should be quoted per.
  final UnitPriceBasis unitPriceBasis;

  Settings copyWith({
    Market? market,
    String? shopName,
    UnitPriceBasis? unitPriceBasis,
  }) => Settings(
    market: market ?? this.market,
    shopName: shopName ?? this.shopName,
    unitPriceBasis: unitPriceBasis ?? this.unitPriceBasis,
  );

  Map<String, Object?> toJson() => {
    'market': market.code,
    'shopName': shopName,
    'unitPriceBasis': unitPriceBasis.name,
  };

  factory Settings.fromJson(Object? json) {
    final m = json is Map ? json : const {};
    return Settings(
      market: Market.fromCode(m['market']),
      shopName: m['shopName'] is String ? m['shopName'] as String : '',
      unitPriceBasis:
          UnitPriceBasis.values
              .where((b) => b.name == m['unitPriceBasis'])
              .firstOrNull ??
          UnitPriceBasis.perStandardUnit,
    );
  }
}

/// One product on the price list.
class CatalogItem {
  const CatalogItem({
    required this.gtin,
    required this.name,
    required this.updatedAt,
    this.brand = '',
    this.category = '',
    this.pack = '',
    this.priceMinor,
    this.mrpMinor,
    this.srpMinor,
    this.maker = '',
    this.origin = '',
  });

  final Gtin gtin;

  /// Common or generic name of the product, e.g. "Sunflower oil".
  final String name;
  final String brand;

  /// Free-text shelf section, e.g. "Oil & ghee". Groups the price list.
  final String category;

  /// Net quantity as typed, e.g. "1 L" or "6 x 200 ml"; see [netQuantity].
  final String pack;

  /// Your selling price. Null until you set it.
  final int? priceMinor;

  /// India: the MRP printed on the pack (retail sale price, inclusive of all
  /// taxes).
  final int? mrpMinor;

  /// Philippines: the DTI suggested retail price, for goods that have one.
  final int? srpMinor;

  /// Name and address of the manufacturer, packer or importer.
  final String maker;

  /// Country of origin.
  final String origin;

  final DateTime updatedAt;

  String get key => gtin.key;

  NetQuantity? get netQuantity => parsePack(pack);

  /// "Brand Name", without doubling a brand the name already starts with.
  String get title {
    if (brand.isEmpty) return name;
    if (name.toLowerCase().startsWith(brand.toLowerCase())) return name;
    return '$brand $name';
  }

  UnitPrice? unitPrice(UnitPriceBasis basis) {
    final q = netQuantity;
    final p = priceMinor;
    if (q == null || p == null) return null;
    return unitPriceOf(p, q, basis);
  }

  Map<String, Object?> toJson() => {
    'gtin': gtin.key,
    'kind': gtin.kind.name,
    'name': name,
    'brand': brand,
    'category': category,
    'pack': pack,
    'price': priceMinor,
    'mrp': mrpMinor,
    'srp': srpMinor,
    'maker': maker,
    'origin': origin,
    'updated': updatedAt.toIso8601String(),
  };

  /// Null for a row that is not a valid item (bad barcode, no name), so one
  /// damaged row never takes the whole catalog down with it.
  static CatalogItem? fromJson(Object? json) {
    if (json is! Map) return null;
    String str(String k) => json[k] is String ? json[k] as String : '';
    int? price(String k) {
      final v = json[k];
      return v is int && v >= 0 && v <= maxPriceMinor ? v : null;
    }

    final gtin = gtinFromStored(str('gtin'), str('kind'));
    if (gtin == null || str('name').trim().isEmpty) return null;
    return CatalogItem(
      gtin: gtin,
      name: str('name'),
      brand: str('brand'),
      category: str('category'),
      pack: str('pack'),
      priceMinor: price('price'),
      mrpMinor: price('mrp'),
      srpMinor: price('srp'),
      maker: str('maker'),
      origin: str('origin'),
      updatedAt: DateTime.tryParse(str('updated')) ?? DateTime(2000),
    );
  }
}

/// How much a gap matters.
enum GapLevel {
  /// A field the price list or label should carry is empty.
  missing,

  /// The data is there but breaks a rule (e.g. price above MRP).
  breach,

  /// Worth knowing, not wrong.
  note,
}

class Gap {
  const Gap(this.level, this.message);
  final GapLevel level;
  final String message;

  @override
  String toString() => message;
}

/// What an item still lacks for a compliant catalog in [market].
///
/// India: the declarations the Legal Metrology (Packaged Commodities) Rules,
/// 2011 require on a pre-packed commodity and that an online listing is
/// expected to show — generic name, net quantity, MRP, maker, country of
/// origin — and the price may not exceed the MRP.
///
/// Philippines: the fields a price tag under the Consumer Act (RA 7394)
/// carries — product, net content, price — and a notice when the price is
/// above a DTI suggested retail price you entered.
List<Gap> gapsFor(CatalogItem item, Market market) {
  final gaps = <Gap>[];
  if (item.priceMinor == null) {
    gaps.add(const Gap(GapLevel.missing, 'No selling price yet'));
  }
  if (item.netQuantity == null) {
    gaps.add(
      Gap(
        GapLevel.missing,
        item.pack.trim().isEmpty
            ? 'Net quantity missing'
            : 'Net quantity "${item.pack}" is not in a standard unit '
                  '(g, kg, ml, L, m, N)',
      ),
    );
  }
  switch (market) {
    case Market.india:
      final mrp = item.mrpMinor;
      if (mrp == null) {
        gaps.add(const Gap(GapLevel.missing, 'MRP missing'));
      } else if (item.priceMinor != null && item.priceMinor! > mrp) {
        gaps.add(
          Gap(
            GapLevel.breach,
            'Price ${market.money(item.priceMinor!)} is above the MRP '
            '${market.money(mrp)} — a retailer may not charge more than MRP',
          ),
        );
      }
      if (item.maker.trim().isEmpty) {
        gaps.add(
          const Gap(
            GapLevel.missing,
            'Manufacturer / packer / importer name and address missing',
          ),
        );
      }
      if (item.origin.trim().isEmpty) {
        gaps.add(const Gap(GapLevel.missing, 'Country of origin missing'));
      }
    case Market.philippines:
      final srp = item.srpMinor;
      if (srp != null && item.priceMinor != null && item.priceMinor! > srp) {
        gaps.add(
          Gap(
            GapLevel.breach,
            'Price ${market.money(item.priceMinor!)} is above the SRP '
            '${market.money(srp)} you entered — check the current DTI SRP '
            'bulletin',
          ),
        );
      }
  }
  switch (item.gtin.prefixClass) {
    case PrefixClass.restricted:
      gaps.add(
        const Gap(
          GapLevel.note,
          'In-store code: another shop or a marketplace will not recognise it',
        ),
      );
    case PrefixClass.coupon:
      gaps.add(
        const Gap(GapLevel.note, 'This is a coupon code, not a product'),
      );
    case PrefixClass.publication:
    case PrefixClass.trade:
      break;
  }
  return gaps;
}

/// True when nothing is missing or in breach (notes do not count).
bool isComplete(CatalogItem item, Market market) =>
    gapsFor(item, market).every((g) => g.level == GapLevel.note);

/// The whole catalog, keyed by GTIN. Immutable: every change returns a new
/// one, so a failed save can never leave half a change behind.
class Catalog {
  Catalog(Iterable<CatalogItem> items)
    : _items = {for (final i in items) i.key: i};

  static final Catalog empty = Catalog(const []);

  final Map<String, CatalogItem> _items;

  int get length => _items.length;
  bool get isEmpty => _items.isEmpty;

  CatalogItem? operator [](String key) => _items[key];

  /// Category, then title, case-insensitive; uncategorised last.
  List<CatalogItem> get items {
    final list = _items.values.toList();
    list.sort((a, b) {
      final ca = a.category.trim().toLowerCase();
      final cb = b.category.trim().toLowerCase();
      if (ca.isEmpty != cb.isEmpty) return ca.isEmpty ? 1 : -1;
      final c = ca.compareTo(cb);
      if (c != 0) return c;
      final t = a.title.toLowerCase().compareTo(b.title.toLowerCase());
      return t != 0 ? t : a.key.compareTo(b.key);
    });
    return list;
  }

  /// Categories in use, for suggestions when typing a new one.
  List<String> get categories {
    final seen = <String, String>{};
    for (final i in _items.values) {
      final c = i.category.trim();
      if (c.isNotEmpty) seen.putIfAbsent(c.toLowerCase(), () => c);
    }
    return seen.values.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  }

  Catalog withItem(CatalogItem item) =>
      Catalog([..._items.values.where((i) => i.key != item.key), item]);

  Catalog without(String key) =>
      Catalog(_items.values.where((i) => i.key != key));

  /// Items whose title, brand, category or barcode contain [query].
  List<CatalogItem> search(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return items;
    final digits = q.replaceAll(RegExp(r'[\s-]'), '');
    return items
        .where(
          (i) =>
              i.title.toLowerCase().contains(q) ||
              i.category.toLowerCase().contains(q) ||
              (RegExp(r'^\d+$').hasMatch(digits) && i.key.contains(digits)),
        )
        .toList();
  }

  List<Object?> toJson() => [for (final i in items) i.toJson()];

  static Catalog fromJson(Object? json) => json is List
      ? Catalog(json.map(CatalogItem.fromJson).whereType<CatalogItem>())
      : Catalog.empty;
}
