import 'package:app/core/format/price_format.dart';
import 'package:app/design_system/design_system.dart';
import 'package:app/domain/models/squad.dart';
import 'package:app/domain/rules/lineup_rules.dart';
import 'package:app/features/team/application/squad_controller.dart';
import 'package:app/features/team/application/team_view_controller.dart';
import 'package:app/features/team/presentation/player_actions.dart';
import 'package:app/features/team/presentation/team_card.dart';
import 'package:app/features/team/presentation/team_text.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// The same lineup as rows. Text can grow without a limit here.
class LineupList extends ConsumerWidget {
  const LineupList({
    required this.state,
    required this.onOpenPlayer,
    super.key,
  });

  final TeamState state;
  final ValueChanged<int> onOpenPlayer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final players = [...state.team.squad.players]
      ..sort((a, b) => a.slot.compareTo(b.slot));
    final movingId = ref.watch(
      teamViewControllerProvider.select((view) => view.movingId),
    );
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.all(AppSpacing.xs),
      child: Semantics(
        header: true,
        child: Text(text, style: AppText.heading),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heading(l10n.starters),
        for (final player in players) ...[
          if (player.slot == 12) heading(l10n.bench),
          _Row(
            state: state,
            player: player,
            isTarget:
                movingId != null &&
                movingId != player.playerId &&
                checkSwap(
                      state.team.squad,
                      movingId,
                      player.playerId,
                      state.asOf,
                    ) ==
                    null,
            onTap: () => tapPlayer(
              context,
              ref,
              state,
              player,
              onOpenPlayer: onOpenPlayer,
            ),
          ),
        ],
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.state,
    required this.player,
    required this.isTarget,
    required this.onTap,
  });

  final TeamState state;
  final SquadPlayer player;
  final bool isTarget;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final info = state.team.info[player.playerId]!;
    final squad = state.team.squad;
    final role = switch (player.playerId) {
      final id when id == squad.captainId => l10n.captain,
      final id when id == squad.viceCaptainId => l10n.viceCaptain,
      _ => null,
    };
    return ListTile(
      onTap: onTap,
      tileColor: isTarget ? AppColors.raised : null,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(AppRadius.chip),
      ),
      title: Text(
        role == null ? info.name : l10n.nameWithRole(info.name, role),
        style: AppText.body,
      ),
      subtitle: Text(
        l10n.playerSummary(
          l10n.positionName(player.position),
          opponentText(l10n, info),
        ),
        style: AppText.label.copyWith(color: AppColors.muted),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (player.isLockedAt(state.asOf))
            Icon(
              Icons.lock,
              size: 18,
              color: AppColors.text,
              semanticLabel: l10n.locked,
            ),
          const SizedBox(width: AppSpacing.xs),
          Text(
            formatPrice(l10n, player.currentPriceTenths),
            style: AppText.label,
          ),
        ],
      ),
    );
  }
}
