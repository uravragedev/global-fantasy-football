import 'package:app/design_system/tokens.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:flutter/widgets.dart';

/// One statistic with its value, its percentile and a tick at the median.
class PercentileBar extends StatelessWidget {
  const PercentileBar({
    required this.metric,
    required this.value,
    required this.percentile,
    this.minutesSample,
    super.key,
  }) : assert(
         percentile >= 0 && percentile <= 100,
         'A percentile is between 0 and 100',
       );

  final String metric;

  /// The real number, already formatted, for example "0.51".
  final String value;
  final int percentile;
  final int? minutesSample;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Semantics(
      label: l10n.percentileLabel(metric, value, percentile),
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(metric, style: AppText.label)),
              const SizedBox(width: AppSpacing.xs),
              Text(
                value,
                style: AppText.label.copyWith(color: AppColors.muted),
              ),
              const SizedBox(width: AppSpacing.sm),
              Text('$percentile', style: AppText.heading),
            ],
          ),
          const SizedBox(height: AppSpacing.xxs),
          SizedBox(
            height: 12,
            width: double.infinity,
            child: CustomPaint(
              painter: _BarPainter(
                percentile / 100,
                Directionality.of(context),
              ),
            ),
          ),
          if (minutesSample != null)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xxs),
              child: Text(
                l10n.basedOnMinutes(minutesSample!),
                style: AppText.micro.copyWith(color: AppColors.muted),
              ),
            ),
        ],
      ),
    );
  }
}

class _BarPainter extends CustomPainter {
  const _BarPainter(this.fraction, this.direction);

  final double fraction;
  final TextDirection direction;

  @override
  void paint(Canvas canvas, Size size) {
    final track = Rect.fromLTWH(0, 2, size.width, size.height - 4);
    final width = size.width * fraction;
    final left = direction == TextDirection.ltr ? 0.0 : size.width - width;
    canvas
      ..drawRRect(
        RRect.fromRectAndRadius(track, const Radius.circular(4)),
        Paint()..color = AppColors.raised,
      )
      ..drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(left, 2, width, size.height - 4),
          const Radius.circular(4),
        ),
        Paint()..color = fraction >= 0.5 ? AppColors.up : AppColors.down,
      )
      ..drawRect(
        Rect.fromCenter(
          center: size.center(Offset.zero),
          width: 2,
          height: size.height,
        ),
        Paint()..color = AppColors.text,
      );
  }

  @override
  bool shouldRepaint(_BarPainter old) =>
      old.fraction != fraction || old.direction != direction;
}
