import 'package:app/core/app_failure.dart';
import 'package:app/domain/models/leagues.dart';
import 'package:app/domain/rules/rivalry.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'leagues_repository.g.dart';

/// Private leagues and everything around them. Every method can throw an
/// [AppFailure] with a code from docs/04 4.5.
abstract interface class LeaguesRepository {
  Future<List<LeagueSummary>> fetchMine();
  Future<LeagueDetail> fetchLeague(int id);

  /// Returns the ID of the new league.
  Future<int> create(String name);

  /// Returns the ID of the league.
  Future<int> join(String inviteCode);
  Future<void> start(int id);

  Future<({String username, List<RivalryWeek> weeks})> fetchRivalry(
    String opponentUserId,
  );

  /// The next or running theme week, if one was announced.
  Future<ThemeWeek?> fetchTheme();
  Future<void> joinTheme(int id);

  Future<CountrySeason> fetchCountrySeason();
  Future<void> changeCountry(String code);
}

/// Set in `bootstrap`.
@Riverpod(keepAlive: true)
LeaguesRepository leaguesRepository(Ref ref) => throw UnimplementedError();

/// Used when a build has no Supabase key.
class UnconfiguredLeaguesRepository implements LeaguesRepository {
  const UnconfiguredLeaguesRepository();

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw const AppFailure(FailureCodes.notConfigured);
}
