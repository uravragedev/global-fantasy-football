@Tags(['golden'])
library;

import 'package:app/features/gallery/gallery_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'pump.dart';

/// Update with the "Update goldens" step described in README.md.
void main() {
  for (final scale in [1.0, 2.0]) {
    final name = '${scale.toInt()}x';
    testWidgets('all pitch card states at $name', (tester) async {
      await tester.pumpComponent(
        const Center(child: PitchCardSamples()),
        textScale: scale,
        height: 340,
      );
      await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile('goldens/pitch_cards_$name.png'),
      );
    });

    testWidgets('gallery at $name', (tester) async {
      await tester.pumpComponent(
        const GalleryScreen(),
        textScale: scale,
        height: scale == 1 ? 2100 : 3400,
      );
      await expectLater(
        find.byType(GalleryScreen),
        matchesGoldenFile('goldens/gallery_$name.png'),
      );
    });
  }
}
