import 'package:app/domain/models/leagues.dart';
import 'package:app/domain/rules/country_break.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  InternationalBreak window(int id, DateTime start, int days) => (
    id: id,
    startsOn: start,
    endsOn: start.add(Duration(days: days)),
    matches: 2,
  );
  final september = window(1, DateTime.utc(2027, 9, 20), 15);
  final november = window(2, DateTime.utc(2027, 11, 8), 8);
  final breaks = [september, november];

  CountryMatch match(int breakId, int round, DateTime kicksOffAt) => (
    breakId: breakId,
    round: round,
    gameweek: round,
    countsFor: 'NG',
    home: 'NG',
    away: 'BR',
    homeScore: null,
    awayScore: null,
    kicksOffAt: kicksOffAt,
  );

  test('the current break runs until the end of its last day', () {
    expect(currentBreak(breaks, DateTime.utc(2027, 8)), september);
    expect(currentBreak(breaks, DateTime.utc(2027, 10, 5, 23)), september);
    expect(currentBreak(breaks, DateTime.utc(2027, 10, 6)), november);
    expect(currentBreak(breaks, DateTime.utc(2027, 12)), isNull);
  });

  test('the newest played match comes first, then the next one', () {
    final matches = [
      match(1, 1, DateTime.utc(2027, 9, 23)),
      match(1, 2, DateTime.utc(2027, 10, 5)),
      match(2, 1, DateTime.utc(2027, 11, 11)),
    ];
    CountryMatch? at(DateTime now) => featuredMatch(matches, september, now);
    expect(at(DateTime.utc(2027, 9, 21)), matches[0]);
    expect(at(DateTime.utc(2027, 9, 23)), matches[0]);
    expect(at(DateTime.utc(2027, 10, 5)), matches[1]);
    expect(at(DateTime.utc(2027, 11, 20)), matches[1]); // not of another break
    expect(
      featuredMatch(const [], september, DateTime.utc(2027, 9, 21)),
      isNull,
    );
  });
}
