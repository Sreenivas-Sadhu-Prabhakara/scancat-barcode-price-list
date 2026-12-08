import 'package:flutter_test/flutter_test.dart';
import 'package:scancat/domain/pack.dart';

void main() {
  group('parsePack', () {
    test('reads single packs in every common spelling', () {
      final cases = <String, String>{
        '500 g': '500 g',
        '500g': '500 g',
        '500 gm': '500 g',
        '500 GMS': '500 g',
        '1 kg': '1 kg',
        '1.5 kg': '1.5 kg',
        '1.255kg': '1.255 kg',
        '1000 g': '1 kg',
        '1,000 ml': '1 L',
        '1 L': '1 L',
        '1 ltr': '1 L',
        '2.25 litre': '2.25 L',
        '200 ml': '200 ml',
        '7.5 ml': '7.5 ml',
        '.5 L': '500 ml',
        '50 cl': '500 ml',
        '250 mg': '250 mg',
        '10 N': '10 N',
        '10 pcs': '10 N',
        '10s': '10 N',
        '1 piece': '1 N',
        '5 m': '5 m',
        '90 cm': '90 cm',
        '15 g.': '15 g',
      };
      cases.forEach((input, label) {
        expect(parsePack(input)?.label, label, reason: input);
      });
    });

    test('multipacks keep the pack count and total exactly', () {
      final a = parsePack('6 x 200 ml')!;
      expect(a.packs, 6);
      expect(a.milli, 1200000);
      expect(a.label, '6 x 200 ml (1.2 L)');
      expect(parsePack('200ml x 6'), a);
      expect(parsePack('6x200ml'), a);
      expect(parsePack('6 × 200 ml'), a);
      expect(parsePack('4 x 1.5 L')!.label, '4 x 1.5 L (6 L)');
    });

    test('dimension and exact amount', () {
      final q = parsePack('1.5 kg')!;
      expect(q.dimension, Dimension.mass);
      expect(q.milli, 1500000);
      expect(q.standard, ('1.5', 'kg'));
      expect(parsePack('200 ml')!.standard, ('200', 'ml'));
      expect(parsePack('10 N')!.dimension, Dimension.count);
    });

    test('anything unclear is null, not guessed', () {
      for (final bad in [
        '',
        'big',
        '500',
        '500 bags',
        '0 g',
        '1.2345678 kg',
        '0.0001 g', // finer than a milligram
        '20000 kg', // over the cap
        '1 kg 200 g',
        'approx 1 kg',
      ]) {
        expect(parsePack(bad), isNull, reason: bad);
      }
    });
  });

  group('unit price', () {
    test('per kg / L and per 100 g / ml, rounded half up', () {
      final rice = parsePack('5 kg')!;
      expect(
        unitPriceOf(32500, rice, UnitPriceBasis.perStandardUnit).minor,
        6500,
      );
      expect(unitPriceOf(32500, rice, UnitPriceBasis.per100).minor, 650);

      final biscuits = parsePack('75 g')!;
      // ₹10 / 75 g = ₹133.333…/kg → ₹133.33; ₹13.333…/100 g → ₹13.33
      expect(
        unitPriceOf(1000, biscuits, UnitPriceBasis.perStandardUnit).minor,
        13333,
      );
      expect(unitPriceOf(1000, biscuits, UnitPriceBasis.per100).minor, 1333);

      final oil = parsePack('1 L')!;
      final up = unitPriceOf(18500, oil, UnitPriceBasis.perStandardUnit);
      expect(up.per, 'L');
      expect(up.minor, 18500);

      // ₱8 for 3 pieces = ₱2.666… → ₱2.67
      final eggs = parsePack('3 pcs')!;
      final e = unitPriceOf(800, eggs, UnitPriceBasis.per100);
      expect(e.per, 'N');
      expect(e.minor, 267);
    });

    test('half a paisa rounds up', () {
      // ₹1.25 for 500 g → 250 paise/kg exactly; ₹0.01 for 2 kg → 0.5 → 1
      expect(
        unitPriceOf(
          1,
          parsePack('2 kg')!,
          UnitPriceBasis.perStandardUnit,
        ).minor,
        1,
      );
      expect(
        unitPriceOf(
          1,
          parsePack('3 kg')!,
          UnitPriceBasis.perStandardUnit,
        ).minor,
        0,
      );
    });

    test('the largest price on the largest pack does not overflow', () {
      final big = unitPriceOf(
        1000000000,
        parsePack('1 mg')!,
        UnitPriceBasis.perStandardUnit,
      );
      expect(big.minor, 1000000000 * 1000000);
    });
  });
}
