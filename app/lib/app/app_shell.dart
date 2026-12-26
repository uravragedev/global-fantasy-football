import 'package:app/app/redirects.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// The five tabs. Each tab keeps its own stack and scroll position.
class AppShell extends StatelessWidget {
  const AppShell({required this.shell, super.key});

  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isFirstTab = shell.currentIndex == 0;
    // Android back returns to the first tab, and leaves the app only there.
    return PopScope(
      canPop: isFirstTab,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) shell.goBranch(0);
      },
      child: Scaffold(
        body: shell,
        bottomNavigationBar: NavigationBar(
          selectedIndex: shell.currentIndex,
          // Tapping the open tab again returns to its first screen.
          onDestinationSelected: (index) => shell.goBranch(
            index,
            initialLocation: index == shell.currentIndex,
          ),
          destinations: [
            for (final path in AppPaths.tabs) _destination(l10n, path),
          ],
        ),
      ),
    );
  }

  NavigationDestination _destination(AppLocalizations l10n, String path) {
    final (label, icon, selectedIcon) = switch (path) {
      AppPaths.team => (l10n.tabTeam, Icons.shield_outlined, Icons.shield),
      AppPaths.market => (
        l10n.tabMarket,
        Icons.storefront_outlined,
        Icons.storefront,
      ),
      AppPaths.discover => (
        l10n.tabDiscover,
        Icons.explore_outlined,
        Icons.explore,
      ),
      AppPaths.leagues => (
        l10n.tabLeagues,
        Icons.emoji_events_outlined,
        Icons.emoji_events,
      ),
      _ => (l10n.tabProfile, Icons.person_outline, Icons.person),
    };
    return NavigationDestination(
      label: label,
      icon: Icon(icon),
      selectedIcon: Icon(selectedIcon),
    );
  }
}
