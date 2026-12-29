import 'package:app/core/app_failure.dart';
import 'package:app/core/session/session_controller.dart';
import 'package:app/domain/rules/rivalry.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../app/app_driver.dart';
import 'fake_leagues.dart';

void main() {
  Future<AppDriver> open(
    WidgetTester tester, {
    String link = '/leagues',
    void Function(FakeLeagues leagues)? prepare,
  }) async {
    final app = AppDriver(tester);
    prepare?.call(app.leagues);
    await app.start(link: link, status: SessionStatus.ready, height: 1400);
    return app;
  }

  group('Leagues tab', () {
    testWidgets('creates a league', (tester) async {
      final app = await open(tester);
      await app.tap('Create or join a league');
      await app.enter('League name', '  FC ');
      await app.tap('Create a league');
      // The heading has the same text, so tap the button itself.
      await tester.tap(find.text('Create a league').last);
      await tester.pumpAndSettle();
      expect(
        find.text('A league name has 3 to 40 characters.'),
        findsOneWidget,
      );
      expect(app.leagues.calls, isNot(contains(startsWith('create'))));
      await app.enter('League name', ' Mates ');
      await tester.tap(find.text('Create a league').last);
      await tester.pumpAndSettle();
      expect(app.leagues.calls, contains('create Mates'));
      expect(app.location, '/leagues/5');
    });

    testWidgets('joins with a code and explains a wrong one', (tester) async {
      final app = await open(tester);
      await app.tap('Create or join a league');
      await app.enter('Invite code', ' legends1 ');
      app.leagues.failNext = 'LEAGUE_NOT_FOUND';
      await app.tap('Join');
      expect(find.textContaining('could not find that league'), findsOneWidget);
      await app.tap('Join');
      expect(
        app.leagues.calls.where((c) => c == 'join legends1'),
        hasLength(2),
      );
      expect(app.location, '/leagues/1');
    });

    testWidgets('one failed part leaves the others', (tester) async {
      final app = await open(
        tester,
        // The theme is asked for first, so it gets the failure.
        prepare: (leagues) => leagues.failNext = FailureCodes.offline,
      );
      expect(find.textContaining('could not reach'), findsOneWidget);
      expect(find.text('Lagos Legends'), findsOneWidget);
      expect(find.textContaining('Your score counts'), findsOneWidget);
      await app.tap('Try again');
      expect(find.text('Under-21s only'), findsOneWidget);
      expect(find.textContaining('could not reach'), findsNothing);
    });
  });

  group('Theme week', () {
    testWidgets('shows who fits, and joins once', (tester) async {
      final app = await open(tester);
      expect(find.textContaining('2 starters fit'), findsOneWidget);
      expect(find.text('Osei, Falk'), findsOneWidget);
      expect(find.text('1 more is on your bench.'), findsOneWidget);
      app.leagues.failNext = 'THEME_CLOSED';
      await app.tap('Join');
      expect(find.textContaining('has already started'), findsOneWidget);
      await app.tap('Join');
      expect(find.text('You are in. Good luck!'), findsOneWidget);
      expect(find.text('Join'), findsNothing);
    });

    testWidgets('shows the score', (tester) async {
      await open(
        tester,
        prepare: (leagues) => leagues.theme = themeWith(
          leagues.theme!,
          hasJoined: true,
          points: 21.5,
          rank: 4,
        ),
      );
      expect(find.text('21.5 pts, rank 4'), findsOneWidget);
    });

    testWidgets('is not there without a theme', (tester) async {
      await open(tester, prepare: (leagues) => leagues.theme = null);
      expect(find.text('Theme week'), findsNothing);
    });
  });

  testWidgets('invites friends when there is no league yet', (tester) async {
    await open(tester, prepare: (leagues) => leagues.mine = []);
    expect(find.textContaining('better with rivals'), findsOneWidget);
  });

  group('League', () {
    testWidgets('shows awards, shared ones too, and the cabinet', (
      tester,
    ) async {
      await open(tester, link: '/leagues/1');
      expect(find.text('Gameweek 11 awards'), findsOneWidget);
      expect(find.text('ada_1 with Ivo Franken'), findsOneWidget);
      expect(find.text('tunde with Luis Restrepo'), findsOneWidget);
      expect(find.text('amara with Femi Bello'), findsOneWidget);
      expect(find.text('18.5'), findsOneWidget);
      expect(find.text('Best captain × 2'), findsOneWidget);
    });

    testWidgets('can be started by its owner', (tester) async {
      final app = await open(
        tester,
        link: '/leagues/1',
        prepare: (leagues) => leagues.detail = lobbyDetail(isOwner: true),
      );
      expect(find.text('LEGENDS1'), findsOneWidget);
      app.leagues.failNext = 'NOT_ENOUGH_MEMBERS';
      await app.tap('Start league');
      expect(find.textContaining('at least 2 members'), findsOneWidget);
      await app.tap('Start league');
      expect(find.text('LEGENDS1'), findsNothing);
      expect(find.text('Table'), findsOneWidget);
    });

    testWidgets('makes members wait', (tester) async {
      await open(
        tester,
        link: '/leagues/1',
        prepare: (leagues) => leagues.detail = lobbyDetail(isOwner: false),
      );
      expect(find.text('Start league'), findsNothing);
      expect(find.textContaining('when its owner is ready'), findsOneWidget);
    });
  });

  group('Rivalry', () {
    testWidgets('opens from a friend in the table', (tester) async {
      final app = await open(tester, link: '/leagues/1');
      await app.tap('ada_1'); // the user himself
      expect(app.location, '/leagues/1');
      await app.tap('tunde');
      expect(app.leagues.calls.last, 'fetchRivalry user-2');
      expect(find.text('2 – 1'), findsOneWidget);
      expect(find.text('1 draw'), findsOneWidget);
      expect(find.text('You have won 2 in a row.'), findsOneWidget);
      expect(
        find.text('Biggest win: 61.2 – 30.5 in gameweek 7'),
        findsOneWidget,
      );
      await app.pressBack();
      expect(app.location, '/leagues/1');
    });

    testWidgets('says when there is no match yet', (tester) async {
      await open(
        tester,
        link: '/leagues/1/rivalry/user-2',
        prepare: (leagues) => leagues.weeks = <RivalryWeek>[],
      );
      expect(find.textContaining('not finished a match'), findsOneWidget);
    });
  });

  group('Country week', () {
    testWidgets('shows the newest result, the matches and the table', (
      tester,
    ) async {
      final app = await open(tester);
      expect(
        find.text('International break, Aug 9 to Aug 17'),
        findsOneWidget,
      );
      expect(find.text('45.1 – 48.2'), findsOneWidget);
      expect(find.text('Match 1 of 2'), findsOneWidget);
      await app.tap('Your score counts for Nigeria.');
      expect(app.location, '/leagues/country');
      // The second result is still secret. Only its time is known.
      expect(find.text('Nigeria v Rest of the world'), findsOneWidget);
      expect(find.textContaining('Tue, Aug 17'), findsOneWidget);
      expect(find.text('Scores from gameweek 10'), findsOneWidget);
      expect(find.text('5 won, 1 drawn, 3 lost'), findsOneWidget);
    });

    testWidgets('announces the next break', (tester) async {
      await open(
        tester,
        prepare: (leagues) => leagues.country = countrySeason(
          startsOn: DateTime.utc(2027, 9, 20),
          matches: [],
        ),
      );
      expect(
        find.text('International break, Sep 20 to Sep 28'),
        findsOneWidget,
      );
      expect(
        find.textContaining('scores in the 2 gameweeks before the break'),
        findsOneWidget,
      );
    });

    testWidgets('says when there are no more breaks', (tester) async {
      await open(
        tester,
        prepare: (leagues) => leagues.country = countrySeason(
          hasBreaks: false,
          matches: [],
        ),
      );
      expect(find.textContaining('no more international'), findsOneWidget);
    });

    testWidgets('changes the country once a season', (tester) async {
      final app = await open(tester, link: '/leagues/country');
      Future<void> change() async {
        await app.tap('Change country');
        await app.enter('Search countries', 'ghana');
        // The screen under the sheet can show the same name.
        await tester.tap(find.text('Ghana').last);
        await tester.pumpAndSettle();
      }

      await change();
      expect(app.leagues.calls, contains('changeCountry GH'));
      expect(find.text('Ghana'), findsOneWidget);
      app.leagues.failNext = 'COUNTRY_LOCKED';
      await change();
      expect(find.textContaining('already changed'), findsOneWidget);
    });

    testWidgets('asks for a country, or explains why nothing counts', (
      tester,
    ) async {
      await open(
        tester,
        prepare: (leagues) =>
            leagues.country = countrySeason(myCountry: null, matches: []),
      );
      expect(find.text('Choose your country to join in.'), findsOneWidget);
      await open(
        tester,
        prepare: (leagues) => leagues.country = countrySeason(matches: []),
      );
      expect(find.textContaining('do not count in this break'), findsOneWidget);
    });

    testWidgets('shows a country that plays the average', (tester) async {
      await open(
        tester,
        prepare: (leagues) => leagues.country = countrySeason(
          matches: [
            countryMatch(
              1,
              kicksOffAt: DateTime.utc(2027, 8, 15, 18),
              home: 'NG',
              away: null,
            ),
          ],
        ),
      );
      expect(find.text('Average of all countries'), findsOneWidget);
      expect(find.text('v'), findsOneWidget);
      expect(find.textContaining('Result: Sun, Aug 15'), findsOneWidget);
    });
  });
}
