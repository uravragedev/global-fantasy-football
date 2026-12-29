import 'package:app/design_system/theme.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

extension PumpComponent on WidgetTester {
  /// Shows [child] on a 360-wide phone. Any overflow fails the test.
  Future<void> pumpComponent(
    Widget child, {
    double textScale = 1,
    double height = 800,
    TextDirection direction = TextDirection.ltr,
  }) async {
    view
      ..devicePixelRatio = 1
      ..physicalSize = Size(360, height);
    addTearDown(view.reset);
    await pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        home: MediaQuery(
          data: MediaQueryData(
            size: Size(360, height),
            textScaler: TextScaler.linear(textScale),
          ),
          child: Directionality(
            textDirection: direction,
            child: Scaffold(body: child),
          ),
        ),
      ),
    );
  }
}
