import 'package:app/core/widgets/async_view.dart';
import 'package:app/core/widgets/code_box.dart';
import 'package:app/design_system/design_system.dart';
import 'package:app/features/co_manager/application/co_manager_controller.dart';
import 'package:app/features/co_manager/data/co_manager_repository.dart';
import 'package:app/l10n/failure_text.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// Who runs the squad, and who changed what.
class CoManagerScreen extends ConsumerWidget {
  const CoManagerScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.screenCoManager)),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          AsyncView(
            value: ref.watch(squadManagersProvider),
            onRetry: () => ref.invalidate(squadManagersProvider),
            builder: _Managers.new,
          ),
        ],
      ),
    );
  }
}

class _Managers extends ConsumerWidget {
  const _Managers(this.managers);

  final SquadManagers managers;

  Future<void> _remove(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final controller = ref.read(coManagerControllerProvider.notifier);
    final isSure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.base,
        title: Text(
          managers.isOwner ? l10n.removeCoManager : l10n.leaveSquad,
          style: AppText.title,
        ),
        content: Text(
          managers.isOwner ? l10n.removeCoManagerHelp : l10n.leaveSquadHelp,
          style: AppText.body,
        ),
        actions: [
          AppButton(
            label: l10n.cancel,
            kind: AppButtonKind.text,
            onPressed: () => Navigator.pop(context, false),
          ),
          AppButton(
            label: managers.isOwner ? l10n.removePlayer : l10n.leave,
            kind: AppButtonKind.danger,
            onPressed: () => Navigator.pop(context, true),
          ),
        ],
      ),
    );
    if (isSure ?? false) await controller.remove(managers.squadId);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(coManagerControllerProvider);
    final isBusy = state.action.isBusy;
    final time = DateFormat.MMMd(l10n.localeName).add_Hm();
    Widget person(String name, String role) => ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.person_outline, color: AppColors.text),
      title: Text(name, style: AppText.body),
      subtitle: Text(
        role,
        style: AppText.label.copyWith(color: AppColors.muted),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        person(managers.owner, l10n.owner),
        if (managers.coManager case final name?)
          person(name, l10n.coManager)
        else
          Text(l10n.coManagerHelp, style: AppText.body),
        const SizedBox(height: AppSpacing.md),
        if (state.action.failureCode case final code?) ...[
          Notice(message: l10n.failureText(code), kind: NoticeKind.error),
          const SizedBox(height: AppSpacing.sm),
        ],
        if (managers.coManager != null)
          AppButton(
            label: managers.isOwner ? l10n.removeCoManager : l10n.leaveSquad,
            kind: AppButtonKind.secondary,
            onPressed: isBusy ? null : () => _remove(context, ref).ignore(),
          )
        else ...[
          if (state.invite case final invite?) ...[
            Text(
              l10n.coManagerCode(time.format(invite.expiresAt.toLocal())),
              style: AppText.body,
            ),
            const SizedBox(height: AppSpacing.xs),
            CodeBox(code: invite.code),
            const SizedBox(height: AppSpacing.sm),
          ],
          AppButton(
            label: isBusy
                ? l10n.loading
                : state.invite == null
                ? l10n.inviteCoManager
                : l10n.newCode,
            kind: state.invite == null
                ? AppButtonKind.primary
                : AppButtonKind.secondary,
            onPressed: isBusy
                ? null
                : () => ref
                      .read(coManagerControllerProvider.notifier)
                      .invite(managers.squadId)
                      .ignore(),
          ),
        ],
        const SizedBox(height: AppSpacing.lg),
        Semantics(
          header: true,
          child: Text(l10n.recentChanges, style: AppText.heading),
        ),
        const SizedBox(height: AppSpacing.xs),
        if (managers.log.isEmpty) Text(l10n.noChanges, style: AppText.body),
        for (final entry in managers.log)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              [
                for (final change in SquadChange.values)
                  if (entry.changes.contains(change))
                    switch (change) {
                      SquadChange.lineup => l10n.changeLineup,
                      SquadChange.captain => l10n.changeCaptain,
                      SquadChange.transfer => l10n.changeTransfer,
                      SquadChange.chip => l10n.changeChip,
                      SquadChange.pack => l10n.changePack,
                    },
              ].join(', '),
              style: AppText.body,
            ),
            subtitle: Text(
              l10n.playerSummary(
                entry.username ?? l10n.deletedUser,
                time.format(entry.changedAt.toLocal()),
              ),
              style: AppText.label.copyWith(color: AppColors.muted),
            ),
          ),
      ],
    );
  }
}
