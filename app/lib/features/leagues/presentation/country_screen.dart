import 'package:app/core/format/price_format.dart';
import 'package:app/core/widgets/async_view.dart';
import 'package:app/core/widgets/country_sheet.dart';
import 'package:app/design_system/design_system.dart';
import 'package:app/domain/models/leagues.dart';
import 'package:app/features/leagues/application/leagues_providers.dart';
import 'package:app/features/leagues/presentation/country_card.dart';
import 'package:app/features/leagues/presentation/leagues_text.dart';
import 'package:app/features/leagues/presentation/table_row.dart';
import 'package:app/l10n/failure_text.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class CountryScreen extends ConsumerWidget {
  const CountryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final actions = leagueActionsProvider('country');
    final action = ref.watch(actions);

    Future<void> choose() async {
      final controller = ref.read(actions.notifier);
      final code = await showCountrySheet(context);
      if (code != null) await controller.changeCountry(code);
    }

    return Scaffold(
      appBar: AppBar(title: Text(l10n.countryWeek)),
      body: RefreshIndicator(
        onRefresh: () => ref
            .refresh(countrySeasonProvider.future)
            .then((_) {})
            .catchError((Object _) {}),
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.md),
          children: [
            AsyncView(
              value: ref.watch(countrySeasonProvider),
              onRetry: () => ref.invalidate(countrySeasonProvider),
              builder: (season) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  CountryCard(season: season),
                  const SizedBox(height: AppSpacing.md),
                  Text(l10n.countryHelp, style: AppText.label),
                  if (season.matches.isNotEmpty) ...[
                    SectionTitle(l10n.countryMatches),
                    for (final match in season.matches.reversed)
                      _MatchRow(match),
                  ],
                  SectionTitle(l10n.table),
                  if (season.table.isEmpty)
                    Text(l10n.noCountryTable, style: AppText.body),
                  for (final (index, row) in season.table.indexed)
                    StandingRow(
                      rank: index + 1,
                      name: l10n.teamName(row.country),
                      won: row.won,
                      drawn: row.drawn,
                      lost: row.lost,
                      points: row.points,
                      isMine:
                          row.country ==
                          (season.matches.lastOrNull?.countsFor ??
                              season.myCountry),
                    ),
                  SectionTitle(l10n.yourCountry),
                  Text(
                    season.myCountry == null
                        ? l10n.countryNone
                        : l10n.countryName(season.myCountry!),
                    style: AppText.body,
                  ),
                  Text(
                    l10n.countryChangeHelp,
                    style: AppText.label.copyWith(color: AppColors.muted),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  if (action.failureCode case final code?) ...[
                    Notice(
                      message: l10n.failureText(code),
                      kind: NoticeKind.error,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                  ],
                  AppButton(
                    label: action.isBusy
                        ? l10n.loading
                        : season.myCountry == null
                        ? l10n.chooseCountry
                        : l10n.changeCountry,
                    kind: AppButtonKind.secondary,
                    onPressed: action.isBusy ? null : () => choose().ignore(),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One round: the score, or when it is revealed.
class _MatchRow extends StatelessWidget {
  const _MatchRow(this.match);

  final CountryMatch match;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final (home, away) = (match.homeScore, match.awayScore);
    // Stacked, so that long names and large text have the full width.
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.matchTitle(
                l10n.teamName(match.home),
                l10n.opponentName(match.away),
              ),
              style: AppText.body,
            ),
            Text(
              home == null || away == null
                  ? l10n.resultAt(kickoffText(l10n, match))
                  : l10n.scoreLine(
                      formatOneDecimal(l10n, home),
                      formatOneDecimal(l10n, away),
                    ),
              style: AppText.heading,
            ),
            Text(
              l10n.scoresFromGameweek(match.gameweek),
              style: AppText.label.copyWith(color: AppColors.muted),
            ),
          ],
        ),
      ),
    );
  }
}
