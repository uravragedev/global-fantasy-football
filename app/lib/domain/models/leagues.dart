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

/// `away` is null when `home` plays the average of all countries.
typedef CountryMatch = ({
  String home,
  String? away,
  double? homeScore,
  double? awayScore,
});

/// `countsFor` is null when the user's score does not count this week.
typedef CountryWeek = ({
  String? myCountry,
  String? countsFor,
  int gameweek,
  CountryMatch? match,
  List<CountryRow> table,
});

/// Small countries play together under this code.
const worldTeam = 'WORLD';
