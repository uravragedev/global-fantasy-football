import 'package:app/design_system/tokens.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:flutter/widgets.dart';

enum SkeletonShape { row, card, chart }

/// Still placeholder in the final layout. It does not shimmer, so it is
/// already right for people who turn motion off.
class SkeletonBlock extends StatelessWidget {
  const SkeletonBlock({required this.shape, super.key});

  final SkeletonShape shape;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: AppLocalizations.of(context).loading,
      child: switch (shape) {
        SkeletonShape.card => const _Block(width: 64, height: 84),
        SkeletonShape.chart => const _Block(height: 180),
        SkeletonShape.row => const Padding(
          padding: EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          child: Row(
            children: [
              _Block(width: 40, height: 40),
              SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Block(width: 140, height: 16),
                    SizedBox(height: AppSpacing.xs),
                    _Block(width: 90, height: 12),
                  ],
                ),
              ),
            ],
          ),
        ),
      },
    );
  }
}

class _Block extends StatelessWidget {
  const _Block({required this.height, this.width = double.infinity});

  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.all(AppRadius.chip),
      ),
    );
  }
}
