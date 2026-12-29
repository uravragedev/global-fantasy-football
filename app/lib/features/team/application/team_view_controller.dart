import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'team_view_controller.freezed.dart';
part 'team_view_controller.g.dart';

@freezed
abstract class TeamViewState with _$TeamViewState {
  const factory TeamViewState({
    @Default(false) bool isList,

    /// The player who is being swapped.
    int? movingId,

    /// He is dragged. Otherwise the user taps the other player.
    @Default(false) bool isDragging,
  }) = _TeamViewState;
}

@riverpod
class TeamViewController extends _$TeamViewController {
  @override
  TeamViewState build() => const TeamViewState();

  void showList({required bool value}) => state = state.copyWith(isList: value);

  void startMove(int playerId, {bool isDragging = false}) =>
      state = state.copyWith(movingId: playerId, isDragging: isDragging);

  void endMove() => state = state.copyWith(movingId: null, isDragging: false);
}
