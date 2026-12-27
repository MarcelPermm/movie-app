part of 'hoops_game.dart';

Paint _fill(Color color) => Paint()..color = color;
Paint _line(Color color, double width) => _fill(color)
  ..style = PaintingStyle.stroke
  ..strokeWidth = width
  ..strokeCap = StrokeCap.round;

class _Sunset extends CustomPainter {
  @override
  void paint(Canvas c, Size size) {
    c.scale(size.width / 500);
    const sky = Rect.fromLTWH(0, 0, 500, 354);
    c.drawRect(
      sky,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xff172157), Color(0xff76478e), Color(0xfff98273), Color(0xffffc57b)],
        ).createShader(sky),
    );
    const sun = Offset(100, 202);
    c.drawCircle(
      sun,
      140,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0x99ffcc6c), Color(0x00ffd467)],
        ).createShader(Rect.fromCircle(center: sun, radius: 140)),
    );
    c.drawCircle(sun, 45, _fill(const Color(0xffffde96)));
    final rng = math.Random(44);
    for (int i = 0; i < 62; i++) {
      c.drawCircle(
        Offset(500 * rng.nextDouble(), 116 * rng.nextDouble()),
        rng.nextDouble() + .3,
        _fill(Colors.white38),
      );
    }
    for (int i = 0; i < 15; i++) {
      final x = 500 * rng.nextDouble(), y = 155 + 70 * rng.nextDouble();
      c.drawLine(
        Offset(x, y),
        Offset(x + 22 + rng.nextDouble() * 74, y),
        _line(const Color(0x52ffbeb7), rng.nextDouble() * 4 + 1),
      );
    }
    for (int k = 0; k < 2; k++) {
      final ink = _fill(k == 0 ? const Color(0xff744478) : const Color(0xff2b2956));
      for (double x = 0; x < 500;) {
        final width = 25 + rng.nextDouble() * 40;
        final y = 210 + rng.nextDouble() * 75 + k * 36;
        c.drawRect(Rect.fromLTWH(x, y, width, 355 - y), ink);
        if (rng.nextBool()) {
          c.drawRect(Rect.fromLTWH(x + 8, y - 10, width - 16, 11), ink);
          c.drawRect(Rect.fromLTWH(x + 12, y - 31, 2, 23), ink);
        }
        for (double a = x + 6; a < x + width - 5; a += 9) {
          for (double b = y + 6; b < 346; b += 12) {
            if (rng.nextDouble() < .3) c.drawRect(Rect.fromLTWH(a, b, 4, 6), _fill(const Color(0x87ffbf84)));
          }
        }
        x += width - .5;
      }
    }
    c.drawRect(const Rect.fromLTWH(0, 297, 500, 57), _fill(Colors.black12));
    for (int x = -60; x < 560; x += 16) {
      for (final dir in [-1, 1]) {
        c.drawLine(Offset(x.toDouble(), 297), Offset(x + dir * 55.0, 352), _line(Colors.black26, 1));
      }
    }
    for (int i = 0; i < 6; i++) {
      c.drawLine(Offset(100.0 * i, 297), Offset(100.0 * i, 352), _line(const Color(0xff212044), 4));
    }
    c.drawLine(const Offset(0, 297), const Offset(500, 297), _line(const Color(0xff212044), 4));
    const floor = Rect.fromLTWH(0, 352, 500, 90);
    c.drawRect(
      floor,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xff3d838e), Color(0xff153c5f)],
        ).createShader(floor),
    );
    c.drawRect(const Rect.fromLTWH(0, 352, 500, 6), _fill(const Color(0xff151b3c)));
    c.drawOval(const Rect.fromLTWH(226, 362, 352, 75), _line(Colors.white60, 2.5));
    c.drawRect(const Rect.fromLTWH(321, 377, 180, 40), _fill(const Color(0x9954599a)));
    c.drawRect(const Rect.fromLTWH(321, 377, 180, 40), _line(Colors.white70, 2.5));
    c.drawOval(const Rect.fromLTWH(254, 377, 134, 40), _line(Colors.white70, 2));
    c.drawLine(const Offset(0, 428), const Offset(500, 428), _line(Colors.white70, 3));
    const dark = Color(0xff141936);
    c.drawOval(const Rect.fromLTWH(432, 384, 73, 14), _fill(Colors.black38));
    c.drawLine(const Offset(472, 383), const Offset(472, 139), _line(dark, 14));
    c.drawLine(const Offset(472, 134), const Offset(438, 134), _line(dark, 12));
    c.drawLine(const Offset(472, 214), const Offset(440, 164), _line(dark, 6));
    c.drawLine(const Offset(469, 143), const Offset(469, 375), _line(Colors.white24, 3));
    c.drawRect(const Rect.fromLTWH(456, 290, 32, 101), _fill(const Color(0xff2e3170)));
    c.drawRect(const Rect.fromLTWH(456, 290, 7, 101), _fill(const Color(0xff56579c)));
    const glass = Rect.fromLTWH(434, 72, 16, 147);
    c.drawRRect(RRect.fromRectAndRadius(glass, const Radius.circular(3)), _fill(const Color(0xff89cbe6)));
    c.drawRRect(RRect.fromRectAndRadius(glass, const Radius.circular(3)), _line(Colors.white, 3));
    c.drawRect(const Rect.fromLTWH(436, 128, 4, 65), _fill(const Color(0xfff34338)));
    c.drawLine(const Offset(429, 195), const Offset(439, 195), _line(dark, 8));
  }

  @override
  bool shouldRepaint(_Sunset old) => false;
}

class _Shot extends CustomPainter {
  final Offset start, aim;
  final HoopsBall? ball;
  final List<Offset> trail, dots;
  _Shot(this.start, this.ball, this.trail, this.dots, this.aim);
  @override
  void paint(Canvas c, Size size) {
    c.scale(size.width / 500);
    final p = ball?.pos ?? start;
    final goalTime = ball?.goalTime;
    final t = goalTime == null ? 0.0 : (ball!.time - goalTime);
    final swing = math.sin(t * 15) * math.exp(-4 * t);
    if (t > 0 && t < .45) {
      for (int i = 0; i < 12; i++) {
        final v = Offset.fromDirection(i * math.pi / 6, 62 + 118 * t);
        c.drawLine(
          HoopsBall.hoop + v,
          HoopsBall.hoop + v * 1.14,
          _line(Colors.amberAccent.withValues(alpha: 1 - t / .45), 3),
        );
      }
    }
    c.drawOval(
      Rect.fromCenter(center: Offset(p.dx, HoopsBall.floor), width: 29 + p.dy / 10, height: 11),
      _fill(Colors.black26),
    );
    for (int i = 1; i < trail.length; i++) {
      c.drawLine(trail[i - 1], trail[i], _line(const Color(0xffffb343).withValues(alpha: i / 26), i * 3));
    }
    for (final d in dots) {
      c.drawCircle(d, 4, _fill(Colors.black26));
      c.drawCircle(d, 2.8, _fill(Colors.white));
    }
    if (ball == null) {
      c.drawCircle(p, 22, _line(Colors.white38, 2));
      c.drawArc(
        Rect.fromCircle(center: p, radius: 22),
        -math.pi / 2,
        2 * math.pi * aim.distance / HoopsBall.maxSpeed,
        false,
        _line(Colors.amberAccent, 3.5),
      );
    }
    c.save();
    c.translate(p.dx, p.dy);
    c.rotate(ball?.spin ?? -.48);
    const circle = Rect.fromLTWH(-16, -16, 32, 32);
    c.drawCircle(
      Offset.zero,
      16,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-.5, -.65),
          radius: .85,
          colors: [Color(0xffffd56a), Color(0xfffc842d), Color(0xffb72b15)],
        ).createShader(circle),
    );
    final seam = _line(const Color(0xff46212c), 1.65);
    c.drawCircle(Offset.zero, 16, seam);
    c.drawLine(const Offset(-16, 0), const Offset(16, 0), seam);
    c.drawLine(const Offset(0, -16), const Offset(0, 16), seam);
    for (final sign in [-1.0, 1.0]) {
      c.drawPath(
        Path()
          ..moveTo(10 * sign, -12)
          ..quadraticBezierTo(2 * sign, 0, 10 * sign, 12),
        seam,
      );
    }
    c.restore();
    // Передняя часть сетки растягивается, когда в неё проходит мяч.
    Offset point(int column, int row) {
      final f = row / 4;
      return Offset(390 + (column - 4) * (9 - 3 * f) + swing * f * 13, 195 + (53 + swing * 16) * f);
    }

    final net = _line(Colors.white.withValues(alpha: .78), 1.9);
    for (int j = 0; j < 4; j++) {
      for (int i = 0; i < 8; i++) {
        c.drawLine(point(i, j), point(i + 1, j + 1), net);
        c.drawLine(point(i + 1, j), point(i, j + 1), net);
      }
    }
    c.drawLine(point(0, 4), point(8, 4), net);
    c.drawLine(const Offset(351, 196), const Offset(429, 196), _line(const Color(0xff7a262d), 8));
    c.drawLine(const Offset(351, 194), const Offset(429, 194), _line(const Color(0xffff5739), 6));
    c.drawLine(const Offset(351, 192), const Offset(429, 192), _line(const Color(0xffffbd73), 1.8));
  }

  @override
  bool shouldRepaint(_Shot old) => true;
}
