import 'package:app/design_system/design_system.dart';
import 'package:app/features/team/application/test_squad_controller.dart';
import 'package:app/features/team/presentation/team_text.dart';
import 'package:app/l10n/failure_text.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Stands in for the squad builder until P15.
class TestSquadScreen extends ConsumerWidget {
  const TestSquadScreen({
    required this.onLookAround,
    required this.onBecomeCoManager,
    super.key,
  });

  final VoidCallback onLookAround;
  final VoidCallback onBecomeCoManager;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(testSquadControllerProvider);
    final controller = ref.read(testSquadControllerProvider.notifier);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.screenSquadBuilder)),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          Text(l10n.placeholderMessage, style: AppText.body),
          const SizedBox(height: AppSpacing.md),
          if (state.failureCode case final code?) ...[
            Notice(
              message: l10n.teamFailure(code) ?? l10n.failureText(code),
              kind: NoticeKind.error,
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          AppButton(
            label: state.isBusy ? l10n.loading : l10n.testSquad,
            onPressed: state.isBusy ? null : () => controller.create().ignore(),
          ),
          const SizedBox(height: AppSpacing.sm),
          AppButton(
            label: l10n.lookAround,
            kind: AppButtonKind.secondary,
            onPressed: onLookAround,
          ),
          const SizedBox(height: AppSpacing.sm),
          AppButton(
            label: l10n.becomeCoManager,
            kind: AppButtonKind.text,
            onPressed: onBecomeCoManager,
          ),
        ],
      ),
    );
  }
}
