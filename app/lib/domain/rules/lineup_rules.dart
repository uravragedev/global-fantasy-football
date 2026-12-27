import 'package:app/domain/models/enums.dart';
import 'package:app/domain/models/squad.dart';

enum SwapProblem {
  /// Both players start, so the swap would change nothing.
  sameZone,
  locked,
  goalkeeperOnly,
  formation,

  /// The Spotlight player must stay in the starting eleven.
  spotlight,
}

/// Each line has one to five starters. Together they make ten.
bool isValidFormation(int def, int mid, int fwd) =>
    [def, mid, fwd].every((count) => count >= 1 && count <= 5) &&
    def + mid + fwd == 10;

/// Returns null when the swap is legal. Mirrors `save_lineup` in docs/04.
SwapProblem? checkSwap(Squad squad, int aId, int bId, DateTime now) {
  final a = squad.player(aId);
  final b = squad.player(bId);

  if (a.isStarter && b.isStarter) return SwapProblem.sameZone;
  if (a.isLockedAt(now) || b.isLockedAt(now)) return SwapProblem.locked;
  if ((a.position == Position.gk) != (b.position == Position.gk)) {
    return SwapProblem.goalkeeperOnly;
  }
  if (a.isStarter == b.isStarter) return null; // bench order

  final leaving = a.isStarter ? a : b;
  final entering = a.isStarter ? b : a;
  if (leaving.playerId == squad.spotlightPlayerId) return SwapProblem.spotlight;
  // The armband would move, and it cannot after either match has started.
  final hasArmband =
      leaving.playerId == squad.captainId ||
      leaving.playerId == squad.viceCaptainId;
  if (hasArmband && (a.hasStartedAt(now) || b.hasStartedAt(now))) {
    return SwapProblem.locked;
  }

  int count(Position position) =>
      squad.players.where((p) => p.isStarter && p.position == position).length -
      (leaving.position == position ? 1 : 0) +
      (entering.position == position ? 1 : 0);

  final isValid = isValidFormation(
    count(Position.def),
    count(Position.mid),
    count(Position.fwd),
  );
  return isValid ? null : SwapProblem.formation;
}

/// Exchanges two slots. A leaving captain or vice-captain hands the armband
/// to the entering player. Call [checkSwap] first.
Squad applySwap(Squad squad, int aId, int bId) {
  final a = squad.player(aId);
  final b = squad.player(bId);
  final players = [
    for (final p in squad.players)
      if (p.playerId == aId)
        p.copyWith(slot: b.slot)
      else if (p.playerId == bId)
        p.copyWith(slot: a.slot)
      else
        p,
  ];
  if (a.isStarter == b.isStarter) return squad.copyWith(players: players);

  final leaving = a.isStarter ? a.playerId : b.playerId;
  final entering = a.isStarter ? b.playerId : a.playerId;
  int armband(int holder) => holder == leaving ? entering : holder;
  return squad.copyWith(
    players: players,
    captainId: armband(squad.captainId),
    viceCaptainId: armband(squad.viceCaptainId),
  );
}

enum ArmbandProblem { notStarting, locked, spotlight }

/// Whether [playerId] can become captain or vice-captain.
ArmbandProblem? checkArmband(
  Squad squad,
  int playerId,
  DateTime now, {
  required bool isCaptain,
}) {
  final player = squad.player(playerId);
  final holder = squad.player(
    isCaptain ? squad.captainId : squad.viceCaptainId,
  );
  if (!player.isStarter) return ArmbandProblem.notStarting;
  if (player.hasStartedAt(now) || holder.hasStartedAt(now)) {
    return ArmbandProblem.locked;
  }
  // Spotlight and captain never double each other. The old holder may take
  // the other armband, so he is checked as well.
  final swapsArmbands =
      playerId == (isCaptain ? squad.viceCaptainId : squad.captainId);
  final newCaptain = isCaptain
      ? playerId
      : (swapsArmbands ? holder.playerId : squad.captainId);
  return newCaptain == squad.spotlightPlayerId
      ? ArmbandProblem.spotlight
      : null;
}

/// Gives the armband away. Captain and vice-captain trade places when one of
/// them gets the other's armband. Call [checkArmband] first.
Squad applyArmband(Squad squad, int playerId, {required bool isCaptain}) {
  final (captain, vice) = (squad.captainId, squad.viceCaptainId);
  return isCaptain
      ? squad.copyWith(
          captainId: playerId,
          viceCaptainId: playerId == vice ? captain : vice,
        )
      : squad.copyWith(
          viceCaptainId: playerId,
          captainId: playerId == captain ? vice : captain,
        );
}
