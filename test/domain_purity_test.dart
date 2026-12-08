import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// `lib/domain/` is the whole of the business logic and must stay runnable
/// without a device, so this test fails the build if a Flutter or plugin
/// import ever creeps into it.
void main() {
  final domain = Directory('lib/domain');

  test('no file in lib/domain imports Flutter or anything platform-bound', () {
    const banned = <String>[
      'package:flutter/',
      'dart:ui',
      'dart:io',
      'package:shared_preferences/',
      'package:share_plus/',
      'package:mobile_scanner/',
    ];
    final offences = <String>[];
    final files = domain.listSync().whereType<File>().where(
      (f) => f.path.endsWith('.dart'),
    );
    expect(files.length, greaterThanOrEqualTo(7));
    for (final file in files) {
      for (final line in file.readAsLinesSync()) {
        final t = line.trim();
        if (!t.startsWith('import ') && !t.startsWith('export ')) continue;
        for (final needle in banned) {
          if (t.contains(needle)) offences.add('${file.path}: $t');
        }
      }
    }
    expect(offences, isEmpty);
  });

  test('no file anywhere in lib makes a network call', () {
    const banned = <String>[
      'package:http/',
      'dart:html',
      'HttpClient',
      'Socket.connect',
      'WebSocket',
    ];
    final offences = <String>[];
    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final source = entity.readAsStringSync();
      for (final needle in banned) {
        if (source.contains(needle)) offences.add('${entity.path}: $needle');
      }
    }
    expect(offences, isEmpty);
  });
}
