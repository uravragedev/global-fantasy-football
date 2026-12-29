import 'package:app/core/format/price_format.dart';
import 'package:app/core/widgets/async_view.dart';
import 'package:app/core/widgets/code_box.dart';
import 'package:app/design_system/design_system.dart';
import 'package:app/domain/models/leagues.dart';
import 'package:app/features/leagues/application/leagues_providers.dart';
import 'package:app/features/leagues/presentation/leagues_text.dart';
import 'package:app/features/leagues/presentation/table_row.dart';
import 'package:app/l10n/failure_text.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Awards and table of one private league. Fixtures and reactions come in P20.
class LeagueScreen extends ConsumerWidget {
  const LeagueScreen({
    required this.leagueId,
    required this.onOpenRivalry,
    super.key,
  });

  final int leagueId;

  /// Called with the user ID of the opponent.
  final ValueChanged<String> onOpenRivalry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final detail = ref.watch(leagueProvider(leagueId));
    return Scaffold(
      appBar: AppBar(
        title: Text(detail.value?.league.name ?? l10n.screenLeague),
      ),
      body: RefreshIndicator(
        onRefresh: () => ref
            .refresh(leagueProvider(leagueId).future)
            .then((_) {})
            .catchError((Object _) {}),
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.md),
          children: [
            AsyncView(
              value: detail,
              onRetry: () => ref.invalidate(leagueProvider(leagueId)),
              builder: (detail) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!detail.league.hasStarted) _Lobby(detail.league),
                  if (detail.awards.isNotEmpty) ..._awards(l10n, detail),
                  SectionTitle(
                    detail.league.hasStarted ? l10n.table : l10n.members,
                  ),
                  if (detail.league.hasStarted)
                    Text(l10n.rivalryHint, style: AppText.label),
                  for (final (index, row) in detail.rows.indexed)
                    StandingRow(
                      rank: index + 1,
                      name: row.username,
                      won: row.won,
                      drawn: row.drawn,
                      lost: row.lost,
                      points: row.points,
                      isMine: row.squadId == detail.mySquadId,
                      onTap: row.squadId == detail.mySquadId
                          ? null
                          : () => onOpenRivalry(row.userId),
                    ),
                  if (detail.awards.isNotEmpty) _History(detail.awards),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The three titles of the newest finished gameweek.
  List<Widget> _awards(AppLocalizations l10n, LeagueDetail detail) {
    final gameweek = detail.awards.first.gameweek;
    return [
      SectionTitle(l10n.awardsTitle(gameweek)),
      for (final award in Award.values)
        if ([
              for (final a in detail.awards)
                if (a.gameweek == gameweek && a.award == award) a,
            ]
            case final winners when winners.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.xs),
            child: _AwardCard(winners),
          ),
    ];
  }
}

/// Before the league starts: the code, and the start button for the owner.
class _Lobby extends ConsumerWidget {
  const _Lobby(this.league);

  final LeagueSummary league;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final actions = leagueActionsProvider('start');
    final action = ref.watch(actions);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.notStarted(league.memberCount, league.maxMembers),
          style: AppText.label,
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(l10n.shareCode, style: AppText.body),
        const SizedBox(height: AppSpacing.xs),
        CodeBox(code: league.inviteCode),
        const SizedBox(height: AppSpacing.md),
        if (action.failureCode case final code?) ...[
          Notice(message: l10n.failureText(code), kind: NoticeKind.error),
          const SizedBox(height: AppSpacing.sm),
        ],
        if (league.isOwner) ...[
          Text(l10n.startLeagueHelp, style: AppText.label),
          const SizedBox(height: AppSpacing.xs),
          AppButton(
            label: action.isBusy ? l10n.loading : l10n.startLeague,
            onPressed: action.isBusy
                ? null
                : () => ref.read(actions.notifier).start(league.id).ignore(),
          ),
        ] else
          Text(l10n.waitForOwner, style: AppText.label),
      ],
    );
  }
}

class _AwardCard extends StatelessWidget {
  const _AwardCard(this.winners);

  /// All winners of one award in one gameweek.
  final List<LeagueAward> winners;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final award = winners.first.award;
    return SurfaceCard(
      child: Row(
        children: [
          Icon(switch (award) {
            Award.bestCaptain => Icons.military_tech_outlined,
            Award.worstBench => Icons.event_seat_outlined,
            Award.bestFind => Icons.travel_explore,
          }, color: AppColors.accent),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.awardName(award),
                  style: AppText.label.copyWith(color: AppColors.muted),
                ),
                for (final winner in winners)
                  Text(winnerText(l10n, winner), style: AppText.body),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          Text(
            formatOneDecimal(l10n, winners.first.value),
            style: AppText.title,
          ),
        ],
      ),
    );
  }
}

String winnerText(AppLocalizations l10n, LeagueAward award) =>
    switch (award.playerName) {
      null => award.username,
      final player => l10n.awardWinner(award.username, player),
    };

/// How often each member has won each title.
class _History extends StatelessWidget {
  const _History(this.awards);

  final List<LeagueAward> awards;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final counts = <String, Map<Award, int>>{};
    for (final award in awards) {
      counts
          .putIfAbsent(award.username, () => {})
          .update(award.award, (n) => n + 1, ifAbsent: () => 1);
    }
    int total(String name) => counts[name]!.values.fold(0, (a, b) => a + b);
    final names = counts.keys.toList()
      ..sort((a, b) => total(b).compareTo(total(a)));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(l10n.trophyCabinet),
        for (final name in names)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(name, style: AppText.body),
            subtitle: Text(
              [
                for (final award in Award.values)
                  if (counts[name]![award] case final count?)
                    l10n.awardCount(l10n.awardName(award), count),
              ].join(', '),
              style: AppText.label.copyWith(color: AppColors.muted),
            ),
          ),
      ],
    );
  }
}
