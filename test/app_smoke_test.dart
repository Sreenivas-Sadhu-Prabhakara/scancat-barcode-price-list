import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scancat/data/catalog_repository.dart';
import 'package:scancat/data/catalog_store.dart';
import 'package:scancat/main.dart';

import 'fixtures.dart';

/// The real widget tree over a catalog held in memory. Scans go through the
/// typed / USB-scanner field, which is the same path a camera read takes.
Future<CatalogStore> pumpApp(WidgetTester tester) async {
  tester.view.physicalSize = const Size(420, 1000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final store = CatalogStore(CatalogRepository.unavailable(), clock: () => t0);
  await tester.pumpWidget(ScanCatApp(store: store, useCamera: false));
  await tester.pumpAndSettle();
  return store;
}

Future<void> scan(WidgetTester tester, String code) async {
  await tester.enterText(find.byType(TextField).first, code);
  await tester.tap(find.text('Look up'));
  await tester.pumpAndSettle();
}

Finder field(String label) => find.widgetWithText(TextField, label);

final Finder saveButton = find.widgetWithText(
  FilledButton,
  'Save to price list',
);

/// The form is a lazy list on a small phone: scroll Save into view first.
Future<void> scrollToSave(WidgetTester tester) async {
  await tester.scrollUntilVisible(
    saveButton,
    300,
    scrollable: find
        .descendant(
          of: find.byType(ListView).last,
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.ensureVisible(saveButton);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('an empty catalog invites the first scan', (tester) async {
    await pumpApp(tester);
    expect(find.text('ScanCat'), findsOneWidget);
    expect(find.text('No items yet'), findsOneWidget);
    expect(find.text('Scan barcodes'), findsOneWidget);
  });

  testWidgets('a bad check digit is refused before any form opens', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.text('Scan barcodes'));
    await tester.pumpAndSettle();
    await scan(tester, '8901000000027');
    expect(find.textContaining('does not check out'), findsOneWidget);
    expect(find.text('New item'), findsNothing);
  });

  testWidgets('scan → dictionary fills in → set price → save → next', (
    tester,
  ) async {
    final store = await pumpApp(tester);
    await store.importDictionary(
      'barcode,name,brand,pack,category,mrp\n'
      '$riceCode,Sona Masoori rice,Annapurna,5 kg,Rice & grains,325\n',
    );
    await tester.tap(find.text('Scan barcodes'));
    await tester.pumpAndSettle();
    await scan(tester, riceCode);

    expect(find.text('New item'), findsOneWidget);
    expect(find.textContaining('Found in the dictionary'), findsOneWidget);
    expect(find.text('Sona Masoori rice'), findsOneWidget);
    expect(find.text('Reads as 5 kg'), findsOneWidget);
    expect(find.text('Unit price ₹65/kg'), findsOneWidget);

    await tester.enterText(field('Your selling price (₹)'), '310');
    await tester.pumpAndSettle();
    expect(find.text('Unit price ₹62/kg'), findsOneWidget);
    expect(find.textContaining('Manufacturer / packer'), findsWidgets);

    await scrollToSave(tester);
    await tester.tap(saveButton);
    await tester.pumpAndSettle();

    expect(store.catalog.length, 1);
    expect(store.catalog.items.single.priceMinor, 31000);
    expect(
      find.text(
        'Saved Annapurna Sona Masoori rice at ₹310. Scan the next one.',
      ),
      findsOneWidget,
    );
    expect(find.text('Scan barcodes · 1 saved'), findsOneWidget);

    // An unknown barcode: name required before Save works.
    await scan(tester, biscuitCode);
    expect(find.textContaining('New barcode'), findsOneWidget);
    await scrollToSave(tester);
    expect(tester.widget<FilledButton>(saveButton).onPressed, isNull);
    await tester.enterText(field('Product name'), 'Glucose biscuits');
    await tester.enterText(field('Net quantity'), '75 g');
    await tester.enterText(field('Your selling price (₹)'), '12');
    await tester.enterText(field('MRP on the pack (₹)'), '10');
    await tester.pumpAndSettle();
    expect(find.textContaining('above the MRP'), findsOneWidget);
    await scrollToSave(tester);
    await tester.tap(saveButton);
    await tester.pumpAndSettle();
    expect(store.catalog.length, 2);

    // Back home: both listed, the MRP breach visible.
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(
      find.textContaining('2 items · 2 priced · 0 complete'),
      findsOneWidget,
    );
    expect(find.textContaining('above the MRP'), findsOneWidget);

    // Export preview carries both.
    await tester.tap(find.byTooltip('Export price list'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Glucose biscuits 75 g — ₹12'), findsOneWidget);
  });

  testWidgets('switching to the Philippines asks for SRP, not MRP', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Philippines (₱)'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Scan barcodes'));
    await tester.pumpAndSettle();
    await scan(tester, sardinesCode);
    expect(find.text('DTI SRP, if this product has one (₱)'), findsOneWidget);
    expect(find.text('MRP on the pack (₹)'), findsNothing);
    expect(find.textContaining('GS1 Philippines'), findsOneWidget);
  });

  testWidgets('delete from the edit screen, then undo', (tester) async {
    final store = await pumpApp(tester);
    await store.save(store.draftFor(gtin(oilCode))..name = 'Sunflower oil');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sunflower oil'));
    await tester.pumpAndSettle();
    expect(find.text('Edit item'), findsOneWidget);
    await tester.tap(find.byTooltip('Remove from price list'));
    await tester.pumpAndSettle();
    expect(store.catalog.isEmpty, isTrue);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(store.catalog.length, 1);
  });
}
