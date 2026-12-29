import 'package:app/core/time/clock_provider.dart';
import 'package:app/core/widgets/versus.dart';
import 'package:app/design_system/design_system.dart';
import 'package:app/domain/models/leagues.dart';
import 'package:app/domain/rules/country_break.dart';
import 'package:app/features/leagues/presentation/leagues_text.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// The running international break, the next one, or why the user is not in it.
class CountryCard extends ConsumerWidget {
  const CountryCard({required this.season, this.onOpen, super.key});

  final CountrySeason season;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final now = ref.watch(clockProvider).now();
    final item = currentBreak(season.breaks, now);
    final match = item == null
        ? null
        : featuredMatch(season.matches, item, now);
    return SurfaceCard(
      onTap: onOpen,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: item == null
            ? [Text(l10n.noMoreBreaks, style: AppText.body)]
            : [
                Text(
                  l10n.internationalBreak(
                    // Calendar days, the same in every time zone.
                    DateFormat.MMMd(l10n.localeName).format(item.startsOn),
                    DateFormat.MMMd(l10n.localeName).format(item.endsOn),
                  ),
                  style: AppText.label.copyWith(color: AppColors.muted),
                ),
                const SizedBox(height: AppSpacing.xs),
                if (match != null)
                  ..._match(l10n, match, item)
                else
                  Text(
                    season.myCountry == null
                        ? l10n.noCountry
                        : now.isBefore(item.startsOn)
                        ? l10n.breakComing(item.matches)
                        : l10n.notCounting,
                    style: AppText.body,
                  ),
              ],
      ),
    );
  }

  List<Widget> _match(
    AppLocalizations l10n,
    CountryMatch match,
    InternationalBreak item,
  ) => [
    Versus(
      left: l10n.teamName(match.home),
      right: l10n.opponentName(match.away),
      leftScore: match.homeScore,
      rightScore: match.awayScore,
    ),
    const SizedBox(height: AppSpacing.xs),
    Text(l10n.roundOf(match.round, item.matches), style: AppText.label),
    Text(
      l10n.yourScoreCounts(l10n.teamName(match.countsFor)),
      style: AppText.label,
    ),
    if (match.homeScore == null)
      Text(
        l10n.resultAt(kickoffText(l10n, match)),
        style: AppText.label.copyWith(color: AppColors.muted),
      ),
  ];
}

String kickoffText(AppLocalizations l10n, CountryMatch match) =>
    DateFormat.MMMEd(
      l10n.localeName,
    ).add_Hm().format(match.kicksOffAt.toLocal());
