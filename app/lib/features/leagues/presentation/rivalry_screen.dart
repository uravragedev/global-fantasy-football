import 'package:app/core/format/price_format.dart';
import 'package:app/core/widgets/async_view.dart';
import 'package:app/design_system/design_system.dart';
import 'package:app/domain/rules/rivalry.dart';
import 'package:app/features/leagues/application/leagues_providers.dart';
import 'package:app/features/leagues/presentation/leagues_text.dart';
import 'package:app/features/leagues/presentation/table_row.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// The all-time record against one friend.
class RivalryScreen extends ConsumerWidget {
  const RivalryScreen({required this.opponentUserId, super.key});

  static const _recentWeeks = 5;

  final String opponentUserId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final rivalry = rivalryProvider(opponentUserId);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.screenRivalry)),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          AsyncView(
            value: ref.watch(rivalry),
            onRetry: () => ref.invalidate(rivalry),
            builder: (value) => value.weeks.isEmpty
                ? EmptyState(
                    icon: Icons.sports_soccer,
                    message: l10n.noRivalry(value.username),
                  )
                : _Record(value.username, RivalryRecord(value.weeks)),
          ),
        ],
      ),
    );
  }
}

class _Record extends StatelessWidget {
  const _Record(this.username, this.record);

  final String username;
  final RivalryRecord record;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final won = record.count(MatchResult.won);
    final lost = record.count(MatchResult.lost);
    final streak = record.streak!;
    String score(RivalryWeek week) => l10n.scoreLine(
      formatOneDecimal(l10n, week.mine),
      formatOneDecimal(l10n, week.theirs),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MergeSemantics(
          child: SurfaceCard(
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(child: Text(l10n.you, style: AppText.heading)),
                    Expanded(
                      child: Text(
                        username,
                        style: AppText.heading,
                        textAlign: TextAlign.end,
                      ),
                    ),
                  ],
                ),
                Text(l10n.scoreLine('$won', '$lost'), style: AppText.score),
                Text(
                  l10n.drawnCount(record.count(MatchResult.drawn)),
                  style: AppText.label.copyWith(color: AppColors.muted),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Text(
          l10n.streakText(streak.result, streak.length),
          style: AppText.heading,
        ),
        if (record.biggestWin case final week?)
          Text(
            l10n.biggestWin(score(week), week.gameweek),
            style: AppText.body,
          ),
        SectionTitle(l10n.lastResults),
        for (final week in record.weeks.take(RivalryScreen._recentWeeks))
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(score(week), style: AppText.heading),
            subtitle: Text(
              l10n.gameweekTitle(week.gameweek),
              style: AppText.label.copyWith(color: AppColors.muted),
            ),
            trailing: Text(
              l10n.resultText(resultOf(week)),
              style: AppText.label.copyWith(
                color: switch (resultOf(week)) {
                  MatchResult.won => AppColors.up,
                  MatchResult.drawn => AppColors.muted,
                  MatchResult.lost => AppColors.down,
                },
              ),
            ),
          ),
      ],
    );
  }
}
