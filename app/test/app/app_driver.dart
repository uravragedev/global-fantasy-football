import 'package:app/app/app.dart';
import 'package:app/app/router.dart';
import 'package:app/core/session/session_controller.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Starts the whole app the way a phone does.
class AppDriver {
  AppDriver(this.tester);

  final WidgetTester tester;
  final List<String> platformCalls = [];

  Future<void> start({
    String link = '/',
    SessionStatus status = SessionStatus.signedOut,
    double height = 800,
    double textScale = 1,
  }) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = Size(360, height);
    tester.platformDispatcher
      ..defaultRouteNameTestValue = link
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
        overrides: [
          sessionControllerProvider.overrideWith(() => _TestSession(status)),
        ],
        child: const App(),
      ),
    );
    await tester.pumpAndSettle();
  }

  ProviderContainer get container =>
      ProviderScope.containerOf(tester.element(find.byType(App)));

  String get location =>
      container.read(appRouterProvider).state.uri.toString();

  bool get hasLeftTheApp => platformCalls.contains('SystemNavigator.pop');

  Future<void> tap(String label) async {
    await tester.ensureVisible(find.text(label).first);
    await tester.tap(find.text(label).first);
    await tester.pumpAndSettle();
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

class _TestSession extends SessionController {
  _TestSession(this.initial);

  final SessionStatus initial;

  @override
  SessionStatus build() => initial;
}
