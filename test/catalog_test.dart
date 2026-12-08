import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:scancat/domain/catalog.dart';
import 'package:scancat/domain/pack.dart';

import 'fixtures.dart';

List<String> messages(CatalogItem i, Market m) =>
    gapsFor(i, m).map((g) => g.message).toList();

void main() {
  group('gaps, India (Legal Metrology fields)', () {
    test('a full item has none', () {
      expect(gapsFor(item(oilCode), Market.india), isEmpty);
      expect(isComplete(item(oilCode), Market.india), isTrue);
    });

    test('every missing declaration is named', () {
      final bare = item(
        oilCode,
        pack: '',
        price: null,
        mrp: null,
        maker: '',
        origin: ' ',
      );
      expect(messages(bare, Market.india), [
        'No selling price yet',
        'Net quantity missing',
        'MRP missing',
        'Manufacturer / packer / importer name and address missing',
        'Country of origin missing',
      ]);
      expect(isComplete(bare, Market.india), isFalse);
    });

    test('a pack in no standard unit is a gap, quoting what was typed', () {
      expect(
        messages(item(oilCode, pack: '1 bottle'), Market.india).single,
        contains('"1 bottle" is not in a standard unit'),
      );
    });

    test('price above MRP is a breach; at MRP is fine', () {
      final over = item(oilCode, price: 19100, mrp: 19000);
      final g = gapsFor(over, Market.india).single;
      expect(g.level, GapLevel.breach);
      expect(g.message, contains('₹191 is above the MRP ₹190'));
      expect(isComplete(item(oilCode, price: 19000), Market.india), isTrue);
    });
  });

  group('gaps, Philippines (price tag fields)', () {
    test('maker, origin and MRP are not asked for', () {
      final i = item(sardinesCode, mrp: null, maker: '', origin: '');
      expect(gapsFor(i, Market.philippines), isEmpty);
    });

    test('above an SRP you entered is flagged, with centavos', () {
      final i = item(sardinesCode, price: 2650, srp: 2575, mrp: null);
      final g = gapsFor(i, Market.philippines).single;
      expect(g.level, GapLevel.breach);
      expect(g.message, contains('₱26.50 is above the SRP ₱25.75'));
      expect(g.message, contains('DTI'));
      expect(
        gapsFor(item(sardinesCode, price: 2575, srp: 2575), Market.philippines),
        isEmpty,
      );
    });
  });

  test('an in-store code is a note, not a gap', () {
    final i = item(loafCode);
    final g = gapsFor(i, Market.india).single;
    expect(g.level, GapLevel.note);
    expect(isComplete(i, Market.india), isTrue);
  });

  test('title does not repeat the brand', () {
    expect(item(oilCode).title, 'Surya Sunflower oil');
    expect(item(oilCode, name: 'Surya Gold oil').title, 'Surya Gold oil');
    expect(item(oilCode, brand: '').title, 'Sunflower oil');
  });

  test('unit price uses the settings basis', () {
    final rice = item(riceCode, pack: '5 kg', price: 32500);
    expect(rice.unitPrice(UnitPriceBasis.perStandardUnit)!.minor, 6500);
    expect(rice.unitPrice(UnitPriceBasis.per100)!.per, '100 g');
    expect(
      item(riceCode, price: null).unitPrice(UnitPriceBasis.per100),
      isNull,
    );
  });

  group('Catalog', () {
    final cat = Catalog([
      item(oilCode),
      item(riceCode, name: 'Sona Masoori rice', category: 'Rice & grains'),
      item(biscuitCode, name: 'Glucose biscuits', brand: 'Arun', category: ''),
      item(loafCode, name: 'Bread', brand: 'Bakery', category: 'bakery'),
    ]);

    test('shelf order: category, then title; uncategorised last', () {
      expect(cat.items.map((i) => i.name), [
        'Bread',
        'Sunflower oil',
        'Sona Masoori rice',
        'Glucose biscuits',
      ]);
      expect(cat.categories, ['bakery', 'Oil & ghee', 'Rice & grains']);
    });

    test('one item per barcode; withItem replaces', () {
      final next = cat.withItem(item(oilCode, price: 17500));
      expect(next.length, 4);
      expect(next[gtin(oilCode).key]!.priceMinor, 17500);
      expect(cat[gtin(oilCode).key]!.priceMinor, 18500, reason: 'immutable');
      expect(cat.without(gtin(oilCode).key).length, 3);
    });

    test('search by name, category or barcode digits', () {
      expect(cat.search('rice').single.name, 'Sona Masoori rice');
      expect(cat.search('OIL').single.name, 'Sunflower oil');
      expect(cat.search('000000040').single.name, 'Glucose biscuits');
      expect(cat.search('  ').length, 4);
      expect(cat.search('zzz'), isEmpty);
    });

    test('JSON round trip, through a real encode', () {
      final back = Catalog.fromJson(jsonDecode(jsonEncode(cat.toJson())));
      expect(back.length, 4);
      final oil = back[gtin(oilCode).key]!;
      expect(oil.priceMinor, 18500);
      expect(oil.mrpMinor, 19000);
      expect(oil.maker, 'Surya Foods, Pune');
      expect(oil.updatedAt, t0);
      expect(oil.gtin.kind, gtin(oilCode).kind);
    });

    test('a damaged row is dropped, not fatal', () {
      final json = cat.toJson()
        ..add({'gtin': '04006381333932', 'name': 'bad check'})
        ..add({'gtin': '04006381333931', 'name': ''})
        ..add('garbage')
        ..add({
          'gtin': '04006381333931',
          'kind': 'ean13',
          'name': 'ok',
          'price': -5,
        });
      final back = Catalog.fromJson(json);
      expect(back.length, 5);
      expect(back['04006381333931']!.priceMinor, isNull);
      expect(Catalog.fromJson('nonsense').isEmpty, isTrue);
    });
  });

  test('Settings JSON falls back to defaults', () {
    final s = Settings.fromJson({
      'market': 'PH',
      'shopName': 'Aling Nena',
      'unitPriceBasis': 'per100',
    });
    final back = Settings.fromJson(jsonDecode(jsonEncode(s.toJson())));
    expect(back.market, Market.philippines);
    expect(back.shopName, 'Aling Nena');
    expect(back.unitPriceBasis, UnitPriceBasis.per100);
    final d = Settings.fromJson(null);
    expect(d.market, Market.india);
    expect(d.unitPriceBasis, UnitPriceBasis.perStandardUnit);
  });
}
