import 'package:app/design_system/tokens.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

enum PlayerStatus {
  injured,
  doubtful,
  suspended,
  noMatch,
  leagueBreak,
  seasonOver,
}

class StatusBadge extends StatelessWidget {
  const StatusBadge({required this.status, super.key});

  final PlayerStatus status;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final (label, icon, color) = switch (status) {
      PlayerStatus.injured => (
        l10n.statusInjured,
        Icons.local_hospital_outlined,
        AppColors.down,
      ),
      PlayerStatus.doubtful => (
        l10n.statusDoubtful,
        Icons.help_outline,
        AppColors.down,
      ),
      PlayerStatus.suspended => (
        l10n.statusSuspended,
        Icons.block,
        AppColors.danger,
      ),
      PlayerStatus.noMatch => (
        l10n.statusNoMatch,
        Icons.event_busy_outlined,
        AppColors.muted,
      ),
      PlayerStatus.leagueBreak => (
        l10n.statusLeagueBreak,
        Icons.pause_circle_outline,
        AppColors.muted,
      ),
      PlayerStatus.seasonOver => (
        l10n.statusSeasonOver,
        Icons.flag_outlined,
        AppColors.muted,
      ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xs,
        vertical: AppSpacing.xxs,
      ),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.all(AppRadius.chip),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: AppSpacing.xxs),
          Flexible(
            child: Text(label, style: AppText.label.copyWith(color: color)),
          ),
        ],
      ),
    );
  }
}
