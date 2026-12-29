import 'package:app/core/format/price_format.dart';
import 'package:app/design_system/tokens.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

class BudgetBar extends StatelessWidget {
  const BudgetBar({
    required this.bankTenths,
    required this.budgetTenths,
    super.key,
  }) : assert(budgetTenths > 0, 'A budget is needed to draw the bar');

  /// Money left. Negative when the draft squad costs too much.
  final int bankTenths;
  final int budgetTenths;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isOver = bankTenths < 0;
    final spent = ((budgetTenths - bankTenths) / budgetTenths).clamp(0.0, 1.0);
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (isOver) ...[
                const Icon(Icons.error, size: 18, color: AppColors.danger),
                const SizedBox(width: AppSpacing.xxs),
              ],
              Expanded(
                child: Text(
                  isOver
                      ? l10n.overBudget(formatPrice(l10n, -bankTenths))
                      : l10n.moneyLeft,
                  style: AppText.label.copyWith(
                    color: isOver ? AppColors.danger : AppColors.muted,
                  ),
                ),
              ),
              if (!isOver)
                Text(formatPrice(l10n, bankTenths), style: AppText.title),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          ExcludeSemantics(
            child: ClipRRect(
              borderRadius: const BorderRadius.all(Radius.circular(4)),
              child: LinearProgressIndicator(
                value: spent,
                minHeight: 8,
                backgroundColor: AppColors.raised,
                color: isOver ? AppColors.danger : AppColors.accent,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
