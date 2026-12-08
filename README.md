# ScanCat — Barcode to Price List

Building a digital price list by hand is so tedious that most shops never digitise their
catalog at all. ScanCat turns it into scan, price, save, next: point the phone at a
product's EAN/UPC barcode, the name and pack fill in from a barcode dictionary on the
phone, you set your price, and it exports a clean catalog and price list in minutes.

Explainer site: **[sreenivas-sadhu-prabhakara.github.io/scancat-barcode-price-list](https://sreenivas-sadhu-prabhakara.github.io/scancat-barcode-price-list/)** ·
part of [Open MSME](https://sreenivas-sadhu-prabhakara.github.io/openmsme/) (MSME-128).

## What it does

- **Reads retail barcodes properly** (`lib/domain/gtin.dart`). EAN-13, EAN-8, UPC-A,
  UPC-E and GTIN-14, from the camera, a USB / Bluetooth "keyboard wedge" scanner, or typed
  digits. The GS1 mod-10 check digit is verified before anything else happens, so a
  mis-read never gets a price. UPC-E is expanded to UPC-A, and every number is reduced to
  one 14-digit key, so the UPC-A, EAN-13 and UPC-E forms of one product are one item.
  In-store (restricted circulation) codes, ISBN/ISSN and coupon numbers are recognised by
  prefix, and the prefixes 890 (GS1 India) and 480 (GS1 Philippines) are named.
- **Barcode dictionary on the phone** (`lib/domain/dictionary.dart`). Every item you save
  teaches it. To fill it in bulk, paste a CSV, semicolon- or tab-separated product list
  (a distributor's list, a billing-software export, an open product database export).
  Header names are matched loosely (`barcode`/`code`/`ean`/`gtin`/`upc`,
  `name`/`product_name`, `brand`/`brands`, `pack`/`quantity`/`net_quantity`,
  `category`, `mrp`, `srp`, `manufacturer`, `country_of_origin`). Bad rows are skipped
  with a reason per row — including barcodes a spreadsheet turned into `8.9E+12`. An import
  never overwrites a product you named yourself.
- **Exact net quantity and unit price** (`lib/domain/pack.dart`). "500 g", "1.5 kg",
  "1,000 ml", "6 x 200 ml", "200ml x 6", "10 N", "10 pcs" are read into an integer number of
  thousandths of a gram / millilitre / centimetre / piece and written back in standard units
  (g, kg, ml, L, m, N). An unclear pack is left unread, not guessed. Unit price per
  kg / L / m / piece, or per 100 g / 100 ml, from integer paise or centavos, rounded half up.
- **Compliance gaps per item** (`lib/domain/catalog.dart`): what the catalog still lacks
  for the selected market (table below), and a price above the MRP flagged as a breach.
  The home screen filters to *Needs attention*.
- **Nothing saved until Save.** The form shows where its values came from (your list, the
  dictionary, or a new barcode). In India a dictionary MRP pre-fills the price; in the
  Philippines no price is suggested.
- **Two exports** (`lib/domain/export.dart`): a price list as text, grouped by category
  with unit prices, for a chat (unpriced items are counted, not shown); and a catalog CSV
  — barcode, symbol, name, brand, category, net quantity, net unit, price, MRP, SRP, unit
  price, maker, country of origin, complete yes/no, gaps. Prices are plain decimals; cells
  starting with `= + - @` are prefixed so a spreadsheet does not run them.
- **Offline, private, no account.** No sign-up, no server, no analytics, no online barcode
  lookup; the app's own code makes no network calls (a test enforces this).

## Who it's for

Kirana shop owners in India and sari-sari store and small grocery owners in the
Philippines who want a digital catalog for ordering, ONDC or a storefront, but have
hundreds of SKUs.

## The rules it implements

| Rule | Where | What the app does |
| --- | --- | --- |
| Legal Metrology Act, 2009 and Legal Metrology (Packaged Commodities) Rules, 2011 (India) | `domain/catalog.dart` `gapsFor` | Captures the declarations a pre-packed commodity carries and a listing is expected to show — common or generic name, net quantity in standard units, MRP (retail sale price inclusive of all taxes), manufacturer / packer / importer name and address, country of origin — and flags any that are missing |
| Selling above MRP (India) | `domain/catalog.dart` | A selling price above the MRP is a breach, shown in red on the list, the form and the CSV |
| Consumer Act of the Philippines, RA 7394 — price tags | `domain/catalog.dart` | Product, net content and price (pesos with centavos) captured and checked |
| DTI suggested retail prices (Philippines) | `domain/catalog.dart` | Optional SRP per item, typed from the current DTI bulletin; a price above it is flagged. No SRP values ship with the app |
| GS1 General Specifications — GTIN, mod-10 check digit, UPC-E zero suppression, restricted-circulation prefixes | `domain/gtin.dart` | Validation, normalisation to a 14-digit key, prefix classes |
| Standard units of net quantity | `domain/pack.dart` | g, kg, mg, ml, L, cm, m, N (number); multipacks keep count and total |
| Unit-price basis | `domain/pack.dart`, Settings | Per kg / L or per 100 g / 100 ml — **a setting; check current rules** for what your market requires |

No section numbers are quoted: the app checks that the fields are present, not the
precise wording of each rule.

## Install and run

Flutter 3.44 or newer with Dart 3.12.

```sh
flutter pub get
flutter run                 # on a connected phone or emulator

flutter test                # barcodes, packs, unit price, gaps, import, export, store, UI flow
flutter analyze
dart format --output=none --set-exit-if-changed .

flutter build apk --release # Android
flutter build ios --release # iOS, on a Mac with Xcode
```

The app asks for the camera the first time the scan screen opens. Refuse it, or run on a
device with no camera, and the text field still takes typed or USB-scanned barcodes.

### Data

Two JSON documents on the device via `shared_preferences`: `scancat.shop.v1` (settings and
catalog) and `scancat.dictionary.v1` (the barcode dictionary). A corrupt document opens
empty and the unreadable text is kept under a side key instead of being overwritten.

### Code layout

```
lib/
  domain/   pure Dart: gtin, pack, money, catalog + gaps, dictionary + CSV import,
            item form, export (unit-tested)
  data/     the JSON store on the phone, and the store the screens talk to
  ui/       catalog, scan, item form, dictionary, export, settings
test/       unit tests per domain file, a store test, widget tests of the scan flow,
            and the explainer site's worked example
docs/       the explainer site published with GitHub Pages
```

`lib/domain/` imports no Flutter and no plugins — a test enforces it.

### Dependencies, and why each one is here

| Dependency | Why |
| --- | --- |
| `mobile_scanner` | Camera barcode reading (EAN-13, EAN-8, UPC-A, UPC-E). On Android it uses Google ML Kit barcode scanning; on iOS, Apple's Vision framework. |
| `shared_preferences` | The smallest well-known local store on both platforms. |
| `share_plus` | Opens the system share sheet to hand the price list or CSV to the owner's own apps. |
| `flutter_lints` | Lint rules, development only. |

## Scope and accuracy — what it does NOT do

- **No product database ships with it, and there is no online lookup.** The dictionary
  starts empty. It fills from what you save and what you paste in. Shipping barcode → name
  data for real products would mean either a large licensed database or guessing; neither
  is done. Barcodes in the tests and docs are illustrative numbers with valid check digits.
- **It does not read the label.** It cannot check that the MRP, net quantity or maker you
  typed match the pack; it checks the catalog has them.
- **Gaps are not legal advice.** Which declarations apply depends on the commodity (some
  are exempt, some need more, e.g. dates or batch numbers, which this catalog does not
  hold). The Philippine checks cover the price-tag basics only; the app ships no SRP
  values. Check current rules.
- **No ONDC API format.** The CSV carries the fields a seller app or storefront needs; it
  does not produce ONDC's catalog JSON directly.
- **No variable-weight decoding.** In-store codes (prefix 20–29) that embed a price or
  weight are recognised and flagged as shop-internal, not decoded.
- **Dictionary import is paste-only** (no file picker), capped at 50,000 rows per paste;
  the whole dictionary is one key-value document, which suits thousands of products, not
  millions.
- **No stock, billing, GST/VAT, multi-phone sync or automatic backup.** The CSV export is
  the backup.
- **Third-party scanner library.** The app's own code makes no network calls and requests
  no internet permission, but the Android ML Kit library bundled by `mobile_scanner` may add
  entries to the merged Android manifest and is governed by Google's ML Kit terms. If that
  matters, check the merged manifest of your build, or use the USB-scanner / typed path.
- **Design choices made without a user to ask:** an 8-digit number valid as both EAN-8
  and UPC-E is read as EAN-8 unless the camera reports UPC-E; the Indian price pre-fills
  at the MRP from the dictionary; an import never overwrites an item you saved; unpriced
  items are left off the shared price list; Philippine prices always show centavos; the
  default unit-price basis is per kg / L.
- **English-only interface.**
- **Verified by:** `flutter analyze`, `flutter test` (unit, store and widget tests), and
  driving a web build of the screens in headless Chromium (scan → refuse bad check digit →
  new item → save → list) with zero console errors. Not yet run on a physical phone camera.

MIT licensed. Part of [Open MSME](https://sreenivas-sadhu-prabhakara.github.io/openmsme/).
