import 'package:app/app/redirects.dart';
import 'package:app/core/session/session_controller.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// The five tabs. Each tab keeps its own stack and scroll position.
class AppShell extends ConsumerWidget {
  const AppShell({required this.shell, super.key});

  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final status = ref.watch(sessionControllerProvider);
    // Without a squad there is no Team tab to return to.
    final homePath = status == SessionStatus.ready
        ? AppPaths.team
        : AppPaths.discover;
    final homeIndex = AppPaths.tabs.indexOf(homePath);
    final isHome = shell.currentIndex == homeIndex;
    // Android back returns to the home tab, and leaves the app only there.
    return PopScope(
      canPop: isHome && status == SessionStatus.ready,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (!isHome) return shell.goBranch(homeIndex);
        context.go(status.isSignedIn ? AppPaths.newSquad : AppPaths.welcome);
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
        Icons.store,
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
