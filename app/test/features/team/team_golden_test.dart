@Tags(['golden'])
library;

import 'package:app/app/app.dart';
import 'package:app/core/session/session_controller.dart';
import 'package:app/design_system/design_system.dart';
import 'package:app/domain/models/enums.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../app/app_driver.dart';
import '../../domain/squad_builder.dart';
import 'fake_squads.dart';

void main() {
  for (final scale in [1.0, 2.0]) {
    final size = '${scale.toInt()}x';
    Future<void> check(String name) => expectLater(
      find.byType(App),
      matchesGoldenFile('goldens/${name}_$size.png'),
    );

    testWidgets('team at $size', (tester) async {
      final team = buildTeam(edit: {3: (p) => p.copyWith(locksAt: past)});
      final app = AppDriver(tester)
        ..squads = FakeSquads(
          team: team.copyWith(
            info: {
              ...team.info,
              8: infoFor(8, availability: Availability.injured),
            },
          ),
        );
      await app.start(
        status: SessionStatus.ready,
        height: 820,
        textScale: scale,
      );
      await check('team');
      await app.tap('Osei');
      await check('actions');
      await app.tap('Swap');
      await check('swap');
      await app.tap('Cancel');
      await app.tap('Show as list');
      await check('list');
      await app.tap('Show pitch');
      await app.tap('Edit squad');
      for (final name in ['Moberg', 'Marchal']) {
        await app.tap(name);
        await app.tap('Remove');
      }
      await tester.drag(find.byType(Pitch), const Offset(0, 600));
      await tester.pumpAndSettle();
      await check('edit');
    });
  }
}
