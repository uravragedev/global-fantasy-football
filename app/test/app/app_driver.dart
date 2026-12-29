import 'package:app/app/app.dart';
import 'package:app/app/router.dart';
import 'package:app/core/session/account_repository.dart';
import 'package:app/core/session/invite_store.dart';
import 'package:app/core/session/session_controller.dart';
import 'package:app/core/time/clock_provider.dart';
import 'package:app/design_system/design_system.dart';
import 'package:app/features/co_manager/data/co_manager_repository.dart';
import 'package:app/features/leagues/data/leagues_repository.dart';
import 'package:app/features/team/data/squad_repository.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../core/fakes.dart';
import '../features/co_manager/fake_co_managers.dart';
import '../features/leagues/fake_leagues.dart';
import '../features/team/fake_squads.dart';

/// Starts the whole app the way a phone does.
class AppDriver {
  AppDriver(this.tester);

  final WidgetTester tester;
  final List<String> platformCalls = [];
  late FakeAccounts accounts;
  FakeInvites invites = FakeInvites();
  FakeSquads squads = FakeSquads(team: buildTeam());
  final FakeLeagues leagues = FakeLeagues();
  final FakeCoManagers coManagers = FakeCoManagers();
  final FakeClock clock = FakeClock();

  Future<void> start({
    String link = '/',
    SessionStatus status = SessionStatus.signedOut,
    double height = 800,
    double textScale = 1,
    FakeAccounts? withAccounts,
  }) async {
    accounts = withAccounts ?? FakeAccounts(status: status);
    squads.onCreated = () => accounts.serverStatus = SessionStatus.ready;
    coManagers
      ..onAccepted = squads.onCreated
      ..onLeft = () => accounts.serverStatus = SessionStatus.needsSquad;
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = Size(360, height);
    tester.platformDispatcher
      ..defaultRouteNameTestValue = link
      ..localeTestValue = const Locale('en', 'US')
      ..textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final messenger = tester.binding.defaultBinaryMessenger
      ..setMockMethodCallHandler(SystemChannels.platform, (call) async {
        platformCalls.add(call.method);
        return null;
      });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(), // a second start is a new app
        overrides: [
          accountRepositoryProvider.overrideWithValue(accounts),
          inviteStoreProvider.overrideWithValue(invites),
          squadRepositoryProvider.overrideWithValue(squads),
          leaguesRepositoryProvider.overrideWithValue(leagues),
          coManagerRepositoryProvider.overrideWithValue(coManagers),
          clockProvider.overrideWithValue(clock),
        ],
        child: const App(),
      ),
    );
    await tester.pumpAndSettle();
  }

  ProviderContainer get container =>
      ProviderScope.containerOf(tester.element(find.byType(App)));

  String get location => container.read(appRouterProvider).state.uri.toString();

  bool get hasLeftTheApp => platformCalls.contains('SystemNavigator.pop');

  Future<void> tap(String label) async {
    if (find.text(label).evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        find.text(label),
        100,
        scrollable: find.byType(Scrollable).first,
      );
    }
    await tester.ensureVisible(find.text(label).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text(label).first);
    await tester.pumpAndSettle();
  }

  Future<void> enter(String label, String text) async {
    final field = find.descendant(
      of: find.widgetWithText(AppTextField, label),
      matching: find.byType(TextField),
    );
    await tester.enterText(field, text);
    await tester.pumpAndSettle();
  }

  Future<void> requestCode({String email = 'ada@example.com'}) async {
    await enter('Email', email);
    await tap('I am 16 or older');
    await tap('Send code');
  }

  Future<void> openTab(String label) async {
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text(label),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> pressBack() async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  Future<void> go(String location) async {
    container.read(appRouterProvider).go(location);
    await tester.pumpAndSettle();
  }
}
