import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// lib/rf/ must stay plain Dart (PLAN 6.2): only dart: libraries and files in lib/rf/.
void main() {
  test('lib/rf imports neither Flutter nor any package', () {
    final files = Directory('lib/rf')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .toList();
    expect(files, isNotEmpty);
    final directive = RegExp(r'''^\s*(import|export)\s+['"]([^'"]+)['"]''', multiLine: true);
    for (final file in files) {
      for (final match in directive.allMatches(file.readAsStringSync())) {
        final uri = match.group(2)!;
        expect(
          uri.startsWith('dart:') && uri != 'dart:ui' || !uri.contains(':'),
          isTrue,
          reason: '${file.path} imports $uri',
        );
      }
    }
  });
}
