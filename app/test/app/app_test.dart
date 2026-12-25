import 'package:app/app/app.dart';
import 'package:app/design_system/tokens.dart';
import 'package:app/features/gallery/gallery_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('staging opens the component gallery', (tester) async {
    await tester.pumpWidget(const App());
    expect(find.byType(GalleryScreen), findsOneWidget);
    final context = tester.element(find.byType(Scaffold));
    expect(Theme.of(context).scaffoldBackgroundColor, AppColors.base);
  });
}
