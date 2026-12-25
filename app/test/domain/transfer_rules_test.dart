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
  DateTime? locksAt,
}) => IncomingPlayer(
  playerId: id,
  position: position,
  clubId: clubId,
  priceTenths: price,
  isSelectable: isSelectable,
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
      expectProblem(
        TransferProblem.locked,
        [(outId: 10, incoming: forward())],
        squad: buildSquad(edit: {10: (p) => p.copyWith(locksAt: past)}),
      );
    });

    test('Spotlight player cannot leave', () {
      expectProblem(
        TransferProblem.spotlight,
        [(outId: 10, incoming: forward())],
        squad: buildSquad(spotlightPlayerId: 10),
      );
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
      expectProblem(
        TransferProblem.clubLimit,
        [(outId: 10, incoming: forward(clubId: 50))],
        squad: squad,
      );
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
