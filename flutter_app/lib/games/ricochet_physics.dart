import 'dart:math' as math;
import 'dart:ui';

/// Борт с круглыми торцами. Движение идёт вместе с шайбой, при
/// прицеливании время останавливается, поэтому прогноз воспроизводим.
class Rail {
  final Offset a, b;
  final double sweep;
  const Rail(this.a, this.b, [this.sweep = 0]);
  Offset shift(double t) => Offset(sweep * math.sin(3 * t), 0);
}

class Circuit {
  final String name;
  final Offset start, goal;
  final int par;
  final List<Rail> rails;
  final List<Offset> gates;
  const Circuit(this.name, this.start, this.goal, this.par, this.rails, [this.gates = const []]);

  int stars(int hits) => hits == 0
      ? 0
      : hits <= par
      ? 3
      : hits == par + 1
      ? 2
      : 1;
  static const all = [
    Circuit('Точка старта', Offset(200, 423), Offset(200, 101), 1, [
      Rail(Offset(42, 216), Offset(118, 292)),
      Rail(Offset(358, 216), Offset(282, 292)),
    ]),
    Circuit('От борта', Offset(200, 430), Offset(200, 99), 1, [Rail(Offset(108, 261), Offset(292, 261))]),
    Circuit('Игла', Offset(75, 440), Offset(315, 84), 1, [
      Rail(Offset(0, 329), Offset(117, 329)),
      Rail(Offset(190, 329), Offset(400, 329)),
      Rail(Offset(0, 187), Offset(211, 187)),
      Rail(Offset(278, 187), Offset(400, 187)),
    ]),
    Circuit('За углом', Offset(84, 410), Offset(296, 108), 2, [
      Rail(Offset(0, 290), Offset(250, 290)),
      Rail(Offset(250, 290), Offset(250, 207)),
      Rail(Offset(35, 132), Offset(126, 45)),
    ]),
    Circuit('Змейка', Offset(95, 451), Offset(296, 80), 3, [
      Rail(Offset(0, 345), Offset(260, 345)),
      Rail(Offset(140, 198), Offset(400, 198)),
    ]),
    Circuit('Маятник', Offset(200, 420), Offset(200, 90), 1, [
      Rail(Offset(153, 251), Offset(247, 251), 104),
      Rail(Offset(40, 121), Offset(102, 59)),
      Rail(Offset(360, 121), Offset(298, 59)),
    ]),
    Circuit('Встречный ход', Offset(100, 448), Offset(100, 90), 2, [
      Rail(Offset(150, 351), Offset(250, 351), -95),
      Rail(Offset(150, 190), Offset(250, 190), 95),
      Rail(Offset(0, 265), Offset(160, 265)),
    ]),
    Circuit('Перекрёсток', Offset(314, 442), Offset(80, 85), 3, [
      Rail(Offset(400, 353), Offset(145, 353)),
      Rail(Offset(152, 267), Offset(248, 267), -88),
      Rail(Offset(0, 175), Offset(245, 175)),
    ]),
    Circuit(
      'Портал',
      Offset(105, 440),
      Offset(295, 82),
      1,
      [Rail(Offset(0, 270), Offset(400, 270))],
      [Offset(105, 342), Offset(295, 192)],
    ),
    Circuit(
      'Двойник',
      Offset(95, 440),
      Offset(108, 80),
      2,
      [
        Rail(Offset(0, 270), Offset(400, 270)),
        Rail(Offset(173, 270), Offset(173, 401)),
        Rail(Offset(222, 139), Offset(222, 270)),
      ],
      [Offset(292, 342), Offset(302, 191)],
    ),
    Circuit(
      'Пульсар',
      Offset(80, 435),
      Offset(320, 90),
      2,
      [
        Rail(Offset(200, 0), Offset(200, 540)),
        Rail(Offset(78, 292), Offset(122, 292), 34),
        Rail(Offset(278, 241), Offset(322, 241), -34),
      ],
      [Offset(125, 135), Offset(272, 401)],
    ),
    Circuit(
      'Орбита',
      Offset(308, 456),
      Offset(85, 74),
      3,
      [
        Rail(Offset(0, 270), Offset(400, 270)),
        Rail(Offset(147, 395), Offset(253, 395), 82),
        Rail(Offset(147, 145), Offset(253, 145), -82),
        Rail(Offset(0, 395), Offset(20, 395)),
        Rail(Offset(380, 145), Offset(400, 145)),
      ],
      [Offset(75, 327), Offset(325, 213)],
    ),
  ];
}

class Ricochet {
  static const width = 400.0, height = 540.0, radius = 12.0, railRadius = 9.0, target = 23.0;
  static const _h = 1 / 240, maxSpeed = 1050.0;
  final Circuit level;
  Ricochet(this.level) : pos = level.start;
  Offset pos, velocity = Offset.zero;
  bool won = false, moving = false;
  bool _gateLock = false;
  int hits = 0, rebounds = 0, jumps = 0;
  double time = 0, _carry = 0, _elapsed = 0;
  Offset? impact;
  double impactTime = 0;

  bool shoot(Offset v) {
    if (won || moving || !v.isFinite || v.distance < 50) return false;
    velocity = v.distance > maxSpeed ? v * (maxSpeed / v.distance) : v;
    _carry = _elapsed = 0;
    moving = true;
    hits++;
    return true;
  }

  /// Прогноз использует тот же шаг и положение движущихся бортов.
  List<Offset> predict(Offset v) {
    final copy = Ricochet(level)
      ..pos = pos
      ..time = time
      .._gateLock = _gateLock;
    if (!copy.shoot(v)) return [];
    final dots = <Offset>[];
    for (int i = 0; i < 280 && copy.moving; i++) {
      copy.step(_h);
      if (dots.isEmpty || (copy.pos - dots.last).distance > 13) dots.add(copy.pos);
      if (copy.rebounds >= 2) break;
    }
    return dots;
  }

  void step(double dt) {
    if (!moving || !dt.isFinite || dt <= 0) return;
    _carry += dt;
    while (moving && _carry + 1e-12 >= _h) {
      _carry -= _h;
      time += _h;
      _elapsed += _h;
      pos += velocity * _h;
      // Проекция на отрезок одинаково обрабатывает наклон и оба торца.
      for (final rail in level.rails) {
        final a = rail.a + rail.shift(time);
        final edge = rail.b - rail.a;
        final t = (_dot(pos - a, edge) / edge.distanceSquared).clamp(0.0, 1.0);
        final d = pos - (a + edge * t);
        const reach = radius + railRadius;
        if (d.distanceSquared >= reach * reach) continue;
        final n = d.distance > 1e-8 ? d / d.distance : const Offset(0, -1);
        _bounce(n, reach - d.distance, Offset(3 * rail.sweep * math.cos(3 * time), 0));
      }
      if (pos.dx < radius) _bounce(const Offset(1, 0), radius - pos.dx);
      if (pos.dx > width - radius) _bounce(const Offset(-1, 0), pos.dx - width + radius);
      if (pos.dy < radius) _bounce(const Offset(0, 1), radius - pos.dy);
      if (pos.dy > height - radius) _bounce(const Offset(0, -1), pos.dy - height + radius);
      if (level.gates.isNotEmpty) {
        final i = level.gates.indexWhere((p) => (p - pos).distance < target);
        if (i < 0) {
          _gateLock = false;
        } else if (!_gateLock) {
          pos = level.gates[1 - i];
          jumps++;
          _gateLock = true;
        }
      }
      won = (pos - level.goal).distance <= target;
      final speed = velocity.distance;
      if (won || speed <= 455 * _h || _elapsed >= 5) {
        if (won) pos = level.goal;
        moving = false;
        velocity = Offset.zero;
      } else {
        velocity *= (math.min(1450.0, speed) - 455 * _h) / speed;
      }
    }
  }

  double _dot(Offset a, Offset b) => a.dx * b.dx + a.dy * b.dy;
  void _bounce(Offset n, double depth, [Offset surface = Offset.zero]) {
    pos += n * depth;
    final normal = _dot(velocity - surface, n);
    if (normal >= 0) return;
    velocity -= n * (normal * 1.91);
    rebounds++;
    impact = pos - n * radius;
    impactTime = time;
  }
}
