import 'package:app/core/app_failure.dart';
import 'package:app/core/clock/clock_provider.dart';
import 'package:app/domain/models/enums.dart';
import 'package:app/domain/models/team.dart';
import 'package:app/domain/rules/squad_draft.dart';
import 'package:app/features/team/application/squad_controller.dart';
import 'package:app/features/team/application/team_message.dart';
import 'package:app/features/team/data/squad_repository.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'edit_squad_controller.freezed.dart';
part 'edit_squad_controller.g.dart';

@freezed
abstract class EditSquadState with _$EditSquadState {
  const factory EditSquadState({
    required SquadDraft draft,
    required Map<int, PlayerInfo> info,
    @Default(false) bool isSaving,
    String? failureCode,
  }) = _EditSquadState;
}

/// A draft of the squad. Nothing leaves the phone before [save].
@riverpod
class EditSquadController extends _$EditSquadController {
  /// Read once: the squad must be loaded, and a later reload must not wipe
  /// the draft.
  @override
  EditSquadState build() {
    final team = ref.read(squadControllerProvider).requireValue!.team;
    return EditSquadState(draft: SquadDraft.of(team.squad), info: team.info);
  }

  DateTime get _now => ref.read(clockProvider).now();

  DraftProblem? remove(int id) => _apply(
    state.draft.checkRemove(id, _now),
    () => state.draft.remove(id),
  );

  DraftProblem? move(int id) =>
      _apply(state.draft.checkMove(id, _now), () => state.draft.move(id));

  DraftProblem? add(MarketPlayer market, {int? benchPlace}) {
    final problem = state.draft.checkAdd(
      market.player,
      _now,
      benchPlace: benchPlace,
    );
    if (problem == null) {
      state = state.copyWith(
        info: {...state.info, market.player.playerId: market.info},
      );
    }
    return _apply(
      problem,
      () => state.draft.add(market.player, benchPlace: benchPlace),
    );
  }

  DraftProblem? _apply(DraftProblem? problem, SquadDraft Function() change) {
    if (problem == null) {
      state = state.copyWith(draft: change(), failureCode: null);
    }
    return problem;
  }

  /// True when the editor can be closed.
  Future<bool> save() async {
    final now = _now;
    final draft = state.draft;
    if (state.isSaving || !draft.review(now).canSave) return false;
    if (!draft.hasChanges) return true;
    state = state.copyWith(isSaving: true, failureCode: null);
    final (captainId, viceCaptainId) = draft.armbands(now);
    try {
      await ref
          .read(squadRepositoryProvider)
          .saveSquad(
            draft.original,
            playerIds: draft.playerIds,
            captainId: captainId,
            viceCaptainId: viceCaptainId,
          );
    } on AppFailure catch (failure) {
      if (!ref.mounted) return false;
      // The draft was built on an old squad, so it cannot be saved any more.
      if (failure.code == 'STALE_VERSION') {
        ref.read(teamMessageProvider.notifier).show(failure.code);
        ref.invalidate(squadControllerProvider);
        return true;
      }
      state = state.copyWith(isSaving: false, failureCode: failure.code);
      return false;
    }
    if (!ref.mounted) return false;
    ref.read(teamMessageProvider.notifier).clear();
    ref.invalidate(squadControllerProvider);
    return true;
  }
}

/// Results of the player picker. Waits for a short break in the typing.
@riverpod
Future<List<MarketPlayer>> playerSearch(
  Ref ref,
  int gameweekId,
  Position position,
  String query,
) async {
  if (query.isNotEmpty) {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (!ref.mounted) return const [];
  }
  return ref
      .watch(squadRepositoryProvider)
      .searchPlayers(
        gameweekId: gameweekId,
        position: position,
        query: query,
      );
}
