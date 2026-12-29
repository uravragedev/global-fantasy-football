import 'dart:io';

import 'package:app/design_system/tokens.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

double contrast(Color a, Color b) {
  final x = a.computeLuminance();
  final y = b.computeLuminance();
  final (light, dark) = x > y ? (x, y) : (y, x);
  return (light + 0.05) / (dark + 0.05);
}

void main() {
  const backgrounds = {
    'base': AppColors.base,
    'surface': AppColors.surface,
    'raised': AppColors.raised,
  };

  group('text reaches 4.5:1 on every background', () {
    const foregrounds = {
      'text': AppColors.text,
      'muted': AppColors.muted,
      'faint': AppColors.faint,
      'accent': AppColors.accent,
      'up': AppColors.up,
      'down': AppColors.down,
      'danger': AppColors.danger,
      'live': AppColors.live,
      'rare': AppColors.rarityRare,
      'epic': AppColors.rarityEpic,
      'legendary': AppColors.rarityLegendary,
    };
    for (final MapEntry(key: name, value: color) in foregrounds.entries) {
      for (final MapEntry(key: where, value: back) in backgrounds.entries) {
        test('$name on $where', () {
          expect(contrast(color, back), greaterThanOrEqualTo(4.5));
        });
      }
    }
  });

  test('control borders reach 3:1', () {
    for (final back in backgrounds.values) {
      expect(contrast(AppColors.line, back), greaterThanOrEqualTo(3));
    }
  });

  test('text on filled colours reaches 4.5:1', () {
    expect(contrast(AppColors.onAccent, AppColors.accent), greaterThan(4.5));
    expect(contrast(AppColors.text, AppColors.pitch), greaterThan(4.5));
    expect(contrast(AppColors.base, AppColors.danger), greaterThan(4.5));
    for (final step in AppColors.difficulty) {
      expect(contrast(AppColors.onDifficulty, step), greaterThan(4.5));
    }
  });

  test('raw hex colours appear only in the tokens file', () {
    final offenders = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .where((f) => !f.path.endsWith('tokens.dart'))
        .where((f) => f.readAsStringSync().contains(RegExp(r'Color\(0x')))
        .map((f) => f.path);
    expect(offenders, isEmpty);
  });
}
