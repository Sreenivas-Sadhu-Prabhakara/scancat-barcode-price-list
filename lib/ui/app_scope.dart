import 'package:flutter/widgets.dart';

import '../data/catalog_store.dart';

/// Hands the catalog down the widget tree and rebuilds screens when it
/// changes. One [InheritedNotifier] instead of a state-management package:
/// the app has exactly one piece of shared state.
class CatalogScope extends InheritedNotifier<CatalogStore> {
  const CatalogScope({
    required CatalogStore super.notifier,
    required super.child,
    super.key,
  });

  static CatalogStore of(BuildContext context) {
    final store = context
        .dependOnInheritedWidgetOfExactType<CatalogScope>()
        ?.notifier;
    assert(store != null, 'No CatalogScope above this widget');
    return store!;
  }

  /// For callbacks that only need to act, not rebuild.
  static CatalogStore read(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<CatalogScope>();
    assert(scope?.notifier != null, 'No CatalogScope above this widget');
    return scope!.notifier!;
  }
}
