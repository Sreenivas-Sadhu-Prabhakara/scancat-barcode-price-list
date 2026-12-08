import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/catalog.dart';
import '../domain/dictionary.dart';

/// Reads and writes the shop (settings + catalog) and the barcode dictionary
/// to the phone's own storage, as two JSON documents under two keys.
///
/// There is no server and no sync. Nothing in this class opens a socket.
class CatalogRepository {
  CatalogRepository(SharedPreferences prefs) : _prefs = prefs;

  /// For a phone that would not hand over its storage, and for tests. The
  /// app still runs; it just cannot keep anything, and says so.
  CatalogRepository.unavailable() : _prefs = null;

  /// Versioned, so a future format change can migrate instead of guessing.
  static const String shopKey = 'scancat.shop.v1';
  static const String dictionaryKey = 'scancat.dictionary.v1';

  final SharedPreferences? _prefs;

  bool get isPersistent => _prefs != null;

  /// A missing or corrupt document opens empty rather than as an error
  /// screen; the corrupt text is kept under a side key so the next save does
  /// not destroy it.
  Object? _read(String key) {
    final raw = _prefs?.getString(key);
    if (raw == null || raw.isEmpty) return null;
    try {
      return jsonDecode(raw);
    } on FormatException {
      _prefs?.setString('$key.unreadable', raw);
      return null;
    }
  }

  (Settings, Catalog) loadShop() {
    final json = _read(shopKey);
    final m = json is Map ? json : const {};
    return (Settings.fromJson(m['settings']), Catalog.fromJson(m['items']));
  }

  Dictionary loadDictionary() => Dictionary.fromJson(_read(dictionaryKey));

  /// Returns false if the platform refused to store it.
  Future<bool> saveShop(Settings settings, Catalog catalog) async {
    final prefs = _prefs;
    if (prefs == null) return false;
    return prefs.setString(
      shopKey,
      jsonEncode({'settings': settings.toJson(), 'items': catalog.toJson()}),
    );
  }

  Future<bool> saveDictionary(Dictionary dictionary) async {
    final prefs = _prefs;
    if (prefs == null) return false;
    return prefs.setString(dictionaryKey, jsonEncode(dictionary.toJson()));
  }
}
