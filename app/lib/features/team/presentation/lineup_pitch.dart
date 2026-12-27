import 'package:app/design_system/design_system.dart';
import 'package:app/domain/models/enums.dart';
import 'package:app/domain/models/squad.dart';
import 'package:app/domain/rules/lineup_rules.dart';
import 'package:app/features/team/application/squad_controller.dart';
import 'package:app/features/team/application/team_view_controller.dart';
import 'package:app/features/team/presentation/player_actions.dart';
import 'package:app/features/team/presentation/team_card.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// The eleven on the pitch and the bench below, in auto-substitution order.
class LineupPitch extends StatelessWidget {
  const LineupPitch({
    required this.state,
    required this.onOpenPlayer,
    super.key,
  });

  final TeamState state;
  final ValueChanged<int> onOpenPlayer;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final players = [...state.team.squad.players]
      ..sort((a, b) => a.slot.compareTo(b.slot));
    Widget card(SquadPlayer player) => _LineupCard(
      key: ValueKey(player.playerId),
      state: state,
      player: player,
      onOpenPlayer: onOpenPlayer,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Pitch(
          lines: [
            for (final position in Position.values.reversed)
              [
                for (final p in players)
                  if (p.isStarter && p.position == position) card(p),
              ],
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
          child: Text(l10n.bench, style: AppText.heading),
        ),
        const SizedBox(height: AppSpacing.xs),
        PitchLine(
          children: [
            for (final p in players)
              if (!p.isStarter) card(p),
          ],
        ),
      ],
    );
  }
}

class _LineupCard extends ConsumerWidget {
  const _LineupCard({
    required this.state,
    required this.player,
    required this.onOpenPlayer,
    super.key,
  });

  static const _longPress = Duration(milliseconds: 180);

  final TeamState state;
  final SquadPlayer player;
  final ValueChanged<int> onOpenPlayer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final squad = state.team.squad;
    final id = player.playerId;
    final isLocked = player.isLockedAt(state.asOf);
    final movingId = ref.watch(
      teamViewControllerProvider.select((view) => view.movingId),
    );
    final isTarget =
        movingId != null &&
        movingId != id &&
        checkSwap(squad, movingId, id, state.asOf) == null;

    Widget card({bool isDragging = false}) => TeamCard(
      info: state.team.info[id]!,
      priceTenths: player.currentPriceTenths,
      role: roleOf(squad, id),
      isLocked: isLocked,
      isDragging: isDragging,
      onTap: () => tapPlayer(
        context,
        ref,
        state,
        player,
        onOpenPlayer: onOpenPlayer,
      ),
    );

    final resting = RepaintBoundary(
      child: _Highlight(
        isTarget: isTarget,
        isDimmed: movingId != null && movingId != id && !isTarget,
        isMoving: movingId == id,
        child: card(),
      ),
    );
    if (!state.isOpen) return resting;

    final view = ref.read(teamViewControllerProvider.notifier);
    return DragTarget<int>(
      // Every card accepts, so that an illegal drop can be explained.
      onWillAcceptWithDetails: (details) => details.data != id,
      onAcceptWithDetails: (details) =>
          trySwap(context, ref, details.data, id),
      builder: (context, _, _) => isLocked
          ? resting
          : LongPressDraggable<int>(
              data: id,
              delay: _longPress,
              onDragStarted: () => view.startMove(id, isDragging: true),
              onDragEnd: (_) => view.endMove(),
              feedback: Material(
                type: MaterialType.transparency,
                child: card(isDragging: true),
              ),
              child: resting,
            ),
    );
  }
}

PitchCardRole roleOf(Squad squad, int id) => switch (id) {
  _ when id == squad.captainId => PitchCardRole.captain,
  _ when id == squad.viceCaptainId => PitchCardRole.vice,
  _ when id == squad.spotlightPlayerId => PitchCardRole.spotlight,
  _ => PitchCardRole.none,
};

/// Marks where a player can go. A flat veil dims the others, which is cheaper
/// than an opacity layer for every card.
class _Highlight extends StatelessWidget {
  const _Highlight({
    required this.isTarget,
    required this.isDimmed,
    required this.isMoving,
    required this.child,
  });

  final bool isTarget;
  final bool isDimmed;
  final bool isMoving;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final hasBorder = isTarget || isMoving;
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        color: isDimmed ? AppColors.veil : null,
        border: hasBorder
            ? Border.all(
                color: isMoving ? AppColors.text : AppColors.accent,
                width: 3,
              )
            : null,
        borderRadius: const BorderRadius.all(AppRadius.chip),
      ),
      child: child,
    );
  }
}
