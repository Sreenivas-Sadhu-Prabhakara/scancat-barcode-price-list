import 'package:flutter_test/flutter_test.dart';
import 'package:scancat/data/catalog_repository.dart';
import 'package:scancat/data/catalog_store.dart';
import 'package:scancat/domain/catalog.dart';
import 'package:scancat/domain/dictionary.dart';
import 'package:scancat/domain/item_draft.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures.dart';

Future<CatalogStore> open() async => CatalogStore(
  CatalogRepository(await SharedPreferences.getInstance()),
  clock: () => t0,
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('save puts the item on the list, teaches the dictionary, and '
      'survives a restart', () async {
    final store = await open();
    final d = store.draftFor(gtin(biscuitCode))
      ..name = 'Glucose biscuits'
      ..pack = '75 g'
      ..price = '10';
    expect(await store.save(d), isNotNull);
    expect(store.catalog.length, 1);
    expect(store.dictionary.ownCount, 1);

    final again = await open();
    expect(again.catalog[gtin(biscuitCode).key]!.priceMinor, 1000);
    expect(
      again.dictionary.lookup(gtin(biscuitCode))!.name,
      'Glucose biscuits',
    );
    expect(again.saveError, isNull);
  });

  test('a removed item comes back from the dictionary when scanned', () async {
    final store = await open();
    await store.save(store.draftFor(gtin(oilCode))..name = 'Oil');
    final removed = await store.remove(gtin(oilCode).key);
    expect(store.catalog.isEmpty, isTrue);
    final d = store.draftFor(gtin(oilCode));
    expect(d.origin, DraftOrigin.dictionary);
    expect(d.name, 'Oil');
    await store.restore(removed!);
    expect(store.catalog.length, 1);
  });

  test('a draft with problems is not saved', () async {
    final store = await open();
    expect(await store.save(store.draftFor(gtin(oilCode))), isNull);
    expect(store.catalog.isEmpty, isTrue);
  });

  test('import and clear-imported persist; a bad header throws', () async {
    final store = await open();
    final report = await store.importDictionary(
      'barcode,name\n$riceCode,Rice\n$oilCode,Oil\n',
    );
    expect(report.added, 2);
    expect((await open()).dictionary.length, 2);
    await store.clearImported();
    expect((await open()).dictionary.length, 0);
    expect(
      () => store.importDictionary('no header here'),
      throwsA(isA<ImportFormatException>()),
    );
  });

  test('settings persist', () async {
    final store = await open();
    await store.updateSettings(
      store.settings.copyWith(market: Market.philippines, shopName: 'Nena'),
    );
    final again = await open();
    expect(again.settings.market, Market.philippines);
    expect(again.settings.shopName, 'Nena');
  });

  test('a corrupt document opens empty and is kept aside', () async {
    SharedPreferences.setMockInitialValues({
      CatalogRepository.shopKey: '{not json',
    });
    final prefs = await SharedPreferences.getInstance();
    final store = CatalogStore(CatalogRepository(prefs));
    expect(store.catalog.isEmpty, isTrue);
    expect(
      prefs.getString('${CatalogRepository.shopKey}.unreadable'),
      '{not json',
    );
  });

  test('without storage the app still works for the session', () async {
    final store = CatalogStore(CatalogRepository.unavailable());
    expect(store.isPersistent, isFalse);
    await store.save(store.draftFor(gtin(oilCode))..name = 'Oil');
    expect(store.catalog.length, 1);
    expect(store.saveError, isNull);
  });
}
