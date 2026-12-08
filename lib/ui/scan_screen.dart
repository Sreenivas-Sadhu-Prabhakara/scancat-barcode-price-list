import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../domain/catalog.dart';
import '../domain/gtin.dart';
import 'app_scope.dart';
import 'item_screen.dart';
import 'theme.dart';

/// Scan, price, save, next. The camera reads EAN and UPC barcodes; a USB or
/// Bluetooth barcode scanner, or a person typing the number, goes in the
/// text field. Both take the same path: check digit, then the item form.
class ScanScreen extends StatefulWidget {
  const ScanScreen({required this.useCamera, super.key});

  final bool useCamera;

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  final _typed = TextEditingController();
  final _focus = FocusNode();
  MobileScannerController? _camera;

  String? _message;
  bool _messageOk = true;
  int _savedHere = 0;
  bool _busy = false;
  String? _lastRaw;
  DateTime? _lastRawAt;

  @override
  void initState() {
    super.initState();
    if (widget.useCamera) {
      _camera = MobileScannerController(
        formats: const [
          BarcodeFormat.ean13,
          BarcodeFormat.ean8,
          BarcodeFormat.upcA,
          BarcodeFormat.upcE,
        ],
      );
    }
  }

  @override
  void dispose() {
    _typed.dispose();
    _focus.dispose();
    _camera?.dispose();
    super.dispose();
  }

  Future<void> _handle(
    String raw, {
    bool fromCamera = false,
    GtinKind? hint,
  }) async {
    if (_busy) return;
    final text = raw.trim();
    // The camera reports the same pack many times a second while it is in
    // view; after a refusal, wait a moment before saying it again.
    final now = DateTime.now();
    if (fromCamera &&
        text == _lastRaw &&
        _lastRawAt != null &&
        now.difference(_lastRawAt!) < const Duration(seconds: 3)) {
      return;
    }
    _lastRaw = text;
    _lastRawAt = now;

    final read = readBarcode(text, hint: hint);
    if (!read.ok) {
      setState(() {
        _message = read.problem;
        _messageOk = false;
      });
      return;
    }
    _busy = true;
    await _camera?.stop();
    if (!mounted) return;
    final store = CatalogScope.read(context);
    final saved = await Navigator.of(context).push<CatalogItem>(
      MaterialPageRoute(
        builder: (_) => ItemScreen(draft: store.draftFor(read.gtin!)),
      ),
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (saved != null) {
        _savedHere++;
        _message =
            'Saved ${saved.title}'
            '${saved.priceMinor == null ? '' : ' at ${store.settings.market.money(saved.priceMinor!)}'}'
            '. Scan the next one.';
        _messageOk = true;
      } else {
        _message = 'Not saved. Scan the next one.';
        _messageOk = true;
      }
    });
    _typed.clear();
    // Leave the last read behind so the same pack, still in view, is not
    // opened again the instant the camera restarts.
    _lastRawAt = DateTime.now();
    await _camera?.start();
    if (!fromCamera && mounted) _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final message = _message;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _savedHere == 0
              ? 'Scan barcodes'
              : 'Scan barcodes · $_savedHere saved',
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_camera != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                height: 260,
                child: MobileScanner(
                  controller: _camera,
                  onDetect: (capture) {
                    for (final b in capture.barcodes) {
                      final v = b.rawValue;
                      if (v != null && v.isNotEmpty) {
                        _handle(
                          v,
                          fromCamera: true,
                          hint: b.format == BarcodeFormat.upcE
                              ? GtinKind.upcE
                              : null,
                        );
                        break;
                      }
                    }
                  },
                  errorBuilder: (context, error) => Container(
                    color: scheme.surfaceContainerHighest,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.all(16),
                    child: const Text(
                      'The camera is not available. Type the barcode number, '
                      'or use a USB or Bluetooth scanner in the field below.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ),
            ),
          if (message != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: _messageOk
                    ? AppTheme.okInk(scheme).withValues(alpha: 0.15)
                    : scheme.errorContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                message,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            controller: _typed,
            focusNode: _focus,
            autofocus: !widget.useCamera,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.go,
            decoration: const InputDecoration(
              labelText: 'Type or scan with a USB scanner',
              helperText:
                  'The digits under the barcode: 8, 12, 13 or 14 of them',
            ),
            onSubmitted: _handle,
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _busy ? null : () => _handle(_typed.text),
            child: const Text('Look up'),
          ),
        ],
      ),
    );
  }
}
