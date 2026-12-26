import 'package:app/core/config/env.dart';
import 'package:app/design_system/theme.dart';
import 'package:app/features/gallery/gallery_screen.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

class App extends StatelessWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      // P06 replaces this with the router. The gallery stays staging-only.
      home: Env.name == 'staging' ? const GalleryScreen() : const Scaffold(),
    );
  }
}
