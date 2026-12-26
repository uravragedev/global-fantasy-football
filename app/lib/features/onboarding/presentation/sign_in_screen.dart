import 'package:app/core/session/session_controller.dart';
import 'package:app/design_system/design_system.dart';
import 'package:app/features/onboarding/application/sign_in_controller.dart';
import 'package:app/features/onboarding/presentation/onboarding_page.dart';
import 'package:app/l10n/failure_text.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Email first, then the one-time code. The router leaves this screen as soon
/// as the session changes.
class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({required this.onBack, this.inviteCode, super.key});

  final VoidCallback onBack;
  final String? inviteCode;

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  final _email = TextEditingController();
  final _code = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    super.dispose();
  }

  void _useAnotherEmail() {
    _code.clear();
    ref.read(signInControllerProvider.notifier).changeEmail();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(signInControllerProvider);
    final controller = ref.read(signInControllerProvider.notifier);
    final hasExpired =
        ref.watch(sessionControllerProvider) == SessionStatus.expired;
    final failure = [
      if (state.failureCode case final code?) ...[
        Notice(message: l10n.failureText(code), kind: NoticeKind.error),
        const SizedBox(height: AppSpacing.md),
      ],
    ];

    if (state.codeSentTo case final email?) {
      void confirm() => controller.confirmCode(_code.text).ignore();
      return OnboardingPage(
        title: l10n.codeTitle,
        inviteCode: widget.inviteCode,
        onBack: _useAnotherEmail,
        children: [
          Text(l10n.codeMessage(email), style: AppText.body),
          const SizedBox(height: AppSpacing.md),
          AppTextField(
            label: l10n.codeLabel,
            controller: _code,
            keyboardType: TextInputType.number,
            autofillHints: const [AutofillHints.oneTimeCode],
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            onSubmitted: (_) => confirm(),
          ),
          const SizedBox(height: AppSpacing.md),
          ...failure,
          AppButton(
            label: state.isBusy ? l10n.loading : l10n.confirmCode,
            onPressed: state.isBusy ? null : confirm,
          ),
          const SizedBox(height: AppSpacing.sm),
          AppButton(
            label: l10n.sendNewCode,
            kind: AppButtonKind.text,
            onPressed: state.isBusy
                ? null
                : () => controller.sendCode(email).ignore(),
          ),
          AppButton(
            label: l10n.useAnotherEmail,
            kind: AppButtonKind.text,
            onPressed: state.isBusy ? null : _useAnotherEmail,
          ),
        ],
      );
    }

    void send() => controller.sendCode(_email.text).ignore();
    return OnboardingPage(
      title: l10n.signInTitle,
      inviteCode: widget.inviteCode,
      onBack: widget.onBack,
      children: [
        if (hasExpired) ...[
          Notice(message: l10n.failureSessionExpired),
          const SizedBox(height: AppSpacing.md),
        ],
        Text(l10n.signInMessage, style: AppText.body),
        const SizedBox(height: AppSpacing.md),
        AppTextField(
          label: l10n.emailLabel,
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          onSubmitted: (_) => send(),
        ),
        CheckboxListTile(
          value: state.isOver16,
          onChanged: (value) => controller.setOver16(value: value ?? false),
          title: Text(l10n.over16, style: AppText.body),
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: EdgeInsets.zero,
        ),
        const SizedBox(height: AppSpacing.xs),
        ...failure,
        AppButton(
          label: state.isBusy ? l10n.loading : l10n.sendCode,
          onPressed: state.isBusy ? null : send,
        ),
      ],
    );
  }
}
