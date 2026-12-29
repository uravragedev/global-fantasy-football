import 'package:app/core/widgets/versus.dart';
import 'package:app/design_system/design_system.dart';
import 'package:app/domain/models/leagues.dart';
import 'package:app/features/leagues/presentation/leagues_text.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// This week's match of the user's country, or why there is none.
class CountryCard extends StatelessWidget {
  const CountryCard({required this.week, this.onOpen, super.key});

  final CountryWeek week;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final match = week.match;
    return SurfaceCard(
      onTap: onOpen,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (match != null) ...[
            Versus(
              left: l10n.teamName(match.home),
              right: switch (match.away) {
                final away? => l10n.teamName(away),
                null => l10n.averageOfAll,
              },
              leftScore: match.homeScore,
              rightScore: match.awayScore,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              l10n.yourScoreCounts(l10n.teamName(week.countsFor!)),
              style: AppText.label,
            ),
          ] else
            Text(
              week.myCountry == null ? l10n.noCountry : l10n.notCounting,
              style: AppText.body,
            ),
        ],
      ),
    );
  }
}
