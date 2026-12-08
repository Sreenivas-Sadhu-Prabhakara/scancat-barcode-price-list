import 'package:flutter_test/flutter_test.dart';
import 'package:scancat/domain/money.dart';

void main() {
  test('parsePrice reads the shapes a shopkeeper types', () {
    expect(parsePrice('45'), 4500);
    expect(parsePrice('45.5'), 4550);
    expect(parsePrice('45.05'), 4505);
    expect(parsePrice('1,200'), 120000);
    expect(parsePrice('₹ 45'), 4500);
    expect(parsePrice('Rs.45'), 4500);
    expect(parsePrice('₱45.75'), 4575);
    expect(parsePrice('P45'), 4500);
    expect(parsePrice('45/-'), 4500);
    expect(parsePrice('0'), 0);
  });

  test('parsePrice refuses rather than rounds', () {
    expect(parsePrice('45.555'), isNull);
    expect(parsePrice('-5'), isNull);
    expect(parsePrice('4.5.0'), isNull);
    expect(parsePrice('abc'), isNull);
    expect(parsePrice(''), isNull);
    expect(parsePrice('10000001'), isNull); // over the cap
    expect(parsePrice('10000000'), maxPriceMinor);
  });

  test('formatMoney groups per currency', () {
    expect(formatMoney(12345600, Currency.inr), '₹1,23,456');
    expect(formatMoney(12345650, Currency.inr), '₹1,23,456.50');
    expect(formatMoney(12345600, Currency.php), '₱123,456');
    expect(formatMoney(4500, Currency.php, alwaysCents: true), '₱45.00');
    expect(formatMoney(-500, Currency.inr), '-₹5');
  });

  test('round trips through the edit field and the CSV', () {
    expect(minorToInputString(4500), '45');
    expect(minorToInputString(4505), '45.05');
    expect(minorToDecimalString(4500), '45.00');
    expect(minorToDecimalString(5), '0.05');
    for (final v in [0, 5, 99, 100, 4505, 123456789]) {
      expect(parsePrice(minorToInputString(v)), v);
      expect(parsePrice(minorToDecimalString(v)), v);
    }
  });

  test('divRoundHalfUp', () {
    expect(divRoundHalfUp(5, 2), 3);
    expect(divRoundHalfUp(4, 3), 1);
    expect(divRoundHalfUp(5, 3), 2);
    expect(divRoundHalfUp(0, 7), 0);
  });
}
