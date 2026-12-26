import 'package:app/app/app_shell.dart';
import 'package:app/app/placeholder_screen.dart';
import 'package:app/app/redirects.dart';
import 'package:app/core/config/env.dart';
import 'package:app/core/session/session_controller.dart';
import 'package:app/design_system/design_system.dart';
import 'package:app/features/gallery/gallery_screen.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'router.g.dart';

/// Every route in docs/05 5.3.
@Riverpod(keepAlive: true)
GoRouter appRouter(Ref ref) {
  final session = ref.read(sessionControllerProvider.notifier);
  final router = GoRouter(
    initialLocation: AppPaths.team,
    redirect: (context, state) =>
        redirectFor(ref.read(sessionControllerProvider), state.uri),
    errorBuilder: (context, state) => const _NotFoundScreen(),
    routes: [
      _screen(
        AppPaths.welcome,
        (l10n, state) => PlaceholderScreen(
          title: l10n.screenWelcome,
          detail: inviteCodeIn(state.uri),
          actionLabel: l10n.start,
          onAction: () => ref
              .read(appRouterProvider)
              .go(keepInvite(AppPaths.signIn, from: state.uri)),
        ),
      ),
      _screen(
        AppPaths.signIn,
        (l10n, state) => PlaceholderScreen(
          title: l10n.screenSignIn,
          backTo: keepInvite(AppPaths.welcome, from: state.uri),
          actionLabel: l10n.testSignIn,
          onAction: session.signIn,
        ),
      ),
      _screen(
        AppPaths.newSquad,
        (l10n, state) => PlaceholderScreen(
          title: l10n.screenSquadBuilder,
          actionLabel: l10n.testSquad,
          onAction: session.completeSquad,
        ),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AppShell(shell: shell),
        branches: [
          _tab(
            AppPaths.team,
            (l10n, state) => PlaceholderScreen(
              title: l10n.tabTeam,
              isTabRoot: true,
              links: {
                l10n.screenEditSquad: '/team/edit',
                l10n.screenPacks: '/market/packs',
              },
            ),
            [
              _screen(
                'edit',
                (l10n, state) => PlaceholderScreen(title: l10n.screenEditSquad),
              ),
            ],
          ),
          _tab(
            AppPaths.market,
            (l10n, state) => PlaceholderScreen(
              title: l10n.tabMarket,
              isTabRoot: true,
              links: {
                l10n.screenPacks: '/market/packs',
                l10n.screenTransferReview: '/market/review',
                l10n.screenPlayer: '/player/1',
              },
            ),
            [
              _screen(
                'packs',
                (l10n, state) => PlaceholderScreen(title: l10n.screenPacks),
              ),
              _screen(
                'review',
                (l10n, state) =>
                    PlaceholderScreen(title: l10n.screenTransferReview),
              ),
            ],
          ),
          _tab(
            AppPaths.discover,
            (l10n, state) => PlaceholderScreen(
              title: l10n.tabDiscover,
              isTabRoot: true,
              links: {
                l10n.screenWatchlist: '/watchlist',
                l10n.screenPlayer: '/player/1',
              },
            ),
          ),
          _tab(
            AppPaths.leagues,
            (l10n, state) => PlaceholderScreen(
              title: l10n.tabLeagues,
              isTabRoot: true,
              links: {
                l10n.screenNewLeague: '/leagues/new',
                l10n.screenLeague: '/leagues/1',
                l10n.screenLeaderboards: '/leaderboards',
              },
            ),
            [
              _screen(
                'new',
                (l10n, state) => PlaceholderScreen(title: l10n.screenNewLeague),
              ),
              _screen(
                r':leagueId(\d+)',
                (l10n, state) => PlaceholderScreen(
                  title: l10n.screenLeague,
                  detail: state.pathParameters['leagueId'],
                  links: {
                    l10n.screenRival:
                        '/leagues/${state.pathParameters['leagueId']}/rival/2',
                  },
                ),
                [
                  _screen(
                    r'rival/:squadId(\d+)',
                    (l10n, state) => PlaceholderScreen(
                      title: l10n.screenRival,
                      detail: state.pathParameters['squadId'],
                    ),
                  ),
                ],
              ),
            ],
          ),
          _tab(
            AppPaths.profile,
            (l10n, state) => PlaceholderScreen(
              title: l10n.tabProfile,
              isTabRoot: true,
              links: {
                l10n.screenInventory: '/profile/inventory',
                l10n.screenWatchlist: '/watchlist',
                if (Env.name == 'staging') l10n.screenGallery: '/gallery',
              },
            ),
            [
              _screen(
                'inventory',
                (l10n, state) => PlaceholderScreen(
                  title: l10n.screenInventory,
                  links: {l10n.screenShop: '/shop'},
                ),
              ),
            ],
          ),
        ],
      ),
      // Screens that open on top of the tabs.
      _screen(
        r'/player/:playerId(\d+)',
        (l10n, state) => PlaceholderScreen(
          title: l10n.screenPlayer,
          detail: state.pathParameters['playerId'],
          backTo: AppPaths.team,
          links: {
            l10n.screenCompare:
                '/compare/${state.pathParameters['playerId']}/2',
          },
        ),
      ),
      _screen(
        r'/compare/:playerId(\d+)/:otherId(\d+)',
        (l10n, state) => PlaceholderScreen(
          title: l10n.screenCompare,
          backTo: AppPaths.team,
        ),
      ),
      _screen(
        '/watchlist',
        (l10n, state) => PlaceholderScreen(
          title: l10n.screenWatchlist,
          backTo: AppPaths.discover,
        ),
      ),
      _screen(
        '/leaderboards',
        (l10n, state) => PlaceholderScreen(
          title: l10n.screenLeaderboards,
          backTo: AppPaths.leagues,
        ),
      ),
      _screen(
        '/shop',
        (l10n, state) => PlaceholderScreen(
          title: l10n.screenShop,
          backTo: AppPaths.profile,
        ),
      ),
      _screen(
        '/settings',
        (l10n, state) => PlaceholderScreen(
          title: l10n.screenSettings,
          backTo: AppPaths.profile,
          actionLabel: l10n.signOut,
          onAction: session.signOut,
        ),
      ),
      _screen(
        '${AppPaths.join}/:code',
        (l10n, state) => PlaceholderScreen(
          title: l10n.screenJoin,
          detail: inviteCodeIn(state.uri) ?? l10n.invalidInvite,
          backTo: AppPaths.leagues,
        ),
      ),
      if (Env.name == 'staging')
        GoRoute(
          path: '/gallery',
          builder: (context, state) => const GalleryScreen(),
        ),
    ],
  );
  // Replaces the whole stack, so nothing from before stays open underneath.
  ref
    ..listen(sessionControllerProvider, (_, status) {
      final target = redirectFor(status, router.state.uri);
      if (target != null) router.go(target);
    })
    ..onDispose(router.dispose);
  return router;
}

typedef _ScreenBuilder =
    Widget Function(AppLocalizations l10n, GoRouterState state);

GoRoute _screen(
  String path,
  _ScreenBuilder builder, [
  List<RouteBase> routes = const [],
]) => GoRoute(
  path: path,
  builder: (context, state) => builder(AppLocalizations.of(context), state),
  routes: routes,
);

StatefulShellBranch _tab(
  String path,
  _ScreenBuilder builder, [
  List<RouteBase> routes = const [],
]) => StatefulShellBranch(routes: [_screen(path, builder, routes)]);

class _NotFoundScreen extends StatelessWidget {
  const _NotFoundScreen();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      body: Center(
        child: EmptyState(
          icon: Icons.search_off,
          message: l10n.pageNotFound,
          actionLabel: l10n.goToTeam,
          onAction: () => context.go(AppPaths.team),
        ),
      ),
    );
  }
}
