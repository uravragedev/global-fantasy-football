import 'package:app/core/app_failure.dart';
import 'package:app/core/session/session_controller.dart';
import 'package:app/design_system/design_system.dart';
import 'package:app/domain/models/enums.dart';
import 'package:app/domain/models/squad.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_driver.dart';
import '../../domain/squad_builder.dart';
import 'fake_squads.dart';

extension on AppDriver {
  Finder card(String name) => find.widgetWithText(PlayerPitchCard, name);

  Future<void> tapCard(String name) async {
    await tester.ensureVisible(card(name));
    await tester.pumpAndSettle();
    await tester.tap(card(name));
    await tester.pumpAndSettle();
  }

  Future<void> drag(String from, String to) async {
    final start = tester.getCenter(card(from));
    final end = tester.getCenter(card(to));
    final gesture = await tester.startGesture(start);
    await tester.pump(const Duration(milliseconds: 200));
    await gesture.moveTo(Offset.lerp(start, end, 0.5)!);
    await tester.pump();
    await gesture.moveTo(end);
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
  }

  Squad get saved => squads.team!.squad;

  Future<void> waitForSave() async {
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
  }
}

void main() {
  Future<AppDriver> open(WidgetTester tester, {FakeSquads? squads}) async {
    final app = AppDriver(tester);
    if (squads != null) app.squads = squads;
    await app.start(status: SessionStatus.ready, height: 900);
    return app;
  }

  group('Team', () {
    testWidgets('shows the gameweek, money and next lock', (tester) async {
      await open(tester);
      expect(find.text('Gameweek 12'), findsOneWidget);
      expect(find.text('Bank 1.0M'), findsOneWidget);
      expect(find.text('2 free transfers'), findsOneWidget);
      expect(find.textContaining('Next lock: Seidel, Sat'), findsOneWidget);
      expect(find.byType(PlayerPitchCard), findsNWidgets(15));
    });

    testWidgets('swaps by dragging', (tester) async {
      final app = await open(tester);
      await app.drag('Osei', 'Tarek');
      expect(find.text('Saving…'), findsOneWidget);
      await app.waitForSave();
      expect(find.text('Saved'), findsOneWidget);
      expect(app.saved.player(14).isStarter, isTrue);
      expect(app.saved.player(5).isStarter, isFalse);
    });

    testWidgets('explains an illegal drop and changes nothing', (tester) async {
      final app = await open(tester);
      await app.drag('Seidel', 'Tarek');
      expect(find.textContaining('only swap with the other'), findsOneWidget);
      await app.waitForSave();
      expect(app.saved.version, 1);
    });

    testWidgets('names the line that a drop would break', (tester) async {
      SquadPlayer play(SquadPlayer p, Position position) =>
          p.copyWith(position: position);
      final app = await open(
        tester,
        squads: FakeSquads(
          team: buildTeam(
            edit: {
              // One defender and five midfielders start.
              2: (p) => play(p, Position.mid),
              3: (p) => play(p, Position.fwd),
              4: (p) => play(p, Position.fwd),
            },
          ),
        ),
      );
      await app.drag('Osei', 'Tarek');
      expect(find.text('You need at least 1 defender.'), findsOneWidget);
      await app.drag('Franken', 'Tarek');
      expect(find.textContaining('at most 5 players'), findsOneWidget);
    });

    testWidgets('dragging the captain to the bench moves the armband', (
      tester,
    ) async {
      final app = await open(tester);
      await app.drag('Franken', 'Marchal');
      await app.waitForSave();
      expect(app.saved.captainId, 15);
    });

    testWidgets('swaps by tapping', (tester) async {
      final app = await open(tester);
      await app.tapCard('Osei');
      await app.tap('Swap');
      expect(find.text('Choose who to swap with Osei.'), findsOneWidget);
      // A wrong choice is explained and can be corrected.
      await app.tapCard('Falk');
      expect(find.textContaining('already start'), findsOneWidget);
      await app.tapCard('Tarek');
      expect(find.textContaining('Choose who'), findsNothing);
      await app.waitForSave();
      expect(app.saved.player(14).isStarter, isTrue);
    });

    testWidgets('a swap can be cancelled', (tester) async {
      final app = await open(tester);
      await app.tapCard('Osei');
      await app.tap('Swap');
      await app.tap('Cancel');
      await app.tapCard('Tarek');
      expect(find.text('Swap'), findsOneWidget); // his own actions
    });

    testWidgets('changes captain and vice-captain', (tester) async {
      final app = await open(tester);
      await app.tapCard('Moberg');
      await app.tap('Make captain');
      await app.tapCard('Osei');
      await app.tap('Make vice-captain');
      await app.waitForSave();
      expect((app.saved.captainId, app.saved.viceCaptainId), (7, 5));
    });

    testWidgets('locked players cannot be moved', (tester) async {
      final app = await open(
        tester,
        squads: FakeSquads(
          team: buildTeam(edit: {5: (p) => p.copyWith(locksAt: past)}),
        ),
      );
      await app.tapCard('Osei');
      expect(find.textContaining('His match has started'), findsOneWidget);
      expect(find.text('Swap'), findsNothing);
      await app.pressBack();
      await app.drag('Osei', 'Tarek');
      await app.drag('Tarek', 'Osei');
      expect(find.textContaining('His match has started'), findsOneWidget);
      await app.waitForSave();
      expect(app.saved.version, 1);
    });

    testWidgets('works as a list without dragging', (tester) async {
      final app = await open(tester);
      await app.tap('Show as list');
      expect(find.byType(PlayerPitchCard), findsNothing);
      expect(find.text('Ivo Franken (captain)'), findsOneWidget);
      await app.tap('Ivo Osei');
      await app.tap('Swap');
      await app.tap('Ivo Tarek');
      await app.waitForSave();
      expect(app.saved.player(14).isStarter, isTrue);
    });

    testWidgets('says when a save failed', (tester) async {
      final app = await open(tester);
      await app.drag('Osei', 'Tarek');
      app.squads.failNext = FailureCodes.offline;
      await app.waitForSave();
      expect(find.textContaining('could not reach'), findsOneWidget);
    });

    testWidgets('is read-only while the gameweek is closing', (tester) async {
      final app = await open(
        tester,
        squads: FakeSquads(team: buildTeam().copyWith(closesAt: null)),
      );
      expect(find.textContaining('being closed'), findsOneWidget);
      await app.tapCard('Osei');
      expect(find.text('Swap'), findsNothing);
      expect(find.text('Player profile'), findsOneWidget);
    });

    testWidgets('can be loaded again after a failure', (tester) async {
      final app = await open(
        tester,
        squads: FakeSquads(team: buildTeam())..failNext = FailureCodes.offline,
      );
      await app.tap('Try again');
      expect(find.byType(PlayerPitchCard), findsNWidgets(15));
    });

    testWidgets('without a squad leads to the builder', (tester) async {
      await open(tester, squads: FakeSquads());
      expect(find.text('You do not have a squad yet.'), findsOneWidget);
    });

    testWidgets('reads every card out', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester);
      expect(
        find.bySemanticsLabel(RegExp('Franken, captain, 6.0M')),
        findsOneWidget,
      );
      handle.dispose();
    });
  });

  group('Edit squad', () {
    Future<AppDriver> edit(WidgetTester tester, {FakeSquads? squads}) async {
      final app = await open(tester, squads: squads);
      await app.tap('Edit squad');
      expect(app.location, '/team/edit');
      return app;
    }

    Future<void> remove(AppDriver app, String name) async {
      await app.tapCard(name);
      await app.tap('Remove');
    }

    bool canSave(WidgetTester tester) =>
        tester
            .widget<AppButton>(find.widgetWithText(AppButton, 'Save squad'))
            .onPressed !=
        null;

    testWidgets('centres every line and every card in its place', (
      tester,
    ) async {
      final app = await edit(tester);
      final pitch = tester.getRect(find.byType(Pitch));
      void expectCentred(List<String> names) {
        final centres = [
          for (final name in names) tester.getCenter(app.card(name)),
        ];
        final mean = centres.fold(0.0, (sum, c) => sum + c.dx) / centres.length;
        expect(mean, moreOrLessEquals(pitch.center.dx, epsilon: 0.5));
        // All on one height.
        expect({for (final c in centres) c.dy}, hasLength(1));
      }

      expect(find.byType(EmptyPlace), findsNWidgets(5));
      expectCentred(['Franken', 'Kuipers']);
      expectCentred(['Berrueta', 'Moberg', 'Changwon', 'Colton']);
      expectCentred(['Seidel']);
      await remove(app, 'Moberg');
      expectCentred(['Berrueta', 'Changwon', 'Colton']);
      await remove(app, 'Colton');
      expectCentred(['Berrueta', 'Changwon']);
      await remove(app, 'Berrueta');
      expectCentred(['Changwon']);

      // Cards sit in the middle of their fifth of the line.
      final line = tester.getRect(
        find
            .ancestor(of: app.card('Wouters'), matching: find.byType(PitchLine))
            .first,
      );
      final place = line.width / 5;
      for (final (index, name) in [(0, 'Wouters'), (1, 'Falk'), (4, 'Osei')]) {
        expect(
          tester.getCenter(app.card(name)).dx,
          moreOrLessEquals(line.left + place * (index + 0.5), epsilon: 0.5),
        );
      }
    });

    testWidgets('signs a player in another position and saves once', (
      tester,
    ) async {
      final app = await edit(tester);
      await remove(app, 'Osei');
      expect(find.text('Add 1 more starter.'), findsOneWidget);
      expect(find.text('Bank 7.0M'), findsOneWidget);
      expect(canSave(tester), isFalse);

      await tester.tap(find.byType(EmptyPlace).first); // forward line
      await tester.pumpAndSettle();
      expect(app.squads.calls.last, 'search fwd ""');
      await app.tap('New Player401');
      expect(find.text('Bank 2.0M'), findsOneWidget);
      expect(find.textContaining('covered by your free'), findsOneWidget);
      expect(app.saved.version, 1);

      await app.tap('Save squad');
      expect(app.location, '/team');
      expect(app.squads.calls.where((call) => call.startsWith('saveSquad')), [
        'saveSquad v1 1,2,3,4,6,7,8,9,10,11,401,12,13,14,15 C10 V6',
      ]);
      expect(app.card('Player401'), findsOneWidget);
    });

    testWidgets('fills the bench with any outfield position', (tester) async {
      final app = await edit(tester);
      await remove(app, 'Tarek');
      await tester.tap(find.byType(EmptyPlace).last);
      await tester.pumpAndSettle();
      await app.tap('Forward');
      await app.enter('Search players', '402');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      await app.tap('New Player402');
      await app.tap('Save squad');
      expect(app.saved.player(402).slot, 14);
    });

    testWidgets('shows what extra transfers cost', (tester) async {
      final app = await edit(
        tester,
        squads: FakeSquads(team: buildTeam(freeTransfers: 0)),
      );
      await remove(app, 'Marchal');
      await tester.tap(find.byType(EmptyPlace).last);
      await tester.pumpAndSettle();
      await app.tap('New Player201');
      expect(find.text('1 new player. This costs 4 points.'), findsOneWidget);
    });

    testWidgets('cancel asks first and changes nothing', (tester) async {
      final app = await edit(tester);
      await remove(app, 'Osei');
      await app.pressBack();
      await app.tap('Keep editing');
      expect(find.text('14 of 15 players'), findsOneWidget);
      await app.pressBack();
      await app.tap('Discard');
      expect(app.location, '/team');
      expect(app.card('Osei'), findsOneWidget);
      expect(app.squads.calls, isNot(contains(startsWith('saveSquad'))));
      // Without changes it closes at once.
      await app.tap('Edit squad');
      expect(find.text('15 of 15 players'), findsOneWidget);
      await app.pressBack();
      expect(app.location, '/team');
    });

    testWidgets('keeps the draft after a lost connection', (tester) async {
      final app = await edit(tester);
      await app.tapCard('Seidel');
      await app.tap('Move to the bench');
      app.squads.failNext = FailureCodes.offline;
      await app.tap('Save squad');
      expect(app.location, '/team/edit');
      expect(find.textContaining('could not reach'), findsOneWidget);
      await app.tap('Save squad');
      expect(app.saved.player(12).slot, 1);
    });

    testWidgets('goes back when another device changed the squad', (
      tester,
    ) async {
      final app = await edit(tester);
      app.squads.team = app.squads.team!.copyWith(
        squad: app.saved.copyWith(version: 9),
      );
      await app.tapCard('Seidel');
      await app.tap('Move to the bench');
      await app.tap('Save squad');
      expect(app.location, '/team');
      expect(find.textContaining('another device'), findsOneWidget);
    });

    testWidgets('first saves a change that is still waiting', (tester) async {
      final app = await open(tester);
      await app.drag('Osei', 'Tarek');
      await app.tap('Edit squad');
      expect(app.saved.version, 2);
      await remove(app, 'Marchal');
      await tester.tap(find.byType(EmptyPlace).last);
      await tester.pumpAndSettle();
      await app.tap('New Player201');
      await app.tap('Save squad');
      expect(app.saved.version, 3);
      expect(app.saved.player(14).isStarter, isTrue);
    });

    testWidgets('locked players stay', (tester) async {
      final app = await edit(
        tester,
        squads: FakeSquads(
          team: buildTeam(edit: {5: (p) => p.copyWith(locksAt: past)}),
        )..market = [marketPlayer(201, Position.def, locksAt: past)],
      );
      await app.tapCard('Osei');
      expect(find.text('Remove'), findsNothing);
      expect(find.textContaining('His match has started'), findsOneWidget);
    });
  });
}
