import 'package:app/core/app_failure.dart';
import 'package:app/core/supabase_failure.dart';
import 'package:app/domain/models/leagues.dart';
import 'package:app/domain/rules/rivalry.dart';
import 'package:app/features/leagues/data/leagues_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

typedef _Json = Map<String, dynamic>;

const _leagueColumns =
    'id, name, status, invite_code, max_members, owner_user_id, '
    'fantasy_league_members(count)';

class SupabaseLeaguesRepository implements LeaguesRepository {
  const SupabaseLeaguesRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<List<LeagueSummary>> fetchMine() async {
    final squad = await _squad();
    final rows = await guardRequest(
      () => _client
          .from('fantasy_leagues')
          // One join finds the user's leagues, the other counts all members.
          .select(
            '$_leagueColumns, mine:fantasy_league_members!inner(squad_id)',
          )
          .eq('kind', 'private_h2h')
          .eq('season_id', squad.seasonId)
          .eq('mine.squad_id', squad.id)
          .order('name'),
    );
    return rows.map(_league).toList();
  }

  @override
  Future<LeagueDetail> fetchLeague(int id) async {
    final row = await guardRequest(
      () => _client
          .from('fantasy_leagues')
          .select(_leagueColumns)
          .eq('id', id)
          .eq('kind', 'private_h2h')
          .maybeSingle(),
    );
    if (row == null) throw const AppFailure('LEAGUE_NOT_FOUND');
    final results = await Future.wait<Object>([
      _squad(),
      guardRequest(
        () => _client
            .from('h2h_standings')
            .select('squad_id, won, drawn, lost, league_points, points_for')
            .eq('fantasy_league_id', id),
      ),
      guardRequest(
        () => _client
            .from('league_awards')
            .select(
              'award, squad_id, value::float8, players(name), '
              'gameweeks(number)',
            )
            .eq('fantasy_league_id', id)
            .order('gameweek_id', ascending: false)
            .limit(300),
      ),
    ]);
    final squad = results[0] as _Squad;
    final table = (results[1] as List).cast<_Json>()
      ..sort(
        (a, b) => switch ((b['league_points'] as int).compareTo(
          a['league_points'] as int,
        )) {
          0 => (b['points_for'] as num).compareTo(a['points_for'] as num),
          final order => order,
        },
      );
    final names = await _names([
      for (final row in table) row['squad_id'] as int,
    ]);
    return (
      league: _league(row),
      mySquadId: squad.id,
      rows: [
        for (final row in table)
          // Banned users are not in `public_squads`.
          if (names[row['squad_id']] case final owner?)
            (
              squadId: row['squad_id'] as int,
              userId: owner.userId,
              username: owner.username,
              won: row['won'] as int,
              drawn: row['drawn'] as int,
              lost: row['lost'] as int,
              points: row['league_points'] as int,
            ),
      ],
      awards: [
        for (final row in (results[2] as List).cast<_Json>())
          if (names[row['squad_id']] case final owner?)
            (
              award: switch (row['award']) {
                'best_captain' => Award.bestCaptain,
                'worst_bench' => Award.worstBench,
                _ => Award.bestFind,
              },
              gameweek: (row['gameweeks'] as _Json)['number'] as int,
              username: owner.username,
              playerName: (row['players'] as _Json?)?['name'] as String?,
              value: (row['value'] as num).toDouble(),
            ),
      ],
    );
  }

  @override
  Future<int> create(String name) async {
    final rows = await guardRequest(
      () => _client.rpc<List<dynamic>>(
        'create_private_league',
        params: {'p_name': name},
      ),
    );
    return (rows.single as _Json)['fantasy_league_id'] as int;
  }

  @override
  Future<int> join(String inviteCode) => guardRequest(
    () =>
        _client.rpc<int>('join_league', params: {'p_invite_code': inviteCode}),
  );

  @override
  Future<void> start(int id) => guardRequest(
    () => _client.rpc<dynamic>(
      'start_private_league',
      params: {'p_fantasy_league_id': id},
    ),
  );

  @override
  Future<({String username, List<RivalryWeek> weeks})> fetchRivalry(
    String opponentUserId,
  ) async {
    final opponent = await guardRequest(
      () => _client
          .from('public_squads')
          .select('username')
          .eq('user_id', opponentUserId)
          .limit(1)
          .maybeSingle(),
    );
    final weeks = await guardRequest(
      () => _client.rpc<List<dynamic>>(
        'get_rivalry',
        params: {'p_opponent_user_id': opponentUserId},
      ),
    );
    return (
      username: opponent?['username'] as String? ?? '',
      weeks: [
        for (final week in weeks.cast<_Json>())
          (
            season: week['season_id'] as int,
            gameweek: week['gameweek_number'] as int,
            mine: (week['my_points'] as num).toDouble(),
            theirs: (week['opponent_points'] as num).toDouble(),
          ),
      ],
    );
  }

  @override
  Future<ThemeWeek?> fetchTheme() async {
    final squad = await _squad();
    final row = await guardRequest(
      () => _client
          .from('fantasy_leagues')
          .select('id, name, rule, start_gameweek')
          .eq('kind', 'event')
          .eq('season_id', squad.seasonId)
          .neq('status', 'completed')
          .order('start_gameweek')
          .limit(1)
          .maybeSingle(),
    );
    if (row == null) return null;
    final id = row['id'] as int;
    final member = await guardRequest(
      () => _client
          .from('fantasy_league_members')
          .select('points::float8, rank')
          .eq('fantasy_league_id', id)
          .eq('squad_id', squad.id)
          .maybeSingle(),
    );
    final players = await guardRequest(
      () => _client.rpc<List<dynamic>>(
        'get_theme_matches',
        params: {'p_fantasy_league_id': id},
      ),
    );
    final rank = member?['rank'] as int?;
    return (
      id: id,
      key: (row['rule'] as _Json)['theme'] as String? ?? '',
      name: row['name'] as String,
      gameweek: row['start_gameweek'] as int,
      hasJoined: member != null,
      rank: rank,
      points: rank == null ? null : (member!['points'] as num).toDouble(),
      players: [
        for (final player in players.cast<_Json>())
          (
            name: player['name'] as String,
            isStarter: player['is_starter'] as bool,
          ),
      ],
    );
  }

  @override
  Future<void> joinTheme(int id) => guardRequest(
    () => _client.rpc<dynamic>(
      'join_league',
      params: {'p_fantasy_league_id': id},
    ),
  );

  @override
  Future<CountrySeason> fetchCountrySeason() async {
    final squad = await _squad();
    final results = await Future.wait<Object?>([
      guardRequest(
        () => _client.from('profiles').select('country_code').maybeSingle(),
      ),
      guardRequest(
        () => _client
            .from('international_breaks')
            .select('id, starts_on, ends_on, matches')
            .eq('season_id', squad.seasonId)
            .order('starts_on', ascending: true),
      ),
      guardRequest(
        () => _client.rpc<List<dynamic>>('get_my_country_matches'),
      ),
      guardRequest(
        () => _client
            .from('country_standings')
            .select('country, won, drawn, lost, points, points_for')
            .eq('season_id', squad.seasonId)
            .order('points', ascending: false)
            .order('points_for', ascending: false)
            .order('country', ascending: true),
      ),
    ]);
    List<_Json> rows(int index) => (results[index]! as List).cast<_Json>();
    return (
      myCountry: (results[0] as _Json?)?['country_code'] as String?,
      breaks: [
        for (final row in rows(1))
          (
            id: row['id'] as int,
            startsOn: _day(row['starts_on'] as String),
            endsOn: _day(row['ends_on'] as String),
            matches: row['matches'] as int,
          ),
      ],
      matches: [
        for (final row in rows(2))
          (
            breakId: row['break_id'] as int,
            round: row['round'] as int,
            gameweek: row['gameweek_number'] as int,
            countsFor: row['counts_for'] as String,
            home: row['home_country'] as String,
            away: row['away_country'] as String?,
            homeScore: (row['home_points'] as num?)?.toDouble(),
            awayScore: (row['away_points'] as num?)?.toDouble(),
            kicksOffAt: DateTime.parse(row['kicks_off_at'] as String),
          ),
      ],
      table: [
        for (final row in rows(3))
          (
            country: row['country'] as String,
            won: row['won'] as int,
            drawn: row['drawn'] as int,
            lost: row['lost'] as int,
            points: row['points'] as int,
          ),
      ],
    );
  }

  @override
  Future<void> changeCountry(String code) => guardRequest(
    () => _client.rpc<dynamic>(
      'change_country',
      params: {'p_country_code': code},
    ),
  );

  LeagueSummary _league(_Json row) => (
    id: row['id'] as int,
    name: row['name'] as String,
    hasStarted: row['status'] != 'open',
    isOwner: row['owner_user_id'] == _client.auth.currentUser?.id,
    inviteCode: row['invite_code'] as String,
    memberCount:
        ((row['fantasy_league_members'] as List).single as _Json)['count']
            as int,
    maxMembers: row['max_members'] as int,
  );

  /// The squad of this season, own or shared.
  Future<_Squad> _squad() async {
    final row = await guardRequest(
      () => _client
          .from('squads')
          .select('id, season_id, seasons!inner(status)')
          .neq('seasons.status', 'completed')
          .limit(1)
          .maybeSingle(),
    );
    if (row == null) throw const AppFailure('SQUAD_NOT_FOUND');
    return (id: row['id'] as int, seasonId: row['season_id'] as int);
  }

  Future<Map<int, ({String userId, String username})>> _names(
    List<int> squadIds,
  ) async {
    final rows = await guardRequest(
      () => _client
          .from('public_squads')
          .select('squad_id, user_id, username')
          .inFilter('squad_id', squadIds),
    );
    return {
      for (final row in rows)
        row['squad_id'] as int: (
          userId: row['user_id'] as String,
          username: row['username'] as String,
        ),
    };
  }
}

typedef _Squad = ({int id, int seasonId});

/// '2027-09-20' as the start of that day in UTC.
DateTime _day(String date) => DateTime.parse('${date}T00:00:00Z');
