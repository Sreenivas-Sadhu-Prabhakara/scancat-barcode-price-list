import 'package:scancat/domain/catalog.dart';
import 'package:scancat/domain/gtin.dart';

/// 8 Dec 2026, 10:00 local.
final DateTime t0 = DateTime(2026, 12, 8, 10);

/// Illustrative numbers with valid check digits. They are not looked up
/// anywhere and stand for no real product.
const String oilCode = '8901000000026'; // GS1 India range
const String riceCode = '8901000000033';
const String biscuitCode = '8901000000040';
const String sardinesCode = '4801000000016'; // GS1 Philippines range
const String noodlesCode = '4801000000023';
const String loafCode = '2000000001234'; // in-store code

Gtin gtin(String code) => readBarcode(code).gtin!;

/// A complete Indian item unless a field is overridden.
CatalogItem item(
  String code, {
  String name = 'Sunflower oil',
  String brand = 'Surya',
  String category = 'Oil & ghee',
  String pack = '1 L',
  int? price = 18500,
  int? mrp = 19000,
  int? srp,
  String maker = 'Surya Foods, Pune',
  String origin = 'India',
}) => CatalogItem(
  gtin: gtin(code),
  name: name,
  brand: brand,
  category: category,
  pack: pack,
  priceMinor: price,
  mrpMinor: mrp,
  srpMinor: srp,
  maker: maker,
  origin: origin,
  updatedAt: t0,
);
