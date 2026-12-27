part of 'lander_game.dart';

Paint _color(Color c) => Paint()..color = c;
Paint _stroke(Color c, double w) => _color(c)
  ..style = PaintingStyle.stroke
  ..strokeWidth = w
  ..strokeCap = StrokeCap.round;

void _light(Canvas c, Offset center, double radius, Color color) {
  c.drawCircle(
    center,
    radius,
    Paint()
      ..shader = RadialGradient(
        colors: [color, color.withAlpha(0)],
      ).createShader(Rect.fromCircle(center: center, radius: radius)),
  );
}

void _poly(Canvas c, Color color, List<Offset> points) =>
    c.drawPath(Path()..addPolygon(points, true), _color(color));
void _box(Canvas c, Color color, double x, double y, double w, double h, {double radius = 2}) =>
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(radius)), _color(color));

class _Moon extends CustomPainter {
  final Lander ship;
  _Moon(this.ship);

  @override
  void paint(Canvas c, Size size) {
    c.scale(size.width / 800);
    final rand = math.Random(51 + ship.level * 4);
    const sky = Rect.fromLTWH(0, 0, 800, 680);
    final horizon = const [
      Color(0xffdb8b96),
      Color(0xff4695c3),
      Color(0xff9972da),
      Color(0xff4fbaaa),
      Color(0xffe07853),
    ][ship.level];
    c.drawRect(
      sky,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [const Color(0xff050e26), const Color(0xff2b3661), horizon, const Color(0xffffd090)],
          stops: const [0, .49, .76, 1],
        ).createShader(sky),
    );
    final planet = Offset(ship.site.start < 380 ? 636 : 164, 182);
    _light(c, planet, 260, const Color(0x70438aff));
    for (int i = 0; i < 460; i++) {
      final p = Offset(rand.nextDouble() * 800, rand.nextDouble() * 500);
      c.drawCircle(p, rand.nextDouble() * 1.5 + .4, _color(Colors.white.withAlpha(rand.nextInt(185) + 65)));
      if (i % 31 == 0) {
        _light(c, p, 13, Colors.white38);
        c.drawLine(p - const Offset(0, 6), p + const Offset(0, 6), _stroke(Colors.white60, 1.3));
      }
    }
    c.save();
    c.translate(planet.dx, planet.dy);
    c.rotate(-.43);
    const orb = Rect.fromLTWH(-91, -91, 182, 182);
    c.clipPath(Path()..addOval(orb));
    c.drawRect(orb, _color(const Color(0xff4ac2f7)));
    for (int i = 0; i < 35; i++) {
      double x = rand.nextDouble() * 180 - 90;
      double y = rand.nextDouble() * 180 - 90;
      for (int j = 0; j < 8; j++) {
        x += rand.nextDouble() * 18 - 7;
        y += rand.nextDouble() * 15 - 7;
        c.drawOval(
          Rect.fromCenter(
            center: Offset(x, y),
            width: 10 + rand.nextDouble() * 42,
            height: 4 + rand.nextDouble() * 14,
          ),
          _color(i.isEven ? const Color(0xb25ff2bb) : Colors.white60),
        );
      }
    }
    c.drawRect(
      orb,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-.69, -.67),
          radius: .91,
          colors: [Colors.transparent, Color(0x40123b85), Color(0xff0e1a46), Color(0xff131939)],
          stops: [0, .45, .69, 1],
        ).createShader(orb),
    );
    c.drawCircle(Offset.zero, 89, _stroke(const Color(0x9dd1fcff), 4));
    c.restore();
    _light(c, Offset(400, 520), 400, horizon.withAlpha(145));

    for (int row = 0; row < 3; row++) {
      final base = 462.0 + row * 47;
      final shade = const [Color(0xff655b85), Color(0xff454e7b), Color(0xff313963)][row];
      for (int j = -1; j < 10; j++) {
        final x = j * 105.0;
        final top = Offset(x + rand.nextDouble() * 65, base - 34 - rand.nextDouble() * 118);
        final a = Offset(x - 122, base + 36), b = Offset(x + 194, base + 36);
        _poly(c, shade, [a, top, b]);
        _poly(c, Color.lerp(shade, horizon, .37)!, [
          a,
          top,
          top + const Offset(-16, 48),
          top + const Offset(-32, 41),
          Offset(x - 58, base + 36),
        ]);
      }
    }
    final edge = Path()
      ..addPolygon(ship.terrain, false)
      ..lineTo(800, 680)
      ..lineTo(0, 680)
      ..close();
    c.drawPath(edge, _color(const Color(0xff161e40)));
    c.save();
    c.clipPath(edge);
    for (int i = 0; i < 130; i++) {
      final x = rand.nextDouble() * 800, y = 440 + rand.nextDouble() * 240;
      final w = 5 + rand.nextDouble() * 41;
      final crater = Rect.fromCenter(center: Offset(x, y), width: w, height: w * .31);
      c.drawOval(crater.shift(const Offset(0, 2)), _color(const Color(0xff354169)));
      c.drawOval(crater, _color(const Color(0xff0c1229)));
    }
    c.restore();
    c.drawPath(Path()..addPolygon(ship.terrain, false), _stroke(const Color(0xff949dc8), 4));

    c.translate(ship.site.center, Lander.deck);
    final half = ship.site.width / 2;
    _light(c, Offset.zero, 130, _aqua.withAlpha(90));
    _box(c, const Color(0xff25395a), -half, 0, 2 * half, 21);
    _box(c, _aqua, -half, 0, half * 2, 6);
    for (double x = -half + 7; x < half - 7; x += 14) {
      c.drawLine(Offset(x, 16), Offset(x + 5, 10), _stroke(_aqua.withAlpha(155), 3));
    }
    for (final x in [-half, half]) {
      c.drawLine(Offset(x, 0), Offset(x, -34), _stroke(arcadeText, 4));
      _light(c, Offset(x, -35), 27, _aqua);
      c.drawCircle(Offset(x, -35), 6, _color(_aqua));
    }
  }

  @override
  bool shouldRepaint(_Moon oldDelegate) => oldDelegate.ship != ship;
}

class _Rocket extends CustomPainter {
  final Lander ship;
  final double flash;
  _Rocket(this.ship, this.flash);

  void _flame(Canvas c, double h) {
    _light(c, Offset(0, h * .4), h * .91, _hot.withAlpha(202));
    _poly(c, _hot, [const Offset(-9, 0), Offset(0, h), const Offset(9, 0)]);
    _poly(c, const Color(0xfffff7b1), [const Offset(-7, 0), Offset(0, h * .68), const Offset(7, 0)]);
    _poly(c, Colors.white, [const Offset(-5, 0), Offset(0, h * .34), const Offset(5, 0)]);
  }

  @override
  void paint(Canvas c, Size size) {
    c.scale(size.width / 800);
    final y = ship.y;
    if (ship.flying) {
      final end = math.min(ship.ground(ship.x), Lander.deck);
      final color = ship.aligned ? _aqua : Colors.white60;
      for (double at = y + 24; at < end - 8; at += 17) {
        c.drawCircle(Offset(ship.x, at), 2, _color(color));
      }
      c.drawOval(Rect.fromCenter(center: Offset(ship.x, end), width: 54, height: 6), _color(color));
    }
    c.translate(ship.x, y);
    if (!ship.flying && flash < .53) {
      final col = ship.status == LandingStatus.landed ? _aqua : _hot;
      final t = flash / .53;
      _light(c, Offset.zero, 112 * (1 - t), col);
      for (int i = 0; i < 26; i++) {
        final vec = Offset.fromDirection(i * .72, t * (70 + i * 2));
        c.drawLine(vec * .72, vec, _stroke(col.withValues(alpha: 1 - t), 5));
      }
    }
    if (!ship.flying && ship.status != LandingStatus.landed) return;
    final f = math.sin(ship.elapsed * 61);
    if (ship.burning) {
      c.save();
      c.translate(0, -8);
      _flame(c, 49 + 10 * f);
      c.restore();
    }
    if (ship.jet != 0) {
      c.save();
      c.translate(-26.0 * ship.jet, -30);
      c.rotate(ship.jet * math.pi / 2);
      _flame(c, 28 + 6 * f);
      c.restore();
    }
    _box(c, const Color(0xffa1accf), -11, -21, 22, 14);
    _box(c, arcadeInk, -12, -12, 24, 4);
    for (int sign in [-1, 1]) {
      c.save();
      c.scale(sign.toDouble(), 1);
      c.drawLine(const Offset(10, -22), const Offset(22, -3), _stroke(arcadeText, 4));
      _box(c, _hot, 16, -5, 11, 5);
      _box(c, const Color(0xff6c7eab), 13, -44, 13, 25, radius: 6);
      _box(c, _hot, 16, -42, 9, 21, radius: 4);
      _box(c, arcadeText, 23, -34, 5, 8);
      c.restore();
    }
    _box(c, arcadeText, -18, -56, 36, 38, radius: 13);
    _box(c, const Color(0xffbccfe2), -17, -30, 34, 12, radius: 5);
    _box(c, arcadeInk, -14, -49, 28, 17, radius: 9);
    _box(c, const Color(0xff40bce4), -10, -46, 19, 8, radius: 5);
    _box(c, Colors.white, -7, -46, 9, 4);
    _box(c, _hot, -9, -27, 18, 6);
    c.drawLine(const Offset(-10, -51), const Offset(-10, -65), _stroke(Colors.white, 2));
    c.drawCircle(const Offset(-10, -65), 3, _color(_hot));
  }

  @override
  bool shouldRepaint(_Rocket oldDelegate) => true;
}
