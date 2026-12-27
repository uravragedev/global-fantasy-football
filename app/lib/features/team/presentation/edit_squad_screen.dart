import 'package:app/core/clock/clock_provider.dart';
import 'package:app/core/format/price_format.dart';
import 'package:app/design_system/design_system.dart';
import 'package:app/domain/models/enums.dart';
import 'package:app/domain/rules/squad_draft.dart';
import 'package:app/features/team/application/edit_squad_controller.dart';
import 'package:app/features/team/application/squad_controller.dart';
import 'package:app/features/team/presentation/player_actions.dart';
import 'package:app/features/team/presentation/player_picker.dart';
import 'package:app/features/team/presentation/team_card.dart';
import 'package:app/features/team/presentation/team_text.dart';
import 'package:app/l10n/failure_text.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Five places in every line. Nothing changes before Save.
class EditSquadScreen extends ConsumerWidget {
  const EditSquadScreen({required this.onClose, super.key});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    // Opened from a link, the squad may still be loading.
    final squad = ref.watch(squadControllerProvider);
    if (squad.value != null) return _Editor(onClose: onClose);
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: onClose),
        title: Text(l10n.screenEditSquad),
      ),
      body: squad.isLoading
          ? const SkeletonBlock(shape: SkeletonShape.row)
          : Center(
              child: EmptyState(
                icon: Icons.shield_outlined,
                message: l10n.noSquad,
                actionLabel: l10n.goToTeam,
                onAction: onClose,
              ),
            ),
    );
  }
}

class _Editor extends ConsumerWidget {
  const _Editor({required this.onClose});

  final VoidCallback onClose;

  Future<void> _cancel(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    if (ref.read(editSquadControllerProvider).draft.hasChanges) {
      final discard = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: AppColors.base,
          title: Text(l10n.discardTitle, style: AppText.title),
          content: Text(l10n.discardMessage, style: AppText.body),
          actions: [
            AppButton(
              label: l10n.keepEditing,
              kind: AppButtonKind.text,
              onPressed: () => Navigator.pop(context, false),
            ),
            AppButton(
              label: l10n.discard,
              kind: AppButtonKind.danger,
              onPressed: () => Navigator.pop(context, true),
            ),
          ],
        ),
      );
      if (discard != true) return;
    }
    onClose();
  }

  Future<void> _save(WidgetRef ref) async {
    final isDone = await ref.read(editSquadControllerProvider.notifier).save();
    if (isDone) onClose();
  }

  Future<void> _pick(
    BuildContext context,
    WidgetRef ref,
    List<Position> positions, {
    int? benchPlace,
  }) async {
    final l10n = AppLocalizations.of(context);
    final player = await showPlayerPicker(context, positions);
    if (player == null || !context.mounted) return;
    final problem = ref
        .read(editSquadControllerProvider.notifier)
        .add(player, benchPlace: benchPlace);
    if (problem != null) showReason(context, l10n.draftProblem(problem));
  }

  Future<void> _tap(BuildContext context, WidgetRef ref, int id) async {
    final l10n = AppLocalizations.of(context);
    final state = ref.read(editSquadControllerProvider);
    final now = ref.read(clockProvider).now();
    if (state.draft.isLocked(id, now)) {
      return showReason(context, l10n.playerLocked);
    }
    final isStarter = state.draft.starters.contains(id);
    final move = await showModalBottomSheet<bool>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: AppColors.base,
      builder: (context) => SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(state.info[id]!.name, style: AppText.title),
            const SizedBox(height: AppSpacing.sm),
            AppButton(
              label: isStarter ? l10n.moveToBench : l10n.moveToPitch,
              kind: AppButtonKind.secondary,
              onPressed: () => Navigator.pop(context, true),
            ),
            const SizedBox(height: AppSpacing.xs),
            AppButton(
              label: l10n.removePlayer,
              kind: AppButtonKind.secondary,
              onPressed: () => Navigator.pop(context, false),
            ),
          ],
        ),
      ),
    );
    if (move == null || !context.mounted) return;
    final controller = ref.read(editSquadControllerProvider.notifier);
    final problem = move ? controller.move(id) : controller.remove(id);
    if (problem != null) showReason(context, l10n.draftProblem(problem));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(editSquadControllerProvider);
    final draft = state.draft;
    final now = ref.watch(clockProvider).now();
    final review = draft.review(now);

    Widget card(int id) => TeamCard(
      key: ValueKey(id),
      info: state.info[id]!,
      priceTenths:
          draft.incoming[id]?.priceTenths ??
          draft.original.player(id).currentPriceTenths,
      isLocked: draft.isLocked(id, now),
      onTap: () => _tap(context, ref, id).ignore(),
    );
    Widget empty(List<Position> positions, {int? benchPlace}) => EmptyPlace(
      label: benchPlace == null || benchPlace == 0
          ? l10n.addToLine(l10n.positionName(positions.first))
          : l10n.addToBench,
      isOnPitch: benchPlace == null,
      onTap: () =>
          _pick(context, ref, positions, benchPlace: benchPlace).ignore(),
    );
    List<Widget> line(Position position) {
      final players = draft.line(position);
      if (position == Position.gk) {
        return [
          if (players.isEmpty) empty([position]) else card(players.first),
        ];
      }
      final places = centredPlaces(players.length);
      return [
        for (var place = 0; place < placesPerLine; place++)
          if (places.indexOf(place) case final index when index >= 0)
            card(players[index])
          else
            empty([position]),
      ];
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _cancel(context, ref).ignore();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: BackButton(onPressed: () => _cancel(context, ref).ignore()),
          title: Text(l10n.screenEditSquad),
        ),
        body: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(AppSpacing.xs),
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.xs,
                    ),
                    child: Text(l10n.editSquadHelp, style: AppText.label),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Pitch(
                    lines: [
                      for (final position in Position.values.reversed)
                        line(position),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.xs,
                    ),
                    child: Text(l10n.bench, style: AppText.heading),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  PitchLine(
                    children: [
                      for (final (place, id) in draft.bench.indexed)
                        if (id != null)
                          card(id)
                        else
                          empty(
                            place == 0
                                ? const [Position.gk]
                                : const [
                                    Position.def,
                                    Position.mid,
                                    Position.fwd,
                                  ],
                            benchPlace: place,
                          ),
                    ],
                  ),
                ],
              ),
            ),
            _Footer(
              state: state,
              review: review,
              onSave: () => _save(ref).ignore(),
            ),
          ],
        ),
      ),
    );
  }
}

/// What is missing, what it costs, and Save.
class _Footer extends StatelessWidget {
  const _Footer({
    required this.state,
    required this.review,
    required this.onSave,
  });

  final EditSquadState state;
  final DraftReview review;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final problem = switch (state.failureCode) {
      final code? => l10n.teamFailure(code) ?? l10n.failureText(code),
      _ when review.gaps.isNotEmpty => l10n.gapText(review.gaps.first),
      _ when review.problems.isNotEmpty => l10n.transferProblem(
        review.problems.first,
      ),
      _ => null,
    };
    final cost = switch (review) {
      DraftReview(newPlayers: 0) => l10n.noNewPlayers,
      DraftReview(isFree: true) => l10n.newPlayersFree(review.newPlayers),
      DraftReview(hitPoints: 0) => l10n.newPlayersCovered(review.newPlayers),
      _ => l10n.newPlayersCost(review.newPlayers, review.hitPoints),
    };
    return Material(
      color: AppColors.surface,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: AppSpacing.md,
              children: [
                Text(
                  l10n.playersOf15(review.playerCount),
                  style: AppText.label,
                ),
                Text(
                  l10n.startersOf11(review.starterCount),
                  style: AppText.label,
                ),
                Text(
                  l10n.bankAmount(formatPrice(l10n, review.bankTenths)),
                  style: AppText.label.copyWith(
                    color: review.bankTenths < 0 ? AppColors.danger : null,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xxs),
            Semantics(
              liveRegion: true,
              child: Text(
                problem ?? cost,
                style: AppText.label.copyWith(
                  color: problem == null ? AppColors.muted : AppColors.danger,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            AppButton(
              label: state.isSaving ? l10n.saving : l10n.saveSquad,
              onPressed: review.canSave && !state.isSaving ? onSave : null,
            ),
          ],
        ),
      ),
    );
  }
}
