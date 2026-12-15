import 'package:flutter/material.dart';

/// Brand colours of the mark. The launcher icon keeps them in dark mode too.
abstract final class LogoColors {
  static const Color green = Color(0xFF0F5C45);
  static const Color mint = Color(0xFF7FD8B4);
  static const Color white = Color(0xFFFFFFFF);
}

/// The LenDen mark, "Rupaya chakra": a rupee inside two arrows going round
/// with solid heads (money goes out and comes back). Drawn on the same 108-unit grid as the
/// Android adaptive icon (res/drawable/ic_launcher_foreground.xml), so the
/// app, the splash and the launcher match.
class LogoPainter extends CustomPainter {
  const LogoPainter({
    this.background,
    this.backgroundRadius = 0,
    this.loop = LogoColors.mint,
    this.rupee = LogoColors.white,
    this.zoom = 1,
  });

  /// Fill behind the mark; null leaves it clear.
  final Color? background;

  /// Corner radius of the background, as a share of the side (0.5 = circle).
  final double backgroundRadius;
  final Color loop;
  final Color rupee;

  /// 1 draws the full 108 grid (adaptive icon); larger crops in on the mark.
  final double zoom;

  static Path loopPath() => Path()
    ..moveTo(33.3, 46.5)
    ..arcToPoint(const Offset(70.3, 39.3), radius: const Radius.circular(22))
    ..moveTo(74.7, 61.5)
    ..arcToPoint(const Offset(37.7, 68.7), radius: const Radius.circular(22));

  /// The two solid arrowheads at the ends of the loop.
  static Path headsPath() => Path()
    ..moveTo(75.8, 45.4)
    ..lineTo(73.1, 35.7)
    ..lineTo(66.5, 41.6)
    ..close()
    ..moveTo(32.2, 62.6)
    ..lineTo(34.9, 72.3)
    ..lineTo(41.5, 66.4)
    ..close();

  static Path rupeePath() => Path()
    ..moveTo(46.5, 43.5)
    ..lineTo(61.5, 43.5)
    ..moveTo(46.5, 49.5)
    ..lineTo(61.5, 49.5)
    ..moveTo(49.5, 43.5)
    ..cubicTo(58.5, 43.5, 58.5, 56, 49.5, 56)
    ..lineTo(60.5, 66);

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.shortestSide;
    if (background != null) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(side * backgroundRadius)),
        Paint()..color = background!,
      );
    }
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(side / 108 * zoom);
    canvas.translate(-54, -54);
    Paint stroke(Color c, double w) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;
    canvas.drawPath(loopPath(), stroke(loop, 4));
    // Filled, with a thin stroke so the corners are softly rounded.
    canvas.drawPath(headsPath(), Paint()..color = loop..isAntiAlias = true);
    canvas.drawPath(headsPath(), stroke(loop, 1.6));
    canvas.drawPath(rupeePath(), stroke(rupee, 3.8));
    canvas.restore();
  }

  @override
  bool shouldRepaint(LogoPainter old) =>
      old.background != background ||
      old.backgroundRadius != backgroundRadius ||
      old.loop != loop ||
      old.rupee != rupee ||
      old.zoom != zoom;
}

/// The mark in the brand squircle, as on the Welcome screen.
class LogoMark extends StatelessWidget {
  const LogoMark({super.key, this.size = 120});

  final double size;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox(
        width: size,
        height: size,
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: LogoColors.green,
            shape: ContinuousRectangleBorder(borderRadius: BorderRadius.circular(size * 0.6)),
          ),
          // Same size as on the splash: the mark spans about 62% of the squircle.
          child: const CustomPaint(painter: LogoPainter(zoom: 1.35)),
        ),
      ),
    );
  }
}
