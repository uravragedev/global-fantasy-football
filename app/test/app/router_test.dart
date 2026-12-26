import 'package:app/core/session/session_controller.dart';
import 'package:app/features/gallery/gallery_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'app_driver.dart';

void main() {
  const ready = SessionStatus.ready;

  group('sign-up', () {
    testWidgets('leads from welcome to the team', (tester) async {
      final app = AppDriver(tester);
      await app.start();
      expect(app.location, '/welcome');
      await app.tap('Start');
      expect(app.location, '/sign-in');
      await app.tap('Continue with a test account');
      expect(app.location, '/squad/new');
      await app.tap('Use a test squad');
      expect(app.location, '/team');
    });

    testWidgets('remembers an invite from a cold start', (tester) async {
      final app = AppDriver(tester);
      await app.start(link: '/join/ABCD1234');
      expect(app.location, '/welcome?join=ABCD1234');
      expect(find.text('ABCD1234'), findsOneWidget);
      await app.tap('Start');
      // Going back and forward keeps it too.
      await app.pressBack();
      expect(app.location, '/welcome?join=ABCD1234');
      await app.tap('Start');
      await app.tap('Continue with a test account');
      await app.tap('Use a test squad');
      expect(app.location, '/join/ABCD1234');
      expect(find.text('ABCD1234'), findsOneWidget);
      await app.pressBack();
      expect(app.location, '/leagues');
      expect(app.hasLeftTheApp, isFalse);
    });

    testWidgets('a signed-in user opens an invite directly', (tester) async {
      final app = AppDriver(tester);
      await app.start(link: '/join/ABCD1234', status: ready);
      expect(app.location, '/join/ABCD1234');
    });

    testWidgets('a broken invite is explained', (tester) async {
      final app = AppDriver(tester);
      await app.start(link: '/join/ABC', status: ready);
      expect(find.textContaining('not valid'), findsOneWidget);
    });

    testWidgets('signing out closes everything', (tester) async {
      final app = AppDriver(tester);
      await app.start(status: ready);
      await app.openTab('Market');
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      expect(app.location, '/settings');
      await app.tap('Sign out');
      expect(app.location, '/welcome');
      expect(find.text('Settings'), findsNothing);
      await app.pressBack();
      expect(app.hasLeftTheApp, isTrue);
    });
  });

  group('tabs', () {
    testWidgets('keep their stack', (tester) async {
      final app = AppDriver(tester);
      await app.start(status: ready);
      await app.openTab('Leagues');
      await app.tap('League');
      await app.tap('Rival lineup');
      expect(app.location, '/leagues/1/rival/2');
      await app.openTab('Discover');
      expect(app.location, '/discover');
      await app.openTab('Leagues');
      expect(app.location, '/leagues/1/rival/2');
      // Tapping the open tab goes to its first screen.
      await app.openTab('Leagues');
      expect(app.location, '/leagues');
    });

    testWidgets('keep their scroll position', (tester) async {
      final app = AppDriver(tester);
      await app.start(status: ready, height: 300);
      await app.openTab('Market');
      double offset() => tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position
          .pixels;
      await tester.drag(find.byType(ListView), const Offset(0, -60));
      await tester.pumpAndSettle();
      final before = offset();
      expect(before, greaterThan(0));
      await app.openTab('Team');
      expect(offset(), 0);
      await app.openTab('Market');
      expect(offset(), before);
    });
  });

  group('Android back', () {
    testWidgets('leaves the app only from the first tab', (tester) async {
      final app = AppDriver(tester);
      await app.start(status: ready);
      await app.openTab('Market');
      await app.tap('Packs and cards');
      await app.pressBack();
      expect(app.location, '/market');
      await app.pressBack();
      expect(app.location, '/team');
      expect(app.hasLeftTheApp, isFalse);
      await app.pressBack();
      expect(app.hasLeftTheApp, isTrue);
    });

    testWidgets('returns to the tab under a player', (tester) async {
      final app = AppDriver(tester);
      await app.start(status: ready);
      await app.openTab('Market');
      await app.tap('Player profile');
      await app.tap('Compare players');
      expect(app.location, '/compare/1/2');
      await app.pressBack();
      expect(app.location, '/player/1');
      await app.pressBack();
      expect(app.location, '/market');
    });

    testWidgets('after opening a link leads into the app', (tester) async {
      final app = AppDriver(tester);
      await app.start(link: '/player/1', status: ready);
      await app.pressBack();
      expect(app.location, '/team');
      expect(app.hasLeftTheApp, isFalse);
    });
  });

  testWidgets('an unknown page offers a way back', (tester) async {
    final app = AppDriver(tester);
    await app.start(link: '/player/not-a-number', status: ready);
    await app.tap('Go to Team');
    expect(app.location, '/team');
  });

  testWidgets('staging has the component gallery', (tester) async {
    final app = AppDriver(tester);
    await app.start(link: '/gallery', status: ready);
    expect(find.byType(GalleryScreen), findsOneWidget);
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('every route fits 360 wide at ${scale}x', (tester) async {
      final app = AppDriver(tester);
      await app.start(status: ready, textScale: scale);
      for (final route in [
        '/team', '/team/edit', '/market', '/market/packs', '/market/review', //
        '/discover', '/watchlist', '/player/1', '/compare/1/2', '/leagues', //
        '/leagues/new', '/leagues/1', '/leagues/1/rival/2', '/leaderboards', //
        '/profile', '/profile/inventory', '/shop', '/settings', //
        '/join/ABCD1234',
      ]) {
        await app.go(route);
        expect(app.location, route);
        expect(tester.takeException(), isNull, reason: route);
        expect(find.text('Go to Team'), findsNothing, reason: route);
      }
    });
  }
}
