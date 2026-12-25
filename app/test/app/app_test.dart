import 'package:app/app/app.dart';
import 'package:app/design_system/tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('starts on a blank screen in the dark theme', (tester) async {
    await tester.pumpWidget(const App());
    final context = tester.element(find.byType(Scaffold));
    expect(Theme.of(context).scaffoldBackgroundColor, AppColors.base);
  });
}
