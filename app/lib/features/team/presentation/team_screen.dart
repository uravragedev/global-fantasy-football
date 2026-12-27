import 'package:app/core/app_failure.dart';
import 'package:app/core/format/price_format.dart';
import 'package:app/design_system/design_system.dart';
import 'package:app/domain/models/squad.dart';
import 'package:app/features/team/application/squad_controller.dart';
import 'package:app/features/team/application/team_message.dart';
import 'package:app/features/team/application/team_view_controller.dart';
import 'package:app/features/team/presentation/lineup_list.dart';
import 'package:app/features/team/presentation/lineup_pitch.dart';
import 'package:app/features/team/presentation/team_text.dart';
import 'package:app/l10n/failure_text.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// The Team tab in Lineup mode. Points mode comes with live scores (P19).
class TeamScreen extends ConsumerWidget {
  const TeamScreen({
    required this.actions,
    required this.onEditSquad,
    required this.onBuildSquad,
    required this.onOpenPlayer,
    super.key,
  });

  /// Shop and settings.
  final List<Widget> actions;
  final VoidCallback onEditSquad;
  final VoidCallback onBuildSquad;
  final ValueChanged<int> onOpenPlayer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final squad = ref.watch(squadControllerProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          switch (squad.value) {
            final state? => l10n.gameweekTitle(state.team.gameweekNumber),
            null => l10n.tabTeam,
          },
        ),
        actions: actions,
      ),
      body: switch (squad) {
        // A reload keeps the old squad on screen.
        AsyncValue(:final value?) => _TeamView(
          state: value,
          onEditSquad: onEditSquad,
          onOpenPlayer: onOpenPlayer,
        ),
        AsyncError(:final error) => Center(
          child: EmptyState(
            icon: Icons.cloud_off,
            message: l10n.failureText(
              error is AppFailure ? error.code : FailureCodes.unknown,
            ),
            actionLabel: l10n.tryAgain,
            onAction: () => ref.invalidate(squadControllerProvider),
          ),
        ),
        AsyncData() => Center(
          child: EmptyState(
            icon: Icons.shield_outlined,
            message: l10n.noSquad,
            actionLabel: l10n.screenSquadBuilder,
            onAction: onBuildSquad,
          ),
        ),
        _ => ListView(
          children: [
            for (var i = 0; i < 6; i++)
              const SkeletonBlock(shape: SkeletonShape.row),
          ],
        ),
      },
    );
  }
}

class _TeamView extends ConsumerWidget {
  const _TeamView({
    required this.state,
    required this.onEditSquad,
    required this.onOpenPlayer,
  });

  final TeamState state;
  final VoidCallback onEditSquad;
  final ValueChanged<int> onOpenPlayer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final view = ref.watch(teamViewControllerProvider);
    final viewController = ref.read(teamViewControllerProvider.notifier);
    final message = ref.watch(teamMessageProvider);
    final squad = state.team.squad;
    final movingId = view.isDragging ? null : view.movingId;

    return ListView(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xs,
        vertical: AppSpacing.xs,
      ),
      children: [
        if (message != null) ...[
          Notice(
            message: l10n.teamFailure(message) ?? l10n.failureText(message),
            kind: NoticeKind.error,
          ),
          const SizedBox(height: AppSpacing.xs),
        ],
        if (!state.isOpen) ...[
          Notice(message: l10n.failureMarketClosed),
          const SizedBox(height: AppSpacing.xs),
        ],
        _Summary(state: state),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          alignment: WrapAlignment.spaceBetween,
          children: [
            AppButton(
              label: l10n.screenEditSquad,
              icon: Icons.edit_outlined,
              kind: AppButtonKind.secondary,
              onPressed: state.isOpen
                  ? () async {
                      // Edit squad starts from what the server has.
                      await ref.read(squadControllerProvider.notifier).flush();
                      onEditSquad();
                    }
                  : null,
            ),
            AppButton(
              label: view.isList ? l10n.showPitch : l10n.showList,
              icon: view.isList ? Icons.grid_view : Icons.list,
              kind: AppButtonKind.text,
              onPressed: () => viewController.showList(value: !view.isList),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        if (movingId != null) ...[
          _MoveBanner(
            name: state.team.info[movingId]!.surname,
            onCancel: viewController.endMove,
          ),
          const SizedBox(height: AppSpacing.xs),
        ],
        if (view.isList)
          LineupList(state: state, onOpenPlayer: onOpenPlayer)
        else
          LineupPitch(state: state, onOpenPlayer: onOpenPlayer),
        const SizedBox(height: AppSpacing.sm),
        if (_nextLock(squad) case final player?)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
            child: Text(
              l10n.nextLock(
                state.team.info[player.playerId]!.surname,
                DateFormat.E(
                  l10n.localeName,
                ).add_Hm().format(player.locksAt!.toLocal()),
              ),
              style: AppText.label.copyWith(color: AppColors.muted),
            ),
          ),
      ],
    );
  }

  SquadPlayer? _nextLock(Squad squad) {
    final waiting = [
      for (final p in squad.players)
        if (p.isStarter && p.locksAt != null && !p.hasStartedAt(state.asOf)) p,
    ]..sort((a, b) => a.locksAt!.compareTo(b.locksAt!));
    return waiting.firstOrNull;
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.state});

  final TeamState state;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final squad = state.team.squad;
    final status = switch (state.saveStatus) {
      SaveStatus.idle => null,
      SaveStatus.unsaved || SaveStatus.saving => l10n.saving,
      SaveStatus.saved => l10n.saved,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
      child: Wrap(
        spacing: AppSpacing.md,
        children: [
          Text(
            l10n.bankAmount(formatPrice(l10n, squad.bankTenths)),
            style: AppText.label,
          ),
          Text(
            squad.isEntryGameweek
                ? l10n.unlimitedTransfers
                : l10n.freeTransfers(squad.freeTransfers),
            style: AppText.label,
          ),
          if (status != null)
            Semantics(
              liveRegion: true,
              child: Text(
                status,
                style: AppText.label.copyWith(color: AppColors.muted),
              ),
            ),
        ],
      ),
    );
  }
}

class _MoveBanner extends StatelessWidget {
  const _MoveBanner({required this.name, required this.onCancel});

  final String name;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Row(
      children: [
        Expanded(child: Notice(message: l10n.chooseSwap(name))),
        AppButton(
          label: l10n.cancel,
          kind: AppButtonKind.text,
          onPressed: onCancel,
        ),
      ],
    );
  }
}
