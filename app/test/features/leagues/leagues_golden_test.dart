@Tags(['golden'])
library;

import 'package:app/app/app.dart';
import 'package:app/core/session/session_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../app/app_driver.dart';

void main() {
  for (final scale in [1.0, 2.0]) {
    final size = '${scale.toInt()}x';
    testWidgets('leagues at $size', (tester) async {
      final app = AppDriver(tester);
      app.coManagers.coManager = 'tunde';
      await app.start(
        status: SessionStatus.ready,
        height: scale == 1 ? 1100 : 1900,
        textScale: scale,
      );
      for (final (name, route) in [
        ('leagues', '/leagues'),
        ('league', '/leagues/1'),
        ('rivalry', '/leagues/1/rivalry/user-2'),
        ('country', '/leagues/country'),
        ('co_manager', '/profile/co-manager'),
      ]) {
        await app.go(route);
        await expectLater(
          find.byType(App),
          matchesGoldenFile('goldens/${name}_$size.png'),
        );
      }
    });
  }
}
