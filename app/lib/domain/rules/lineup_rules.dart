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

SquadPlayer _find(Squad squad, int playerId) =>
    squad.players.firstWhere((p) => p.playerId == playerId);

/// Returns null when the swap is legal. Mirrors `save_lineup` in docs/04.
SwapProblem? checkSwap(Squad squad, int aId, int bId, DateTime now) {
  final a = _find(squad, aId);
  final b = _find(squad, bId);

  if (a.isStarter && b.isStarter) return SwapProblem.sameZone;
  if (a.isLockedAt(now) || b.isLockedAt(now)) return SwapProblem.locked;
  if ((a.position == Position.gk) != (b.position == Position.gk)) {
    return SwapProblem.goalkeeperOnly;
  }
  if (a.isStarter == b.isStarter) return null; // bench order

  final leaving = a.isStarter ? a : b;
  final entering = a.isStarter ? b : a;
  if (leaving.playerId == squad.spotlightPlayerId) return SwapProblem.spotlight;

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
  final a = _find(squad, aId);
  final b = _find(squad, bId);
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
