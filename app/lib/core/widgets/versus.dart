import 'package:app/core/format/price_format.dart';
import 'package:app/design_system/design_system.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// Two sides with their scores in the middle. Null scores show as "v".
class Versus extends StatelessWidget {
  const Versus({
    required this.left,
    required this.right,
    this.leftScore,
    this.rightScore,
    super.key,
  });

  final String left;
  final String right;
  final double? leftScore;
  final double? rightScore;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final (a, b) = (leftScore, rightScore);
    return Column(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: Text(left, style: AppText.heading)),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                right,
                style: AppText.heading,
                textAlign: TextAlign.end,
              ),
            ),
          ],
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            a == null || b == null
                ? l10n.versus
                : l10n.scoreLine(
                    formatOneDecimal(l10n, a),
                    formatOneDecimal(l10n, b),
                  ),
            style: AppText.score,
          ),
        ),
      ],
    );
  }
}
