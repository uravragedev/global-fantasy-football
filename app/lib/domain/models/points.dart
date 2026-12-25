import 'package:freezed_annotation/freezed_annotation.dart';

part 'points.freezed.dart';
part 'points.g.dart';

@freezed
abstract class PointsLine with _$PointsLine {
  const factory PointsLine({
    required String key, // 'goal', 'assist', 'clean_sheet' ...
    required int count,
    required double base,
    required double mult,
    required double points,
  }) = _PointsLine;

  factory PointsLine.fromJson(Map<String, dynamic> json) =>
      _$PointsLineFromJson(json);
}

/// One row of live/{gameweek_id}.json: [points, minutes, fixtures_played].
@freezed
abstract class LivePlayerScore with _$LivePlayerScore {
  const factory LivePlayerScore({
    required double points,
    required int minutes,
    required int fixturesPlayed,
  }) = _LivePlayerScore;

  factory LivePlayerScore.fromRow(List<dynamic> row) => LivePlayerScore(
        points: (row[0] as num).toDouble(),
        minutes: (row[1] as num).toInt(),
        fixturesPlayed: (row[2] as num).toInt(),
      );
}
