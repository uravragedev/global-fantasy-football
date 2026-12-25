import 'package:freezed_annotation/freezed_annotation.dart';

part 'analytics.freezed.dart';
part 'analytics.g.dart';

@freezed
abstract class PlayerAnalytics with _$PlayerAnalytics {
  const factory PlayerAnalytics({
    required int playerId,
    required String role,
    required int minutesSample,
    required Map<String, double> per90,
    required Map<String, double> pctLeague,
    required Map<String, double> pctGlobal,
    required Map<String, double> attributes, // six radar axes
    required double form,
    required double valueScore,
  }) = _PlayerAnalytics;

  factory PlayerAnalytics.fromJson(Map<String, dynamic> json) =>
      _$PlayerAnalyticsFromJson(json);

  const PlayerAnalytics._();

  bool get hasPercentiles => minutesSample >= 450;
}
