import 'package:app/domain/rules/rivalry.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  RivalryWeek week(
    int gameweek,
    double mine,
    double theirs, {
    int season = 1,
  }) => (season: season, gameweek: gameweek, mine: mine, theirs: theirs);

  test('counts results across seasons', () {
    final record = RivalryRecord([
      week(2, 50, 40, season: 2),
      week(30, 40, 40),
      week(20, 10, 40),
      week(10, 41, 40),
    ]);
    expect(record.count(MatchResult.won), 2);
    expect(record.count(MatchResult.drawn), 1);
    expect(record.count(MatchResult.lost), 1);
  });

  test('the streak counts back from the newest week', () {
    expect(RivalryRecord([]).streak, isNull);
    expect(
      RivalryRecord([week(4, 9, 1), week(3, 9, 1), week(2, 1, 1)]).streak,
      (result: MatchResult.won, length: 2),
    );
    // A draw ends a winning streak.
    expect(RivalryRecord([week(4, 1, 1), week(3, 9, 1)]).streak, (
      result: MatchResult.drawn,
      length: 1,
    ));
  });

  test('the biggest win is the newest of equal ones', () {
    expect(RivalryRecord([week(1, 1, 2)]).biggestWin, isNull);
    final weeks = [week(4, 20, 5), week(3, 60, 45), week(2, 90, 80)];
    expect(RivalryRecord(weeks).biggestWin, weeks.first);
  });
}
