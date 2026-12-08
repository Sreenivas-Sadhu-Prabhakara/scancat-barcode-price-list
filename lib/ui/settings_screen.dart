import 'package:flutter/material.dart';

import '../domain/catalog.dart';
import '../domain/pack.dart';
import 'app_scope.dart';

/// Market (which sets the currency and the label fields checked), the shop
/// name printed on the price list, and the unit-price basis.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final _shop = TextEditingController(
    text: CatalogScope.read(context).settings.shopName,
  );

  @override
  void dispose() {
    _shop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = CatalogScope.of(context);
    final s = store.settings;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _shop,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Shop name',
              helperText: 'Heads the shared price list',
            ),
            onChanged: (v) => store.updateSettings(s.copyWith(shopName: v)),
          ),
          const SizedBox(height: 24),
          Text('Market', style: text.titleMedium),
          const SizedBox(height: 8),
          SegmentedButton<Market>(
            segments: [
              for (final m in Market.values)
                ButtonSegment(
                  value: m,
                  label: Text('${m.label} (${m.currency.symbol})'),
                ),
            ],
            selected: {s.market},
            onSelectionChanged: (v) =>
                store.updateSettings(s.copyWith(market: v.first)),
          ),
          const SizedBox(height: 8),
          Text(
            s.market == Market.india
                ? 'Checks each item for the Legal Metrology declarations a '
                      'packaged-goods listing should carry: name, net '
                      'quantity, MRP, manufacturer / packer / importer, '
                      'country of origin — and a price no higher than MRP.'
                : 'Checks each item for the price-tag fields: product, net '
                      'content and price — and flags a price above a DTI SRP '
                      'you entered.',
          ),
          const SizedBox(height: 24),
          Text('Unit price quoted per', style: text.titleMedium),
          RadioGroup<UnitPriceBasis>(
            groupValue: s.unitPriceBasis,
            onChanged: (v) {
              if (v != null) {
                store.updateSettings(s.copyWith(unitPriceBasis: v));
              }
            },
            child: const Column(
              children: [
                RadioListTile(
                  value: UnitPriceBasis.perStandardUnit,
                  title: Text('kg / L / m / piece'),
                ),
                RadioListTile(
                  value: UnitPriceBasis.per100,
                  title: Text('100 g / 100 ml / m / piece'),
                ),
              ],
            ),
          ),
          const Text(
            'Check current rules for the basis your market requires on '
            'price displays.',
          ),
          const SizedBox(height: 24),
          Text(
            store.isPersistent
                ? 'Everything is stored on this phone only. Export is the '
                      'backup.'
                : 'This phone is not letting the app store anything.',
            style: text.bodyMedium,
          ),
        ],
      ),
    );
  }
}
