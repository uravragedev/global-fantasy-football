import 'package:app/core/widgets/async_view.dart';
import 'package:app/core/widgets/country_sheet.dart';
import 'package:app/design_system/design_system.dart';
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
            .refresh(countryWeekProvider.future)
            .then((_) {})
            .catchError((Object _) {}),
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.md),
          children: [
            AsyncView(
              value: ref.watch(countryWeekProvider),
              onRetry: () => ref.invalidate(countryWeekProvider),
              builder: (week) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  CountryCard(week: week),
                  const SizedBox(height: AppSpacing.md),
                  Text(l10n.countryHelp, style: AppText.label),
                  SectionTitle(l10n.table),
                  if (week.table.isEmpty)
                    Text(l10n.noCountryTable, style: AppText.body),
                  for (final (index, row) in week.table.indexed)
                    StandingRow(
                      rank: index + 1,
                      name: l10n.teamName(row.country),
                      won: row.won,
                      drawn: row.drawn,
                      lost: row.lost,
                      points: row.points,
                      isMine: row.country == week.countsFor,
                    ),
                  SectionTitle(l10n.yourCountry),
                  Text(
                    week.myCountry == null
                        ? l10n.countryNone
                        : l10n.countryName(week.myCountry!),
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
                        : week.myCountry == null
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
