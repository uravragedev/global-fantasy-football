import 'package:app/design_system/tokens.dart';
import 'package:flutter/widgets.dart';

enum ShirtPattern { plain, stripe, stripes, hoops, halves, sash, yoke, sleeves }

/// A generic shirt made from two colours. Never copies a real kit.
class Shirt extends StatelessWidget {
  const Shirt({
    required this.primary,
    required this.secondary,
    this.pattern = ShirtPattern.plain,
    super.key,
  });

  final Color primary;
  final Color secondary;
  final ShirtPattern pattern;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1,
      child: CustomPaint(painter: _ShirtPainter(primary, secondary, pattern)),
    );
  }
}

class _ShirtPainter extends CustomPainter {
  const _ShirtPainter(this.primary, this.secondary, this.pattern);

  final Color primary;
  final Color secondary;
  final ShirtPattern pattern;

  @override
  void paint(Canvas canvas, Size size) {
    // Drawn on a 44 x 44 grid.
    canvas
      ..save()
      ..scale(size.width / 44, size.height / 44);
    final outline = Path()
      ..moveTo(15, 5)
      ..lineTo(3, 12)
      ..lineTo(8, 22)
      ..lineTo(13, 19.5)
      ..lineTo(13, 40)
      ..lineTo(31, 40)
      ..lineTo(31, 19.5)
      ..lineTo(36, 22)
      ..lineTo(41, 12)
      ..lineTo(29, 5)
      ..quadraticBezierTo(22, 12, 15, 5)
      ..close();
    canvas
      ..clipPath(outline)
      ..drawPaint(Paint()..color = primary);

    final second = Paint()..color = secondary;
    void rect(double left, double top, double right, double bottom) =>
        canvas.drawRect(Rect.fromLTRB(left, top, right, bottom), second);
    switch (pattern) {
      case ShirtPattern.plain:
        break;
      case ShirtPattern.stripe:
        rect(19.5, 0, 24.5, 44);
      case ShirtPattern.stripes:
        for (final x in [14.0, 20.5, 27.0]) {
          rect(x, 0, x + 3, 44);
        }
      case ShirtPattern.hoops:
        for (final y in [15.0, 23.0, 31.0]) {
          rect(0, y, 44, y + 4);
        }
      case ShirtPattern.halves:
        rect(22, 0, 44, 44);
      case ShirtPattern.sash:
        canvas.drawPath(
          Path()
            ..moveTo(13, 12)
            ..lineTo(18, 9)
            ..lineTo(31, 33)
            ..lineTo(31, 40)
            ..lineTo(28, 40)
            ..close(),
          second,
        );
      case ShirtPattern.yoke:
        rect(0, 0, 44, 15);
      case ShirtPattern.sleeves:
        rect(0, 0, 13, 44);
        rect(31, 0, 44, 44);
    }
    // One soft shade on the right gives the shirt some volume.
    canvas
      ..drawRect(
        const Rect.fromLTRB(26, 0, 44, 44),
        Paint()..color = AppColors.shirtShade,
      )
      // Keeps a white shirt visible on a light card.
      ..drawPath(
        outline,
        Paint()
          ..color = AppColors.line
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_ShirtPainter old) =>
      old.primary != primary ||
      old.secondary != secondary ||
      old.pattern != pattern;
}
