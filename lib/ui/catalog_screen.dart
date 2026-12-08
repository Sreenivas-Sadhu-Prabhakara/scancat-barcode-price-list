import 'package:flutter/material.dart';

import '../domain/catalog.dart';
import 'app_scope.dart';
import 'dictionary_screen.dart';
import 'export_screen.dart';
import 'item_screen.dart';
import 'scan_screen.dart';
import 'settings_screen.dart';
import 'theme.dart';

/// Home: the price list so far, how complete it is, and the Scan button.
class CatalogScreen extends StatefulWidget {
  const CatalogScreen({required this.useCamera, super.key});

  final bool useCamera;

  @override
  State<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends State<CatalogScreen> {
  String _query = '';
  bool _gapsOnly = false;

  void _open(Widget screen) => Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => screen));

  @override
  Widget build(BuildContext context) {
    final store = CatalogScope.of(context);
    final market = store.settings.market;
    final catalog = store.catalog;
    final all = catalog.items;
    final priced = all.where((i) => i.priceMinor != null).length;
    final complete = all.where((i) => isComplete(i, market)).length;
    var shown = catalog.search(_query);
    if (_gapsOnly) shown = shown.where((i) => !isComplete(i, market)).toList();
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('ScanCat'),
        actions: [
          IconButton(
            tooltip: 'Export price list',
            icon: const Icon(Icons.ios_share),
            onPressed: () => _open(const ExportScreen()),
          ),
          PopupMenuButton<String>(
            tooltip: 'More',
            onSelected: (v) => _open(
              v == 'dict' ? const DictionaryScreen() : const SettingsScreen(),
            ),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'dict', child: Text('Barcode dictionary')),
              PopupMenuItem(value: 'settings', child: Text('Settings')),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _open(ScanScreen(useCamera: widget.useCamera)),
        icon: const Icon(Icons.qr_code_scanner),
        label: const Text('Scan barcodes'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          if (store.saveError != null || !store.isPersistent)
            Card(
              color: scheme.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  store.saveError ??
                      'This phone is not letting the app keep data. Changes '
                          'last until the app closes — export before then.',
                ),
              ),
            ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    store.settings.shopName.isEmpty
                        ? 'Your price list'
                        : store.settings.shopName,
                    style: text.titleLarge,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${all.length} item${all.length == 1 ? '' : 's'} · '
                    '$priced priced · $complete complete · ${market.label}',
                    style: text.bodyMedium,
                  ),
                  if (all.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    LinearProgressIndicator(
                      value: complete / all.length,
                      color: AppTheme.okInk(scheme),
                      minHeight: 6,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (all.isEmpty) ...[
            const SizedBox(height: 32),
            Text(
              'No items yet',
              style: text.headlineMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            const Text(
              'Scan a product\'s barcode. If the barcode dictionary knows it, '
              'the name and pack fill in; you set the price.',
              textAlign: TextAlign.center,
            ),
          ] else ...[
            const SizedBox(height: 8),
            TextField(
              decoration: const InputDecoration(
                labelText: 'Search name, category or barcode',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
            const SizedBox(height: 8),
            FilterChip(
              label: Text('Needs attention (${all.length - complete})'),
              selected: _gapsOnly,
              onSelected: (v) => setState(() => _gapsOnly = v),
            ),
            const SizedBox(height: 8),
            if (shown.isEmpty)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text('Nothing matches.', textAlign: TextAlign.center),
              ),
            for (final item in shown) _ItemTile(item: item, market: market),
          ],
        ],
      ),
    );
  }
}

class _ItemTile extends StatelessWidget {
  const _ItemTile({required this.item, required this.market});

  final CatalogItem item;
  final Market market;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final gaps = gapsFor(item, market);
    final breach = gaps.any((g) => g.level == GapLevel.breach);
    final missing = gaps.where((g) => g.level == GapLevel.missing).length;
    final q = item.netQuantity;
    final sub = [
      if (q != null) q.label else if (item.pack.isNotEmpty) item.pack,
      if (item.category.isNotEmpty) item.category,
      item.gtin.display,
    ].join(' · ');
    final String status;
    final Color ink;
    if (breach) {
      status = gaps.firstWhere((g) => g.level == GapLevel.breach).message;
      ink = AppTheme.breachInk(scheme);
    } else if (missing > 0) {
      status = missing == 1
          ? gaps.firstWhere((g) => g.level == GapLevel.missing).message
          : '$missing fields to fill';
      ink = AppTheme.missingInk(scheme);
    } else {
      status = 'Complete';
      ink = AppTheme.okInk(scheme);
    }
    return Card(
      child: ListTile(
        minVerticalPadding: 12,
        title: Text(item.title),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(sub),
            Text(status, style: TextStyle(color: ink)),
          ],
        ),
        trailing: Text(
          item.priceMinor == null ? '—' : market.money(item.priceMinor!),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => ItemScreen(
              draft: CatalogScope.read(context).draftFor(item.gtin),
            ),
          ),
        ),
      ),
    );
  }
}
