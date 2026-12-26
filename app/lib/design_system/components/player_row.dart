import 'package:app/core/format/price_format.dart';
import 'package:app/design_system/components/price_tag.dart';
import 'package:app/design_system/components/shirt.dart';
import 'package:app/design_system/tokens.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// A player in a list. [trailing] holds the action, such as a watchlist star
/// or a compare tick box, and [badge] holds a status.
class PlayerRow extends StatelessWidget {
  const PlayerRow({
    required this.name,
    required this.meta,
    required this.priceTenths,
    required this.form,
    required this.primary,
    required this.secondary,
    this.pattern = ShirtPattern.plain,
    this.deltaTenths = 0,
    this.isSelected = false,
    this.badge,
    this.trailing,
    this.onTap,
    super.key,
  });

  final String name;

  /// Position, league and tier, already formatted.
  final String meta;
  final int priceTenths;
  final int deltaTenths;
  final double form;
  final Color primary;
  final Color secondary;
  final ShirtPattern pattern;
  final bool isSelected;
  final Widget? badge;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // Side by side when there is room, stacked when text is large.
    final isStacked = MediaQuery.textScalerOf(context).scale(10) > 13;
    final price = PriceTag(priceTenths: priceTenths, deltaTenths: deltaTenths);
    final formText = Text(
      l10n.formValue(formatOneDecimal(l10n, form)),
      style: AppText.label.copyWith(color: AppColors.muted),
    );
    return Material(
      color: isSelected ? AppColors.raised : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          child: Row(
            children: [
              SizedBox(
                width: 40,
                child: Shirt(
                  primary: primary,
                  secondary: secondary,
                  pattern: pattern,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, style: AppText.heading),
                    Text(
                      meta,
                      style: AppText.label.copyWith(color: AppColors.muted),
                    ),
                    if (isStacked) ...[price, formText],
                    if (badge != null) ...[
                      const SizedBox(height: AppSpacing.xxs),
                      badge!,
                    ],
                  ],
                ),
              ),
              if (!isStacked) ...[
                const SizedBox(width: AppSpacing.xs),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [price, formText],
                ),
              ],
              ?trailing,
            ],
          ),
        ),
      ),
    );
  }
}
