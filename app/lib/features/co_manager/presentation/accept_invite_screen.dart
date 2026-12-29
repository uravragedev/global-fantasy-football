import 'package:app/design_system/design_system.dart';
import 'package:app/features/co_manager/application/co_manager_controller.dart';
import 'package:app/l10n/failure_text.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// For someone without a squad who wants to run a friend's squad.
class AcceptInviteScreen extends ConsumerStatefulWidget {
  const AcceptInviteScreen({super.key});

  @override
  ConsumerState<AcceptInviteScreen> createState() => _AcceptInviteScreenState();
}

class _AcceptInviteScreenState extends ConsumerState<AcceptInviteScreen> {
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final action = ref.watch(coManagerControllerProvider).action;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.becomeCoManager)),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          Text(l10n.becomeCoManagerHelp, style: AppText.body),
          const SizedBox(height: AppSpacing.md),
          AppTextField(label: l10n.inviteCode, controller: _code),
          const SizedBox(height: AppSpacing.sm),
          if (action.failureCode case final code?) ...[
            Notice(message: l10n.failureText(code), kind: NoticeKind.error),
            const SizedBox(height: AppSpacing.sm),
          ],
          AppButton(
            label: action.isBusy ? l10n.loading : l10n.becomeCoManager,
            onPressed: action.isBusy
                ? null
                : () => ref
                      .read(coManagerControllerProvider.notifier)
                      .accept(_code.text)
                      .ignore(),
          ),
        ],
      ),
    );
  }
}
