import 'package:app/design_system/design_system.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// A place in a table: rank, name, record and points.
class StandingRow extends StatelessWidget {
  const StandingRow({
    required this.rank,
    required this.name,
    required this.won,
    required this.drawn,
    required this.lost,
    required this.points,
    this.isMine = false,
    this.onTap,
    super.key,
  });

  final int rank;
  final String name;
  final int won;
  final int drawn;
  final int lost;
  final int points;
  final bool isMine;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListTile(
      onTap: onTap,
      tileColor: isMine ? AppColors.raised : null,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(AppRadius.chip),
      ),
      leading: Text('$rank', style: AppText.heading),
      title: Text(name, style: AppText.body),
      subtitle: Text(
        l10n.record(won, drawn, lost),
        style: AppText.label.copyWith(color: AppColors.muted),
      ),
      trailing: Text(l10n.pointsShort(points), style: AppText.heading),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(
        top: AppSpacing.lg,
        bottom: AppSpacing.xs,
      ),
      child: Semantics(
        header: true,
        child: Text(text, style: AppText.heading),
      ),
    );
  }
}
