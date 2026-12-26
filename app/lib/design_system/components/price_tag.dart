import 'package:app/core/format/price_format.dart';
import 'package:app/design_system/tokens.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// Price with its last change. Direction is shown by arrow as well as colour.
class PriceTag extends StatelessWidget {
  const PriceTag({
    required this.priceTenths,
    this.deltaTenths = 0,
    this.history = const [],
    super.key,
  });

  final int priceTenths;
  final int deltaTenths;

  /// Older to newer prices. Draws a small line when there are two or more.
  final List<int> history;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final price = formatPrice(l10n, priceTenths);
    final change = formatOneDecimal(l10n, deltaTenths.abs() / 10);
    final color = deltaTenths > 0 ? AppColors.up : AppColors.down;
    return Semantics(
      label: switch (deltaTenths) {
        > 0 => l10n.priceUp(price, change),
        < 0 => l10n.priceDown(price, change),
        _ => price,
      },
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (history.length > 1) ...[
            SizedBox(
              width: 40,
              height: 16,
              child: CustomPaint(painter: _SparklinePainter(history)),
            ),
            const SizedBox(width: AppSpacing.xs),
          ],
          Text(price, style: AppText.heading),
          if (deltaTenths != 0) ...[
            const SizedBox(width: AppSpacing.xxs),
            Icon(
              deltaTenths > 0 ? Icons.arrow_upward : Icons.arrow_downward,
              size: 14,
              color: color,
            ),
            Text(change, style: AppText.label.copyWith(color: color)),
          ],
        ],
      ),
    );
  }
}

class _SparklinePainter extends CustomPainter {
  const _SparklinePainter(this.values);

  final List<int> values;

  @override
  void paint(Canvas canvas, Size size) {
    final low = values.reduce((a, b) => a < b ? a : b);
    final high = values.reduce((a, b) => a > b ? a : b);
    final range = high == low ? 1 : high - low;
    final path = Path();
    for (final (i, value) in values.indexed) {
      final x = size.width * i / (values.length - 1);
      final y = size.height * (1 - (value - low) / range);
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = AppColors.muted
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_SparklinePainter old) => old.values != values;
}
