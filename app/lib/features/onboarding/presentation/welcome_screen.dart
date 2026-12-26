import 'package:app/design_system/design_system.dart';
import 'package:app/features/onboarding/presentation/onboarding_page.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({
    required this.onStart,
    required this.onLookAround,
    this.inviteCode,
    super.key,
  });

  final VoidCallback onStart;
  final VoidCallback onLookAround;
  final String? inviteCode;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return OnboardingPage(
      title: l10n.screenWelcome,
      inviteCode: inviteCode,
      children: [
        Text(l10n.welcomeMessage, style: AppText.body),
        const SizedBox(height: AppSpacing.lg),
        const _SamplePitch(),
        const SizedBox(height: AppSpacing.lg),
        AppButton(label: l10n.start, onPressed: onStart),
        const SizedBox(height: AppSpacing.sm),
        AppButton(
          label: l10n.lookAround,
          kind: AppButtonKind.secondary,
          onPressed: onLookAround,
        ),
      ],
    );
  }
}

/// Three invented players, one from each of three less followed leagues.
class _SamplePitch extends StatelessWidget {
  const _SamplePitch();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ExcludeSemantics(
      child: Container(
        height: 220,
        decoration: BoxDecoration(
          color: AppColors.pitch,
          border: Border.all(color: AppColors.pitchLine, width: 2),
          borderRadius: const BorderRadius.all(AppRadius.card),
        ),
        child: Stack(
          children: [
            Align(
              alignment: const Alignment(-0.8, 0.7),
              child: PlayerPitchCard(
                name: 'Farouk',
                value: '9.4',
                detail: l10n.countryName('EG'),
                primary: Colors.red,
                secondary: Colors.white,
                pattern: ShirtPattern.sash,
              ),
            ),
            Align(
              alignment: const Alignment(0, -0.7),
              child: PlayerPitchCard(
                name: 'Morita',
                value: '12.1',
                detail: l10n.countryName('JP'),
                primary: Colors.indigo,
                secondary: Colors.white,
                pattern: ShirtPattern.hoops,
                role: PitchCardRole.captain,
              ),
            ),
            Align(
              alignment: const Alignment(0.8, 0.7),
              child: PlayerPitchCard(
                name: 'Rincón',
                value: '7.8',
                detail: l10n.countryName('CO'),
                primary: Colors.amber,
                secondary: Colors.black,
                pattern: ShirtPattern.halves,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
