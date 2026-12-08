import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:scancat/domain/dictionary.dart';

import 'fixtures.dart';

void main() {
  group('parseDelimited', () {
    test('comma CSV with RFC 4180 quotes', () {
      final rows = parseDelimited(
        'barcode,name\n'
        '1,"Oil, refined"\n'
        '2,"He said ""hi"""\n'
        '3,"two\nlines"\n',
      );
      expect(rows, [
        ['barcode', 'name'],
        ['1', 'Oil, refined'],
        ['2', 'He said "hi"'],
        ['3', 'two\nlines'],
      ]);
    });

    test('tab, semicolon, CRLF, BOM, blank lines', () {
      expect(parseDelimited('code\tproduct_name\r\n1\tA, B\r\n\r\n'), [
        ['code', 'product_name'],
        ['1', 'A, B'],
      ]);
      expect(parseDelimited('﻿ean;name;mrp\n1;Rice;45,50'), [
        ['ean', 'name', 'mrp'],
        ['1', 'Rice', '45,50'],
      ]);
      expect(parseDelimited(''), isEmpty);
    });
  });

  group('import', () {
    test('header aliases, every optional column, and the report', () {
      final (dict, report) = Dictionary.empty.importText(
        'EAN,Product Name,Brands,Quantity,Category,MRP,Manufacturer,'
        'Country of Origin,ignored\n'
        '$oilCode,Sunflower oil,Surya,1 L,Oil & ghee,190,"Surya Foods, Pune",'
        'India,x\n'
        '$riceCode,Sona Masoori rice,,5 kg,,325.50,,,\n',
      );
      expect(report.added, 2);
      expect(report.skipped, 0);
      expect(dict.length, 2);
      final oil = dict.lookup(gtin(oilCode))!;
      expect(oil.name, 'Sunflower oil');
      expect(oil.brand, 'Surya');
      expect(oil.pack, '1 L');
      expect(oil.category, 'Oil & ghee');
      expect(oil.mrpMinor, 19000);
      expect(oil.maker, 'Surya Foods, Pune');
      expect(oil.origin, 'India');
      expect(oil.source, EntrySource.imported);
      expect(dict.lookup(gtin(riceCode))!.mrpMinor, 32550);
    });

    test('UPC-A and EAN-13 forms of one product meet in one entry', () {
      final (dict, report) = Dictionary.empty.importText(
        'code,name\n036000291452,First\n0036000291452,Second\n',
      );
      expect(dict.length, 1);
      expect(report.added, 1);
      expect(report.updated, 1);
      expect(dict.lookup(gtin('036000291452'))!.name, 'Second');
    });

    test('bad rows are skipped with a reason; good rows still land', () {
      final (dict, report) = Dictionary.empty.importText(
        'barcode,name\n'
        '$oilCode,Oil\n'
        '8901000000027,Bad check\n'
        '8.90100E+12,Spreadsheet ate it\n'
        ',No code\n'
        '$riceCode,\n'
        ',\n',
      );
      expect(dict.length, 1);
      expect(report.added, 1);
      expect(report.skipped, 4);
      expect(report.problems[0], startsWith('Row 3: "8901000000027"'));
      expect(report.problems[1], contains('turned into a number'));
      expect(report.problems[2], 'Row 5: no barcode');
      expect(report.problems[3], 'Row 6: no product name');
      expect(report.summary, '1 added · 0 updated · 4 skipped');
    });

    test('an import never overwrites a name you gave', () {
      final own = Dictionary.empty.learn(item(oilCode, name: 'My oil'));
      final (dict, report) = own.importText(
        'barcode,name\n$oilCode,Their oil\n$riceCode,Rice\n',
      );
      expect(dict.lookup(gtin(oilCode))!.name, 'My oil');
      expect(dict.lookup(gtin(oilCode))!.source, EntrySource.own);
      expect(report.keptOwn, 1);
      expect(report.added, 1);
      expect(dict.ownCount, 1);
      expect(dict.importedCount, 1);
      expect(dict.withoutImported().length, 1);
    });

    test('no usable header is an error, not a silent no-op', () {
      expect(
        () => Dictionary.empty.importText('8901000000026,Oil\n'),
        throwsA(isA<ImportFormatException>()),
      );
      expect(
        () => Dictionary.empty.importText('  '),
        throwsA(isA<ImportFormatException>()),
      );
    });

    test('problem list is capped but the count is not', () {
      final rows = StringBuffer('barcode,name\n');
      for (var i = 0; i < 40; i++) {
        rows.writeln('123,x');
      }
      final (_, report) = Dictionary.empty.importText(rows.toString());
      expect(report.skipped, 40);
      expect(report.problems.length, ImportReport.maxProblems);
    });
  });

  test('learn replaces what was known, imported or not', () {
    final (imported, _) = Dictionary.empty.importText(
      'barcode,name,mrp\n$oilCode,Oil,100\n',
    );
    final learned = imported.learn(item(oilCode));
    final e = learned.lookup(gtin(oilCode))!;
    expect(e.source, EntrySource.own);
    expect(e.mrpMinor, 19000);
  });

  test('JSON round trip keeps the source', () {
    final (d, _) = Dictionary.empty
        .learn(item(oilCode))
        .importText('barcode,name,srp\n$sardinesCode,Sardines,25.75\n');
    final back = Dictionary.fromJson(jsonDecode(jsonEncode(d.toJson())));
    expect(back.length, 2);
    expect(back.ownCount, 1);
    expect(back.lookup(gtin(sardinesCode))!.srpMinor, 2575);
    expect(Dictionary.fromJson({'not': 'a list'}).length, 0);
  });
}
