import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../domain/export.dart';
import 'app_scope.dart';

/// The finished price list, out of the phone: a chat-ready text list and a
/// CSV for a spreadsheet, storefront or marketplace upload. This is also the
/// backup — nothing leaves the phone any other way.
class ExportScreen extends StatelessWidget {
  const ExportScreen({super.key});

  /// Hands the export to the system share sheet; the user picks the app.
  /// Where sharing is unavailable the same text goes to the clipboard.
  Future<void> _share(
    BuildContext context,
    ShareParams params,
    String fallbackText,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await SharePlus.instance.share(params);
    } on Exception {
      await Clipboard.setData(ClipboardData(text: fallbackText));
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Sharing is not available here; copied instead'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = CatalogScope.of(context);
    final now = store.now();
    final list = exportPriceList(store.catalog, store.settings, asOf: now);
    final csv = exportCsv(store.catalog, store.settings);
    final stamp =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
    return Scaffold(
      appBar: AppBar(title: const Text('Export')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          FilledButton.icon(
            onPressed: store.catalog.isEmpty
                ? null
                : () => _share(
                    context,
                    ShareParams(text: list, subject: 'Price list'),
                    list,
                  ),
            icon: const Icon(Icons.chat_outlined),
            label: const Text('Share price list as text'),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: store.catalog.isEmpty
                ? null
                : () => _share(
                    context,
                    ShareParams(
                      files: [
                        XFile.fromData(utf8.encode(csv), mimeType: 'text/csv'),
                      ],
                      fileNameOverrides: ['scancat-catalog-$stamp.csv'],
                      subject: 'Catalog CSV',
                    ),
                    csv,
                  ),
            icon: const Icon(Icons.table_chart_outlined),
            label: const Text('Share catalog as CSV'),
          ),
          const SizedBox(height: 8),
          Text(
            'The CSV has one row per item: barcode, name, brand, category, '
            'net quantity and unit, selling price, MRP / SRP, unit price, '
            'maker, country of origin, and what is still missing.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 16),
          Text('Preview', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12),
            ),
            child: SelectableText(list),
          ),
        ],
      ),
    );
  }
}
