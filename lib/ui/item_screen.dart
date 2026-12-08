import 'package:flutter/material.dart';

import '../domain/catalog.dart';
import '../domain/item_draft.dart';
import '../domain/pack.dart';
import 'app_scope.dart';
import 'theme.dart';

/// One product: what the dictionary filled in, what you type, the unit
/// price, and what the label rules still want. Nothing reaches the price
/// list until Save is pressed. Pops with the saved [CatalogItem], or null.
class ItemScreen extends StatefulWidget {
  const ItemScreen({required this.draft, super.key});

  final ItemDraft draft;

  @override
  State<ItemScreen> createState() => _ItemScreenState();
}

class _ItemScreenState extends State<ItemScreen> {
  late final ItemDraft d = widget.draft;
  late final _name = TextEditingController(text: d.name);
  late final _brand = TextEditingController(text: d.brand);
  late final _pack = TextEditingController(text: d.pack);
  late final _category = TextEditingController(text: d.category);
  late final _price = TextEditingController(text: d.price);
  late final _mrp = TextEditingController(text: d.mrp);
  late final _srp = TextEditingController(text: d.srp);
  late final _maker = TextEditingController(text: d.maker);
  late final _origin = TextEditingController(text: d.originCountry);
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [
      _name,
      _brand,
      _pack,
      _category,
      _price,
      _mrp,
      _srp,
      _maker,
      _origin,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _sync() => setState(() {
    d
      ..name = _name.text
      ..brand = _brand.text
      ..pack = _pack.text
      ..category = _category.text
      ..price = _price.text
      ..mrp = _mrp.text
      ..srp = _srp.text
      ..maker = _maker.text
      ..originCountry = _origin.text;
  });

  Future<void> _save() async {
    setState(() => _saving = true);
    final item = await CatalogScope.read(context).save(d);
    if (!mounted) return;
    setState(() => _saving = false);
    if (item != null) Navigator.of(context).pop(item);
  }

  Future<void> _delete() async {
    final store = CatalogScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    final removed = await store.remove(d.gtin.key);
    if (!mounted || removed == null) return;
    Navigator.of(context).pop();
    messenger.showSnackBar(
      SnackBar(
        content: Text('Removed ${removed.title} from the price list'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => store.restore(removed),
        ),
      ),
    );
  }

  Widget _field(
    TextEditingController c,
    String label, {
    String? helper,
    String? error,
    bool money = false,
    int maxLines = 1,
    TextCapitalization caps = TextCapitalization.words,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      controller: c,
      onChanged: (_) => _sync(),
      maxLines: maxLines,
      textCapitalization: caps,
      keyboardType: money
          ? const TextInputType.numberWithOptions(decimal: true)
          : null,
      decoration: InputDecoration(
        labelText: label,
        helperText: helper,
        helperMaxLines: 2,
        errorText: error,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final store = CatalogScope.of(context);
    final settings = store.settings;
    final market = settings.market;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final g = d.gtin;
    final q = parsePack(_pack.text);
    final price = ItemDraft.money(_price.text);
    final unit = q == null || price == null
        ? null
        : unitPriceOf(price, q, settings.unitPriceBasis);
    final preview = d.toItem(store.now());
    final gaps = preview == null ? const <Gap>[] : gapsFor(preview, market);
    final problems = d.problems;
    final categories = store.catalog.categories
        .where(
          (c) =>
              c.toLowerCase() != _category.text.trim().toLowerCase() &&
              c.toLowerCase().contains(_category.text.trim().toLowerCase()),
        )
        .take(8)
        .toList();

    final (banner, bannerInk) = switch (d.origin) {
      DraftOrigin.catalog => ('On your price list', scheme.primary),
      DraftOrigin.dictionary => (
        'Found in the dictionary — check the details and set your price',
        AppTheme.okInk(scheme),
      ),
      DraftOrigin.unknown => (
        'New barcode — type the name and pack once; the app remembers it',
        AppTheme.missingInk(scheme),
      ),
    };

    return Scaffold(
      appBar: AppBar(
        title: Text(d.origin == DraftOrigin.catalog ? 'Edit item' : 'New item'),
        actions: [
          if (d.origin == DraftOrigin.catalog)
            IconButton(
              tooltip: 'Remove from price list',
              icon: const Icon(Icons.delete_outline),
              onPressed: _delete,
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(g.display, style: text.headlineMedium),
          Text('${g.kind.label} · ${g.issuer}', style: text.bodyMedium),
          const SizedBox(height: 4),
          Text(banner, style: TextStyle(color: bannerInk)),
          const SizedBox(height: 16),
          _field(
            _name,
            'Product name',
            helper: 'Generic name, e.g. Sunflower oil',
          ),
          _field(_brand, 'Brand'),
          _field(
            _pack,
            'Net quantity',
            caps: TextCapitalization.none,
            helper: _pack.text.trim().isEmpty
                ? 'e.g. 500 g, 1 L, 6 x 200 ml, 10 N'
                : q == null
                ? 'Not a standard unit — use g, kg, ml, L, m or N'
                : 'Reads as ${q.label}',
          ),
          _field(_category, 'Category', helper: 'Groups the price list'),
          if (categories.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final c in categories)
                    ActionChip(
                      label: Text(c),
                      onPressed: () {
                        _category.text = c;
                        _sync();
                      },
                    ),
                ],
              ),
            ),
          _field(
            _price,
            'Your selling price (${market.currency.symbol})',
            money: true,
            error: ItemDraft.priceError(_price.text),
            helper: unit == null
                ? null
                : 'Unit price ${unit.format(market.currency)}',
          ),
          if (market == Market.india)
            _field(
              _mrp,
              'MRP on the pack (₹)',
              money: true,
              error: ItemDraft.priceError(_mrp.text),
              helper: 'Retail sale price, inclusive of all taxes',
            )
          else
            _field(
              _srp,
              'DTI SRP, if this product has one (₱)',
              money: true,
              error: ItemDraft.priceError(_srp.text),
              helper: 'Suggested retail price from the current DTI bulletin',
            ),
          _field(
            _maker,
            market == Market.india
                ? 'Manufacturer / packer / importer'
                : 'Manufacturer / importer (optional)',
            helper: 'Name and address, as on the pack',
            maxLines: 2,
          ),
          _field(_origin, 'Country of origin'),
          if (gaps.isNotEmpty) ...[
            Text('Still to fill', style: text.titleMedium),
            const SizedBox(height: 4),
            for (final gap in gaps)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text(
                  '• ${gap.message}',
                  style: TextStyle(
                    color: switch (gap.level) {
                      GapLevel.breach => AppTheme.breachInk(scheme),
                      GapLevel.missing => AppTheme.missingInk(scheme),
                      GapLevel.note => scheme.onSurfaceVariant,
                    },
                  ),
                ),
              ),
            const SizedBox(height: 4),
            const Text('You can save now and fill these in later.'),
            const SizedBox(height: 12),
          ],
          if (problems.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                problems.first,
                style: TextStyle(color: scheme.error),
              ),
            ),
          FilledButton(
            onPressed: problems.isEmpty && !_saving ? _save : null,
            child: const Text('Save to price list'),
          ),
        ],
      ),
    );
  }
}
