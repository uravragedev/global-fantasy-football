import 'package:app/core/session/session_controller.dart';
import 'package:app/design_system/design_system.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../app/app_driver.dart';

void main() {
  Future<AppDriver> open(
    WidgetTester tester, {
    String? coManager,
    bool isOwner = true,
  }) async {
    final app = AppDriver(tester);
    app.coManagers
      ..coManager = coManager
      ..isOwner = isOwner;
    await app.start(
      link: '/profile/co-manager',
      status: SessionStatus.ready,
      height: 1000,
    );
    return app;
  }

  testWidgets('the owner gets a code, and a new one replaces it', (
    tester,
  ) async {
    final app = await open(tester);
    app.coManagers.failNext = 'CO_MANAGER_EXISTS';
    await app.tap('Invite a co-manager');
    expect(find.textContaining('already has a co-manager'), findsOneWidget);
    await app.tap('Invite a co-manager');
    expect(find.text('A1B2C3D4E5F6'), findsOneWidget);
    expect(find.textContaining('It works until Aug'), findsOneWidget);
    await app.tap('Copy');
    expect(find.text('Copied'), findsOneWidget);
    await app.tap('Make a new code');
    expect(app.coManagers.calls.where((c) => c == 'invite 1'), hasLength(3));
  });

  testWidgets('the log says who changed what', (tester) async {
    await open(tester, coManager: 'tunde');
    expect(find.text('Transfer'), findsOneWidget);
    expect(find.textContaining('tunde · '), findsOneWidget);
    expect(find.text('Lineup, Captain'), findsOneWidget);
    expect(find.textContaining('Deleted user · '), findsOneWidget);
  });

  testWidgets('the owner removes after a question', (tester) async {
    final app = await open(tester, coManager: 'tunde');
    await app.tap('Remove co-manager');
    await app.tap('Cancel');
    expect(app.coManagers.calls, isNot(contains('remove 1')));
    await app.tap('Remove co-manager');
    await app.tap('Remove');
    expect(app.coManagers.calls, contains('remove 1'));
    expect(find.text('Invite a co-manager'), findsOneWidget);
    expect(app.location, '/profile/co-manager');
  });

  testWidgets('a co-manager who leaves can create a squad', (tester) async {
    final app = await open(tester, coManager: 'tunde', isOwner: false);
    expect(find.text('Invite a co-manager'), findsNothing);
    await app.tap('Leave this squad');
    await app.tap('Leave');
    expect(app.location, '/squad/new');
  });

  testWidgets('someone without a squad accepts a code', (tester) async {
    final app = AppDriver(tester);
    await app.start(status: SessionStatus.needsSquad);
    await app.tap('Become a co-manager');
    expect(app.location, '/squad/new/co-manager');
    await app.enter('Invite code', ' a1b2 ');
    app.coManagers.failNext = 'INVITE_INVALID';
    await tester.tap(find.widgetWithText(AppButton, 'Become a co-manager'));
    await tester.pumpAndSettle();
    expect(find.textContaining('wrong, used or too old'), findsOneWidget);
    await tester.tap(find.widgetWithText(AppButton, 'Become a co-manager'));
    await tester.pumpAndSettle();
    expect(app.coManagers.calls.last, 'accept a1b2');
    expect(app.location, '/team');
    expect(app.squads.calls, ['fetch']);
  });

  testWidgets('a removed co-manager is sent out by the next save', (
    tester,
  ) async {
    final app = AppDriver(tester);
    await app.start(status: SessionStatus.ready, height: 900);
    app.accounts.serverStatus = SessionStatus.needsSquad;
    await app.tap('Osei');
    await app.tap('Swap');
    app.squads.failNext = 'SQUAD_NOT_FOUND';
    await app.tap('Tarek');
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(app.location, '/squad/new');
  });
}
