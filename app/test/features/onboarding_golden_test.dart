@Tags(['golden'])
library;

import 'package:app/app/app.dart';
import 'package:app/core/session/session_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import '../app/app_driver.dart';

void main() {
  for (final scale in [1.0, 2.0]) {
    final size = '${scale.toInt()}x';
    Future<void> check(String name) => expectLater(
      find.byType(App),
      matchesGoldenFile('goldens/${name}_$size.png'),
    );

    testWidgets('sign-up at $size', (tester) async {
      final app = AppDriver(tester);
      await app.start(link: '/join/ABCD1234', textScale: scale);
      await check('welcome');
      await app.tap('Start');
      await app.enter('Email', 'ada@example.com');
      await app.tap('Send code');
      await check('sign_in');
      await app.tap('I am 16 or older');
      await app.tap('Send code');
      await check('code');
    });

    testWidgets('profile at $size', (tester) async {
      final app = AppDriver(tester);
      await app.start(status: SessionStatus.needsProfile, textScale: scale);
      await check('profile');
      await app.tap('Country (optional)');
      await check('countries');
    });
  }
}
