import 'package:app/design_system/components/player_pitch_card.dart';
import 'package:app/design_system/tokens.dart';
import 'package:material_ui/material_ui.dart';

/// The green pitch. Each line has up to five cards.
class Pitch extends StatelessWidget {
  const Pitch({required this.lines, super.key});

  final List<List<Widget>> lines;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: const _PitchPainter(),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xxs,
          vertical: AppSpacing.sm,
        ),
        child: Column(
          children: [
            for (final (index, line) in lines.indexed) ...[
              if (index > 0) const SizedBox(height: AppSpacing.xs),
              PitchLine(children: line),
            ],
          ],
        ),
      ),
    );
  }
}

/// Every place is a fifth of the width with its card in the middle, and the
/// line itself is centred. So lines of any length stay symmetrical.
class PitchLine extends StatelessWidget {
  const PitchLine({required this.children, super.key});

  static const maxCards = 5;

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (final child in children)
            SizedBox(
              width: constraints.maxWidth / maxCards,
              child: Center(child: child),
            ),
        ],
      ),
    );
  }
}

/// A free place that can be filled.
class EmptyPlace extends StatelessWidget {
  const EmptyPlace({
    required this.label,
    required this.onTap,
    this.isOnPitch = true,
    super.key,
  });

  /// Read out by screen readers.
  final String label;
  final VoidCallback onTap;
  final bool isOnPitch;

  @override
  Widget build(BuildContext context) {
    final color = isOnPitch ? AppColors.onAccent : AppColors.accent;
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox.fromSize(
          size: PlayerPitchCard.size,
          child: CustomPaint(
            painter: _DashedBorder(
              color,
              // Hides the pitch markings behind the place.
              fill: isOnPitch ? AppColors.pitch : AppColors.base,
            ),
            child: Center(child: Icon(Icons.add, color: color)),
          ),
        ),
      ),
    );
  }
}

class _PitchPainter extends CustomPainter {
  const _PitchPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final area = RRect.fromRectAndRadius(Offset.zero & size, AppRadius.card);
    final line = Paint()
      ..color = AppColors.pitchLine
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas
      ..save()
      ..clipRRect(area)
      ..drawRRect(area, Paint()..color = AppColors.pitch)
      ..drawCircle(Offset(size.width / 2, 0), 54, line)
      ..drawRect(
        Rect.fromLTRB(
          size.width * 0.22,
          size.height - 72,
          size.width * 0.78,
          size.height + 2,
        ),
        line,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_PitchPainter old) => false;
}

class _DashedBorder extends CustomPainter {
  const _DashedBorder(this.color, {required this.fill});

  final Color color;
  final Color fill;

  @override
  void paint(Canvas canvas, Size size) {
    const dash = 5.0;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final shape = RRect.fromRectAndRadius(
      (Offset.zero & size).deflate(1),
      AppRadius.chip,
    );
    canvas.drawRRect(shape, Paint()..color = fill);
    final border = Path()..addRRect(shape);
    for (final metric in border.computeMetrics()) {
      for (var start = 0.0; start < metric.length; start += dash * 2) {
        canvas.drawPath(metric.extractPath(start, start + dash), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorder old) => 
      old.color != color || old.fill != fill;
}
