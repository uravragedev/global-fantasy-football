import 'package:app/domain/models/enums.dart';
import 'package:app/domain/models/squad.dart';
import 'package:app/domain/rules/transfer_rules.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'team.freezed.dart';

/// What a card shows about a player. The rules only need [SquadPlayer].
@freezed
abstract class PlayerInfo with _$PlayerInfo {
  const factory PlayerInfo({
    required String name,
    required int clubId,
    required String clubShortName,
    required int primaryColour, // 0xFFRRGGBB
    required int secondaryColour,
    required Availability availability,

    /// First match of the gameweek. Null when there is none.
    String? opponent,
    @Default(false) bool isHome,
  }) = _PlayerInfo;

  const PlayerInfo._();

  String get surname => name.split(' ').last;

  bool get isUnavailable => switch (availability) {
    Availability.injured ||
    Availability.suspended ||
    Availability.left => true,
    Availability.available || Availability.doubtful => false,
  };
}

/// The user's squad in one gameweek, with everything the Team screen shows.
@freezed
abstract class Team with _$Team {
  const factory Team({
    required Squad squad,
    required Map<int, PlayerInfo> info,
    required int gameweekNumber,

    /// Null while the gameweek is being closed.
    DateTime? closesAt,
  }) = _Team;

  const Team._();

  bool isOpenAt(DateTime now) => closesAt != null && now.isBefore(closesAt!);
}

/// A player who can be signed.
typedef MarketPlayer = ({IncomingPlayer player, PlayerInfo info});
