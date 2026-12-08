import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/catalog_repository.dart';
import 'data/catalog_store.dart';
import 'ui/app_scope.dart';
import 'ui/catalog_screen.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // If the phone will not give the app its own storage, the catalog still
  // opens and works for the session; it says it cannot keep anything.
  CatalogRepository repository;
  try {
    repository = CatalogRepository(await SharedPreferences.getInstance());
  } on Exception {
    repository = CatalogRepository.unavailable();
  }

  // The web build exists only to preview the screens in a browser; the
  // scanner's web backend would fetch a decoder from a CDN, so it stays off.
  runApp(ScanCatApp(store: CatalogStore(repository), useCamera: !kIsWeb));
}

class ScanCatApp extends StatefulWidget {
  const ScanCatApp({required this.store, this.useCamera = true, super.key});

  final CatalogStore store;

  /// Off in widget tests, which have no camera; scanning then goes through
  /// the typed / USB-scanner field, the same path a camera read takes.
  final bool useCamera;

  @override
  State<ScanCatApp> createState() => _ScanCatAppState();
}

class _ScanCatAppState extends State<ScanCatApp> {
  @override
  void dispose() {
    widget.store.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CatalogScope(
      notifier: widget.store,
      child: MaterialApp(
        title: 'ScanCat',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        home: CatalogScreen(useCamera: widget.useCamera),
      ),
    );
  }
}
