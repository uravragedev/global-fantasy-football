import 'package:app/domain/models/enums.dart';
import 'package:app/domain/models/squad.dart';

final DateTime now = DateTime.utc(2027, 8, 14, 12);
final DateTime past = now.subtract(const Duration(hours: 1));

/// 4-4-2. Player IDs equal their slot (1-15) and every club is different.
/// Slot 10 is captain and slot 6 is vice-captain.
Squad buildSquad({
  Map<int, SquadPlayer Function(SquadPlayer)> edit = const {},
  int bankTenths = 10,
  int freeTransfers = 2,
  int reliefTransfers = 0,
  bool isEntryGameweek = false,
  Chip? chip,
  int? spotlightPlayerId,
}) {
  Position positionOf(int slot) => switch (slot) {
    1 || 12 => Position.gk,
    <= 5 || 13 => Position.def,
    <= 9 || 14 => Position.mid,
    _ => Position.fwd,
  };
  return Squad(
    id: 1,
    name: 'Test',
    gameweekId: 1,
    version: 1,
    bankTenths: bankTenths,
    freeTransfers: freeTransfers,
    reliefTransfers: reliefTransfers,
    isEntryGameweek: isEntryGameweek,
    chip: chip,
    spotlightPlayerId: spotlightPlayerId,
    captainId: 10,
    viceCaptainId: 6,
    players: [
      for (var slot = 1; slot <= 15; slot++)
        (edit[slot] ?? (p) => p)(
          SquadPlayer(
            playerId: slot,
            position: positionOf(slot),
            clubId: slot,
            purchasePriceTenths: 60,
            currentPriceTenths: 60,
            slot: slot,
            isEligible: true,
          ),
        ),
    ],
  );
}
