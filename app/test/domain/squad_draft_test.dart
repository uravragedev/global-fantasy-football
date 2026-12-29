import 'package:app/domain/models/enums.dart';
import 'package:app/domain/models/squad.dart';
import 'package:app/domain/rules/squad_draft.dart';
import 'package:app/domain/rules/transfer_rules.dart';
import 'package:flutter_test/flutter_test.dart';

import 'squad_builder.dart';

IncomingPlayer player(int id, Position position, {int price = 50}) =>
    IncomingPlayer(
      playerId: id,
      position: position,
      clubId: id,
      priceTenths: price,
    );

void main() {
  SquadPlayer started(SquadPlayer p) => p.copyWith(locksAt: past);
  List<GapKind> gaps(SquadDraft draft) => [
    for (final gap in draft.review(now).gaps) gap.kind,
  ];

  test('every line is centred in its five places', () {
    for (var count = 0; count <= 5; count++) {
      final places = centredPlaces(count);
      expect(places, hasLength(count));
      // The same places seen from the other side.
      expect(places.map((place) => 4 - place).toSet(), places.toSet());
    }
  });

  test('an untouched draft can be saved and has no changes', () {
    final draft = SquadDraft.of(buildSquad());
    final review = draft.review(now);
    expect(review.canSave, isTrue);
    expect(draft.hasChanges, isFalse);
    expect(draft.playerIds, List.generate(15, (i) => i + 1));
    expect(draft.armbands(now), (10, 6));
    expect(
      (review.newPlayers, review.hitPoints, review.bankTenths),
      (0, 0, 10),
    );
  });

  test('a new shape keeps slot order: goalkeeper, lines, bench', () {
    // Two defenders and a forward leave. Three midfielders come.
    var draft = SquadDraft.of(buildSquad()).remove(2).remove(3).remove(15);
    expect(draft.review(now).gaps, [
      (kind: GapKind.tooFewStarters, count: 2),
      (kind: GapKind.tooFewOnBench, count: 1),
    ]);
    draft = draft
        .add(player(101, Position.mid))
        .add(player(102, Position.fwd))
        .add(player(103, Position.mid), benchPlace: 3);
    expect(draft.playerIds, [
      1, 4, 5, 6, 7, 8, 9, 101, 10, 11, 102, 12, 13, 14, 103, //
    ]);
    final review = draft.review(now);
    expect(review.canSave, isTrue);
    expect(review.newPlayers, 3);
    expect(review.hitPoints, 4); // two free transfers
    expect(review.bankTenths, 10 + 3 * 60 - 3 * 50);
  });

  test('explains each gap', () {
    final draft = SquadDraft.of(buildSquad());
    expect(gaps(draft.remove(1)), [
      GapKind.startingGoalkeeper,
      GapKind.tooFewStarters,
    ]);
    expect(gaps(draft.remove(12)), [GapKind.benchGoalkeeper]);
    expect(gaps(draft.remove(10).remove(11)), [
      GapKind.emptyLine,
      GapKind.tooFewStarters,
    ]);
    expect(gaps(draft.add(player(101, Position.mid))), [
      GapKind.tooManyStarters,
    ]);
  });

  test('moves between pitch and bench', () {
    final draft = SquadDraft.of(buildSquad());
    expect(draft.checkMove(2, now), DraftProblem.benchFull);
    final space = draft.remove(14);
    expect(space.checkMove(2, now), isNull);
    final moved = space.move(2);
    expect(moved.bench, [12, 13, 2, 15]); // the free place, not the end
    expect(moved.line(Position.def), [3, 4, 5]);
    expect(moved.move(15).line(Position.fwd), [10, 11, 15]);

    final full = draft.add(player(101, Position.def));
    expect(full.line(Position.def), hasLength(5));
    expect(full.checkMove(13, now), DraftProblem.lineFull);
    expect(
      full.checkAdd(player(102, Position.def), now),
      DraftProblem.lineFull,
    );
  });

  test('goalkeepers trade places', () {
    final draft = SquadDraft.of(buildSquad());
    final swapped = draft.move(1);
    expect(swapped.line(Position.gk), [12]);
    expect(swapped.bench.first, 1);
    expect(swapped.move(1).playerIds, draft.playerIds);
    // Also when there is only one.
    final alone = draft.remove(12).move(1);
    expect(alone.bench.first, 1);
    expect(gaps(alone), contains(GapKind.startingGoalkeeper));
  });

  test('checks what is added', () {
    final draft = SquadDraft.of(buildSquad()).remove(13);
    expect(
      draft.checkAdd(player(5, Position.def), now),
      DraftProblem.alreadyIn,
    );
    expect(
      draft.checkAdd(player(101, Position.gk), now, benchPlace: 1),
      DraftProblem.wrongPlace,
    );
    expect(
      draft.checkAdd(player(101, Position.def), now, benchPlace: 2),
      DraftProblem.benchFull,
    );
    expect(
      draft.checkAdd(
        IncomingPlayer(
          playerId: 101,
          position: Position.def,
          clubId: 1,
          priceTenths: 50,
          locksAt: past,
        ),
        now,
        benchPlace: 1,
      ),
      DraftProblem.locked,
    );
  });

  test('a player who comes back is not a transfer', () {
    final original = SquadDraft.of(buildSquad());
    final draft = original
        .remove(13)
        .add(player(13, Position.def, price: 90), benchPlace: 1);
    expect(draft.hasChanges, isFalse);
    expect(draft.review(now).newPlayers, 0);
    expect(draft.review(now).bankTenths, 10);
  });

  test('locked players stay where they are', () {
    final draft = SquadDraft.of(buildSquad(edit: {12: started, 14: started}));
    expect(draft.checkRemove(14, now), DraftProblem.locked);
    expect(draft.checkMove(14, now), DraftProblem.locked);
    expect(draft.checkMove(1, now), DraftProblem.locked); // the other is locked
    // The bench does not close up, because he may not change his place.
    expect(draft.remove(13).bench, [12, null, 14, 15]);
  });

  test('reports money, clubs and free gameweeks', () {
    SquadDraft swapFor(IncomingPlayer incoming, {bool isEntry = false}) =>
        SquadDraft.of(
          buildSquad(isEntryGameweek: isEntry, freeTransfers: 0),
        ).remove(11).add(incoming);
    expect(swapFor(player(101, Position.fwd, price: 71)).review(now).problems, {
      TransferProblem.overBudget,
    });
    final free = swapFor(player(101, Position.fwd), isEntry: true).review(now);
    expect((free.isFree, free.hitPoints), (true, 0));
    final sameClub = SquadDraft.of(
      buildSquad(
        edit: {
          for (final slot in [2, 3, 4]) slot: (p) => p.copyWith(clubId: 101),
        },
      ),
    ).remove(11).add(player(101, Position.fwd));
    expect(sameClub.review(now).problems, {TransferProblem.clubLimit});
  });

  group('armbands', () {
    test('go to the vice-captain, then to the most expensive starter', () {
      final squad = buildSquad(
        edit: {
          8: (p) => p.copyWith(currentPriceTenths: 90),
          9: (p) => p.copyWith(currentPriceTenths: 80),
        },
      );
      final draft = SquadDraft.of(squad);
      expect(draft.remove(10).armbands(now), (6, 8));
      expect(draft.remove(6).armbands(now), (10, 8));
      expect(draft.remove(10).remove(6).armbands(now), (8, 9));
    });

    test('skip players who have started, and the Spotlight player', () {
      final squad = buildSquad(
        chip: Chip.spotlight,
        spotlightPlayerId: 9,
        edit: {
          6: started,
          8: (p) => started(p).copyWith(currentPriceTenths: 90),
          9: (p) => p.copyWith(currentPriceTenths: 80),
          7: (p) => p.copyWith(currentPriceTenths: 70),
        },
      );
      expect(SquadDraft.of(squad).remove(10).armbands(now), (7, 6));
    });
  });
}
