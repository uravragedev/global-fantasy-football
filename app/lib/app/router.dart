import 'package:app/app/app_shell.dart';
import 'package:app/app/placeholder_screen.dart';
import 'package:app/app/redirects.dart';
import 'package:app/app/tab_actions.dart';
import 'package:app/core/config/env.dart';
import 'package:app/core/session/invite_store.dart';
import 'package:app/core/session/session_controller.dart';
import 'package:app/design_system/design_system.dart';
import 'package:app/features/co_manager/presentation/accept_invite_screen.dart';
import 'package:app/features/co_manager/presentation/co_manager_screen.dart';
import 'package:app/features/gallery/gallery_screen.dart';
import 'package:app/features/leagues/presentation/country_screen.dart';
import 'package:app/features/leagues/presentation/league_screen.dart';
import 'package:app/features/leagues/presentation/leagues_screen.dart';
import 'package:app/features/leagues/presentation/new_league_screen.dart';
import 'package:app/features/leagues/presentation/rivalry_screen.dart';
import 'package:app/features/onboarding/presentation/profile_screen.dart';
import 'package:app/features/onboarding/presentation/sign_in_screen.dart';
import 'package:app/features/onboarding/presentation/welcome_screen.dart';
import 'package:app/features/team/presentation/edit_squad_screen.dart';
import 'package:app/features/team/presentation/team_screen.dart';
import 'package:app/features/team/presentation/test_squad_screen.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'router.g.dart';

/// Every route in docs/05 5.3.
@Riverpod(keepAlive: true)
GoRouter appRouter(Ref ref) {
  final session = ref.read(sessionControllerProvider.notifier);
  final invites = ref.read(inviteStoreProvider);
  late final GoRouter router;
  router = GoRouter(
    initialLocation: AppPaths.team,
    redirect: (context, state) =>
        _redirect(ref.read(sessionControllerProvider), state.uri, invites),
    errorBuilder: (context, state) => const _NotFoundScreen(),
    routes: [
      GoRoute(
        path: AppPaths.welcome,
        builder: (context, state) => WelcomeScreen(
          inviteCode: inviteCodeIn(state.uri),
          onStart: () =>
              router.go(keepInvite(AppPaths.signIn, from: state.uri)),
          onLookAround: () => router.go(AppPaths.discover),
        ),
      ),
      GoRoute(
        path: AppPaths.signIn,
        builder: (context, state) => SignInScreen(
          inviteCode: inviteCodeIn(state.uri),
          onBack: () =>
              router.go(keepInvite(AppPaths.welcome, from: state.uri)),
        ),
      ),
      GoRoute(
        path: AppPaths.newProfile,
        builder: (context, state) =>
            ProfileScreen(inviteCode: inviteCodeIn(state.uri)),
      ),
      GoRoute(
        path: AppPaths.newSquad,
        builder: (context, state) => TestSquadScreen(
          onLookAround: () => router.go(AppPaths.discover),
          onBecomeCoManager: () => router.go(AppPaths.becomeCoManager),
        ),
        routes: [
          GoRoute(
            path: 'co-manager',
            builder: (context, state) => const AcceptInviteScreen(),
          ),
        ],
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AppShell(shell: shell),
        branches: [
          _tab(
            AppPaths.team,
            (l10n, state) => TeamScreen(
              actions: const [TabActions()],
              onEditSquad: () => router.go(AppPaths.editSquad),
              onBuildSquad: () => router.go(AppPaths.newSquad),
              onOpenPlayer: (id) => router.push<void>('/player/$id').ignore(),
            ),
            [
              _screen(
                'edit',
                (l10n, state) =>
                    EditSquadScreen(onClose: () => router.go(AppPaths.team)),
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
            (l10n, state) => LeaguesScreen(
              actions: const [TabActions()],
              onOpenLeague: (id) => router.go('${AppPaths.leagues}/$id'),
              onNewLeague: () => router.go('${AppPaths.leagues}/new'),
              onOpenCountry: () => router.go('${AppPaths.leagues}/country'),
              onOpenLeaderboards: () =>
                  router.push<void>('/leaderboards').ignore(),
            ),
            [
              _screen(
                'new',
                (l10n, state) => NewLeagueScreen(
                  onDone: (id) => router.go('${AppPaths.leagues}/$id'),
                ),
              ),
              _screen('country', (l10n, state) => const CountryScreen()),
              _screen(
                r':leagueId(\d+)',
                (l10n, state) => LeagueScreen(
                  leagueId: int.parse(state.pathParameters['leagueId']!),
                  onOpenRivalry: (userId) => router.go(
                    '${AppPaths.leagues}/${state.pathParameters['leagueId']}'
                    '/rivalry/$userId',
                  ),
                ),
                [
                  _screen(
                    'rivalry/:userId',
                    (l10n, state) => RivalryScreen(
                      opponentUserId: state.pathParameters['userId']!,
                    ),
                  ),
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
                l10n.screenCoManager: '/profile/co-manager',
                l10n.screenInventory: '/profile/inventory',
                l10n.screenWatchlist: '/watchlist',
                if (Env.name == 'staging') l10n.screenGallery: '/gallery',
              },
            ),
            [
              _screen('co-manager', (l10n, state) => const CoManagerScreen()),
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
        (l10n, state) =>
            PlaceholderScreen(title: l10n.screenCompare, backTo: AppPaths.team),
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
        (l10n, state) =>
            PlaceholderScreen(title: l10n.screenShop, backTo: AppPaths.profile),
      ),
      _screen(
        AppPaths.settings,
        (l10n, state) => PlaceholderScreen(
          title: l10n.screenSettings,
          backTo: AppPaths.profile,
          actionLabel: l10n.signOut,
          onAction: () => session.signOut().ignore(),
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
    ..listen(sessionControllerProvider, (previous, status) {
      // The router is not on screen before the saved sign-in was checked.
      if (previous == SessionStatus.loading ||
          previous == SessionStatus.unavailable) {
        return;
      }
      final target = _redirect(status, router.state.uri, invites);
      if (target != null) router.go(target);
    })
    ..onDispose(router.dispose);
  return router;
}

String? _redirect(SessionStatus status, Uri uri, InviteStore invites) {
  if (status == SessionStatus.ready && uri.pathSegments.firstOrNull == 'join') {
    invites.save(null).ignore();
    return null;
  }
  final code = inviteCodeIn(uri);
  if (code != null && code != invites.code) invites.save(code).ignore();
  return redirectFor(status, uri, savedInvite: code ?? invites.code);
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
