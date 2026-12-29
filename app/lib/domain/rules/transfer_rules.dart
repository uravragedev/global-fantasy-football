import 'package:app/domain/models/enums.dart';
import 'package:app/domain/models/squad.dart';

/// Each value carries the error code that `make_transfers` or `save_squad`
/// raises for it.
enum TransferProblem {
  invalid('INVALID_TRANSFER'),
  notOwned('PLAYER_NOT_OWNED'),
  alreadyOwned('ALREADY_OWNED'),
  positionMismatch('POSITION_MISMATCH'),
  locked('PLAYER_LOCKED'),
  spotlight('SPOTLIGHT_PLAYER'),
  overBudget('OVER_BUDGET'),
  clubLimit('CLUB_LIMIT'),

  // Raised by `save_squad` only.
  unavailable('PLAYER_UNAVAILABLE'),
  composition('SQUAD_COMPOSITION'),
  cardLimit('CARD_LIMIT');

  const TransferProblem(this.serverCode);

  final String serverCode;
}

const maxPlayersPerClub = 3;
const maxCardPlayers = 3;

/// The price of a player signed with a card, rounded to 0.1M like `card_price`.
int cardPriceTenths(int priceTenths, int discountPct) =>
    (priceTenths * (100 - discountPct) + 50) ~/ 100;

enum TransferKind { entry, wildcard, relief, free, hit }

/// The parts of a market player that a transfer needs.
class IncomingPlayer {
  const IncomingPlayer({
    required this.playerId,
    required this.position,
    required this.clubId,
    required this.priceTenths,
    this.isSelectable = true,
    this.cardDiscountPct,
    this.locksAt,
  });

  final int playerId;
  final Position position;
  final int clubId;
  final int priceTenths;
  final bool isSelectable;

  /// Set when the user signs him with a card.
  final int? cardDiscountPct;
  final DateTime? locksAt;

  int get costTenths => cardDiscountPct == null
      ? priceTenths
      : cardPriceTenths(priceTenths, cardDiscountPct!);

  bool isLockedAt(DateTime now) => locksAt != null && !now.isBefore(locksAt!);
}

typedef TransferPair = ({int outId, IncomingPlayer incoming});

class TransferPreview {
  const TransferPreview({
    required this.problems,
    required this.kinds,
    required this.bankAfterTenths,
    required this.freeTransfersAfter,
    required this.reliefTransfersAfter,
  });

  final Set<TransferProblem> problems;
  final List<TransferKind> kinds;
  final int bankAfterTenths;
  final int freeTransfersAfter;
  final int reliefTransfersAfter;

  bool get isAllowed => problems.isEmpty;
  int get hitPoints => 4 * kinds.where((k) => k == TransferKind.hit).length;
}

/// Calculates the cost of transfers the same way as `make_transfers` in
/// docs/04, or as `save_squad` when [isSquadEdit] is true. A squad edit may
/// change the mix of positions, as long as two goalkeepers remain. The server
/// result always wins.
TransferPreview previewTransfers(
  Squad squad,
  List<TransferPair> pairs,
  DateTime now, {
  bool isSquadEdit = false,
}) {
  final problems = <TransferProblem>{};
  final kinds = <TransferKind>[];
  final owned = {for (final p in squad.players) p.playerId: p};
  final clubs = {for (final p in squad.players) p.playerId: p.clubId};
  var goalkeepers = squad.players
      .where((p) => p.position == Position.gk)
      .length;
  var cardPlayers = squad.players.where((p) => p.isCardPlayer).length;
  var bank = squad.bankTenths;
  var free = squad.freeTransfers;
  var relief = squad.reliefTransfers;

  final ids = <int>{
    for (final pair in pairs) ...[pair.outId, pair.incoming.playerId],
  };
  if (pairs.isEmpty || pairs.length > 15 || ids.length != pairs.length * 2) {
    problems.add(TransferProblem.invalid);
  }

  for (final (:outId, :incoming) in pairs) {
    final out = owned[outId];
    if (out == null) {
      problems.add(TransferProblem.notOwned);
      continue;
    }
    if (owned.containsKey(incoming.playerId)) {
      problems.add(TransferProblem.alreadyOwned);
    }
    if (isSquadEdit) {
      if (!incoming.isSelectable) problems.add(TransferProblem.unavailable);
      if (out.position == Position.gk) goalkeepers--;
      if (incoming.position == Position.gk) goalkeepers++;
      if (out.isCardPlayer) cardPlayers--;
      if (incoming.cardDiscountPct != null) cardPlayers++;
    } else if (out.position != incoming.position || !incoming.isSelectable) {
      problems.add(TransferProblem.positionMismatch);
    }
    if (out.isLockedAt(now) || incoming.isLockedAt(now)) {
      problems.add(TransferProblem.locked);
    }
    if (outId == squad.spotlightPlayerId) {
      problems.add(TransferProblem.spotlight);
    }

    bank += out.sellPriceTenths - incoming.costTenths;
    clubs
      ..remove(outId)
      ..[incoming.playerId] = incoming.clubId;

    if (squad.isEntryGameweek) {
      kinds.add(TransferKind.entry);
    } else if (squad.chip == Chip.wildcard) {
      kinds.add(TransferKind.wildcard);
    } else if (out.isLeagueDormant && relief > 0) {
      relief--;
      kinds.add(TransferKind.relief);
    } else if (free > 0) {
      free--;
      kinds.add(TransferKind.free);
    } else {
      kinds.add(TransferKind.hit);
    }
  }

  if (bank < 0) problems.add(TransferProblem.overBudget);
  final perClub = <int, int>{};
  for (final club in clubs.values) {
    perClub[club] = (perClub[club] ?? 0) + 1;
  }
  if (perClub.values.any((count) => count > maxPlayersPerClub)) {
    problems.add(TransferProblem.clubLimit);
  }
  if (goalkeepers != 2) problems.add(TransferProblem.composition);
  if (cardPlayers > maxCardPlayers) problems.add(TransferProblem.cardLimit);

  return TransferPreview(
    problems: problems,
    kinds: kinds,
    bankAfterTenths: bank,
    freeTransfersAfter: free,
    reliefTransfersAfter: relief,
  );
}
