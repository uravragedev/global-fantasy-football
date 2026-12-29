import 'package:app/design_system/design_system.dart';
import 'package:app/features/leagues/application/leagues_providers.dart';
import 'package:app/features/leagues/presentation/table_row.dart';
import 'package:app/l10n/failure_text.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class NewLeagueScreen extends ConsumerStatefulWidget {
  const NewLeagueScreen({required this.onDone, super.key});

  /// Called with the ID of the league.
  final ValueChanged<int> onDone;

  @override
  ConsumerState<NewLeagueScreen> createState() => _NewLeagueScreenState();
}

class _NewLeagueScreenState extends ConsumerState<NewLeagueScreen> {
  final _name = TextEditingController();
  final _code = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _finish(Future<int?> request) async {
    final id = await request;
    if (id != null && mounted) widget.onDone(id);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final create = leagueActionsProvider('create');
    final join = leagueActionsProvider('join');
    final isBusy = ref.watch(create).isBusy || ref.watch(join).isBusy;

    List<Widget> form({
      required String title,
      required String label,
      required TextEditingController controller,
      required String button,
      required String? failureCode,
      required Future<int?> Function() onSubmit,
      String? helper,
    }) => [
      SectionTitle(title),
      AppTextField(label: label, controller: controller, helper: helper),
      const SizedBox(height: AppSpacing.sm),
      if (failureCode != null) ...[
        Notice(message: l10n.failureText(failureCode), kind: NoticeKind.error),
        const SizedBox(height: AppSpacing.sm),
      ],
      AppButton(
        label: isBusy ? l10n.loading : button,
        onPressed: isBusy ? null : () => _finish(onSubmit()).ignore(),
      ),
    ];

    return Scaffold(
      appBar: AppBar(title: Text(l10n.screenNewLeague)),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          ...form(
            title: l10n.createLeague,
            label: l10n.leagueName,
            controller: _name,
            helper: l10n.leagueNameHelp,
            button: l10n.createLeague,
            failureCode: ref.watch(create).failureCode,
            onSubmit: () => ref.read(create.notifier).create(_name.text),
          ),
          ...form(
            title: l10n.joinWithCode,
            label: l10n.inviteCode,
            controller: _code,
            button: l10n.joinLeague,
            failureCode: ref.watch(join).failureCode,
            onSubmit: () => ref.read(join.notifier).join(_code.text),
          ),
        ],
      ),
    );
  }
}
