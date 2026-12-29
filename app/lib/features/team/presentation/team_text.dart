import 'package:app/domain/models/enums.dart';
import 'package:app/domain/models/squad.dart';
import 'package:app/domain/rules/lineup_rules.dart';
import 'package:app/domain/rules/squad_draft.dart';
import 'package:app/domain/rules/transfer_rules.dart';
import 'package:app/l10n/generated/app_localizations.dart';

extension TeamText on AppLocalizations {
  String positionName(Position position) => switch (position) {
    Position.gk => positionGoalkeeper,
    Position.def => positionDefender,
    Position.mid => positionMidfielder,
    Position.fwd => positionForward,
  };

  /// Why [aId] and [bId] cannot swap. Names the line that would break.
  String swapProblem(SwapProblem problem, Squad squad, int aId, int bId) =>
      switch (problem) {
        SwapProblem.sameZone => swapSameZone,
        SwapProblem.locked => playerLocked,
        SwapProblem.goalkeeperOnly => swapGoalkeeperOnly,
        SwapProblem.formation => _brokenLine(squad, aId, bId),
        SwapProblem.spotlight => spotlightMustStart,
      };

  String _brokenLine(Squad squad, int aId, int bId) {
    final (a, b) = (squad.player(aId), squad.player(bId));
    final (leaving, entering) = a.isStarter ? (a, b) : (b, a);
    final left = squad.players.where(
      (p) => p.isStarter && p.position == leaving.position,
    );
    return left.length == 1
        ? needOneInLine(positionName(leaving.position).toLowerCase())
        : lineAlreadyFull(positionName(entering.position).toLowerCase());
  }

  String armbandProblem(ArmbandProblem problem) => switch (problem) {
    ArmbandProblem.notStarting => armbandNotStarting,
    ArmbandProblem.locked => armbandLocked,
    ArmbandProblem.spotlight => armbandSpotlight,
  };

  String draftProblem(DraftProblem problem) => switch (problem) {
    DraftProblem.locked => playerLocked,
    DraftProblem.lineFull => draftLineFull,
    DraftProblem.benchFull => draftBenchFull,
    DraftProblem.alreadyIn => draftAlreadyIn,
    DraftProblem.wrongPlace => draftWrongPlace,
  };

  String gapText(DraftGap gap) => switch (gap.kind) {
    GapKind.startingGoalkeeper => gapStartingGoalkeeper,
    GapKind.emptyLine => gapEmptyLine,
    GapKind.tooFewStarters => gapTooFewStarters(gap.count),
    GapKind.tooManyStarters => gapTooManyStarters(gap.count),
    GapKind.benchGoalkeeper => gapBenchGoalkeeper,
    GapKind.tooFewOnBench => gapTooFewOnBench(gap.count),
  };

  String transferProblem(TransferProblem problem) =>
      teamFailure(problem.serverCode) ?? failureUnknown;

  /// Codes of `save_lineup`, `save_squad` and `create_squad`. Null for others.
  String? teamFailure(String code) => switch (code) {
    'STALE_VERSION' => failureStaleVersion,
    'MARKET_CLOSED' => failureMarketClosed,
    'PLAYER_LOCKED' => playerLocked,
    'CAPTAIN_LOCKED' => armbandLocked,
    'INVALID_FORMATION' => swapFormation,
    'SPOTLIGHT_PLAYER' => spotlightMustStart,
    'OVER_BUDGET' => failureOverBudget,
    'CLUB_LIMIT' => failureClubLimit,
    'CARD_LIMIT' => failureCardLimit,
    'SQUAD_COMPOSITION' => failureComposition,
    'PLAYER_UNAVAILABLE' => failurePlayerUnavailable,
    'ACCOUNT_SUSPENDED' => failureAccountSuspended,
    _ => null,
  };
}
