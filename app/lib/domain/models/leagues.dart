/// One of the user's private leagues.
typedef LeagueSummary = ({
  int id,
  String name,
  bool hasStarted,
  bool isOwner,
  String inviteCode,
  int memberCount,
  int maxMembers,
});

typedef LeagueRow = ({
  int squadId,
  String userId,
  String username,
  int won,
  int drawn,
  int lost,
  int points,
});

enum Award { bestCaptain, worstBench, bestFind }

/// `playerName` is null for the worst bench.
typedef LeagueAward = ({
  Award award,
  int gameweek,
  String username,
  String? playerName,
  double value,
});

/// `rows` are in table order. `awards` are newest first.
typedef LeagueDetail = ({
  LeagueSummary league,
  int? mySquadId,
  List<LeagueRow> rows,
  List<LeagueAward> awards,
});

typedef ThemePlayer = ({String name, bool isStarter});

/// `points` and `rank` are null before the gameweek was scored.
typedef ThemeWeek = ({
  int id,
  String key,
  String name,
  int gameweek,
  bool hasJoined,
  double? points,
  int? rank,
  List<ThemePlayer> players,
});

typedef CountryRow = ({
  String country,
  int won,
  int drawn,
  int lost,
  int points,
});

/// A window in which national teams play. `endsOn` is its last day.
typedef InternationalBreak = ({
  int id,
  DateTime startsOn,
  DateTime endsOn,
  int matches,
});

/// `away` is null when `home` plays the average of all countries. The scores
/// are null before the kickoff.
typedef CountryMatch = ({
  int breakId,
  int round,
  int gameweek,
  String countsFor,
  String home,
  String? away,
  double? homeScore,
  double? awayScore,
  DateTime kicksOffAt,
});

/// `breaks` and `matches` are oldest first. `matches` has only the matches
/// that the user's scores count in.
typedef CountrySeason = ({
  String? myCountry,
  List<InternationalBreak> breaks,
  List<CountryMatch> matches,
  List<CountryRow> table,
});

/// Small countries play together under this code.
const worldTeam = 'WORLD';
