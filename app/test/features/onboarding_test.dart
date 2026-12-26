import 'package:app/core/app_failure.dart';
import 'package:app/core/session/session_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../app/app_driver.dart';
import '../core/fakes.dart';

void main() {
  group('sign-up', () {
    testWidgets('leads from welcome to the team', (tester) async {
      final app = AppDriver(tester);
      await app.start();
      expect(app.location, '/welcome');
      await app.tap('Start');
      await app.requestCode();
      expect(find.textContaining('ada@example.com'), findsOneWidget);
      await app.enter('Code', '123456');
      await app.tap('Confirm');
      expect(app.location, '/welcome/profile');
      expect(find.text('United States'), findsOneWidget);
      await app.enter('Username', 'ada_1');
      await app.tap('Continue');
      expect(app.location, '/squad/new');
      expect(app.accounts.calls, contains('createProfile ada_1 US'));
      await app.tap('Use a test squad');
      expect(app.location, '/team');
    });

    testWidgets('sends nothing without the 16+ box', (tester) async {
      final app = AppDriver(tester);
      await app.start(link: '/sign-in');
      await app.enter('Email', 'ada@example.com');
      await app.tap('Send code');
      expect(find.textContaining('16 or older to have'), findsOneWidget);
      expect(app.accounts.calls, isEmpty);
      expect(app.invites.code, isNull);
    });

    testWidgets('explains a wrong email', (tester) async {
      final app = AppDriver(tester);
      await app.start(link: '/sign-in');
      await app.requestCode(email: 'ada@');
      expect(find.textContaining('does not look like'), findsOneWidget);
      expect(app.accounts.calls, isEmpty);
    });

    testWidgets('a wrong or old code can be replaced', (tester) async {
      final app = AppDriver(tester);
      await app.start(link: '/sign-in');
      await app.requestCode();
      await app.enter('Code', '999999');
      await app.tap('Confirm');
      expect(find.textContaining('wrong or too old'), findsOneWidget);
      await app.tap('Send a new code');
      expect(find.textContaining('wrong or too old'), findsNothing);
      expect(
        app.accounts.calls.where((c) => c.startsWith('sendCode')),
        hasLength(2),
      );
      app.accounts.failNext = FailureCodes.rateLimited;
      await app.tap('Send a new code');
      expect(find.textContaining('Wait a minute'), findsOneWidget);
    });

    testWidgets('back from the code returns to the email', (tester) async {
      final app = AppDriver(tester);
      await app.start(link: '/sign-in');
      await app.requestCode();
      await app.pressBack();
      expect(find.text('ada@example.com'), findsOneWidget);
      expect(find.text('Send code'), findsOneWidget);
      await app.pressBack();
      expect(app.location, '/welcome');
    });

    testWidgets('a lost connection can be repeated at each step', (
      tester,
    ) async {
      final app = AppDriver(tester);
      await app.start(link: '/sign-in');
      app.accounts.failNext = FailureCodes.offline;
      await app.requestCode();
      expect(find.textContaining('could not reach'), findsOneWidget);
      await app.tap('Send code');

      // The code is accepted, but the step after it fails.
      app.accounts.isSignedIn = true;
      app.accounts.failNext = FailureCodes.offline;
      await app.enter('Code', '123456');
      await app.tap('Confirm');
      expect(find.textContaining('could not reach'), findsOneWidget);
      await app.tap('Confirm');
      expect(app.location, '/welcome/profile');
      expect(
        app.accounts.calls.where((c) => c.startsWith('verifyCode')),
        isEmpty,
      );

      app.accounts.failNext = FailureCodes.offline;
      await app.enter('Username', 'ada_1');
      await app.tap('Continue');
      expect(app.location, '/welcome/profile');
      await app.tap('Continue');
      expect(app.location, '/squad/new');
    });
  });

  group('username', () {
    Future<AppDriver> open(WidgetTester tester) async {
      final app = AppDriver(tester);
      await app.start(status: SessionStatus.needsProfile);
      expect(app.location, '/welcome/profile');
      return app;
    }

    testWidgets('that is taken offers three others', (tester) async {
      final app = await open(tester);
      app.accounts.takenNames.add('ada');
      await app.enter('Username', 'ada');
      await app.tap('Continue');
      expect(find.text('That username is taken.'), findsOneWidget);
      final suggestions = find.textContaining(RegExp(r'^ada\d{3}$'));
      expect(suggestions, findsNWidgets(3));
      final name = tester.widget<Text>(suggestions.first).data!;
      await app.tap(name);
      await app.tap('Continue');
      expect(app.accounts.calls, contains('createProfile $name US'));
      expect(app.location, '/squad/new');
    });

    testWidgets('that is taken is explained without suggestions too', (
      tester,
    ) async {
      final app = await open(tester);
      app.accounts
        ..takenNames.add('ada')
        ..canSuggest = false;
      await app.enter('Username', 'ada');
      await app.tap('Continue');
      expect(find.text('That username is taken.'), findsOneWidget);
      expect(find.text('Try one of these:'), findsNothing);
      expect(find.text('Continue'), findsOneWidget);
    });

    testWidgets('that breaks the rule is not sent', (tester) async {
      final app = await open(tester);
      await app.enter('Username', 'a b');
      await app.tap('Continue');
      expect(find.textContaining('Use 3 to 20'), findsOneWidget);
      expect(app.accounts.calls, ['loadStatus']);
    });

    testWidgets('goes with a country from the list', (tester) async {
      final app = await open(tester);
      await app.tap('Country (optional)');
      await app.enter('Search countries', 'ghan');
      expect(find.text('Afghanistan'), findsOneWidget);
      await app.tap('Ghana');
      expect(find.text('Ghana'), findsOneWidget);
      await app.enter('Username', 'ada_1');
      await app.tap('Continue');
      expect(app.accounts.calls, contains('createProfile ada_1 GH'));
    });

    testWidgets('can be left by signing out', (tester) async {
      final app = await open(tester);
      await app.tap('Sign out');
      expect(app.location, '/welcome');
    });
  });

  group('browsing without an account', () {
    testWidgets('opens Market and Discover only', (tester) async {
      final app = AppDriver(tester);
      await app.start();
      await app.tap('Look around first');
      expect(app.location, '/discover');
      await app.tap('Player profile');
      expect(app.location, '/player/1');
      await app.pressBack();
      await app.openTab('Market');
      expect(app.location, '/market');
      expect(find.byTooltip('Settings'), findsNothing);
      await app.tap('Packs and cards');
      expect(app.location, '/welcome');
      await app.tap('Look around first');
      await app.openTab('Leagues');
      expect(app.location, '/welcome');
    });

    testWidgets('has a sensible Android back', (tester) async {
      final app = AppDriver(tester);
      await app.start(link: '/market');
      await app.pressBack();
      expect(app.location, '/discover');
      await app.pressBack();
      expect(app.location, '/welcome');
      expect(app.hasLeftTheApp, isFalse);
      await app.pressBack();
      expect(app.hasLeftTheApp, isTrue);
    });

    testWidgets('works while the squad is missing', (tester) async {
      final app = AppDriver(tester);
      await app.start(status: SessionStatus.needsSquad);
      expect(app.location, '/squad/new');
      await app.tap('Look around first');
      await app.openTab('Team');
      expect(app.location, '/squad/new');
    });
  });

  group('an invite', () {
    testWidgets('survives closing the app during sign-up', (tester) async {
      final first = AppDriver(tester);
      await first.start(link: '/join/ABCD1234');
      expect(first.location, '/welcome?join=ABCD1234');
      expect(find.textContaining('ABCD1234'), findsOneWidget);

      // Closed, and opened again from the icon.
      final second = AppDriver(tester)..invites = first.invites;
      await second.start();
      expect(second.location, '/welcome?join=ABCD1234');
      await second.tap('Look around first');
      await second.tap('Sign in');
      await second.requestCode();
      await second.enter('Code', '123456');
      await second.tap('Confirm');
      expect(find.textContaining('ABCD1234'), findsOneWidget);
      await second.enter('Username', 'ada_1');
      await second.tap('Continue');
      await second.tap('Use a test squad');
      expect(second.location, '/join/ABCD1234');
      expect(second.invites.code, isNull);
      await second.pressBack();
      expect(second.location, '/leagues');
    });
  });

  group('a saved sign-in', () {
    testWidgets('opens the team', (tester) async {
      final app = AppDriver(tester);
      await app.start(status: SessionStatus.ready);
      expect(app.location, '/team');
    });

    testWidgets('offers another try when offline', (tester) async {
      final app = AppDriver(tester);
      await app.start(
        withAccounts: FakeAccounts(status: SessionStatus.ready)
          ..failNext = FailureCodes.offline,
      );
      expect(find.byType(NavigationBar), findsNothing);
      await app.tap('Try again');
      expect(app.location, '/team');
    });

    testWidgets('that the server ended asks to sign in again', (tester) async {
      final app = AppDriver(tester);
      await app.start(status: SessionStatus.ready);
      app.accounts.endSession();
      await tester.pumpAndSettle();
      expect(app.location, '/sign-in');
      expect(find.textContaining('sign-in has ended'), findsOneWidget);
    });

    testWidgets('that ended while closed asks to sign in again', (
      tester,
    ) async {
      final app = AppDriver(tester);
      await app.start(
        withAccounts: FakeAccounts(status: SessionStatus.ready)
          ..failNext = FailureCodes.sessionExpired,
      );
      expect(app.location, '/sign-in');
    });
  });
}
