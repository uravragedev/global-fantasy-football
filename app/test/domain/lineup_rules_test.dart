import 'package:app/domain/models/enums.dart';
import 'package:app/domain/rules/lineup_rules.dart';
import 'package:flutter_test/flutter_test.dart';

import 'squad_builder.dart';

void main() {
  group('isValidFormation', () {
    const valid = [
      (3, 4, 3), (3, 5, 2), (4, 3, 3), (4, 4, 2), //
      (4, 5, 1), (5, 2, 3), (5, 3, 2), (5, 4, 1), //
      (2, 5, 3), (5, 1, 4), (1, 5, 4), (1, 4, 5), (2, 3, 5), (4, 1, 5),
    ];
    const invalid = [
      (3, 6, 1), (4, 4, 3), (5, 5, 0), (0, 5, 5), //
      (6, 2, 2), (2, 2, 6), (3, 3, 3), (-1, 6, 5),
    ];

    for (final (d, m, f) in valid) {
      test('$d-$m-$f is valid', () {
        expect(isValidFormation(d, m, f), isTrue);
      });
    }
    for (final (d, m, f) in invalid) {
      test(
        '$d-$m-$f is not valid',
        () => expect(isValidFormation(d, m, f), isFalse),
      );
    }
  });

  group('checkSwap', () {
    test('allows a swap that keeps a valid formation', () {
      expect(checkSwap(buildSquad(), 5, 14, now), isNull); // 3-5-2
    });

    test('works in either order', () {
      expect(checkSwap(buildSquad(), 14, 5, now), isNull);
    });

    test('allows a new bench order', () {
      expect(checkSwap(buildSquad(), 13, 15, now), isNull);
    });

    test('reports two starters', () {
      expect(checkSwap(buildSquad(), 5, 9, now), SwapProblem.sameZone);
    });

    test('keeps goalkeepers in goal', () {
      expect(checkSwap(buildSquad(), 1, 13, now), SwapProblem.goalkeeperOnly);
      expect(checkSwap(buildSquad(), 12, 13, now), SwapProblem.goalkeeperOnly);
      expect(checkSwap(buildSquad(), 1, 12, now), isNull);
    });

    test('blocks an invalid formation', () {
      // 4-5-1, then a sixth midfielder, then the only forward.
      final squad = applySwap(
        buildSquad(edit: {13: (p) => p.copyWith(position: Position.mid)}),
        11,
        14,
      );
      expect(checkSwap(squad, 5, 13, now), SwapProblem.formation);
      expect(checkSwap(squad, 10, 13, now), SwapProblem.formation);
    });

    test('allows two defenders', () {
      final threeAtTheBack = applySwap(buildSquad(), 5, 14);
      expect(checkSwap(threeAtTheBack, 4, 15, now), isNull);
    });

    test('blocks a locked player from the moment of kickoff', () {
      final squad = buildSquad(edit: {5: (p) => p.copyWith(locksAt: now)});
      expect(checkSwap(squad, 5, 14, now), SwapProblem.locked);
      expect(checkSwap(squad, 5, 14, past), isNull);
    });

    test('does not lock a player who only scores from next gameweek', () {
      final squad = buildSquad(
        edit: {5: (p) => p.copyWith(locksAt: past, isEligible: false)},
      );
      expect(checkSwap(squad, 5, 14, now), isNull);
    });

    test('keeps the Spotlight player in the starting eleven', () {
      final squad = buildSquad(spotlightPlayerId: 5);
      expect(checkSwap(squad, 5, 14, now), SwapProblem.spotlight);
    });
  });

  group('applySwap', () {
    test('exchanges slots and leaves the original squad unchanged', () {
      final before = buildSquad();
      final after = applySwap(before, 5, 14);
      int slotOf(int id) =>
          after.players.firstWhere((p) => p.playerId == id).slot;
      expect((slotOf(5), slotOf(14)), (14, 5));
      expect(before.players[4].slot, 5);
    });

    test('hands the armband to the entering player', () {
      expect(applySwap(buildSquad(), 10, 15).captainId, 15);
      expect(applySwap(buildSquad(), 14, 6).viceCaptainId, 14);
    });

    test('does not move the armband for a bench reorder', () {
      final after = applySwap(buildSquad(), 13, 14);
      expect((after.captainId, after.viceCaptainId), (10, 6));
    });
  });
}
