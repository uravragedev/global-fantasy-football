import 'package:app/app/router.dart';
import 'package:app/app/start_screen.dart';
import 'package:app/core/session/session_controller.dart';
import 'package:app/design_system/theme.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class App extends ConsumerWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) =>
          switch (ref.watch(sessionControllerProvider)) {
            SessionStatus.loading => const StartScreen(),
            SessionStatus.unavailable => const StartScreen(isOffline: true),
            _ => child!,
          },
      routerConfig: ref.watch(appRouterProvider),
    );
  }
}
