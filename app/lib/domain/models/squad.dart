import 'package:app/domain/models/enums.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'squad.freezed.dart';

@freezed
abstract class SquadPlayer with _$SquadPlayer {
  const factory SquadPlayer({
    required int playerId,
    required Position position,
    required int clubId,
    required int purchasePriceTenths,
    required int currentPriceTenths,
    required int slot, // 1-11 starters, 12 bench GK, 13-15 bench
    required bool isEligible,
    @Default(false) bool isLeagueDormant, // league in break or ended
    int? cardMarketPriceTenths, // market price when signed with a card
    DateTime? locksAt, // null = no fixture this gameweek
  }) = _SquadPlayer;

  const SquadPlayer._();

  bool get isStarter => slot <= 11;

  bool hasStartedAt(DateTime now) =>
      locksAt != null && !now.isBefore(locksAt!);

  bool isLockedAt(DateTime now) => isEligible && hasStartedAt(now);

  bool get isCardPlayer => cardMarketPriceTenths != null;

  /// Half of a rise is kept and a fall counts in full. A card player is
  /// measured from the market price on the day he was signed, so a discount
  /// can never be sold for a profit.
  int get sellPriceTenths {
    final change =
        currentPriceTenths - (cardMarketPriceTenths ?? purchasePriceTenths);
    final value = purchasePriceTenths + (change > 0 ? change ~/ 2 : change);
    return value < 0 ? 0 : value;
  }
}

@freezed
abstract class Squad with _$Squad {
  const factory Squad({
    required int id,
    required String name,
    required int gameweekId,
    required int version,
    required int bankTenths,
    required int freeTransfers,
    required int reliefTransfers,
    required List<SquadPlayer> players,
    required int captainId,
    required int viceCaptainId,
    Chip? chip,
    int? spotlightPlayerId,
    @Default(0) int hitPoints,
    @Default(false) bool isEntryGameweek,
  }) = _Squad;

  const Squad._();

  SquadPlayer player(int id) => players.firstWhere((p) => p.playerId == id);

  /// The order that `save_lineup` and `save_squad` expect.
  List<int> get idsInSlotOrder => [
    for (final p in [...players]..sort((a, b) => a.slot.compareTo(b.slot)))
      p.playerId,
  ];
}
