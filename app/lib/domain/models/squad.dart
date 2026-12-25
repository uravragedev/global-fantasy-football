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
    DateTime? locksAt, // null = no fixture this gameweek
  }) = _SquadPlayer;

  const SquadPlayer._();

  bool get isStarter => slot <= 11;

  bool isLockedAt(DateTime now) =>
      isEligible && locksAt != null && !now.isBefore(locksAt!);

  int get sellPriceTenths => currentPriceTenths <= purchasePriceTenths
      ? currentPriceTenths
      : purchasePriceTenths + (currentPriceTenths - purchasePriceTenths) ~/ 2;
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
}
