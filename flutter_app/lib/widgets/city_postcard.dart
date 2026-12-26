import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Небо, набережная и силуэты города рисуются локально.
class CityPostcard extends CustomPainter {
  final bool kazan;
  const CityPostcard({required this.kazan});

  static CityPostcard? forName(String name) {
    final s = name.toLowerCase();
    if (s.contains('казан') || s.contains('kazan')) return const CityPostcard(kazan: true);
    if (s.contains('москв') || s.contains('moscow')) return const CityPostcard(kazan: false);
    return null;
  }

  @override
  void paint(Canvas c, Size size) {
    if (size.isEmpty) return;
    c.save();
    c.clipRect(Offset.zero & size);
    final height = size.height;
    final scale = math.min(height / 270, size.width / 530);
    c.translate(size.width * .66, height * .59);
    c.scale(scale);
    final w = size.width / scale;
    final h = height / scale;
    final sky = Rect.fromLTWH(-w, -.59 * h, 2 * w, h);
    final p = Paint();
    final colors = kazan
        ? const [Color(0xff153347), Color(0xff388993), Color(0xffedcb92), Color(0xff568488)]
        : const [Color(0xff282644), Color(0xff98546d), Color(0xffffab74), Color(0xff694264)];
    void gradient(Rect r, List<Color> stops) {
      c.drawRect(
        r,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: stops,
          ).createShader(r),
      );
    }

    void block(double x, double y, double width, double height, int ink) =>
        c.drawRect(Rect.fromLTWH(x, y, width, height), p..color = Color(ink));
    void dot(double x, double y, double radius, int ink) =>
        c.drawCircle(Offset(x, y), radius, p..color = Color(ink));
    void triangle(double x, double y, double radius, double up, int ink) => c.drawPath(
      Path()
        ..moveTo(x - radius, y)
        ..lineTo(x, y - up)
        ..lineTo(x + radius, y)
        ..close(),
      p..color = Color(ink),
    );
    final rnd = math.Random(74);
    gradient(sky, colors);
    for (var i = 0; i < 63; i++) {
      dot(
        (rnd.nextDouble() - .65) * w,
        -h * (.22 + rnd.nextDouble() * .37),
        rnd.nextDouble() * .85 + .2,
        0x99fff4cc,
      );
    }
    final sunX = kazan ? -82.0 : -103.0;
    for (final pair in [(78.0, 0x18ffcf94), (64.0, 0x26ffda97), (50.0, 0xffffdf9e)]) {
      dot(sunX, -34, pair.$1, pair.$2);
    }
    for (var i = 0; i < 13; i++) {
      block(
        rnd.nextDouble() * 510 - 340,
        -88 + rnd.nextDouble() * 72,
        26 + rnd.nextDouble() * 120,
        .6 + rnd.nextDouble() * 2,
        0x44fff0c0,
      );
    }
    final far = kazan ? 0xff4f7778 : 0xff995d6a;
    final stone = kazan ? 0xff214450 : 0xff572f46;
    final dark = kazan ? 0xff122d39 : 0xff291f36;
    final light = kazan ? 0xff6cb8b2 : 0xffcd785c;
    const gold = 0xffffcf82;
    for (var i = 0; i < 75; i++) {
      final x = rnd.nextDouble() * w - .7 * w;
      final y = rnd.nextDouble() * 40;
      block(x, 12 - y, 18, y + 35, far);
      if (i % 4 == 0) triangle(x + 9, 12 - y, 9, 9, far);
    }
    for (var i = 0; i < 63; i++) {
      final x = rnd.nextDouble() * w - .7 * w;
      final y = rnd.nextDouble() * 24;
      block(x, 16 - y, 21, 26 + y, stone);
      for (var k = 0; k < 3; k++) {
        if (rnd.nextBool()) block(x + 3 + k * 5, 21 - y, 2.4, 3.4, 0xaaffce86);
      }
    }
    void spire(double x, double foot, double width, double rise) {
      block(x - width, foot - rise, width * 2, rise, dark);
      block(x - width, foot - rise, width * .7, rise, stone);
      block(x - width - 2, foot - rise, width * 2 + 4, 3, gold);
      triangle(x, foot - rise, width + 2, width * 4.5, dark);
      block(x - .6, foot - rise - width * 4.5 - 8, 1.2, 9, gold);
      dot(x, foot - rise - width * 4.5 - 9, 1.6, gold);
      for (var i = 0; i < 5; i++) {
        block(x - 1, foot - rise + 8 + i * 7, 2, 4, light);
      }
    }

    if (kazan) {
      for (final x in [-39.0, 77.0]) {
        spire(x, 28, 4, 95);
      }
      dot(19, -15, 44, stone);
      c.drawArc(
        const Rect.fromLTWH(-21, -78, 80, 90),
        math.pi,
        math.pi,
        true,
        p..color = const Color(0xff17485a),
      );
      for (var i = -3; i <= 3; i++) {
        final x = i * 10.0 + 19;
        c.drawPath(
          Path()
            ..moveTo(19, -78)
            ..quadraticBezierTo(x, -66, x, -32),
          Paint()
            ..color = Color(light)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.3,
        );
      }
      block(18, -93, 2, 16, gold);
      dot(19, -95, 4, gold);
      dot(21, -96, 3, 0xff3c747e);
      block(-25, -32, 88, 57, stone);
      for (var i = 0; i < 7; i++) {
        final x = i * 12 - 21.0;
        block(x, -16, 7, 32, dark);
        triangle(x + 3.5, -16, 3.5, 9, dark);
        block(x + 2, -14, 2, 14, gold);
      }
      for (final x in [-19.0, 57.0]) {
        spire(x, 21, 5, 104);
      }
      for (var i = 0; i < 5; i++) {
        block(119.0 + i * 2, 4.0 - i * 12, 29.0 - i * 4, 13, dark);
      }
      triangle(133.5, -44, 7, 43, stone);
      dot(133.5, -89, 2, gold);
    } else {
      void onion(double x, double y, double r, int ink) {
        block(x - r * .72, y, r * 1.44, 44 - y, stone);
        block(x - r * .67, y, r * .35, 40 - y, light);
        final bulb = Path()
          ..moveTo(x - r * .62, y)
          ..cubicTo(x - 1.65 * r, y - 1.15 * r, x - .24 * r, y - 1.45 * r, x, y - 2.3 * r)
          ..cubicTo(x + .24 * r, y - 1.45 * r, x + 1.65 * r, y - 1.15 * r, x + r * .62, y)
          ..close();
        c.drawPath(bulb, p..color = Color(ink));
        c.save();
        c.clipPath(bulb);
        for (var j = -2; j <= 2; j++) {
          c.drawPath(
            Path()
              ..moveTo(x + j * r * .52, y)
              ..quadraticBezierTo(x + j * r * .48 + r, y - r, x, y - 2.3 * r),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = r * .16
              ..color = const Color(0xffefb470),
          );
        }
        c.restore();
        block(x - .65, y - r * 2.3 - 9, 1.3, 10, gold);
        block(x - 3.5, y - r * 2.3 - 6, 7, 1, gold);
        for (var j = -1; j <= 1; j++) {
          block(x + j * r * .38 - 1, y + 5, 2, 10, gold);
        }
      }

      block(-28, -26, 54, 66, dark);
      triangle(-1, -25, 28, 82, stone);
      for (var j = 0; j < 6; j++) {
        block(-6 - j * 2.7, -90 + j * 11, 10 + j * 5.4, 2, gold);
      }
      onion(-1, -103, 6.5, 0xffc65b4a);
      onion(-38, -27, 14, 0xff29666f);
      onion(29, -43, 17, 0xffa03d40);
      onion(62, -20, 11, 0xff307774);
      onion(-7, -13, 16, 0xff448b7e);
      block(100, -56, 34, 90, stone);
      block(106, -72, 22, 16, dark);
      triangle(117, -72, 13, 45, 0xff244958);
      dot(117, -118, 2.6, gold);
      block(98, -56, 38, 3, light);
      dot(117, -38, 10, gold);
      dot(117, -38, 8, dark);
      block(116, -44, 1.4, 6, gold);
      block(116, -39, 5, 1.5, gold);
    }
    block(-w, 23, w * 2, 15, dark);
    for (var i = -48; i < 40; i++) {
      block(i * 8.0, 19, 5, 5, dark);
      if (i % 3 == 0) block(i * 8.0, 28, 3, 4, gold);
    }
    final water = Rect.fromLTWH(-w, 38, 2 * w, h * .41);
    gradient(water, [Color(stone), Color(dark)]);
    for (var i = 0; i < 214; i++) {
      final dy = rnd.nextDouble() * (.41 * h - 38);
      final lit = i % 3 == 0;
      block(
        lit ? sunX + (rnd.nextDouble() - .5) * (115 - dy * .5) : (rnd.nextDouble() - .7) * w,
        40 + dy,
        3 + rnd.nextDouble() * 33,
        rnd.nextDouble() * 1.6 + .25,
        lit ? 0xaaffb674 : 0x555d95ab,
      );
    }
    final bridge = Path()
      ..moveTo(5, 75)
      ..lineTo(5, 61)
      ..quadraticBezierTo(134, 47, 300, 47)
      ..lineTo(300, 125)
      ..lineTo(246, 115)
      ..quadraticBezierTo(147, 10, 50, 83)
      ..close();
    c.drawPath(bridge, p..color = Color(dark));
    for (var i = 0; i < 6; i++) {
      final x = 29 + i * 45.0;
      final y = 58 - i * 2.0;
      block(x, y - 13, 1.5, 15, dark);
      dot(x + .75, y - 14, 2.4, gold);
    }
    c.restore();
  }

  @override
  bool shouldRepaint(CityPostcard oldDelegate) => oldDelegate.kazan != kazan;
}
