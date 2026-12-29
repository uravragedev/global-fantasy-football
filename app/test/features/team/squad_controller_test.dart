import 'dart:async';

import 'package:app/core/app_failure.dart';
import 'package:app/core/session/account_repository.dart';
import 'package:app/core/session/session_controller.dart';
import 'package:app/core/time/clock_provider.dart';
import 'package:app/domain/rules/lineup_rules.dart';
import 'package:app/features/team/application/squad_controller.dart';
import 'package:app/features/team/application/team_message.dart';
import 'package:app/features/team/data/squad_repository.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/fakes.dart';
import '../../domain/squad_builder.dart';
import 'fake_squads.dart';

void main() {
  late FakeSquads squads;
  late FakeClock clock;
  late ProviderContainer container;

  SquadController controller() =>
      container.read(squadControllerProvider.notifier);
  TeamState state() => container.read(squadControllerProvider).requireValue!;
  String? message() => container.read(teamMessageProvider);
  List<String> saves() =>
      squads.calls.where((call) => call.startsWith('saveLineup')).toList();
  bool starts(int id) => state().team.squad.player(id).isStarter;

  /// The widget tester controls timers. It ends with an empty tree.
  void squadTest(String name, Future<void> Function(WidgetTester) body) =>
      testWidgets(name, (tester) async {
        squads = FakeSquads(team: buildTeam());
        clock = FakeClock();
        container = ProviderContainer(
          overrides: [
            squadRepositoryProvider.overrideWithValue(squads),
            clockProvider.overrideWithValue(clock),
            accountRepositoryProvider.overrideWithValue(
              FakeAccounts(status: SessionStatus.ready),
            ),
          ],
        )..read(sessionControllerProvider);
        await tester.pump(); // signed in, as when the Team tab opens
        container.listen(squadControllerProvider, (_, _) {});
        await tester.pump();
        await tester.pump();
        squads.calls.clear();
        await body(tester);
        container.dispose();
      });

  squadTest('shows a swap at once and saves it after 800 ms', (tester) async {
    expect(controller().swap(5, 14), isNull);
    expect(starts(14), isTrue);
    expect(state().saveStatus, SaveStatus.unsaved);
    await tester.pump(const Duration(milliseconds: 799));
    expect(saves(), isEmpty);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump();
    expect(saves(), ['saveLineup v1 1,2,3,4,14,6,7,8,9,10,11,12,13,5,15']);
    expect(state().saveStatus, SaveStatus.saved);
    expect(state().team.squad.version, 2);
  });

  squadTest('sends quick changes together', (tester) async {
    controller().swap(5, 14);
    await tester.pump(const Duration(milliseconds: 500));
    controller().giveArmband(9, isCaptain: true);
    await tester.pump(const Duration(milliseconds: 500));
    expect(saves(), isEmpty);
    await tester.pump(const Duration(seconds: 1));
    expect(saves(), hasLength(1));
    expect(squads.team!.squad.captainId, 9);
  });

  squadTest('a change undone before saving sends nothing', (tester) async {
    controller()
      ..swap(5, 14)
      ..swap(14, 5);
    await tester.pump(const Duration(seconds: 1));
    expect(saves(), isEmpty);
  });

  squadTest('a change during a save waits and uses the new version', (
    tester,
  ) async {
    final hold = squads.hold = Completer();
    controller().swap(5, 14);
    await tester.pump(const Duration(milliseconds: 800));
    expect(state().saveStatus, SaveStatus.saving);
    controller().swap(11, 15);
    await tester.pump(const Duration(seconds: 2));
    expect(saves(), isEmpty);
    hold.complete();
    await tester.pump();
    await tester.pump();
    expect(saves(), [
      startsWith('saveLineup v1 '),
      startsWith('saveLineup v2 '),
    ]);
    expect(message(), isNull);
    expect((starts(14), starts(15)), (true, true));
    expect(state().team.squad.version, 3);
    expect(state().saveStatus, SaveStatus.saved);
  });

  squadTest('a reload during a save does not undo the change', (tester) async {
    final hold = squads.hold = Completer();
    controller().swap(5, 14);
    await tester.pump(const Duration(milliseconds: 800));
    container.invalidate(squadControllerProvider);
    // Reloads run on a timer, which needs time to pass.
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump();
    expect(starts(14), isFalse); // the server does not have it yet
    hold.complete();
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(saves(), hasLength(1));
    expect(starts(14), isTrue);
    expect(state().team.squad.version, 2);
    expect(message(), isNull);
  });

  squadTest('a lost connection brings the saved lineup back', (tester) async {
    controller().swap(5, 14);
    squads.failNext = FailureCodes.offline;
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pump();
    expect(starts(14), isFalse);
    expect(message(), FailureCodes.offline);
    expect(state().saveStatus, SaveStatus.idle);
    // The next change works and removes the message.
    controller().swap(5, 14);
    expect(message(), isNull);
    await tester.pump(const Duration(seconds: 1));
    expect(state().saveStatus, SaveStatus.saved);
  });

  squadTest('a change from another device loads the latest squad', (
    tester,
  ) async {
    squads.team = squads.team!.copyWith(
      squad: applySwap(squads.team!.squad, 11, 15).copyWith(version: 7),
    );
    controller().swap(5, 14);
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pump();
    await tester.pump();
    expect(message(), 'STALE_VERSION');
    expect((starts(14), starts(15)), (false, true));
    expect(state().team.squad.version, 7);
  });

  squadTest('an illegal change is explained and not sent', (tester) async {
    expect(controller().swap(1, 14), SwapProblem.goalkeeperOnly);
    expect(
      controller().giveArmband(14, isCaptain: true),
      ArmbandProblem.notStarting,
    );
    await tester.pump(const Duration(seconds: 1));
    expect(saves(), isEmpty);
  });

  squadTest('leaving the app saves at once', (tester) async {
    controller().swap(5, 14);
    [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
    ].forEach(tester.binding.handleAppLifecycleStateChanged);
    await tester.pump();
    expect(saves(), hasLength(1));
    [
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ].forEach(tester.binding.handleAppLifecycleStateChanged);
  });

  squadTest('players lock at kickoff while the screen is open', (tester) async {
    expect(state().team.squad.player(5).isLockedAt(state().asOf), isFalse);
    clock.time = now.add(const Duration(hours: 2));
    await tester.pump(const Duration(hours: 2));
    expect(state().team.squad.player(5).isLockedAt(state().asOf), isTrue);
    expect(controller().swap(5, 14), SwapProblem.locked);
    expect(state().isOpen, isTrue);
    clock.time = now.add(const Duration(days: 2));
    await tester.pump(const Duration(days: 2));
    expect(state().isOpen, isFalse);
  });
}
