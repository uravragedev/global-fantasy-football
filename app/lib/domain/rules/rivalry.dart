/// One final head-to-head week, seen from the user's side.
typedef RivalryWeek = ({int season, int gameweek, double mine, double theirs});

enum MatchResult { won, drawn, lost }

MatchResult resultOf(RivalryWeek week) => switch (week.mine - week.theirs) {
  > 0 => MatchResult.won,
  < 0 => MatchResult.lost,
  _ => MatchResult.drawn,
};

/// The all-time record against one opponent.
class RivalryRecord {
  /// [weeks] are newest first.
  RivalryRecord(this.weeks);

  final List<RivalryWeek> weeks;

  int count(MatchResult result) =>
      weeks.where((week) => resultOf(week) == result).length;

  /// The newest one when two are equally big. Null without a win.
  RivalryWeek? get biggestWin {
    RivalryWeek? best;
    for (final week in weeks) {
      if (resultOf(week) != MatchResult.won) continue;
      if (best == null || week.mine - week.theirs > best.mine - best.theirs) {
        best = week;
      }
    }
    return best;
  }

  /// Equal results in a row, up to the newest week.
  ({MatchResult result, int length})? get streak {
    if (weeks.isEmpty) return null;
    final result = resultOf(weeks.first);
    return (
      result: result,
      length: weeks.takeWhile((week) => resultOf(week) == result).length,
    );
  }
}
