import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('lib/domain does not import Flutter', () {
    final offenders = Directory('lib/domain')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .where((f) => f.readAsStringSync().contains('package:flutter'))
        .map((f) => f.path);
    expect(offenders, isEmpty);
  });
}
