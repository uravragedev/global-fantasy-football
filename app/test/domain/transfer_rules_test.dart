import 'package:app/domain/models/enums.dart';
import 'package:app/domain/models/squad.dart';
import 'package:app/domain/rules/transfer_rules.dart';
import 'package:flutter_test/flutter_test.dart';

import 'squad_builder.dart';

IncomingPlayer forward({
  int id = 100,
  int clubId = 100,
  int price = 60,
  Position position = Position.fwd,
  bool isSelectable = true,
  int? cardDiscountPct,
  DateTime? locksAt,
}) => IncomingPlayer(
  playerId: id,
  position: position,
  clubId: clubId,
  priceTenths: price,
  isSelectable: isSelectable,
  cardDiscountPct: cardDiscountPct,
  locksAt: locksAt,
);

void main() {
  TransferPreview preview(Squad squad, List<TransferPair> pairs) =>
      previewTransfers(squad, pairs, now);

  group('sell price', () {
    for (final (bought, current, expected) in const [
      (60, 73, 66),
      (60, 55, 55),
      (60, 60, 60),
      (60, 61, 60),
      (45, 90, 67),
    ]) {
      test('bought at $bought, now $current, sells for $expected', () {
        final squad = buildSquad(
          edit: {
            10: (p) => p.copyWith(
              purchasePriceTenths: bought,
              currentPriceTenths: current,
            ),
          },
        );
        expect(squad.players[9].sellPriceTenths, expected);
      });
    }
  });

  group('card players', () {
    test('cost the discounted price, rounded to 0.1M', () {
      expect(cardPriceTenths(100, 11), 89);
      expect(cardPriceTenths(61, 5), 58); // 57.95
      expect(cardPriceTenths(50, 15), 43); // 42.5 rounds up
    });

    for (final (current, expected) in const [
      (100, 89), // no change, no profit
      (103, 90),
      (95, 84),
      (5, 0),
    ]) {
      test('signed at 89 with a market price of 100, now $current', () {
        final squad = buildSquad(
          edit: {
            10: (p) => p.copyWith(
              purchasePriceTenths: 89,
              cardMarketPriceTenths: 100,
              currentPriceTenths: current,
            ),
          },
        );
        expect(squad.players[9].sellPriceTenths, expected);
      });
    }
  });

  group('squad edit', () {
    TransferPreview edit(Squad squad, List<TransferPair> pairs) =>
        previewTransfers(squad, pairs, now, isSquadEdit: true);

    test('may change position at the normal cost', () {
      final result = edit(buildSquad(freeTransfers: 1), [
        (outId: 15, incoming: forward(position: Position.def)),
        (
          outId: 11,
          incoming: forward(id: 101, clubId: 101, position: Position.mid),
        ),
      ]);
      expect(result.isAllowed, isTrue);
      expect(result.kinds, [TransferKind.free, TransferKind.hit]);
    });

    test('must keep exactly two goalkeepers', () {
      expect(
        edit(buildSquad(), [
          (outId: 15, incoming: forward(position: Position.gk)),
        ]).problems,
        {TransferProblem.composition},
      );
      expect(edit(buildSquad(), [(outId: 12, incoming: forward())]).problems, {
        TransferProblem.composition,
      });
    });

    test('rejects a player who can no longer be picked', () {
      expect(
        edit(buildSquad(), [
          (outId: 15, incoming: forward(isSelectable: false)),
        ]).problems,
        {TransferProblem.unavailable},
      );
    });

    test('charges the card price and allows three card players', () {
      SquadPlayer signed(SquadPlayer p) =>
          p.copyWith(cardMarketPriceTenths: 60);
      final pair = (
        outId: 15,
        incoming: forward(price: 78, cardDiscountPct: 11),
      );
      final two = buildSquad(edit: {2: signed, 3: signed});
      final three = buildSquad(edit: {2: signed, 3: signed, 4: signed});
      expect(edit(two, [pair]).isAllowed, isTrue);
      expect(edit(two, [pair]).bankAfterTenths, 1); // 10 + 60 - 69
      expect(edit(three, [pair]).problems, {TransferProblem.cardLimit});
      // One card player may replace another.
      expect(
        edit(three, [(outId: 4, incoming: pair.incoming)]).isAllowed,
        isTrue,
      );
    });
  });

  group('cost', () {
    test('uses free transfers first, then charges 4 points each', () {
      final result = preview(buildSquad(freeTransfers: 1), [
        (outId: 10, incoming: forward()),
        (outId: 11, incoming: forward(id: 101, clubId: 101)),
      ]);
      expect(result.isAllowed, isTrue);
      expect(result.kinds, [TransferKind.free, TransferKind.hit]);
      expect((result.hitPoints, result.freeTransfersAfter), (4, 0));
    });

    test('uses relief transfers only for players in dormant leagues', () {
      final squad = buildSquad(
        reliefTransfers: 2,
        edit: {10: (p) => p.copyWith(isLeagueDormant: true)},
      );
      final result = preview(squad, [
        (outId: 10, incoming: forward()),
        (outId: 11, incoming: forward(id: 101, clubId: 101)),
      ]);
      expect(result.kinds, [TransferKind.relief, TransferKind.free]);
      expect(result.reliefTransfersAfter, 1);
    });

    test('is free in the first gameweek and with a wildcard', () {
      final pairs = [(outId: 10, incoming: forward())];
      final entry = buildSquad(freeTransfers: 0, isEntryGameweek: true);
      final wildcard = buildSquad(freeTransfers: 0, chip: Chip.wildcard);
      expect(preview(entry, pairs).kinds, [TransferKind.entry]);
      expect(preview(wildcard, pairs).kinds, [TransferKind.wildcard]);
    });

    test('adds up the bank', () {
      final result = preview(buildSquad(), [
        (outId: 10, incoming: forward(price: 65)),
      ]);
      expect(result.bankAfterTenths, 5);
    });
  });

  group('problems', () {
    void expectProblem(
      TransferProblem problem,
      List<TransferPair> pairs, {
      Squad? squad,
    }) {
      expect(preview(squad ?? buildSquad(), pairs).problems, {problem});
    }

    test('empty or repeated players', () {
      expectProblem(TransferProblem.invalid, []);
      expect(
        preview(buildSquad(), [
          (outId: 10, incoming: forward()),
          (outId: 11, incoming: forward()),
        ]).problems,
        contains(TransferProblem.invalid),
      );
    });

    test('player out is not owned', () {
      expectProblem(TransferProblem.notOwned, [
        (outId: 999, incoming: forward()),
      ]);
    });

    test('player in is already owned', () {
      expectProblem(TransferProblem.alreadyOwned, [
        (outId: 10, incoming: forward(id: 11, clubId: 11)),
      ]);
    });

    test('wrong position, or no longer selectable', () {
      expectProblem(TransferProblem.positionMismatch, [
        (outId: 10, incoming: forward(position: Position.mid)),
      ]);
      expectProblem(TransferProblem.positionMismatch, [
        (outId: 10, incoming: forward(isSelectable: false)),
      ]);
    });

    test('either player is locked', () {
      expectProblem(TransferProblem.locked, [
        (outId: 10, incoming: forward(locksAt: past)),
      ]);
      expectProblem(TransferProblem.locked, [
        (outId: 10, incoming: forward()),
      ], squad: buildSquad(edit: {10: (p) => p.copyWith(locksAt: past)}));
    });

    test('Spotlight player cannot leave', () {
      expectProblem(TransferProblem.spotlight, [
        (outId: 10, incoming: forward()),
      ], squad: buildSquad(spotlightPlayerId: 10));
    });

    test('over budget by 0.1', () {
      expect(
        preview(buildSquad(), [
          (outId: 10, incoming: forward(price: 70)),
        ]).isAllowed,
        isTrue,
      );
      expectProblem(TransferProblem.overBudget, [
        (outId: 10, incoming: forward(price: 71)),
      ]);
    });

    test('fourth player from one club', () {
      final squad = buildSquad(
        edit: {
          for (final slot in [2, 3, 4]) slot: (p) => p.copyWith(clubId: 50),
        },
      );
      expectProblem(TransferProblem.clubLimit, [
        (outId: 10, incoming: forward(clubId: 50)),
      ], squad: squad);
      // Fine when one of the three leaves in the same move.
      expect(
        preview(squad, [
          (outId: 10, incoming: forward(clubId: 50)),
          (
            outId: 2,
            incoming: forward(id: 101, clubId: 101, position: Position.def),
          ),
        ]).isAllowed,
        isTrue,
      );
    });
  });
}
