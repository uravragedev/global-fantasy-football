import 'package:app/design_system/design_system.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// The frame of every sign-up step. An invite stays visible throughout.
class OnboardingPage extends StatelessWidget {
  const OnboardingPage({
    required this.title,
    required this.children,
    this.inviteCode,
    this.onBack,
    super.key,
  });

  final String title;
  final String? inviteCode;

  /// Null hides the back button and lets Android back leave the app.
  final VoidCallback? onBack;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: onBack == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) onBack?.call();
      },
      child: Scaffold(
        appBar: onBack == null
            ? null
            : AppBar(leading: BackButton(onPressed: onBack)),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(AppSpacing.md),
            children: [
              Semantics(
                header: true,
                child: Text(title, style: AppText.title),
              ),
              const SizedBox(height: AppSpacing.sm),
              if (inviteCode != null) ...[
                Notice(
                  message: AppLocalizations.of(context)
                      .inviteNotice(inviteCode!),
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              ...children,
            ],
          ),
        ),
      ),
    );
  }
}
