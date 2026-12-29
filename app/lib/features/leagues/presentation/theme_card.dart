import 'package:app/core/format/price_format.dart';
import 'package:app/design_system/design_system.dart';
import 'package:app/domain/models/leagues.dart';
import 'package:app/features/leagues/application/leagues_providers.dart';
import 'package:app/features/leagues/presentation/leagues_text.dart';
import 'package:app/l10n/failure_text.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class ThemeCard extends ConsumerWidget {
  const ThemeCard({required this.theme, super.key});

  final ThemeWeek theme;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final actions = leagueActionsProvider('theme');
    final action = ref.watch(actions);
    final starting = [
      for (final player in theme.players)
        if (player.isStarter) player.name.split(' ').last,
    ];
    final benched = theme.players.length - starting.length;
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.gameweekTitle(theme.gameweek),
            style: AppText.label.copyWith(color: AppColors.muted),
          ),
          Text(l10n.themeName(theme), style: AppText.title),
          if (l10n.themeHelp(theme) case final help?)
            Text(help, style: AppText.body),
          const SizedBox(height: AppSpacing.xs),
          Text(l10n.themeStarters(starting.length), style: AppText.label),
          if (starting.isNotEmpty)
            Text(
              starting.join(', '),
              style: AppText.label.copyWith(color: AppColors.muted),
            ),
          if (benched > 0)
            Text(
              l10n.themeBenched(benched),
              style: AppText.label.copyWith(color: AppColors.muted),
            ),
          const SizedBox(height: AppSpacing.sm),
          if (action.failureCode case final code?) ...[
            Notice(message: l10n.failureText(code), kind: NoticeKind.error),
            const SizedBox(height: AppSpacing.sm),
          ],
          if (theme case (
            id: _,
            key: _,
            name: _,
            gameweek: _,
            players: _,
            hasJoined: true,
            :final points?,
            :final rank?,
          ))
            Text(
              l10n.themeScore(formatOneDecimal(l10n, points), rank),
              style: AppText.heading,
            )
          else if (theme.hasJoined)
            Text(l10n.themeJoined, style: AppText.heading)
          else
            AppButton(
              label: action.isBusy ? l10n.loading : l10n.joinTheme,
              onPressed: action.isBusy
                  ? null
                  : () => ref
                        .read(actions.notifier)
                        .joinTheme(theme.id)
                        .ignore(),
            ),
        ],
      ),
    );
  }
}
