part of 'ricochet_game.dart';

const _ice = Color(0xff67f7f1), _amber = Color(0xffffd267), _lilac = Color(0xffdf92ff);
Paint _ink(Color c) => Paint()..color = c;
Paint _line(Color c, double w) => _ink(c)
  ..style = PaintingStyle.stroke
  ..strokeCap = StrokeCap.round
  ..strokeWidth = w;
void _halo(Canvas c, Offset p, Color color, double r) {
  c.drawCircle(
    p,
    r,
    Paint()
      ..shader = RadialGradient(
        colors: [color.withValues(alpha: .42), color.withValues(alpha: 0)],
      ).createShader(Rect.fromCircle(center: p, radius: r)),
  );
}

void _rail(Canvas c, Rail rail, double time) {
  final moving = rail.sweep != 0;
  final a = rail.a + rail.shift(time), b = rail.b + rail.shift(time);
  final tone = moving ? const Color(0xffffa15e) : const Color(0xff7eadff);
  final edge = b - a;
  final n = Offset.fromDirection(edge.direction - math.pi / 2);
  c.drawLine(a + const Offset(0, 5), b + const Offset(0, 5), _line(const Color(0x85050c20), 20));
  c.drawLine(a, b, _line(tone, 18));
  c.drawLine(a, b, _line(moving ? const Color(0xffb94929) : const Color(0xff314995), 15));
  c.drawLine(a + n * 4, b + n * 4, _line(tone.withValues(alpha: .6), 3));
  c.drawLine(a - n * 4, b - n * 4, _line(Colors.black26, 3));
  for (final p in [a, b]) {
    c.drawCircle(p, 5, _ink(const Color(0xff13192d)));
    c.drawCircle(p, 2.3, _ink(tone));
  }
  for (int i = -1; i <= 1; i++) {
    final p = (a + b) / 2 + Offset.fromDirection(edge.direction, i * 6.0);
    c.drawLine(p + n * 3, p - n * 3, _line(tone, 2));
  }
}

class _Table extends CustomPainter {
  final Circuit level;
  _Table(this.level);
  @override
  void paint(Canvas c, Size size) {
    c.scale(size.width / 400);
    const bounds = Rect.fromLTWH(0, 0, 400, 540);
    final body = RRect.fromRectAndRadius(bounds, const Radius.circular(14));
    c.drawRRect(body.inflate(4), _ink(const Color(0xff071327)));
    c.drawRRect(
      body,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xff183a57), Color(0xff13264a), Color(0xff251b46)],
        ).createShader(bounds),
    );
    c.save();
    c.clipRRect(body);
    // Координатная сетка помогает запоминать углы и места отскока.
    for (int i = -540; i < 940; i += 40) {
      c.drawLine(
        Offset(i.toDouble(), 0),
        Offset(i + 540.0, 540),
        _line(Colors.white.withValues(alpha: .044), 1),
      );
      c.drawLine(
        Offset(i.toDouble(), 0),
        Offset(i - 540.0, 540),
        _line(Colors.white.withValues(alpha: .044), 1),
      );
    }
    for (int i = 1; i < 20; i++) {
      for (int j = 1; j < 27; j++) {
        if ((i + j).isEven) c.drawCircle(Offset(i * 20.0, j * 20.0), 1, _ink(Colors.white12));
      }
    }
    for (final rail in level.rails) {
      if (rail.sweep == 0) {
        _rail(c, rail, 0);
      } else {
        final center = (rail.a + rail.b) / 2;
        final reach = Offset(rail.sweep.abs() + (rail.b - rail.a).distance / 2, 0);
        c.drawLine(center - reach, center + reach, _line(Colors.black26, 10));
        for (double k = -reach.dx; k < reach.dx; k += 10) {
          c.drawCircle(center + Offset(k, 0), 1.5, _ink(const Color(0xffe08a62)));
        }
      }
    }
    for (final p in level.gates) {
      _halo(c, p, _lilac, 51);
      c.drawCircle(p, 22, _ink(const Color(0xff20113d)));
      for (int i = 0; i < 3; i++) {
        final a = i * math.pi * 2 / 3;
        c.drawArc(Rect.fromCircle(center: p, radius: 23), a, 1.65, false, _line(_lilac, 4));
        c.drawArc(Rect.fromCircle(center: p, radius: 15), a + .6, 1.45, false, _line(_lilac, 2));
      }
      c.drawCircle(p, 6, _ink(_lilac));
    }
    final p = level.goal;
    _halo(c, p, _amber, 67);
    c.drawCircle(p, 23, _ink(const Color(0xff563625)));
    c.drawCircle(p, 23, _line(_amber, 2.5));
    for (int i = 0; i < 4; i++) {
      c.drawArc(Rect.fromCircle(center: p, radius: 30), i * math.pi / 2 - .39, .78, false, _line(_amber, 2));
    }
    final star = Path()
      ..addPolygon([
        for (int i = 0; i < 10; i++)
          p + Offset.fromDirection(i * math.pi / 5 - math.pi / 2, i.isEven ? 16 : 8),
      ], true);
    c.drawPath(star, _ink(_amber));
    c.drawPath(star, _line(const Color(0xffffed9b), 1.8)..strokeJoin = StrokeJoin.round);
    c.restore();
    c.drawRRect(body, _line(const Color(0xff577fc8), 3));
    for (final x in [0.0, 400.0]) {
      for (final y in [50.0, 270.0, 490.0]) {
        c.drawLine(Offset(x, y - 19), Offset(x, y + 19), _line(_ice, 4));
      }
    }
  }

  @override
  bool shouldRepaint(_Table old) => old.level != level;
}

class _Flight extends CustomPainter {
  final Ricochet game;
  final Offset aim;
  final List<Offset> dots, trail;
  _Flight(this.game, this.aim, this.dots, this.trail);
  @override
  void paint(Canvas c, Size size) {
    c.scale(size.width / 400);
    c.clipRect(const Rect.fromLTWH(-4, -4, 408, 548));
    for (final r in game.level.rails) {
      if (r.sweep != 0) _rail(c, r, game.time);
    }
    for (int i = 1; i < trail.length; i++) {
      final t = i / trail.length;
      c.drawLine(trail[i - 1], trail[i], _line(_ice.withValues(alpha: .1 + .48 * t), 16 * t));
    }
    final age = (game.time - game.impactTime) / .22;
    if (game.moving && age < 1 && game.impact != null) {
      final p = game.impact!;
      for (int i = 0; i < 9; i++) {
        final v = Offset.fromDirection(i * 2 * math.pi / 9, 18 + 12 * age);
        c.drawLine(p + v * age, p + v * (.45 + age * .55), _line(_ice.withValues(alpha: 1 - age), 2));
      }
    }
    final p = game.pos;
    if (dots.isNotEmpty) {
      for (int i = 0; i < dots.length; i++) {
        c.drawCircle(dots[i], 2.9, _ink(Colors.white.withValues(alpha: 1 - .64 * i / dots.length)));
      }
      final end = p - aim * (95 / Ricochet.maxSpeed);
      c.drawLine(p, end, _line(_amber.withValues(alpha: .5), 5));
      c.drawCircle(end, 7, _line(_amber, 2.5));
      c.drawArc(
        Rect.fromCircle(center: p, radius: 20),
        -math.pi / 2,
        math.pi * 2 * aim.distance / Ricochet.maxSpeed,
        false,
        _line(_amber, 3),
      );
    } else if (!game.moving) {
      c.drawCircle(p, 21, _line(_ice.withValues(alpha: .55), 1.4));
      for (int i = 0; i < 4; i++) {
        final v = Offset.fromDirection(i * math.pi / 2);
        c.drawLine(p + v * 19, p + v * 25, _line(_ice, 2));
      }
    }
    _halo(c, p, _ice, 41);
    c.drawCircle(p + const Offset(0, 4), 12, _ink(const Color(0xff126478)));
    c.drawCircle(p, 12, _ink(_ice));
    c.drawCircle(p, 9, _ink(const Color(0xff126478)));
    c.drawCircle(p, 7, _ink(Colors.white));
  }

  @override
  bool shouldRepaint(_Flight old) => true;
}
