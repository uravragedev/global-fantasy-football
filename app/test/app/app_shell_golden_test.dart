@Tags(['golden'])
library;

import 'package:app/app/app.dart';
import 'package:app/core/session/session_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_driver.dart';

void main() {
  for (final scale in [1.0, 2.0]) {
    final name = '${scale.toInt()}x';
    testWidgets('tabs at $name', (tester) async {
      final app = AppDriver(tester);
      await app.start(
        status: SessionStatus.ready,
        height: 640,
        textScale: scale,
      );
      await app.openTab('Market');
      await expectLater(
        find.byType(App),
        matchesGoldenFile('goldens/tabs_$name.png'),
      );
    });
  }
}
