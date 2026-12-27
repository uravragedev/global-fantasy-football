import 'dart:math';

import 'package:app/domain/models/enums.dart';
import 'package:app/domain/models/squad.dart';
import 'package:app/domain/rules/transfer_rules.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'squad_draft.freezed.dart';

/// Places in each outfield line of the Edit squad pitch.
const placesPerLine = 5;
const _benchPlaces = 4; // one goalkeeper, then three outfield players

/// Which of the five places hold the players of a line. Every line stays
/// centred, and empty places are spread evenly around the players.
List<int> centredPlaces(int players) => switch (players) {
  0 => const [],
  1 => const [2],
  2 => const [1, 3],
  3 => const [1, 2, 3],
  4 => const [0, 1, 3, 4],
  _ => const [0, 1, 2, 3, 4],
};

enum DraftProblem { locked, lineFull, benchFull, alreadyIn, wrongPlace }

/// What still has to change before the squad can be saved.
enum GapKind {
  startingGoalkeeper,
  emptyLine,
  tooFewStarters,
  tooManyStarters,
  benchGoalkeeper,
  tooFewOnBench,
}

typedef DraftGap = ({GapKind kind, int count});

class DraftReview {
  const DraftReview({
    required this.gaps,
    required this.problems,
    required this.playerCount,
    required this.starterCount,
    required this.bankTenths,
    required this.newPlayers,
    required this.hitPoints,
    required this.isFree,
  });

  /// In the order in which they should be explained.
  final List<DraftGap> gaps;
  final Set<TransferProblem> problems;
  final int playerCount;
  final int starterCount;
  final int bankTenths;
  final int newPlayers;
  final int hitPoints;

  /// Entry gameweek or wildcard: transfers cost nothing.
  final bool isFree;

  bool get canSave => gaps.isEmpty && problems.isEmpty;
}

/// A squad that is being edited. It may break any rule until it is saved.
@freezed
abstract class SquadDraft with _$SquadDraft {
  const factory SquadDraft({
    required Squad original,
    required List<int> starters,

    /// Slots 12 to 15. A place keeps its number, because a locked player may
    /// not change his.
    required List<int?> bench,
    @Default(<int, IncomingPlayer>{}) Map<int, IncomingPlayer> incoming,
  }) = _SquadDraft;

  const SquadDraft._();

  factory SquadDraft.of(Squad squad) {
    final ids = squad.idsInSlotOrder;
    return SquadDraft(
      original: squad,
      starters: ids.sublist(0, 11),
      bench: ids.sublist(11),
    );
  }

  Iterable<int> get _ids => starters.followedBy(bench.nonNulls);

  bool contains(int id) => _ids.contains(id);

  bool isNew(int id) => incoming.containsKey(id);

  bool get hasChanges {
    final before = SquadDraft.of(original);
    return !_sameItems(starters.toSet(), before.starters.toSet()) ||
        bench.indexed.any((place) => place.$2 != before.bench[place.$1]);
  }

  Position positionOf(int id) =>
      incoming[id]?.position ?? original.player(id).position;

  bool isLocked(int id, DateTime now) =>
      incoming[id]?.isLockedAt(now) ?? original.player(id).isLockedAt(now);

  List<int> line(Position position) =>
      starters.where((id) => positionOf(id) == position).toList();

  static int placesIn(Position position) =>
      position == Position.gk ? 1 : placesPerLine;

  /// The first place on the bench for this position, or null when full.
  int? _freeBenchPlace(Position position) {
    if (position == Position.gk) return bench.first == null ? 0 : null;
    final place = bench.indexWhere((id) => id == null, 1);
    return place < 0 ? null : place;
  }

  DraftProblem? checkRemove(int id, DateTime now) =>
      isLocked(id, now) ? DraftProblem.locked : null;

  SquadDraft remove(int id) => copyWith(
    starters: [
      for (final starter in starters)
        if (starter != id) starter,
    ],
    bench: [
      for (final other in bench)
        if (other == id) null else other,
    ],
    incoming: {...incoming}..remove(id),
  );

  /// Between the pitch and the bench. The two goalkeepers trade places.
  DraftProblem? checkMove(int id, DateTime now) {
    if (isLocked(id, now)) return DraftProblem.locked;
    final position = positionOf(id);
    if (position == Position.gk) {
      final other = starters.contains(id)
          ? bench.first
          : line(Position.gk).firstOrNull;
      return other != null && isLocked(other, now) ? DraftProblem.locked : null;
    }
    if (starters.contains(id)) {
      return _freeBenchPlace(position) == null ? DraftProblem.benchFull : null;
    }
    return line(position).length >= placesPerLine
        ? DraftProblem.lineFull
        : null;
  }

  SquadDraft move(int id) {
    final position = positionOf(id);
    if (position == Position.gk) {
      final starting = line(Position.gk).firstOrNull;
      final reserve = bench.first;
      return copyWith(
        starters: [
          for (final starter in starters)
            if (starter != starting) starter,
          ?reserve,
        ],
        bench: [starting, ...bench.skip(1)],
      );
    }
    if (starters.contains(id)) {
      final place = _freeBenchPlace(position)!;
      return copyWith(
        starters: [
          for (final starter in starters)
            if (starter != id) starter,
        ],
        bench: [...bench]..[place] = id,
      );
    }
    return copyWith(
      starters: [...starters, id],
      bench: [
        for (final other in bench)
          if (other == id) null else other,
      ],
    );
  }

  /// [benchPlace] is an index of [bench]. Null means the pitch.
  DraftProblem? checkAdd(
    IncomingPlayer player,
    DateTime now, {
    int? benchPlace,
  }) {
    if (contains(player.playerId)) return DraftProblem.alreadyIn;
    if (player.isLockedAt(now)) return DraftProblem.locked;
    final isGoalkeeper = player.position == Position.gk;
    if (benchPlace != null) {
      if (bench[benchPlace] != null) return DraftProblem.benchFull;
      return isGoalkeeper == (benchPlace == 0) ? null : DraftProblem.wrongPlace;
    }
    return line(player.position).length >= placesIn(player.position)
        ? DraftProblem.lineFull
        : null;
  }

  SquadDraft add(IncomingPlayer player, {int? benchPlace}) {
    final id = player.playerId;
    final isBack = original.players.any((p) => p.playerId == id);
    return copyWith(
      starters: benchPlace == null ? [...starters, id] : starters,
      bench: benchPlace == null ? bench : ([...bench]..[benchPlace] = id),
      incoming: isBack ? incoming : {...incoming, id: player},
    );
  }

  /// Slot order. Only for a complete squad.
  List<int> get playerIds => [
    for (final position in Position.values) ...line(position),
    ...bench.nonNulls,
  ];

  /// Captain and vice-captain. A leaver hands over to the vice-captain, then
  /// to the most expensive starter who can still take it.
  (int, int) armbands(DateTime now) {
    int price(int id) =>
        incoming[id]?.priceTenths ?? original.player(id).currentPriceTenths;
    bool hasStarted(int id) =>
        incoming[id]?.isLockedAt(now) ?? original.player(id).hasStartedAt(now);
    final candidates =
        starters
            .where((id) => !hasStarted(id) && id != original.spotlightPlayerId)
            .toList()
          ..sort((a, b) => price(b).compareTo(price(a)));
    int next(Set<int> taken) => candidates.firstWhere(
      (id) => !taken.contains(id),
      orElse: () => starters.firstWhere((id) => !taken.contains(id)),
    );

    final (captain, vice) = (original.captainId, original.viceCaptainId);
    final keepsVice = starters.contains(vice);
    if (starters.contains(captain)) {
      return (captain, keepsVice ? vice : next({captain}));
    }
    final newCaptain = keepsVice && candidates.contains(vice)
        ? vice
        : next({if (keepsVice) vice});
    return (
      newCaptain,
      keepsVice && newCaptain != vice ? vice : next({newCaptain}),
    );
  }

  DraftReview review(DateTime now) {
    final gaps = <DraftGap>[
      if (line(Position.gk).isEmpty)
        (kind: GapKind.startingGoalkeeper, count: 1),
      if ([
        Position.def,
        Position.mid,
        Position.fwd,
      ].any((position) => line(position).isEmpty))
        (kind: GapKind.emptyLine, count: 1),
      if (starters.length < 11)
        (kind: GapKind.tooFewStarters, count: 11 - starters.length),
      if (starters.length > 11)
        (kind: GapKind.tooManyStarters, count: starters.length - 11),
      if (bench.first == null) (kind: GapKind.benchGoalkeeper, count: 1),
      if (bench.skip(1).nonNulls.length case final count
          when count < _benchPlaces - 1)
        (kind: GapKind.tooFewOnBench, count: _benchPlaces - 1 - count),
    ];
    final leaving = [
      for (final p in original.players)
        if (!contains(p.playerId)) p,
    ];
    final bank =
        original.bankTenths +
        leaving.fold<int>(0, (sum, p) => sum + p.sellPriceTenths) -
        incoming.values.fold<int>(0, (sum, p) => sum + p.costTenths);
    // While players are missing, the cost covers those already signed.
    final arriving = incoming.values.toList();
    final pairs = <TransferPair>[
      for (var i = 0; i < min(leaving.length, arriving.length); i++)
        (outId: leaving[i].playerId, incoming: arriving[i]),
    ];
    final preview = pairs.isEmpty
        ? null
        : previewTransfers(original, pairs, now, isSquadEdit: true);
    return DraftReview(
      gaps: gaps,
      problems: {
        if (gaps.isEmpty && preview != null) ...preview.problems,
        if (bank < 0) TransferProblem.overBudget,
      },
      playerCount: _ids.length,
      starterCount: starters.length,
      bankTenths: bank,
      newPlayers: incoming.length,
      hitPoints: preview?.hitPoints ?? 0,
      isFree: original.isEntryGameweek || original.chip == Chip.wildcard,
    );
  }

  static bool _sameItems(Set<int> a, Set<int> b) =>
      a.length == b.length && a.containsAll(b);
}
