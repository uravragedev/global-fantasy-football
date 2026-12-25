import 'package:app/domain/models/analytics.dart';
import 'package:app/domain/models/points.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('LivePlayerScore reads a compact row from the live file', () {
    final score = LivePlayerScore.fromRow(const [7.2, 63, 1]);
    expect((score.points, score.minutes, score.fixturesPlayed), (7.2, 63, 1));
  });

  test('PlayerAnalytics reads snake_case JSON', () {
    final analytics = PlayerAnalytics.fromJson(const {
      'player_id': 1,
      'role': 'ST',
      'minutes_sample': 449,
      'per90': {'goals': 0.5},
      'pct_league': <String, dynamic>{},
      'pct_global': <String, dynamic>{},
      'attributes': <String, dynamic>{'finishing': 91},
      'form': 6,
      'value_score': 1.2,
    });
    expect(analytics.attributes['finishing'], 91);
    expect(analytics.hasPercentiles, isFalse);
    expect(analytics.copyWith(minutesSample: 450).hasPercentiles, isTrue);
  });
}
