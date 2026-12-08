import 'package:flutter_test/flutter_test.dart';
import 'package:scancat/domain/catalog.dart';
import 'package:scancat/domain/dictionary.dart';
import 'package:scancat/domain/export.dart';
import 'package:scancat/domain/item_draft.dart';
import 'package:scancat/domain/pack.dart';

import 'fixtures.dart';

void main() {
  test('csvEscape quotes and defuses formulas', () {
    expect(csvEscape('plain'), 'plain');
    expect(csvEscape('a, b'), '"a, b"');
    expect(csvEscape('say "hi"'), '"say ""hi"""');
    expect(csvEscape('=SUM(A1)'), "'=SUM(A1)");
    expect(csvEscape('-5'), "'-5");
  });

  test('CSV: header, one row per item, prices as plain decimals', () {
    final cat = Catalog([
      item(oilCode),
      item(riceCode, name: 'Rice, raw', pack: '5 kg', price: null),
    ]);
    final lines = exportCsv(cat, const Settings()).trimRight().split('\n');
    expect(lines.first, csvColumns.join(','));
    expect(lines, hasLength(3));
    expect(
      lines[2],
      '$oilCode,EAN-13,Sunflower oil,Surya,Oil & ghee,1,L,1 L,INR,185.00,'
      '190.00,,185.00,L,"Surya Foods, Pune",India,yes,',
    );
    expect(lines[1], contains('"Rice, raw"'));
    expect(lines[1], contains(',5,kg,5 kg,INR,,190.00,,,,'));
    expect(lines[1], endsWith(',no,No selling price yet'));
  });

  test('CSV keeps the printed form of a UPC-A', () {
    final cat = Catalog([item('036000291452')]);
    final row = exportCsv(cat, const Settings()).split('\n')[1];
    expect(row, startsWith('036000291452,UPC-A,'));
  });

  test('price list: sections, unit price, unpriced counted not shown', () {
    final cat = Catalog([
      item(oilCode, price: 19000),
      item(
        riceCode,
        name: 'Rice',
        category: 'Rice & grains',
        pack: '5 kg',
        price: 31000,
        mrp: 32500,
      ),
      item(biscuitCode, name: 'Biscuits', category: '', price: null),
    ]);
    final text = exportPriceList(
      cat,
      const Settings(shopName: 'Sri Lakshmi Stores'),
      asOf: t0,
    );
    expect(
      text,
      'Sri Lakshmi Stores — price list\n'
      'As of 08-12-2026\n'
      '\n'
      'OIL & GHEE\n'
      'Surya Sunflower oil 1 L — ₹190\n'
      '\n'
      'RICE & GRAINS\n'
      'Surya Rice 5 kg — ₹310 (MRP ₹325, ₹62/kg)\n'
      '\n'
      '(1 item not priced yet)\n',
    );
  });

  test('price list in the Philippines shows centavos and per 100 g', () {
    final cat = Catalog([
      item(
        sardinesCode,
        name: 'Sardines',
        brand: 'Ligo',
        category: 'Canned',
        pack: '155 g',
        price: 2650,
        mrp: null,
      ),
    ]);
    final text = exportPriceList(
      cat,
      const Settings(
        market: Market.philippines,
        unitPriceBasis: UnitPriceBasis.per100,
      ),
    );
    expect(
      text,
      'Price list\n\nCANNED\nLigo Sardines 155 g — ₱26.50 '
      '(₱17.10/100 g)\n',
    );
  });

  test('empty catalog', () {
    expect(
      exportPriceList(Catalog.empty, const Settings()),
      'Price list\n\nNo items yet.\n',
    );
  });

  // The worked example on the explainer site (docs/index.html). If this
  // test changes, change the page.
  test('docs worked example', () {
    final (dict, report) = Dictionary.empty.importText(
      'barcode,name,brand,pack,category,mrp,manufacturer,country_of_origin\n'
      '$riceCode,Sona Masoori rice,Annapurna,5 kg,Rice & grains,325,'
      '"Annapurna Mills, Mandya",India\n'
      '$oilCode,Sunflower oil,Suryakanti,1 L,Oil & ghee,190,'
      '"Suryakanti Oils, Guntur",India\n',
    );
    expect(report.summary, '2 added · 0 updated · 0 skipped');
    var catalog = Catalog.empty;
    const market = Market.india;
    const settings = Settings(shopName: 'Sri Lakshmi Stores');

    // 1. Rice: found, price starts at MRP 325; set 310.
    final rice = ItemDraft.forScan(
      gtin(riceCode),
      catalog: catalog,
      dictionary: dict,
      market: market,
    );
    expect(rice.origin, DraftOrigin.dictionary);
    expect(rice.price, '325');
    rice.price = '310';
    catalog = catalog.withItem(rice.toItem(t0)!);

    // 2. Biscuits: unknown; typed in.
    final bis = ItemDraft.forScan(
      gtin(biscuitCode),
      catalog: catalog,
      dictionary: dict,
      market: market,
    );
    expect(bis.origin, DraftOrigin.unknown);
    bis
      ..name = 'Glucose biscuits'
      ..pack = '75g'
      ..category = 'Biscuits'
      ..price = '10'
      ..mrp = '10';
    final b = bis.toItem(t0)!;
    expect(b.netQuantity!.label, '75 g');
    expect(
      b.unitPrice(settings.unitPriceBasis)!.format(market.currency),
      '₹133.33/kg',
    );
    expect(gapsFor(b, market).map((g) => g.message), [
      'Manufacturer / packer / importer name and address missing',
      'Country of origin missing',
    ]);
    catalog = catalog.withItem(b);

    // 3. Oil: found; typed 195 over the MRP of 190.
    final oil = ItemDraft.forScan(
      gtin(oilCode),
      catalog: catalog,
      dictionary: dict,
      market: market,
    )..price = '195';
    final o = oil.toItem(t0)!;
    expect(
      gapsFor(o, market).single.message,
      'Price ₹195 is above the MRP ₹190 — a retailer may not charge more '
      'than MRP',
    );
    catalog = catalog.withItem((oil..price = '185').toItem(t0)!);

    expect(
      exportPriceList(catalog, settings, asOf: t0),
      'Sri Lakshmi Stores — price list\n'
      'As of 08-12-2026\n'
      '\n'
      'BISCUITS\n'
      'Glucose biscuits 75 g — ₹10 (₹133.33/kg)\n'
      '\n'
      'OIL & GHEE\n'
      'Suryakanti Sunflower oil 1 L — ₹185 (MRP ₹190)\n'
      '\n'
      'RICE & GRAINS\n'
      'Annapurna Sona Masoori rice 5 kg — ₹310 (MRP ₹325, ₹62/kg)\n',
    );
    final csv = exportCsv(catalog, settings).split('\n');
    expect(
      csv[1],
      startsWith(
        '$biscuitCode,EAN-13,Glucose biscuits,,Biscuits,75,g,75g,INR,10.00,10.00,,133.33,kg,,,no,',
      ),
    );
  });
}
