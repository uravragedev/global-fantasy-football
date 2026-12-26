import 'package:app/core/session/session_controller.dart';
import 'package:app/design_system/design_system.dart';
import 'package:app/features/onboarding/application/profile_controller.dart';
import 'package:app/features/onboarding/presentation/country_sheet.dart';
import 'package:app/features/onboarding/presentation/onboarding_page.dart';
import 'package:app/l10n/failure_text.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({this.inviteCode, super.key});

  final String? inviteCode;

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final _username = TextEditingController();

  @override
  void dispose() {
    _username.dispose();
    super.dispose();
  }

  Future<void> _pickCountry() async {
    final code = await showCountrySheet(context);
    if (code == null || !mounted) return;
    ref.read(profileControllerProvider.notifier).setCountry(code);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(profileControllerProvider);
    final controller = ref.read(profileControllerProvider.notifier);
    void save() => controller.save(_username.text).ignore();
    final country = state.countryCode;

    return OnboardingPage(
      title: l10n.profileTitle,
      inviteCode: widget.inviteCode,
      children: [
        AppTextField(
          label: l10n.usernameLabel,
          controller: _username,
          helper: l10n.usernameHelp,
          autofillHints: const [AutofillHints.newUsername],
          onSubmitted: (_) => save(),
        ),
        const SizedBox(height: AppSpacing.md),
        if (state.failureCode case final code?) ...[
          Notice(message: l10n.failureText(code), kind: NoticeKind.error),
          const SizedBox(height: AppSpacing.md),
        ],
        if (state.suggestions.isNotEmpty) ...[
          Text(l10n.tryOneOfThese, style: AppText.label),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              for (final name in state.suggestions)
                AppButton(
                  label: name,
                  kind: AppButtonKind.secondary,
                  onPressed: () => _username.text = name,
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        ListTile(
          title: Text(l10n.countryLabel, style: AppText.label),
          subtitle: Text(
            country == null ? l10n.countryNone : l10n.countryName(country),
            style: AppText.body,
          ),
          trailing: const Icon(Icons.expand_more, color: AppColors.text),
          tileColor: AppColors.surface,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(AppRadius.chip),
          ),
          onTap: () => _pickCountry().ignore(),
        ),
        const SizedBox(height: AppSpacing.lg),
        AppButton(
          label: state.isBusy ? l10n.loading : l10n.continueLabel,
          onPressed: state.isBusy ? null : save,
        ),
        const SizedBox(height: AppSpacing.sm),
        AppButton(
          label: l10n.signOut,
          kind: AppButtonKind.text,
          onPressed: state.isBusy
              ? null
              : () => ref
                    .read(sessionControllerProvider.notifier)
                    .signOut()
                    .ignore(),
        ),
      ],
    );
  }
}
