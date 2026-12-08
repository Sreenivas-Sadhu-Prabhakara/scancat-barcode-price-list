import 'package:flutter_test/flutter_test.dart';
import 'package:scancat/domain/catalog.dart';
import 'package:scancat/domain/dictionary.dart';
import 'package:scancat/domain/item_draft.dart';

import 'fixtures.dart';

void main() {
  final (dict, _) = Dictionary.empty.importText(
    'barcode,name,brand,pack,mrp,srp\n'
    '$riceCode,Sona Masoori rice,Lakshmi,5 kg,325,\n'
    '$sardinesCode,Sardines in tomato sauce,Ligo,155 g,,25.75\n',
  );
  final catalog = Catalog([item(oilCode)]);

  ItemDraft scan(String code, Market m) => ItemDraft.forScan(
    gtin(code),
    catalog: catalog,
    dictionary: dict,
    market: m,
  );

  test('on the price list: the saved item, for editing', () {
    final d = scan(oilCode, Market.india);
    expect(d.origin, DraftOrigin.catalog);
    expect(d.price, '185');
    expect(d.mrp, '190');
  });

  test('in the dictionary, India: price starts at MRP', () {
    final d = scan(riceCode, Market.india);
    expect(d.origin, DraftOrigin.dictionary);
    expect(d.name, 'Sona Masoori rice');
    expect(d.pack, '5 kg');
    expect(d.price, '325');
  });

  test('in the dictionary, Philippines: no price is suggested', () {
    final d = scan(sardinesCode, Market.philippines);
    expect(d.origin, DraftOrigin.dictionary);
    expect(d.srp, '25.75');
    expect(d.price, '');
  });

  test('unknown: blank', () {
    final d = scan(biscuitCode, Market.india);
    expect(d.origin, DraftOrigin.unknown);
    expect(d.name, '');
    expect(d.problems, ['Add the product name.']);
    expect(d.toItem(t0), isNull);
  });

  test('a blank price saves (unpriced); an unreadable one does not', () {
    final d = scan(biscuitCode, Market.india)..name = 'Biscuits';
    expect(d.toItem(t0)!.priceMinor, isNull);
    d.price = '10.555';
    expect(d.problems, ['Selling price: ${ItemDraft.badPrice}.']);
    expect(d.toItem(t0), isNull);
    d
      ..price = '10'
      ..mrp = 'ten';
    expect(d.problems.single, startsWith('MRP:'));
    d
      ..mrp = ''
      ..srp = '1.2.3';
    expect(d.problems.single, startsWith('SRP:'));
  });

  test('toItem tidies whitespace and parses money', () {
    final d = scan(biscuitCode, Market.india)
      ..name = '  Glucose   biscuits '
      ..price = '₹10'
      ..mrp = '10.00'
      ..maker = 'Arun Foods,\n  Chennai';
    final i = d.toItem(t0)!;
    expect(i.name, 'Glucose biscuits');
    expect(i.priceMinor, 1000);
    expect(i.mrpMinor, 1000);
    expect(i.maker, 'Arun Foods, Chennai');
    expect(i.updatedAt, t0);
  });
}
