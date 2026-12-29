import 'package:app/core/app_failure.dart';
import 'package:app/domain/models/leagues.dart';
import 'package:app/features/co_manager/data/co_manager_repository.dart';
import 'package:app/features/co_manager/data/supabase_co_manager_repository.dart';
import 'package:app/features/leagues/data/supabase_leagues_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/fake_supabase.dart';

void main() {
  late FakeSupabase server;
  late SupabaseLeaguesRepository leagues;

  Matcher failsWith(String code) =>
      throwsA(isA<AppFailure>().having((f) => f.code, 'code', code));

  Map<String, Object?> league({String status = 'active'}) => {
    'id': 3,
    'name': 'Mates',
    'status': status,
    'invite_code': 'ABCD1234',
    'max_members': 12,
    'owner_user_id': 'someone',
    'fantasy_league_members': [
      {'count': 4},
    ],
  };

  setUp(() async {
    server = await FakeSupabase.start();
    leagues = SupabaseLeaguesRepository(server.client);
    server.answer('squads', [
      {
        'id': 7,
        'season_id': 2,
        'user_id': 'someone',
        'seasons': {'status': 'active'},
      },
    ]);
  });

  test("reads the user's leagues of this season", () async {
    server.answer('fantasy_leagues', [league(status: 'open')]);
    final mine = await leagues.fetchMine();
    expect(mine.single, (
      id: 3,
      name: 'Mates',
      hasStarted: false,
      isOwner: false,
      inviteCode: 'ABCD1234',
      memberCount: 4,
      maxMembers: 12,
    ));
    expect(
      server.request('fantasy_leagues').query,
      containsPair('mine.squad_id', 'eq.7'),
    );
    server.answer('squads', <Object>[]);
    await expectLater(leagues.fetchMine(), failsWith('SQUAD_NOT_FOUND'));
  });

  test('sorts the table and names the awards', () async {
    Map<String, Object?> standing(int squad, int points, num scored) => {
      'squad_id': squad,
      'won': 1,
      'drawn': 0,
      'lost': 0,
      'league_points': points,
      'points_for': scored,
    };
    server
      ..answer('fantasy_leagues', [league()])
      ..answer('h2h_standings', [
        standing(7, 3, 40),
        standing(8, 3, 50.5),
        standing(9, 6, 10),
        standing(10, 9, 99), // banned
      ])
      ..answer('public_squads', [
        for (final id in [7, 8, 9])
          {'squad_id': id, 'user_id': 'u$id', 'username': 'n$id'},
      ])
      ..answer('league_awards', [
        {
          'award': 'worst_bench',
          'squad_id': 8,
          'value': 12,
          'players': null,
          'gameweeks': {'number': 5},
        },
        {
          'award': 'best_captain',
          'squad_id': 7,
          'value': 21.5,
          'players': {'name': 'Ada Player'},
          'gameweeks': {'number': 4},
        },
      ]);
    final detail = await leagues.fetchLeague(3);
    expect(detail.mySquadId, 7);
    expect(detail.rows.map((r) => r.username), ['n9', 'n8', 'n7']);
    expect(detail.awards, [
      (
        award: Award.worstBench,
        gameweek: 5,
        username: 'n8',
        playerName: null,
        value: 12.0,
      ),
      (
        award: Award.bestCaptain,
        gameweek: 4,
        username: 'n7',
        playerName: 'Ada Player',
        value: 21.5,
      ),
    ]);
    server.answer('fantasy_leagues', <Object>[]);
    await expectLater(leagues.fetchLeague(3), failsWith('LEAGUE_NOT_FOUND'));
  });

  test('creates, joins and starts', () async {
    server
      ..answer('rpc/create_private_league', [
        {'fantasy_league_id': 5, 'invite_code': 'X'},
      ])
      ..answer('rpc/join_league', 6)
      ..answer('rpc/start_private_league', 40)
      ..answer('rpc/change_country', null);
    expect(await leagues.create('Mates'), 5);
    expect(await leagues.join('abcd1234'), 6);
    await leagues.start(5);
    await leagues.joinTheme(9);
    await leagues.changeCountry('GH');
    expect(server.requests.map((r) => r.body), [
      {'p_name': 'Mates'},
      {'p_invite_code': 'abcd1234'},
      {'p_fantasy_league_id': 5},
      {'p_fantasy_league_id': 9},
      {'p_country_code': 'GH'},
    ]);
    server.answer('rpc/join_league', {
      'code': 'P0001',
      'message': 'LEAGUE_FULL',
    }, status: 400);
    await expectLater(leagues.join('x'), failsWith('LEAGUE_FULL'));
  });

  test('reads a rivalry, also with a deleted opponent', () async {
    server
      ..answer('public_squads', <Object>[])
      ..answer('rpc/get_rivalry', [
        {
          'season_id': 2,
          'gameweek_number': 4,
          'my_points': 50,
          'opponent_points': 40.5,
        },
      ]);
    final rivalry = await leagues.fetchRivalry('u8');
    expect(rivalry.username, '');
    expect(rivalry.weeks, [(season: 2, gameweek: 4, mine: 50.0, theirs: 40.5)]);
  });

  test('reads the theme, joined or not', () async {
    server
      ..answer('fantasy_leagues', <Object>[])
      ..answer('fantasy_league_members', <Object>[])
      ..answer('rpc/get_theme_matches', [
        {'player_id': 1, 'name': 'Ada Player', 'is_starter': true},
      ]);
    expect(await leagues.fetchTheme(), isNull);
    server.answer('fantasy_leagues', [
      {
        'id': 9,
        'name': 'Hidden gems',
        'rule': {'theme': 'hidden_gems'},
        'start_gameweek': 12,
      },
    ]);
    var theme = (await leagues.fetchTheme())!;
    expect((theme.key, theme.gameweek), ('hidden_gems', 12));
    expect((theme.hasJoined, theme.points, theme.rank), (false, null, null));
    expect(theme.players, [(name: 'Ada Player', isStarter: true)]);
    server.answer('fantasy_league_members', [
      {'points': 0, 'rank': null},
    ]);
    theme = (await leagues.fetchTheme())!;
    expect((theme.hasJoined, theme.points), (true, null));
    server.answer('fantasy_league_members', [
      {'points': 14, 'rank': 2},
    ]);
    theme = (await leagues.fetchTheme())!;
    expect((theme.points, theme.rank), (14.0, 2));
  });

  test('reads the country season', () async {
    server
      ..answer('profiles', [
        {'country_code': 'NG'},
      ])
      ..answer('international_breaks', [
        {
          'id': 4,
          'starts_on': '2027-09-20',
          'ends_on': '2027-10-05',
          'matches': 4,
        },
      ])
      ..answer('rpc/get_my_country_matches', [
        {
          'break_id': 4,
          'round': 1,
          'gameweek_number': 3,
          'counts_for': 'WORLD',
          'home_country': 'WORLD',
          'away_country': null,
          'home_points': 40,
          'away_points': 38.5,
          'kicks_off_at': '2027-09-23T18:00:00+00:00',
        },
        {
          'break_id': 4,
          'round': 2,
          'gameweek_number': 4,
          'counts_for': 'WORLD',
          'home_country': 'BR',
          'away_country': 'WORLD',
          'home_points': null,
          'away_points': null,
          'kicks_off_at': '2027-09-27T18:00:00+00:00',
        },
      ])
      ..answer('country_standings', [
        {'country': 'BR', 'won': 1, 'drawn': 0, 'lost': 0, 'points': 3},
      ]);
    final season = await leagues.fetchCountrySeason();
    expect(season.myCountry, 'NG');
    expect(season.breaks.single, (
      id: 4,
      startsOn: DateTime.utc(2027, 9, 20),
      endsOn: DateTime.utc(2027, 10, 5),
      matches: 4,
    ));
    final [first, second] = season.matches;
    expect((first.homeScore, first.awayScore, first.away), (40.0, 38.5, null));
    expect(first.countsFor, 'WORLD');
    expect((second.homeScore, second.awayScore), (null, null));
    expect(second.kicksOffAt, DateTime.utc(2027, 9, 27, 18));
    expect(season.table.single.country, 'BR');
  });

  test('reads and changes the co-manager', () async {
    server
      ..answer('rpc/get_squad_managers', [
        {'user_id': 'someone', 'username': 'ada', 'is_owner': true},
        {'user_id': 'other', 'username': 'bob', 'is_owner': false},
      ])
      ..answer('rpc/get_squad_log', [
        {
          'changed_at': '2027-08-14T12:00:00+00:00',
          'username': null,
          'kinds': ['captain', 'lineup'],
        },
      ])
      ..answer('rpc/invite_co_manager', [
        {'code': 'A1', 'expires_at': '2027-08-21T12:00:00+00:00'},
      ])
      ..answer('rpc/accept_co_manager_invite', {
        'code': 'P0001',
        'message': 'INVITE_INVALID',
      }, status: 400);
    final repository = SupabaseCoManagerRepository(server.client);
    final managers = await repository.fetch();
    expect((managers.owner, managers.coManager), ('ada', 'bob'));
    expect(managers.isOwner, isFalse); // nobody is signed in here
    expect(managers.log.single.changes, {
      SquadChange.captain,
      SquadChange.lineup,
    });
    expect(
      (await repository.invite(7)).expiresAt,
      DateTime.utc(2027, 8, 21, 12),
    );
    await expectLater(repository.accept('x'), failsWith('INVITE_INVALID'));
  });
}
