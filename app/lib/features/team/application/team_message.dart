import 'package:app/core/app_failure.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'team_message.g.dart';

/// The code of the last failed save. It outlives a reload of the squad.
@Riverpod(keepAlive: true)
class TeamMessage extends _$TeamMessage {
  @override
  String? build() => null;

  void show(AppFailure failure) => state = failure.code;

  void clear() => state = null;
}
