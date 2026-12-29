import 'package:app/core/widgets/async_view.dart';
import 'package:app/design_system/design_system.dart';
import 'package:app/domain/models/leagues.dart';
import 'package:app/features/leagues/application/leagues_providers.dart';
import 'package:app/features/leagues/presentation/country_card.dart';
import 'package:app/features/leagues/presentation/table_row.dart';
import 'package:app/features/leagues/presentation/theme_card.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// The Leagues tab. Each part loads on its own, so one failure stays small.
class LeaguesScreen extends ConsumerWidget {
  const LeaguesScreen({
    required this.actions,
    required this.onOpenLeague,
    required this.onNewLeague,
    required this.onOpenCountry,
    required this.onOpenLeaderboards,
    super.key,
  });

  /// Shop and settings.
  final List<Widget> actions;
  final ValueChanged<int> onOpenLeague;
  final VoidCallback onNewLeague;
  final VoidCallback onOpenCountry;
  final VoidCallback onOpenLeaderboards;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = ref.watch(themeWeekProvider);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.tabLeagues), actions: actions),
      body: RefreshIndicator(
        onRefresh: () {
          ref
            ..invalidate(themeWeekProvider)
            ..invalidate(countrySeasonProvider);
          return ref
              .refresh(myLeaguesProvider.future)
              .then((_) {})
              .catchError(
                (Object _) {}, // the screen shows it
              );
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            0,
            AppSpacing.md,
            AppSpacing.md,
          ),
          children: [
            SectionTitle(l10n.myLeagues),
            AsyncView(
              value: ref.watch(myLeaguesProvider),
              onRetry: () => ref.invalidate(myLeaguesProvider),
              builder: (leagues) => _MyLeagues(leagues, onOpen: onOpenLeague),
            ),
            const SizedBox(height: AppSpacing.xs),
            AppButton(
              label: l10n.screenNewLeague,
              icon: Icons.add,
              onPressed: onNewLeague,
            ),
            // Without a theme there is nothing to say here.
            if (theme case AsyncValue(value: []))
              const SizedBox.shrink()
            else ...[
              SectionTitle(l10n.themeWeek),
              AsyncView(
                value: theme,
                onRetry: () => ref.invalidate(themeWeekProvider),
                builder: (themes) => ThemeCard(theme: themes.single),
              ),
            ],
            SectionTitle(l10n.countryWeek),
            AsyncView(
              value: ref.watch(countrySeasonProvider),
              onRetry: () => ref.invalidate(countrySeasonProvider),
              builder: (season) =>
                  CountryCard(season: season, onOpen: onOpenCountry),
            ),
            const SizedBox(height: AppSpacing.lg),
            AppButton(
              label: l10n.screenLeaderboards,
              kind: AppButtonKind.secondary,
              onPressed: onOpenLeaderboards,
            ),
          ],
        ),
      ),
    );
  }
}

class _MyLeagues extends StatelessWidget {
  const _MyLeagues(this.leagues, {required this.onOpen});

  final List<LeagueSummary> leagues;
  final ValueChanged<int> onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (leagues.isEmpty) {
      return Text(l10n.noLeagues, style: AppText.body);
    }
    return Column(
      children: [
        for (final league in leagues)
          ListTile(
            onTap: () => onOpen(league.id),
            contentPadding: EdgeInsets.zero,
            title: Text(league.name, style: AppText.body),
            subtitle: Text(
              league.hasStarted
                  ? l10n.memberCount(league.memberCount)
                  : l10n.notStarted(league.memberCount, league.maxMembers),
              style: AppText.label.copyWith(color: AppColors.muted),
            ),
            trailing: const Icon(Icons.chevron_right, color: AppColors.text),
          ),
      ],
    );
  }
}
