import 'package:app/design_system/tokens.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'app_driver.dart';

void main() {
  testWidgets('the app opens on a white welcome screen', (tester) async {
    final app = AppDriver(tester);
    await app.start();
    expect(app.location, '/welcome');
    final context = tester.element(find.byType(Scaffold));
    expect(Theme.of(context).scaffoldBackgroundColor, AppColors.base);
  });
}
