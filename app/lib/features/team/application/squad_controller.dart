import 'dart:async';

import 'package:app/core/app_failure.dart';
import 'package:app/core/no_retry.dart';
import 'package:app/core/session/session_controller.dart';
import 'package:app/core/time/clock_provider.dart';
import 'package:app/domain/models/squad.dart';
import 'package:app/domain/models/team.dart';
import 'package:app/domain/rules/lineup_rules.dart';
import 'package:app/features/team/application/team_message.dart';
import 'package:app/features/team/data/squad_repository.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'squad_controller.freezed.dart';
part 'squad_controller.g.dart';

enum SaveStatus { idle, unsaved, saving, saved }

@freezed
abstract class TeamState with _$TeamState {
  const factory TeamState({
    required Team team,

    /// Locks are judged at this time. It moves on at every kickoff.
    required DateTime asOf,
    @Default(SaveStatus.idle) SaveStatus saveStatus,
  }) = _TeamState;

  const TeamState._();

  bool get isOpen => team.isOpenAt(asOf);
}

/// The user's squad. Changes show at once and are saved shortly after.
/// Null when the user has no squad.
@Riverpod(keepAlive: true, retry: noRetry)
class SquadController extends _$SquadController {
  static const saveDelay = Duration(milliseconds: 800);

  Timer? _saveTimer;
  Timer? _lockTimer;
  Future<void>? _saving;
  Squad? _saved;

  /// Counts the loads. A save must not touch a squad loaded after it began.
  int _load = 0;

  @override
  Future<TeamState?> build() async {
    _load++;
    _saving = null;
    // Another account, or a new or lost squad, means another team.
    ref.watch(
      sessionControllerProvider.select((s) => s == SessionStatus.ready),
    );
    // Leaving the app must not lose a change that is still waiting.
    final lifecycle = AppLifecycleListener(onHide: () => flush().ignore());
    ref.onDispose(() {
      _saveTimer?.cancel();
      _lockTimer?.cancel();
      lifecycle.dispose();
    });
    final team = await ref.watch(squadRepositoryProvider).fetchCurrent();
    if (team == null || !ref.mounted) return null;
    _saved = team.squad;
    final now = _now;
    _waitForNextLock(team, now);
    return TeamState(team: team, asOf: now);
  }

  DateTime get _now => ref.read(clockProvider).now();

  /// Returns a problem to show, or null when the swap was applied.
  SwapProblem? swap(int aId, int bId) {
    final squad = state.requireValue!.team.squad;
    final problem = checkSwap(squad, aId, bId, _now);
    if (problem == null) _change(applySwap(squad, aId, bId));
    return problem;
  }

  ArmbandProblem? giveArmband(int playerId, {required bool isCaptain}) {
    final squad = state.requireValue!.team.squad;
    final problem = checkArmband(squad, playerId, _now, isCaptain: isCaptain);
    if (problem == null) {
      _change(applyArmband(squad, playerId, isCaptain: isCaptain));
    }
    return problem;
  }

  void _change(Squad squad) {
    ref.read(teamMessageProvider.notifier).clear();
    _show(squad, SaveStatus.unsaved);
    _saveTimer?.cancel();
    _saveTimer = Timer(saveDelay, () => flush().ignore());
  }

  /// Saves what is waiting, and returns when everything is saved.
  Future<void> flush() {
    _saveTimer?.cancel();
    final load = _load;
    return _saving ??= _saveAll(load).whenComplete(() {
      if (load == _load) _saving = null;
    });
  }

  /// One request at a time. A change made during a request goes into the next
  /// one, with the version that the first one returned.
  Future<void> _saveAll(int load) async {
    while (ref.mounted) {
      final draft = state.value?.team.squad;
      if (draft == null || _isSaved(draft)) return;
      _show(draft, SaveStatus.saving);
      try {
        final version = await ref
            .read(squadRepositoryProvider)
            .saveLineup(draft);
        if (!ref.mounted) return;
        // The squad was loaded again, maybe without this change.
        if (load != _load) return ref.invalidateSelf();
        _saved = draft.copyWith(version: version);
        final latest = state.requireValue!.team.squad;
        _show(
          latest.copyWith(version: version),
          _isSaved(latest) ? SaveStatus.saved : SaveStatus.unsaved,
        );
      } on AppFailure catch (failure) {
        if (!ref.mounted || load != _load) return;
        ref.read(teamMessageProvider.notifier).show(failure);
        if (failure.code == 'SQUAD_NOT_FOUND') {
          // The owner removed this co-manager.
          ref.read(sessionControllerProvider.notifier).refresh().ignore();
        }
        if (failure.code == 'STALE_VERSION') {
          ref.invalidateSelf();
        } else {
          _show(_saved!, SaveStatus.idle);
        }
        return;
      }
    }
  }

  bool _isSaved(Squad squad) {
    final saved = _saved!;
    return squad.captainId == saved.captainId &&
        squad.viceCaptainId == saved.viceCaptainId &&
        squad.players.every((p) => saved.player(p.playerId).slot == p.slot);
  }

  void _show(Squad squad, SaveStatus status) {
    final current = state.requireValue!;
    state = AsyncData(
      current.copyWith(
        team: current.team.copyWith(squad: squad),
        asOf: _now,
        saveStatus: status,
      ),
    );
  }

  void _waitForNextLock(Team team, DateTime now) {
    final next = [
      team.closesAt,
      for (final player in team.squad.players) player.locksAt,
    ].nonNulls.where((time) => time.isAfter(now)).toList()..sort();
    if (next.isEmpty) return;
    _lockTimer = Timer(next.first.difference(now), () {
      final current = state.value;
      if (current == null) return;
      final time = _now;
      state = AsyncData(current.copyWith(asOf: time));
      _waitForNextLock(current.team, time);
    });
  }
}
