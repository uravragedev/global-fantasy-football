import 'package:app/design_system/design_system.dart';
import 'package:app/domain/models/squad.dart';
import 'package:app/features/team/application/squad_controller.dart';
import 'package:app/features/team/application/team_view_controller.dart';
import 'package:app/features/team/presentation/team_text.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Explains briefly why something was not possible.
void showReason(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Swaps two players, or says why that is not possible.
void trySwap(BuildContext context, WidgetRef ref, int aId, int bId) {
  final l10n = AppLocalizations.of(context);
  final squad = ref.read(squadControllerProvider).requireValue!.team.squad;
  final problem = ref.read(squadControllerProvider.notifier).swap(aId, bId);
  if (problem == null) {
    HapticFeedback.lightImpact().ignore();
    ref.read(teamViewControllerProvider.notifier).endMove();
  } else {
    showReason(context, l10n.swapProblem(problem, squad, aId, bId));
  }
}

/// A tap either finishes a swap or opens the actions of the player.
void tapPlayer(
  BuildContext context,
  WidgetRef ref,
  TeamState state,
  SquadPlayer player, {
  required ValueChanged<int> onOpenPlayer,
}) {
  final movingId = ref.read(teamViewControllerProvider).movingId;
  if (movingId == player.playerId) {
    ref.read(teamViewControllerProvider.notifier).endMove();
  } else if (movingId != null) {
    trySwap(context, ref, movingId, player.playerId);
  } else {
    _showActions(context, ref, state, player, onOpenPlayer).ignore();
  }
}

enum _Action { swap, captain, vice, profile }

Future<void> _showActions(
  BuildContext context,
  WidgetRef ref,
  TeamState state,
  SquadPlayer player,
  ValueChanged<int> onOpenPlayer,
) async {
  final l10n = AppLocalizations.of(context);
  final squad = state.team.squad;
  final id = player.playerId;
  final isLocked = player.isLockedAt(state.asOf);
  final action = await showModalBottomSheet<_Action>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.base,
    builder: (context) {
      Widget button(String label, _Action action) => Padding(
        padding: const EdgeInsets.only(top: AppSpacing.xs),
        child: AppButton(
          label: label,
          kind: AppButtonKind.secondary,
          onPressed: () => Navigator.pop(context, action),
        ),
      );
      final canChange = state.isOpen;
      return SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(state.team.info[id]!.name, style: AppText.title),
            ),
            Text(
              l10n.playerSummary(
                l10n.positionName(player.position),
                state.team.info[id]!.clubShortName,
              ),
              style: AppText.label.copyWith(color: AppColors.muted),
            ),
            if (isLocked) ...[
              const SizedBox(height: AppSpacing.xs),
              Notice(message: l10n.playerLocked),
            ],
            if (canChange && !isLocked) button(l10n.swapPlayer, _Action.swap),
            if (canChange && player.isStarter && id != squad.captainId)
              button(l10n.makeCaptain, _Action.captain),
            if (canChange && player.isStarter && id != squad.viceCaptainId)
              button(l10n.makeViceCaptain, _Action.vice),
            button(l10n.screenPlayer, _Action.profile),
          ],
        ),
      );
    },
  );
  if (action == null || !context.mounted) return;
  switch (action) {
    case _Action.swap:
      ref.read(teamViewControllerProvider.notifier).startMove(id);
    case _Action.captain:
    case _Action.vice:
      final problem = ref
          .read(squadControllerProvider.notifier)
          .giveArmband(id, isCaptain: action == _Action.captain);
      if (problem != null) showReason(context, l10n.armbandProblem(problem));
    case _Action.profile:
      onOpenPlayer(id);
  }
}
