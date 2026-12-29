import 'package:app/core/action_state.dart';
import 'package:app/core/app_failure.dart';
import 'package:app/core/no_retry.dart';
import 'package:app/domain/models/leagues.dart';
import 'package:app/domain/rules/rivalry.dart';
import 'package:app/features/leagues/data/leagues_repository.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'leagues_providers.g.dart';

@Riverpod(retry: noRetry)
Future<List<LeagueSummary>> myLeagues(Ref ref) =>
    ref.watch(leaguesRepositoryProvider).fetchMine();

@Riverpod(retry: noRetry)
Future<LeagueDetail> league(Ref ref, int id) =>
    ref.watch(leaguesRepositoryProvider).fetchLeague(id);

@Riverpod(retry: noRetry)
Future<({String username, List<RivalryWeek> weeks})> rivalry(
  Ref ref,
  String opponentUserId,
) => ref.watch(leaguesRepositoryProvider).fetchRivalry(opponentUserId);

/// In a list, so that "no theme" is different from "not loaded yet".
@Riverpod(retry: noRetry)
Future<List<ThemeWeek>> themeWeek(Ref ref) async => [
  ?await ref.watch(leaguesRepositoryProvider).fetchTheme(),
];

@Riverpod(retry: noRetry)
Future<CountrySeason> countrySeason(Ref ref) =>
    ref.watch(leaguesRepositoryProvider).fetchCountrySeason();

/// Everything a button in Leagues can do. Each [scope] is one place on screen,
/// so that a failure shows only there.
@riverpod
class LeagueActions extends _$LeagueActions {
  static const minNameLength = 3;
  static const maxNameLength = 40;

  @override
  ActionState build(String scope) => idleAction;

  Future<int?> create(String name) => _run((repository) {
    final length = name.trim().length;
    if (length < minNameLength || length > maxNameLength) {
      throw const AppFailure('LEAGUE_NAME_INVALID');
    }
    return repository.create(name.trim());
  }, () => ref.invalidate(myLeaguesProvider));

  Future<int?> join(String code) => _run(
    (repository) => repository.join(code.trim()),
    () => ref.invalidate(myLeaguesProvider),
  );

  Future<void> start(int id) => _run((repository) => repository.start(id), () {
    ref
      ..invalidate(leagueProvider(id))
      ..invalidate(myLeaguesProvider);
  });

  Future<void> joinTheme(int id) => _run(
    (repository) => repository.joinTheme(id),
    () => ref.invalidate(themeWeekProvider),
  );

  Future<void> changeCountry(String code) => _run(
    (repository) => repository.changeCountry(code),
    () => ref.invalidate(countrySeasonProvider),
  );

  Future<T?> _run<T>(
    Future<T> Function(LeaguesRepository repository) action,
    void Function() onDone,
  ) async {
    final repository = ref.read(leaguesRepositoryProvider);
    return await runAction(
      () async {
        final result = await action(repository);
        if (ref.mounted) onDone();
        return result;
      },
      current: state,
      onChange: (next) {
        if (ref.mounted) state = next;
      },
    );
  }
}
