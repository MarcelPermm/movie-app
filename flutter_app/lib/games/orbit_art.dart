part of 'orbit_game.dart';

Paint _ink(Color color) => Paint()..color = color;
Paint _line(Color color, double width) => _ink(color)
  ..style = PaintingStyle.stroke
  ..strokeWidth = width
  ..strokeCap = StrokeCap.round;
void _glow(Canvas c, Offset p, double r, Color col) {
  c.drawCircle(
    p,
    r,
    Paint()
      ..shader = RadialGradient(
        colors: [col, col.withAlpha(0)],
      ).createShader(Rect.fromCircle(center: p, radius: r)),
  );
}

class _SectorPainter extends CustomPainter {
  final OrbitSector sector;
  _SectorPainter(this.sector);

  @override
  void paint(Canvas c, Size size) {
    c.scale(size.width / 960);
    const frame = Rect.fromLTWH(0, 0, 960, 600);
    c.drawRect(frame, _ink(const Color(0xff050820)));
    _glow(c, const Offset(240, 50), 545, const Color(0x80255696));
    _glow(c, const Offset(680, 450), 510, const Color(0x6f692881));
    final r = math.Random(44 + sector.planets.length);
    for (int i = 0; i < 85; i++) {
      final x = r.nextDouble() * 960;
      _glow(
        c,
        Offset(x, 500 - x * .45 + r.nextDouble() * 180 - 90),
        30 + r.nextDouble() * 140,
        i.isEven ? const Color(0x244588ff) : const Color(0x20885bda),
      );
    }
    for (int i = 0; i < 670; i++) {
      final p = Offset(r.nextDouble() * 960, r.nextDouble() * 600);
      final pen = _ink(Colors.white.withAlpha(55 + r.nextInt(185)));
      c.drawCircle(p, .3 + r.nextDouble() * 1.25, pen);
      if (i % 47 == 0) {
        _glow(c, p, 14, const Color(0x8067caff));
        c.drawLine(p - const Offset(0, 5), p + const Offset(0, 5), pen..strokeWidth = 1.3);
        c.drawLine(p - const Offset(4, 0), p + const Offset(4, 0), pen);
      }
    }
    for (final p in sector.planets) {
      _planet(c, p, r);
    }
    c.drawRRect(
      RRect.fromRectAndRadius(frame.deflate(2), const Radius.circular(24)),
      _line(Colors.white12, 2),
    );
  }

  void _planet(Canvas c, OrbitPlanet planet, math.Random r) {
    final colors = const [
      [Color(0xffbbfff0), Color(0xff14b1d7), Color(0xff1e3f91), Color(0xff0d0e36)],
      [Color(0xfffff0b0), Color(0xfff98e4d), Color(0xffc03967), Color(0xff270f39)],
      [Color(0xfffaccff), Color(0xffad74ef), Color(0xff6334a5), Color(0xff130e3c)],
    ][planet.tint];
    const o = Offset.zero;
    c.save();
    c.translate(planet.center.dx, planet.center.dy);
    c.scale(planet.radius / 100);
    c.rotate(planet.tint == 1 ? .34 : -.32);
    _glow(c, o, 210, colors[1].withAlpha(120));
    for (final d in [138.0, 179.0, 226.0]) {
      c.drawCircle(o, d, _line(colors.first.withAlpha(38), 1.7));
    }
    void rings(double start) {
      if (planet.radius < 74) return;
      for (final d in [134.0, 142.0, 154.0, 161.0]) {
        c.drawArc(
          Rect.fromCenter(center: o, width: d * 2, height: d * .40),
          start,
          math.pi,
          false,
          _line(colors[0].withAlpha(d == 142 ? 145 : 96), d == 142 ? 10 : 3),
        );
      }
    }

    rings(math.pi);
    const orb = Rect.fromLTWH(-100, -100, 200, 200);
    c.drawCircle(
      o,
      100,
      Paint()
        ..shader = RadialGradient(
          colors: colors,
          center: const Alignment(-.43, -.59),
          radius: .8,
          stops: [0, .35, .7, 1],
        ).createShader(orb),
    );
    c.save();
    c.clipPath(Path()..addOval(orb));
    for (int i = 0; i < 30; i++) {
      double y = r.nextDouble() * 200 - 100;
      final path = Path()
        ..moveTo(-120, y)
        ..quadraticBezierTo(-25, y + 27, 5, y + 13)
        ..quadraticBezierTo(50, y - 5, 120, y + 4);
      c.drawPath(path, _line((i.isEven ? colors[0] : colors[3]).withAlpha(45), 1 + r.nextDouble() * 8));
    }
    c.drawCircle(
      o,
      100,
      Paint()
        ..shader = RadialGradient(
          colors: [Colors.transparent, Colors.transparent, colors[3].withAlpha(225)],
          stops: [0, .55, .95],
          center: const Alignment(-.56, -.56),
          radius: .85,
        ).createShader(orb),
    );
    c.restore();
    c.drawCircle(o, 99, _line(colors.first.withAlpha(125), 2));
    c.drawArc(orb, 3.2, 1.7, false, _line(colors.first.withAlpha(230), 3));
    rings(0);
    c.restore();
  }

  @override
  bool shouldRepaint(_SectorPainter oldDelegate) => oldDelegate.sector != sector;
}

class _Burst extends CustomPainter {
  final Offset point;
  final double progress;
  _Burst(this.point, this.progress);

  @override
  void paint(Canvas c, Size size) {
    if (progress >= 1) return;
    c.scale(size.width / 960);
    final t = Curves.easeOut.transform(progress);
    final col = const Color(0xffffdb91).withValues(alpha: 1 - progress);
    _glow(c, point, 65 * (1 - progress), col);
    c.drawCircle(point, 9 + 55 * t, _line(col, 3 * (1 - progress)));
    for (int i = 0; i < 15; i++) {
      final radius = 32 + (i * 17) % 60;
      final delta = Offset.fromDirection(i * math.pi * 2 / 15, t * radius);
      c.drawLine(point + delta * .78, point + delta, _line(col, 4));
    }
  }

  @override
  bool shouldRepaint(_Burst oldDelegate) => oldDelegate.progress != progress || oldDelegate.point != point;
}

class _FlightPainter extends CustomPainter {
  final OrbitMatch game;
  final Animation<double> time;
  _FlightPainter(this.game, this.time) : super(repaint: time);

  @override
  void paint(Canvas c, Size size) {
    c.scale(size.width / 960);
    final color = arcadeColor(game.turn);
    final previous = game.previous[game.turn];
    if (previous != null) {
      c.drawPath(Path()..addPolygon(previous.path, false), _line(color.withAlpha(108), 2.5));
      c.drawCircle(previous.path.last, 7, _line(color.withAlpha(175), 2));
    }
    final shot = game.flight;
    if (shot == null && game.ready) {
      final preview = game.simulate(limit: game.previewLength);
      final p = preview.path;
      final end = game.origin + game.direction * game.range;
      c.drawLine(game.origin, end, _line(color.withAlpha(155), 3));
      c.drawCircle(end, 13, _line(color, 3));
      c.drawCircle(end, 5, _ink(Colors.white));
      for (int i = 0; i < 4; i++) {
        final dir = Offset.fromDirection(i * math.pi / 2);
        c.drawLine(end + dir * 10, end + dir * 21, _line(color, 3));
      }
      var last = game.origin;
      for (int i = 0; i < p.length; i++) {
        if ((p[i] - last).distanceSquared < 19 * 19) continue;
        last = p[i];
        c.drawCircle(
          last,
          4 - i / p.length * 1.7,
          _ink(Colors.white.withAlpha(255 - (i / p.length * 85).round())),
        );
      }
      if (preview.result == OrbitResult.planet) {
        for (final dy in [-8.0, 8.0]) {
          c.drawLine(p.last - Offset(8, dy), p.last + Offset(8, dy), _line(const Color(0xffffc76b), 4));
        }
      }
    }
    for (int i = 0; i < 2; i++) {
      _ship(c, i);
    }
    if (shot != null) {
      final idx = ((shot.path.length - 1) * time.value).floor();
      final pen = _line(color, 3);
      for (int i = 0; i < 75 && idx > i; i++) {
        c.drawLine(
          shot.path[idx - i - 1],
          shot.path[idx - i],
          pen
            ..color = color.withAlpha(255 - i * 3)
            ..strokeWidth = 10 - i * .12,
        );
      }
      final at = shot.at(time.value);
      _glow(c, at, 32, color);
      c.drawCircle(at, 7, _ink(Colors.white));
    }
  }

  void _ship(Canvas c, int i) {
    final active = i == game.turn;
    final color = arcadeColor(i);
    final p = game.sector.ship(i);
    _glow(c, p, 76, color.withAlpha(120));
    if (active) {
      for (int j = 0; j < 4; j++) {
        c.drawArc(Rect.fromCircle(center: p, radius: 44), j * math.pi / 2 + .33, .91, false, _line(color, 3));
      }
    } else {
      c.drawCircle(p, 32, _line(color, 2));
    }
    c.save();
    c.translate(p.dx, p.dy);
    c.rotate(active ? game.bearing : i * math.pi);
    for (int sign in [-1, 1]) {
      c.save();
      c.scale(1.0, sign.toDouble());
      c.drawPath(
        Path()
          ..moveTo(-16, 2)
          ..lineTo(-44, 7)
          ..lineTo(-16, 13)
          ..close(),
        _ink(color),
      );
      c.drawPath(
        Path()
          ..moveTo(13, 1)
          ..lineTo(-21, 26)
          ..lineTo(-16, 4)
          ..close(),
        _ink(color),
      );
      c.drawPath(
        Path()
          ..moveTo(-14, 0)
          ..lineTo(-18, 11)
          ..lineTo(7, 9)
          ..lineTo(32, 0)
          ..close(),
        _ink(arcadeText),
      );
      c.drawPath(
        Path()
          ..moveTo(-14, 3)
          ..lineTo(-29, 7)
          ..lineTo(-14, 10)
          ..close(),
        _ink(Colors.white),
      );
      c.restore();
    }
    c.drawOval(const Rect.fromLTWH(-7, -6, 22, 12), _ink(arcadeInk));
    c.drawOval(const Rect.fromLTWH(-6, -4, 16, 8), _ink(color));
    c.restore();
  }

  @override
  bool shouldRepaint(_FlightPainter oldDelegate) => true;
}
