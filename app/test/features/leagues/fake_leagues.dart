import 'package:app/core/app_failure.dart';
import 'package:app/domain/models/leagues.dart';
import 'package:app/domain/rules/rivalry.dart';
import 'package:app/features/leagues/data/leagues_repository.dart';

const LeagueSummary startedLeague = (
  id: 1,
  name: 'Lagos Legends',
  hasStarted: true,
  isOwner: true,
  inviteCode: 'LEGENDS1',
  memberCount: 4,
  maxMembers: 12,
);

LeagueAward award(
  Award award,
  String username,
  double value, {
  String? player,
  int gameweek = 11,
}) => (
  award: award,
  gameweek: gameweek,
  username: username,
  playerName: player,
  value: value,
);

LeagueRow row(int id, String name, int won, int drawn, int lost) => (
  squadId: id,
  userId: 'user-$id',
  username: name,
  won: won,
  drawn: drawn,
  lost: lost,
  points: 3 * won + drawn,
);

class FakeLeagues implements LeaguesRepository {
  final List<String> calls = [];

  /// Thrown once by the next call.
  String? failNext;
  List<LeagueSummary> mine = [startedLeague];
  LeagueDetail detail = (
    league: startedLeague,
    mySquadId: 1,
    rows: [
      row(2, 'tunde', 7, 1, 3),
      row(1, 'ada_1', 6, 2, 3),
      row(3, 'amara', 4, 0, 7),
      row(4, 'kofi', 3, 1, 7),
    ],
    awards: [
      award(Award.bestCaptain, 'ada_1', 26, player: 'Ivo Franken'),
      award(Award.worstBench, 'kofi', 18.5),
      award(Award.bestFind, 'tunde', 14.2, player: 'Luis Restrepo'),
      award(Award.bestFind, 'amara', 14.2, player: 'Femi Bello'),
      award(Award.bestCaptain, 'ada_1', 22, player: 'Ivo Osei', gameweek: 10),
    ],
  );
  String opponent = 'tunde';
  List<RivalryWeek> weeks = [
    (season: 1, gameweek: 10, mine: 58.4, theirs: 51),
    (season: 1, gameweek: 7, mine: 61.2, theirs: 30.5),
    (season: 1, gameweek: 4, mine: 44, theirs: 44),
    (season: 1, gameweek: 1, mine: 39.9, theirs: 47.3),
  ];
  ThemeWeek? theme = (
    id: 9,
    key: 'under_21',
    name: 'Under-21s only',
    gameweek: 12,
    hasJoined: false,
    points: null,
    rank: null,
    players: [
      (name: 'Ivo Osei', isStarter: true),
      (name: 'Ivo Falk', isStarter: true),
      (name: 'Ivo Tarek', isStarter: false),
    ],
  );
  CountryWeek country = (
    myCountry: 'NG',
    countsFor: 'NG',
    gameweek: 12,
    match: (home: 'BR', away: 'NG', homeScore: 45.1, awayScore: 48.2),
    table: [
      (country: 'BR', won: 6, drawn: 1, lost: 2, points: 19),
      (country: 'NG', won: 5, drawn: 1, lost: 3, points: 16),
      (country: 'WORLD', won: 4, drawn: 0, lost: 5, points: 12),
      (country: 'US', won: 2, drawn: 0, lost: 7, points: 6),
    ],
  );

  @override
  Future<List<LeagueSummary>> fetchMine() async => _call('fetchMine', mine);

  @override
  Future<LeagueDetail> fetchLeague(int id) async =>
      _call('fetchLeague $id', detail);

  @override
  Future<int> create(String name) async => _call('create $name', 5);

  @override
  Future<int> join(String inviteCode) async => _call('join $inviteCode', 1);

  @override
  Future<void> start(int id) async {
    _call('start $id', null);
    detail = _withStart(detail);
  }

  @override
  Future<({String username, List<RivalryWeek> weeks})> fetchRivalry(
    String opponentUserId,
  ) async =>
      _call('fetchRivalry $opponentUserId', (username: opponent, weeks: weeks));

  @override
  Future<ThemeWeek?> fetchTheme() async => _call('fetchTheme', theme);

  @override
  Future<void> joinTheme(int id) async {
    _call('joinTheme $id', null);
    theme = themeWith(theme!, hasJoined: true);
  }

  @override
  Future<CountryWeek> fetchCountryWeek() async =>
      _call('fetchCountryWeek', country);

  @override
  Future<void> changeCountry(String code) async {
    _call('changeCountry $code', null);
    country = (
      myCountry: code,
      countsFor: country.countsFor,
      gameweek: country.gameweek,
      match: country.match,
      table: country.table,
    );
  }

  T _call<T>(String name, T answer) {
    calls.add(name);
    final code = failNext;
    failNext = null;
    if (code != null) throw AppFailure(code);
    return answer;
  }
}

ThemeWeek themeWith(
  ThemeWeek theme, {
  required bool hasJoined,
  double? points,
  int? rank,
}) => (
  id: theme.id,
  key: theme.key,
  name: theme.name,
  gameweek: theme.gameweek,
  hasJoined: hasJoined,
  points: points,
  rank: rank,
  players: theme.players,
);

LeagueSummary lobby({required bool isOwner, bool hasStarted = false}) => (
  id: 1,
  name: 'Lagos Legends',
  hasStarted: hasStarted,
  isOwner: isOwner,
  inviteCode: 'LEGENDS1',
  memberCount: 4,
  maxMembers: 12,
);

LeagueDetail _withStart(LeagueDetail detail) => (
  league: lobby(isOwner: detail.league.isOwner, hasStarted: true),
  mySquadId: detail.mySquadId,
  rows: detail.rows,
  awards: detail.awards,
);

LeagueDetail lobbyDetail({required bool isOwner}) => (
  league: lobby(isOwner: isOwner),
  mySquadId: 1,
  rows: [row(1, 'ada_1', 0, 0, 0), row(2, 'tunde', 0, 0, 0)],
  awards: const [],
);
