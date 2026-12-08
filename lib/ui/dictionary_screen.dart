import 'package:flutter/material.dart';

import '../domain/dictionary.dart';
import 'app_scope.dart';

/// What the app knows about barcodes before you type anything, and the one
/// way to teach it in bulk: paste a CSV or tab-separated list.
class DictionaryScreen extends StatefulWidget {
  const DictionaryScreen({super.key});

  @override
  State<DictionaryScreen> createState() => _DictionaryScreenState();
}

class _DictionaryScreenState extends State<DictionaryScreen> {
  final _paste = TextEditingController();
  ImportReport? _report;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _paste.dispose();
    super.dispose();
  }

  Future<void> _import() async {
    setState(() {
      _busy = true;
      _error = null;
      _report = null;
    });
    try {
      final report = await CatalogScope.read(
        context,
      ).importDictionary(_paste.text);
      if (!mounted) return;
      setState(() => _report = report);
      _paste.clear();
    } on ImportFormatException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dict = CatalogScope.of(context).dictionary;
    final text = Theme.of(context).textTheme;
    final report = _report;
    return Scaffold(
      appBar: AppBar(title: const Text('Barcode dictionary')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('${dict.length} barcodes known', style: text.titleLarge),
          Text(
            '${dict.ownCount} you named · ${dict.importedCount} imported',
            style: text.bodyMedium,
          ),
          const SizedBox(height: 12),
          const Text(
            'Every item you save is remembered here, so scanning it again — '
            'or after removing it — fills the form in. To fill it in bulk, '
            'paste a product list below: from your distributor, your billing '
            'software, or an open product database export. The first row must '
            'name the columns; it needs a barcode column (barcode, code, ean, '
            'gtin or upc) and a name column (name or product_name). Brand, '
            'pack / quantity, category, MRP, SRP, manufacturer and '
            'country_of_origin are used if present. Comma, semicolon and '
            'tab-separated all work. An import never overwrites an item you '
            'named yourself.',
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _paste,
            minLines: 5,
            maxLines: 10,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Paste CSV here',
              hintText: 'barcode,name,brand,pack,mrp\n…',
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _busy || _paste.text.trim().isEmpty ? null : _import,
            child: const Text('Import into dictionary'),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
          if (report != null) ...[
            const SizedBox(height: 12),
            Text(report.summary, style: text.titleMedium),
            for (final p in report.problems) Text(p),
            if (report.skipped > report.problems.length)
              Text(
                '… and ${report.skipped - report.problems.length} more '
                'skipped rows',
              ),
          ],
          if (dict.importedCount > 0) ...[
            const SizedBox(height: 24),
            OutlinedButton(
              onPressed: () => CatalogScope.read(context).clearImported(),
              child: const Text('Remove imported entries'),
            ),
          ],
        ],
      ),
    );
  }
}
