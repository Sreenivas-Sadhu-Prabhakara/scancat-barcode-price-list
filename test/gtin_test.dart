import 'package:flutter_test/flutter_test.dart';
import 'package:scancat/domain/gtin.dart';

Gtin read(String s, {GtinKind? hint}) {
  final r = readBarcode(s, hint: hint);
  expect(r.ok, isTrue, reason: '$s: ${r.problem}');
  return r.gtin!;
}

void main() {
  group('GS1 check digit', () {
    test('matches published examples', () {
      expect(gs1CheckDigit('400638133393'), 1); // EAN-13 4006381333931
      expect(gs1CheckDigit('03600029145'), 2); // UPC-A 036000291452
      expect(gs1CheckDigit('9638507'), 4); // EAN-8 96385074
      expect(gs1CheckDigit('978030640615'), 7); // ISBN-13 9780306406157
    });
  });

  group('readBarcode', () {
    test('reads each symbol to the same 14-digit key form', () {
      final ean13 = read('4006381333931');
      expect(ean13.kind, GtinKind.ean13);
      expect(ean13.key, '04006381333931');
      expect(ean13.display, '4006381333931');

      final upcA = read('036000291452');
      expect(upcA.kind, GtinKind.upcA);
      expect(upcA.key, '00036000291452');
      expect(upcA.display, '036000291452');

      final ean8 = read('96385074');
      expect(ean8.kind, GtinKind.ean8);
      expect(ean8.key, '00000096385074');
      expect(ean8.display, '96385074');

      final g14 = read('10012345678902');
      expect(g14.kind, GtinKind.gtin14);
      expect(g14.display, '10012345678902');
    });

    test('a UPC-A and its EAN-13 form are one product', () {
      expect(read('036000291452'), read('0036000291452'));
    });

    test('UPC-E expands to its UPC-A and matches it', () {
      expect(expandUpcE('01234565'), '012345000065');
      expect(expandUpcE('06543217'), '065100004327');
      final e = read('06543217');
      expect(e.kind, GtinKind.upcE);
      expect(e, read('065100004327'));
      expect(e.display, '065100004327');
    });

    test('all four UPC-E expansion patterns', () {
      // last digit 0-2, 3, 4, 5-9
      for (final (body, upcA) in [
        ('0123450', '01200000345'),
        ('0123453', '01230000045'),
        ('0123454', '01234000005'),
        ('0123457', '01234500007'),
      ]) {
        final check = gs1CheckDigit(upcA);
        expect(expandUpcE('$body$check'), '$upcA$check', reason: body);
      }
    });

    test('8 digits valid as both EAN-8 and UPC-E: EAN-8 unless the '
        'scanner says UPC-E', () {
      expect(read('01234565').kind, GtinKind.ean8);
      final e = read('01234565', hint: GtinKind.upcE);
      expect(e.kind, GtinKind.upcE);
      expect(e.key, '00012345000065');
    });

    test('ignores spaces and hyphens', () {
      expect(read(' 4006381 333931 ').key, '04006381333931');
      expect(read('9638-5074').display, '96385074');
    });

    test('refuses a wrong check digit, letters, and odd lengths', () {
      expect(readBarcode('4006381333932').ok, isFalse);
      expect(
        readBarcode('4006381333932').problem,
        contains('does not check out'),
      );
      expect(readBarcode('96385075').ok, isFalse);
      expect(readBarcode('ABC123').problem, contains('digits only'));
      expect(readBarcode('').problem, contains('Scan or type'));
      expect(readBarcode('12345').problem, contains('5 digits'));
      expect(readBarcode('123456789012345').ok, isFalse);
    });
  });

  group('prefix', () {
    test('names the GS1 India and GS1 Philippines ranges', () {
      expect(read('8901000000026').issuer, contains('GS1 India'));
      expect(read('4801000000016').issuer, contains('GS1 Philippines'));
      expect(read('89012345').issuer, contains('GS1 India'));
      expect(read('48012348').issuer, contains('GS1 Philippines'));
      expect(read('036000291452').issuer, contains('GS1 US'));
      expect(read('4006381333931').issuer, contains('another GS1'));
    });

    test('in-store, book, and coupon numbers are told apart', () {
      expect(read('2000000001234').prefixClass, PrefixClass.restricted);
      expect(read('21234569').prefixClass, PrefixClass.restricted);
      expect(read('01234565').prefixClass, PrefixClass.restricted);
      expect(read('9780306406157').prefixClass, PrefixClass.publication);
      expect(read('9780306406157').issuer, contains('ISBN'));
      expect(read('8901000000026').prefixClass, PrefixClass.trade);
      // UPC number system 2 is a store's own weighed-item code.
      final ns2 = '20012345678${gs1CheckDigit('20012345678')}';
      expect(read(ns2).prefixClass, PrefixClass.restricted);
    });
  });

  test('gtinFromStored accepts only a checking 14-digit key', () {
    expect(gtinFromStored('04006381333931', 'ean13')?.kind, GtinKind.ean13);
    expect(gtinFromStored('04006381333932', 'ean13'), isNull);
    expect(gtinFromStored('4006381333931', 'ean13'), isNull);
    expect(gtinFromStored('04006381333931', 'nonsense')?.kind, GtinKind.ean13);
  });
}
