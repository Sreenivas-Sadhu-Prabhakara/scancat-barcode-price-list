import 'package:flutter/foundation.dart';

import '../domain/catalog.dart';
import '../domain/dictionary.dart';
import '../domain/gtin.dart';
import '../domain/item_draft.dart';
import 'catalog_repository.dart';

/// Holds the catalog the app is showing and writes every change straight to
/// the phone. All rules live in `lib/domain/`; this class only decides when
/// to save and where the current time comes from.
class CatalogStore extends ChangeNotifier {
  CatalogStore(this._repository, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now {
    final (settings, catalog) = _repository.loadShop();
    _settings = settings;
    _catalog = catalog;
    _dictionary = _repository.loadDictionary();
  }

  final CatalogRepository _repository;
  final DateTime Function() _clock;

  late Settings _settings;
  late Catalog _catalog;
  late Dictionary _dictionary;

  Settings get settings => _settings;
  Catalog get catalog => _catalog;
  Dictionary get dictionary => _dictionary;

  DateTime now() => _clock();

  bool get isPersistent => _repository.isPersistent;

  String? _saveError;

  /// Set when the last write could not be stored, so the UI can say so
  /// instead of pretending the change is safe.
  String? get saveError => _saveError;

  Future<void> _persist({bool shop = true, bool dictionary = false}) async {
    notifyListeners();
    var ok = true;
    if (shop) ok = await _repository.saveShop(_settings, _catalog) && ok;
    if (dictionary) ok = await _repository.saveDictionary(_dictionary) && ok;
    final error = ok || !isPersistent
        ? null
        : 'This phone would not store the last change.';
    if (error != _saveError) {
      _saveError = error;
      notifyListeners();
    }
  }

  /// The form for a scanned barcode: from the catalog, the dictionary, or
  /// blank.
  ItemDraft draftFor(Gtin gtin) => ItemDraft.forScan(
    gtin,
    catalog: _catalog,
    dictionary: _dictionary,
    market: _settings.market,
  );

  /// Saves the form to the catalog and teaches the dictionary, or returns
  /// null if the form still has problems.
  Future<CatalogItem?> save(ItemDraft draft) async {
    final item = draft.toItem(_clock());
    if (item == null) return null;
    _catalog = _catalog.withItem(item);
    _dictionary = _dictionary.learn(item);
    await _persist(dictionary: true);
    return item;
  }

  /// Takes an item off the price list. The dictionary keeps what it learned,
  /// so scanning it again fills the form back in.
  Future<CatalogItem?> remove(String key) async {
    final item = _catalog[key];
    if (item == null) return null;
    _catalog = _catalog.without(key);
    await _persist();
    return item;
  }

  /// Puts a removed item back (the Undo on the snackbar).
  Future<void> restore(CatalogItem item) async {
    _catalog = _catalog.withItem(item);
    await _persist();
  }

  Future<void> updateSettings(Settings next) async {
    _settings = next;
    await _persist();
  }

  /// Merges pasted CSV / TSV into the dictionary. Throws
  /// [ImportFormatException] when there is no usable header row.
  Future<ImportReport> importDictionary(String text) async {
    final (next, report) = _dictionary.importText(text);
    _dictionary = next;
    await _persist(shop: false, dictionary: true);
    return report;
  }

  Future<void> clearImported() async {
    _dictionary = _dictionary.withoutImported();
    await _persist(shop: false, dictionary: true);
  }
}
