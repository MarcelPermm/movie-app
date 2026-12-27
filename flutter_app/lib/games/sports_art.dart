part of 'sports_games.dart';

Paint _fill(Color color) => Paint()..color = color;
Paint _stroke(Color color, double width) => _fill(color)
  ..style = PaintingStyle.stroke
  ..strokeWidth = width
  ..strokeCap = StrokeCap.round;
Paint _shade(Rect box, List<Color> colors, {bool side = false}) => Paint()
  ..shader = LinearGradient(
    begin: side ? Alignment.centerLeft : Alignment.topCenter,
    end: side ? Alignment.centerRight : Alignment.bottomCenter,
    colors: colors,
  ).createShader(box);

void _orb(Canvas c, Offset p, double r, Color color) {
  c.drawOval(
    Rect.fromCenter(center: p + Offset(.26, .62) * r, width: 2.16 * r, height: 1.35 * r),
    _fill(Colors.black26),
  );
  c.drawCircle(
    p,
    r,
    Paint()
      ..shader = RadialGradient(
        center: const Alignment(-.38, -.52),
        radius: .78,
        colors: [
          Color.lerp(color, Colors.white, .78)!,
          color,
          Color.lerp(color, const Color(0xff152544), .68)!,
        ],
      ).createShader(Rect.fromCircle(center: p, radius: r)),
  );
  c.drawCircle(p + Offset(-.32, -.52) * r, .17 * r, _fill(Colors.white60));
}

void _cross(Canvas c, Offset center, double r, Color color) {
  for (final ink in [_stroke(Colors.black45, 3.5), _stroke(color, 1.65)]) {
    c.drawCircle(center, r, ink);
    for (int i = 0; i < 4; i++) {
      final d = Offset.fromDirection(i * math.pi / 2, r);
      c.drawLine(center + d * .57, center + d * 1.37, ink);
    }
  }
  c.drawCircle(center, 1.8, _fill(color));
}

class _BoardPainter extends CustomPainter {
  final Offset center;
  final double r;
  _BoardPainter(this.center, this.r);
  @override
  void paint(Canvas c, Size size) {
    final box = Rect.fromCircle(center: center, radius: r * 1.22);
    c.drawCircle(center + Offset(0, .018 * r), r * 1.23, _fill(Colors.black38));
    c.drawCircle(
      center,
      r * 1.22,
      _shade(box, const [Color(0xffc1d1df), Color(0xff36405d), Color(0xff7488a3)]),
    );
    c.drawCircle(center, r * 1.196, _shade(box, const [Color(0xff212c3b), Color(0xff0b101d)]));
    const dark = Color(0xff202433), light = Color(0xfff1e4c2);
    const red = Color(0xffe2493b), green = Color(0xff178166);
    final wire = _stroke(const Color(0x99bfb39d), r * .004);
    for (int i = 0; i < 20; i++) {
      final angle = (i * 18 - 90) * math.pi / 180;
      const half = math.pi / 20;
      final ray = Offset.fromDirection(angle - half, r);
      void ring(double out, double inner, Color color) {
        final path = Path()
          ..arcTo(Rect.fromCircle(center: center, radius: r * out), angle - half, half * 2, true)
          ..arcTo(Rect.fromCircle(center: center, radius: r * inner), angle + half, -half * 2, false)
          ..close();
        c.drawPath(path, _fill(color));
      }

      ring(1, Darts.outerBull, i.isEven ? dark : light);
      ring(1, Darts.doubleIn, i.isEven ? red : green);
      ring(Darts.tripleOut, Darts.tripleIn, i.isEven ? red : green);
      c.drawLine(center + ray * Darts.outerBull, center + ray, wire);
      c.drawLine(center + ray * 1.153, center + ray * 1.183, wire);
      final t = TextPainter(
        text: TextSpan(
          text: '${Darts.sectors[i]}',
          style: TextStyle(
            fontFamily: 'Jost',
            color: i == 0 ? const Color(0xffffcf74) : Colors.white,
            fontSize: r * .093,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      t.paint(c, center + Offset.fromDirection(angle, r * 1.092) - Offset(t.width, t.height) / 2);
      t.dispose();
    }
    c.drawCircle(center, r * Darts.outerBull, _fill(green));
    c.drawCircle(center, r * Darts.bull, _fill(red));
    for (final radius in [
      1.0,
      Darts.doubleIn,
      Darts.tripleOut,
      Darts.tripleIn,
      Darts.outerBull,
      Darts.bull,
    ]) {
      c.drawCircle(center, r * radius, wire);
    }
    c.drawCircle(center, r, _shade(box, const [Color(0x18FFFFFF), Color(0x00000000), Color(0x29000000)]));
  }

  @override
  bool shouldRepaint(_BoardPainter old) => old.r != r || old.center != center;
}

class _DartsLayer extends CustomPainter {
  final Offset center;
  final double r;
  final Offset? aim, flying;
  final List<(Offset, String)> darts;
  final double progress;
  final Color color;
  _DartsLayer(this.center, this.r, this.aim, this.darts, this.flying, this.progress, this.color);
  @override
  void paint(Canvas c, Size size) {
    c.clipRect(Offset.zero & size);
    void dart(Offset hit, double scale) {
      final p = center + hit * r;
      c.save();
      c.translate(p.dx, p.dy);
      c.rotate(.65);
      c.scale(r * scale);
      c.drawLine(const Offset(.01, .012), const Offset(.026, -.192), _stroke(Colors.black38, .027));
      c.drawLine(Offset.zero, const Offset(0, -.18), _stroke(const Color(0xff101423), .018));
      c.drawLine(Offset.zero, const Offset(0, -.18), _stroke(const Color(0xffcfd7dc), .01));
      c.drawLine(const Offset(0, -.045), const Offset(0, -.118), _stroke(const Color(0xff414860), .029));
      c.drawLine(const Offset(-.005, -.045), const Offset(-.005, -.118), _stroke(Colors.white70, .009));
      final fin = Path()
        ..moveTo(0, -.15)
        ..lineTo(.035, -.216)
        ..lineTo(.028, -.25)
        ..lineTo(-.026, -.25)
        ..lineTo(-.035, -.211)
        ..close();
      c.drawPath(fin, _fill(color));
      c.drawPath(fin, _stroke(Colors.white70, .004));
      c.drawLine(const Offset(0, -.155), const Offset(0, -.25), _stroke(Colors.black45, .006));
      c.restore();
    }

    for (final d in darts) {
      dart(d.$1, 1);
    }
    if (flying != null) {
      final t = 1 - progress;
      dart(flying! + Offset(.16 * t, t * (1.25 - .3 * progress)), 1 + t);
    }
    if (aim != null) _cross(c, center + aim! * r, (r * .074).clamp(10, 20), const Color(0xffffe9a2));
  }

  @override
  bool shouldRepaint(_DartsLayer old) => true;
}

class _Projection {
  final Size size;
  _Projection(this.size);
  double widthAt(double y) => size.width * (.47 + .30 * y / BowlingLane.length);
  Offset at(double x, double y) =>
      Offset(size.width / 2 + (x - .5) * widthAt(y), size.height * (.07 + .86 * y / BowlingLane.length));
  Offset point(Offset p) => at(p.dx, p.dy);
  Path plank(double a, double b, double y0, double y1) =>
      Path()..addPolygon([at(a, y0), at(b, y0), at(b, y1), at(a, y1)], true);
}

class _LaneSurface extends CustomPainter {
  @override
  void paint(Canvas c, Size size) {
    final lane = _Projection(size);
    final at = lane.at;
    final box = Offset.zero & size;
    c.drawRect(box, _shade(box, const [Color(0xff23294d), Color(0xff10142c)]));
    for (final side in [0, 1]) {
      final f = side == 0 ? -1 : 1;
      for (int i = 0; i < 3; i++) {
        final x = side + f * (.115 + i * .061);
        c.drawLine(at(x, -.45), at(x, 6.6), _stroke(const Color(0x337377fe), 7));
        c.drawLine(
          at(x, -.45),
          at(x, 6.6),
          _stroke(i == 0 ? const Color(0xff67d7ed) : const Color(0x8b8b75fb), 1.8),
        );
      }
      c.drawPath(lane.plank(side.toDouble(), side + f * .1, -.22, 6.6), _fill(const Color(0xff090d20)));
      c.drawLine(at(side + f * .07, 0), at(side + f * .07, 6.6), _stroke(const Color(0xff45466d), 3));
    }
    final rng = math.Random(94);
    for (int i = 0; i < 19; i++) {
      double y = -1.1;
      while (y < 6.55) {
        final h = 1.15 + rng.nextDouble() * 1.42;
        final wood = Color.lerp(const Color(0xffc6874d), const Color(0xffe7b874), rng.nextDouble())!;
        c.drawPath(lane.plank(i / 19, (i + 1) / 19, math.max(y, 0), y + h), _fill(wood));
        y += h;
      }
      c.drawLine(at(i / 19, 0), at(i / 19, 6.6), _stroke(const Color(0x38703718), .6));
    }
    c.drawPath(
      lane.plank(0, 1, 0, 6.5),
      _shade(box, const [Color(0x88451900), Color(0x65ffdeaf), Color(0x11fff9df), Color(0x4b583a3f)]),
    );
    for (int i = -3; i <= 3; i++) {
      final x = .5 + i * .123, y = 3.83 + i.abs() * .17;
      c.drawPath(
        Path()..addPolygon([at(x - .023, y), at(x, y - .118), at(x + .023, y)], true),
        _fill(const Color(0xaa542e2c)),
      );
      c.drawCircle(at(x, 5.08), size.width * .007, _fill(const Color(0x99713d21)));
    }
    c.drawLine(at(0, 5.38), at(1, 5.38), _stroke(const Color(0x9e43272a), 3));
    c.drawLine(at(-.1, 0), at(1.1, 0), _stroke(const Color(0xffe1deff), 2));
    for (int i = -3; i <= 3; i++) {
      final pos = at(.5 + i * .15, -.25);
      c.drawCircle(pos, 3, _fill(const Color(0xffa1e8ff)));
      c.drawCircle(pos, 8, _fill(const Color(0x344bd4ff)));
    }
  }

  @override
  bool shouldRepaint(_LaneSurface old) => false;
}

class _LanePainter extends CustomPainter {
  final BowlingLane lane;
  final BowlingShot? shot;
  final double? start;
  final Color color;
  _LanePainter(this.lane, this.shot, this.start, this.color);
  @override
  void paint(Canvas c, Size size) {
    final project = _Projection(size);
    final at = project.point;
    if (shot != null) {
      // Подсказка заканчивается перед кеглями, контакты можно не проверять.
      final sim = BowlingLane()..pins.clear();
      shot!.launch(sim);
      for (int i = 0; i < 46; i++) {
        sim.step(.035);
        if (sim.ball.dy < 1.12) break;
        final p = at(sim.ball);
        c.drawCircle(p, 3, _fill(Colors.black38));
        c.drawCircle(p, 2.2, _fill(sim.inGutter ? Colors.redAccent : Colors.white));
      }
    }
    final pins = lane.pins.toList()..sort((a, b) => a.pos.dy.compareTo(b.pos.dy));
    for (final pin in pins) {
      final p = at(pin.pos);
      final r = project.widthAt(pin.pos.dy) * BowlingLane.pinR;
      c.drawOval(
        Rect.fromCenter(center: p + Offset(.18 * r, .13 * r), width: 2.4 * r, height: r),
        _fill(Colors.black38),
      );
      c.save();
      c.translate(p.dx, p.dy);
      c.rotate(pin.angle * pin.fall);
      c.scale(r);
      c.translate(0, pin.fall * 1.2);
      final outline = Path()
        ..moveTo(-.60, 0)
        ..cubicTo(-1.29, -1.27, -.4, -1.48, -.4, -2.14)
        ..cubicTo(-.67, -3.46, .67, -3.46, .4, -2.14)
        ..cubicTo(.4, -1.48, 1.29, -1.27, .60, 0)
        ..close();
      c.drawPath(outline, _fill(const Color(0xfffeffff)));
      c.drawPath(
        outline,
        _shade(const Rect.fromLTWH(-1, -3, 2, 3), const [
          Color(0xffccdae8),
          Colors.white,
          Color(0xffebf3fa),
          Color(0xff91a1bf),
        ], side: true),
      );
      c.drawPath(outline, _stroke(const Color(0x77464169), .08));
      c.drawLine(const Offset(-.39, -2.1), const Offset(.39, -2.1), _stroke(const Color(0xffce3241), .18));
      c.drawLine(const Offset(-.43, -1.81), const Offset(.43, -1.81), _stroke(const Color(0xffce3241), .16));
      c.restore();
    }
    if (lane.ball.dy < -.12) return;
    final b = start == null ? lane.ball : Offset(start!.clamp(.085, .915), 5.7);
    final r = project.widthAt(b.dy) * BowlingLane.ballR;
    final p = at(b) - Offset(0, r * .45);
    _orb(c, p, r, Color.lerp(color, const Color(0xff3d27a5), .55)!);
    final angle = (5.7 - b.dy) / BowlingLane.ballR;
    for (final d in [const Offset(-.19, -.4), const Offset(.19, -.4), const Offset(0, .04)]) {
      final a = d.dy - angle;
      if (math.cos(a) < 0) continue;
      c.drawOval(
        Rect.fromCenter(
          center: p + Offset(d.dx, math.sin(a) * .89) * r,
          width: .26 * r,
          height: .27 * r * math.cos(a),
        ),
        _fill(Colors.black87),
      );
    }
    if (!lane.rolling && shot == null) {
      c.drawLine(p - Offset(0, r * 1.7), p - Offset(0, r * 2.82), _stroke(Colors.white, 2));
      for (final f in [-1, 1]) {
        c.drawLine(p - Offset(0, r * 2.82), p - Offset(r * .36 * f, r * 2.43), _stroke(Colors.white, 2));
      }
    }
  }

  @override
  bool shouldRepaint(_LanePainter old) => true;
}

class _CoursePainter extends CustomPainter {
  final GolfHole hole;
  final Offset origin;
  final double s;
  _CoursePainter(this.hole, this.origin, this.s);
  @override
  void paint(Canvas c, Size size) {
    c.save();
    c.translate(origin.dx, origin.dy);
    c.scale(s);
    final box = Rect.fromLTWH(0, 0, 1, hole.length);
    final frame = box.inflate(.026);
    c.drawRRect(
      RRect.fromRectAndRadius(frame.shift(const Offset(0, .009)), const Radius.circular(.046)),
      _fill(const Color(0xff352632)),
    );
    c.drawRRect(
      RRect.fromRectAndRadius(frame, const Radius.circular(.046)),
      _shade(frame, const [Color(0xffffdf9d), Color(0xffbd743c), Color(0xfff1af68)]),
    );
    c.clipRRect(RRect.fromRectAndRadius(box, const Radius.circular(.019)));
    c.drawRect(box, _shade(box, const [Color(0xff197961), Color(0xff3eac72), Color(0xff219265)]));
    for (int i = -10; i < 10; i += 2) {
      c.drawPath(
        Path()..addPolygon([
          Offset(0, i * .19),
          Offset(1, i * .19 + .5),
          Offset(1, (i + 1) * .19 + .5),
          Offset(0, (i + 1) * .19),
        ], true),
        _fill(const Color(0x10244239)),
      );
    }
    for (int i = 0; i < 7; i++) {
      c.drawRRect(
        RRect.fromRectAndRadius(box.deflate(i * .0027), const Radius.circular(.019)),
        _stroke(const Color(0x1d00252c), .004),
      );
    }
    for (final sand in hole.sand) {
      final bunker = RRect.fromRectAndRadius(sand, const Radius.circular(.018));
      c.drawRRect(bunker.inflate(.005), _fill(const Color(0xff53793e)));
      c.drawRRect(bunker, _shade(sand, const [Color(0xffd3a45a), Color(0xffffdc8e), Color(0xfff2bf69)]));
      final rng = math.Random(1);
      for (int i = 0; i < 260; i++) {
        final p = Offset(
          sand.left + sand.width * rng.nextDouble(),
          sand.top + sand.height * rng.nextDouble(),
        );
        if (bunker.contains(p)) c.drawCircle(p, .0019, _fill(i.isEven ? Colors.white30 : Colors.black12));
      }
    }
    for (final wall in hole.walls) {
      final rail = RRect.fromRectAndRadius(wall, const Radius.circular(.008));
      c.drawRRect(rail.shift(const Offset(.006, .014)), _fill(Colors.black26));
      c.drawRRect(rail, _fill(const Color(0xff6f362c)));
      c.drawRRect(
        rail.shift(const Offset(0, -.008)),
        _shade(wall, const [Color(0xfffad397), Color(0xffc68144)]),
      );
      for (final x in [wall.left + .019, wall.right - .019]) {
        c.drawCircle(Offset(x, wall.top + .015), .0048, _fill(const Color(0xff925b37)));
      }
    }
    final cup = hole.cup;
    c.drawCircle(cup, GolfBall.cupR + .005, _fill(Colors.white38));
    c.drawCircle(cup, GolfBall.cupR, _fill(const Color(0xff092d2a)));
    c.drawCircle(cup + const Offset(0, -.006), .038, _fill(const Color(0xff041c20)));
    c.drawLine(cup, cup + const Offset(.112, .05), _stroke(Colors.black26, .008));
    c.drawLine(cup, cup - const Offset(0, .154), _stroke(Colors.white, .008));
    c.drawPath(
      Path()
        ..moveTo(cup.dx, cup.dy - .16)
        ..relativeQuadraticBezierTo(.05, -.014, .109, .027)
        ..relativeLineTo(-.109, .035)
        ..close(),
      _fill(const Color(0xffff484c)),
    );
    c.drawCircle(hole.start, .038, _stroke(Colors.white38, .003));
    c.restore();
  }

  @override
  bool shouldRepaint(_CoursePainter old) => old.hole != hole || old.origin != origin || old.s != s;
}

class _GolfLayer extends CustomPainter {
  final GolfBall ball;
  final Offset origin;
  final double s;
  final Offset? pull;
  final List<Offset> trail;
  _GolfLayer(this.ball, this.origin, this.s, this.pull, this.trail);
  @override
  void paint(Canvas c, Size size) {
    final p = origin + ball.pos * s;
    if (ball.sunk) {
      c.drawCircle(p, .074 * s, _stroke(const Color(0xffffdd89), 3));
      return;
    }
    final v = pull;
    if (v != null && v.distance > .06) {
      final power = (v.distance / GolfBall.maxSpeed).clamp(0.0, 1.0);
      final color = Color.lerp(const Color(0xffdfff9a), const Color(0xffff9356), power)!;
      final points = ball.preview(v);
      for (final (i, point) in points.indexed) {
        final dot = origin + point * s;
        final r = s * (.0059 - i * .000127);
        c.drawCircle(dot, r + 1, _fill(Colors.black26));
        c.drawCircle(dot, r, _fill(Colors.white));
      }
      c.drawArc(
        Rect.fromCircle(center: p, radius: s * .054),
        -math.pi / 2,
        math.pi * 2 * power,
        false,
        _stroke(color, s * .01),
      );
      final q = p - v / v.distance * s * .076;
      final tip = Offset(-v.dy, v.dx) / v.distance * s * .027;
      c.drawLine(q - tip, q + tip, _stroke(color, s * .018));
    }
    for (final (i, point) in trail.indexed) {
      c.drawCircle(
        origin + point * s,
        s * .002 * (i + 1),
        _fill(Colors.white.withValues(alpha: (i + 1) * .027)),
      );
    }
    _orb(c, p, GolfBall.r * s, Colors.white);
  }

  @override
  bool shouldRepaint(_GolfLayer old) => true;
}

class _Stadium extends CustomPainter {
  @override
  void paint(Canvas c, Size size) {
    final g = _goalRect(size);
    final w = size.width, h = size.height;
    final pitch = Rect.fromLTRB(0, g.bottom - g.height * .11, w, h);
    c.drawRect(Offset.zero & size, _shade(Offset.zero & size, const [Color(0xff0e1832), Color(0xff545e94)]));
    final rng = math.Random(76);
    for (int i = 0; i < 560; i++) {
      c.drawCircle(
        Offset(w * rng.nextDouble(), pitch.top * (.18 + rng.nextDouble() * .74)),
        w * .0032,
        _fill(
          [const Color(0x7798befe), Colors.white38, const Color(0x88ff836a), const Color(0xaa8d94e4)][i % 4],
        ),
      );
    }
    for (int i = 0; i < 3; i++) {
      final y = pitch.top * (.19 + i * .32);
      c.drawLine(Offset(0, y), Offset(w, y), _stroke(const Color(0xff2b3b61), h * .016));
      c.drawLine(Offset(0, y), Offset(w, y), _stroke(const Color(0xff91cde3), 1));
    }
    for (final x in [w * .18, w * .82]) {
      final p = Offset(x, h * .055);
      c.drawCircle(
        p,
        h * .23,
        Paint()
          ..shader = const RadialGradient(
            colors: [Color(0x992eecff), Color(0x002791e7)],
          ).createShader(Rect.fromCircle(center: p, radius: h * .23)),
      );
      for (int i = -4; i <= 4; i++) {
        for (int j = 0; j < 2; j++) {
          c.drawCircle(p + Offset(i * w * .016, j * w * .016), w * .0053, _fill(Colors.white));
        }
      }
    }
    c.drawRect(pitch, _shade(pitch, const [Color(0xff127755), Color(0xff30aa6a), Color(0xff1a794e)]));
    for (int i = 0; i < 8; i += 2) {
      c.drawRect(
        Rect.fromLTWH(0, pitch.top + pitch.height * i / 8, w, pitch.height / 8),
        _fill(const Color(0x11001224)),
      );
    }
    for (final y in [g.bottom, h * .67]) {
      c.drawLine(Offset(0, y), Offset(w, y), _stroke(Colors.white70, w * .005));
    }
    c.drawLine(Offset(w * .48, h * .86), Offset(w * .52, h * .86), _stroke(Colors.white70, w * .008));
    c.drawRect(g, _fill(const Color(0x77051024)));
    final mesh = _stroke(Colors.white24, 1);
    for (int i = 0; i < 24; i++) {
      final x = g.left + i * g.width / 24;
      c.drawLine(Offset(x, g.top), Offset(x, g.bottom), mesh);
    }
    for (int i = 1; i < 10; i++) {
      final y = g.top + g.height * i / 10;
      c.drawLine(Offset(g.left, y), Offset(g.right, y), mesh);
    }
    final bar = Path()
      ..moveTo(g.left, g.bottom)
      ..lineTo(g.left, g.top)
      ..lineTo(g.right, g.top)
      ..lineTo(g.right, g.bottom);
    c.drawPath(bar.shift(Offset(w * .006, h * .01)), _stroke(Colors.black38, w * .02));
    c.drawPath(bar, _stroke(Colors.white, w * .014));
  }

  @override
  bool shouldRepaint(_Stadium old) => false;
}

class _PitchPainter extends CustomPainter {
  final int? zone;
  final Offset? target, preview;
  final Color color;
  final Animation<double> flight;
  _PitchPainter(this.zone, this.target, this.preview, this.color, this.flight) : super(repaint: flight);

  @override
  void paint(Canvas c, Size size) {
    final g = _goalRect(size);
    final w = size.width, h = size.height;
    final home = Offset(w * .5, h * .82);
    final v = target;
    final t = v == null ? 0.0 : flight.value;
    final goal = v == null ? home : Offset(g.center.dx + v.dx * g.width / 2, g.bottom - v.dy * g.height);
    final ball = Offset.lerp(home, goal, t)! - Offset(0, h * .105 * 4 * t * (1 - t));
    final z = zone ?? 4;
    final caught = v != null && g.contains(goal) && Penalty.zoneOf(v.dx, v.dy) == z;
    final reach = caught
        ? goal
        : Offset(g.left + (z % 3 + .5) * g.width / 3, g.top + (z ~/ 3 + .5) * g.height / 2);
    final dive = Curves.easeOut.transform(((t - .12) / .88).clamp(0.0, 1.0));
    final side = z % 3 - 1;
    final keeper =
        Offset.lerp(
          Offset(g.center.dx, g.bottom - g.height * .34),
          reach - Offset(side * .205 * g.height, (z < 3 ? -.1 : .02) * g.height),
          dive,
        )! -
        Offset(0, g.height * .44 * dive * (1 - dive));
    c.drawOval(
      Rect.fromCenter(center: Offset(keeper.dx, g.bottom), width: g.height * .55, height: g.height * .09),
      _fill(Colors.black26),
    );
    c.save();
    c.translate(keeper.dx, keeper.dy);
    c.rotate(side * dive * 1.07);
    c.scale(g.height);
    final shirt = _stroke(color, .106), shorts = _stroke(const Color(0xff0e1938), .13);
    for (final a in [-1, 1]) {
      final knee = Offset(a * .128, .186);
      final shoe = Offset(a * .17, .318);
      c.drawLine(const Offset(0, .078), knee, shorts);
      c.drawLine(knee, shoe, _stroke(const Color(0xffcedbec), .077));
      c.drawLine(shoe, shoe + Offset(a * .044, 0), _stroke(const Color(0xff092236), .067));
      final elbow = Offset(a * .17, -.05 - dive * .078);
      final glove = Offset(a * (.23 - .055 * dive), .016 - dive * .29);
      c.drawLine(Offset(a * .078, -.107), elbow, shirt);
      c.drawLine(elbow, glove, shirt);
      c.drawCircle(glove, .068, _fill(const Color(0xfffff3d3)));
    }
    c.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(-.114, -.17, .228, .264), const Radius.circular(.042)),
      _fill(color),
    );
    c.drawLine(const Offset(-.077, -.128), const Offset(.07, -.128), _stroke(Colors.white70, .025));
    c.drawCircle(const Offset(0, -.238), .088, _fill(const Color(0xffdeb081)));
    c.drawArc(
      const Rect.fromLTWH(-.09, -.332, .18, .149),
      math.pi,
      math.pi,
      true,
      _fill(const Color(0xff342c37)),
    );
    c.restore();
    if (preview != null && preview!.dy < g.bottom + g.height * .28) {
      final tint = g.contains(preview!) ? const Color(0xffffedab) : const Color(0xffff7254);
      for (int i = 1; i < 13; i++) {
        final u = i / 13;
        c.drawCircle(Offset.lerp(home, preview, u)! - Offset(0, h * .105 * 4 * u * (1 - u)), 2, _fill(tint));
      }
      _cross(c, preview!, w * .032, tint);
    }
    c.drawOval(
      Rect.fromCenter(
        center: Offset(ball.dx, h * .86 + (g.bottom - h * .86) * t),
        width: w * .116 * (1 - .58 * t),
        height: w * .023,
      ),
      _fill(Colors.black26),
    );
    c.save();
    c.translate(ball.dx, ball.dy);
    final r = w * .052 * (1 - .61 * t);
    _orb(c, Offset.zero, r, Colors.white);
    c.rotate(5 * t);
    c.scale(r);
    c.clipPath(Path()..addOval(Rect.fromCircle(center: Offset.zero, radius: 1)));
    final leather = _fill(const Color(0xff18233d));
    for (int i = -1; i < 5; i++) {
      final angle = i * math.pi * 2 / 5 - math.pi / 2;
      final center = i < 0 ? Offset.zero : Offset.fromDirection(angle, .954);
      c.drawPath(
        Path()..addPolygon([
          for (int k = 0; k < 5; k++) center + Offset.fromDirection(angle + k * math.pi * 2 / 5, .337),
        ], true),
        leather,
      );
      if (i >= 0) c.drawLine(Offset.zero, center, _stroke(const Color(0x99203040), .036));
    }
    c.restore();
  }

  @override
  bool shouldRepaint(_PitchPainter old) => true;
}
