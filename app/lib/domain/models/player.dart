import 'package:app/domain/models/enums.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'player.freezed.dart';

/// Money is stored in tenths of a million (6.1M -> 61) to avoid double errors.
@freezed
abstract class Player with _$Player {
  const factory Player({
    required int id,
    required String name,
    required String searchName,
    required Position position,
    required int clubId,
    required int leagueId,
    required int priceTenths,
    required int priceDeltaTenths,
    required double ownershipPct,
    required double form,
    required double expectedPoints,
    required Availability availability,
    required bool isSelectable,
    required int avatarSeed,
    int? age,
    String? nationality,
    double? xgPer90, // estimate when League.hasXg is false
    double? xaPer90, // always an estimate
  }) = _Player;
}
