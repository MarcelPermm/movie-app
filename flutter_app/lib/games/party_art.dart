import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Affiche with separate sky, silhouettes, mask and moving reflections.
class PartyArt extends StatelessWidget {
  final bool spy;
  const PartyArt({super.key, required this.spy});
  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: AspectRatio(
      aspectRatio: 3.7,
      child: TweenAnimationBuilder<double>(
        duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 850),
        tween: Tween(begin: 0, end: 1),
        curve: Curves.easeOutCubic,
        builder: (_, t, _) => CustomPaint(painter: _Poster(spy, t)),
      ),
    ),
  );
}

class _Poster extends CustomPainter {
  final bool spy;
  final double t;
  const _Poster(this.spy, this.t);
  @override
  void paint(Canvas c, Size size) {
    c.scale(size.width / 444);
    const bounds = Rect.fromLTWH(0, 0, 444, 120);
    c.clipRRect(RRect.fromRectAndRadius(bounds, const Radius.circular(22)));
    c.drawRect(
      bounds,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0, .35),
          radius: 1.95,
          colors: spy
              ? const [Color(0xff318988), Color(0xff0d2446)]
              : const [Color(0xffdf736c), Color(0xff4b2c82)],
        ).createShader(bounds),
    );
    const dark = Color(0xff101629), lemon = Color(0xffffdc89), paper = Color(0xffffeeee);
    final fill = Paint();
    for (int i = 0; i < 35; i++) {
      final x = (i * 173 % 434) + 4.0, y = (i * 71 % 100) + 10.0;
      final r = (i % 3 + 1.0) * (1 + .45 * math.sin(i + t * 6));
      c.drawCircle(Offset(x, y), r, fill..color = i.isEven ? Colors.white38 : lemon);
    }
    c.translate(222, 60);
    if (spy) {
      c.drawCircle(Offset(62, 22 - t * 42), 42, fill..color = lemon);
      for (int i = 0; i < 19; i++) {
        final x = i * 24.0 - 229, y = 60 - (i * 37 % 46) - 17.0;
        c.drawRect(
          Rect.fromLTWH(x, y, 23, 90),
          fill..color = i.isOdd ? const Color(0xff18345b) : const Color(0xff122542),
        );
        for (int j = 0; j < 4; j++) {
          c.drawRect(
            Rect.fromLTWH(x + 4 + j % 2 * 8, y + 5 + (j ~/ 2) * 9, 4, 5),
            fill..color = (j + i) % 3 == 0 ? lemon : Colors.white24,
          );
        }
      }
      c.translate(0, 8 + 40 * (1 - t));
      c.drawPath(
        Path()
          ..moveTo(-90, 60)
          ..lineTo(-46, 33)
          ..lineTo(-62, 5)
          ..lineTo(62, 5)
          ..lineTo(46, 33)
          ..lineTo(90, 60)
          ..close(),
        fill..color = dark,
      );
      c.drawPath(
        Path()
          ..moveTo(-58, 10)
          ..lineTo(-9, 56)
          ..lineTo(-40, 18)
          ..close(),
        fill..color = const Color(0xff447692),
      );
      c.drawPath(
        Path()
          ..moveTo(58, 10)
          ..lineTo(9, 56)
          ..lineTo(40, 18)
          ..close(),
        fill,
      );
      c.drawOval(const Rect.fromLTWH(-35, -40, 70, 78), fill..color = dark);
      for (final d in [-1.0, 1.0]) {
        c.save();
        c.scale(d, 1);
        c.drawPath(
          Path()
            ..moveTo(4, 1)
            ..lineTo(28, -4)
            ..quadraticBezierTo(18, 12, 4, 1),
          fill..color = lemon,
        );
        c.restore();
      }
      c.rotate(.085 * t);
      c.drawPath(
        Path()
          ..moveTo(-42, -17)
          ..lineTo(-30, -56)
          ..lineTo(1, -51)
          ..lineTo(28, -56)
          ..lineTo(43, -17)
          ..close(),
        fill..color = dark,
      );
      c.drawRect(const Rect.fromLTWH(-37, -29, 74, 11), fill..color = const Color(0xff217983));
      c.drawOval(const Rect.fromLTWH(-70, -22, 140, 14), fill..color = dark);
    } else {
      for (int i = -1; i <= 1; i++) {
        c.save();
        c.rotate(i * (.5 - .16 * t));
        c.translate(i * 78, 15 * (1 - t) + i.abs() * 10);
        final face = RRect.fromRectAndRadius(
          const Rect.fromLTWH(-35, -45, 70, 90),
          const Radius.circular(13),
        );
        c.drawRRect(face.shift(const Offset(0, 5)), fill..color = const Color(0x7f321d4e));
        c.drawRRect(
          face,
          fill
            ..color = i == 0
                ? lemon
                : i == 1
                ? const Color(0xff92e5e0)
                : paper,
        );
        if (i == 0) {
          c.drawPath(
            Path()
              ..moveTo(-14, -15)
              ..cubicTo(-15, -35, 20, -33, 14, -15)
              ..cubicTo(11, -6, 0, -8, 0, 7),
            Paint()
              ..color = dark
              ..strokeWidth = 10
              ..style = PaintingStyle.stroke
              ..strokeCap = StrokeCap.round,
          );
          c.drawCircle(const Offset(0, 23), 6, fill..color = dark);
        } else {
          for (final x in [-11.0, 11.0]) {
            c.drawOval(Rect.fromLTWH(x - 4, -14, 8, 14), fill..color = dark);
          }
          c.drawArc(const Rect.fromLTWH(-14, -6, 28, 24), .16, 2.82, true, fill);
        }
        c.restore();
      }
    }
  }

  @override
  bool shouldRepaint(_Poster old) => old.spy != spy || t != old.t;
}
