import 'dart:math' as math;
import 'dart:ui';

class LandingSite {
  final String name;
  final double start, center, width, gravity, fuel;
  const LandingSite(this.name, this.start, this.center, this.width, this.gravity, this.fuel);
}

const landingSites = [
  LandingSite('Тихая бухта', 315, 460, 218, 34, 760),
  LandingSite('Белый мыс', 575, 270, 190, 39, 710),
  LandingSite('Долина теней', 145, 600, 170, 43, 680),
  LandingSite('Северная гряда', 660, 160, 148, 49, 630),
  LandingSite('Край кратера', 115, 665, 126, 55, 580),
];

enum LandingStatus { flying, landed, tooFast, rocks, escaped }

class Lander {
  static const width = 800.0, height = 680.0, deck = 590.0, foot = 25.0;
  static const verticalLimit = 52.0, sideLimit = 36.0;
  static const step = 1 / 180;
  final int level;
  final LandingSite site;
  final List<Offset> terrain = [];
  late double x = site.start, fuel = site.fuel;
  double y = 105, vx = 0, vy = 0, elapsed = 0;
  bool burning = false;
  int jet = 0;
  double _pending = 0;
  LandingStatus status = LandingStatus.flying;

  Lander([this.level = 0]) : site = landingSites[level] {
    final r = math.Random(702 + level);
    for (int i = 0; i <= 20; i++) {
      final at = i * 40.0;
      final delta = (at - site.center).abs() - site.width / 2;
      if (delta <= 0) continue;
      terrain.add(
        Offset(at, deck + 16 - math.min(96 + level * 16.0, delta * .85) * (.18 + r.nextDouble() * .82)),
      );
    }
    terrain.addAll([Offset(left, deck + 10), Offset(right, deck + 10)]);
    terrain.sort((a, b) => a.dx.compareTo(b.dx));
  }

  double get left => site.center - site.width / 2;
  double get right => site.center + site.width / 2;
  bool get aligned => x - foot >= left && x + foot <= right;
  bool get safe => vx.abs() <= sideLimit && vy <= verticalLimit;
  bool get flying => status == LandingStatus.flying;
  double get fill => fuel / site.fuel;

  double ground(double at) {
    for (int i = 1; i < terrain.length; i++) {
      final p = terrain[i - 1], q = terrain[i];
      if (at <= q.dx) return p.dy + (q.dy - p.dy) * (at - p.dx) / (q.dx - p.dx);
    }
    return terrain.last.dy;
  }

  void update(double delta, {bool thrust = false, int side = 0}) {
    _pending += delta;
    while (flying && _pending + 1e-12 >= step) {
      _pending -= step;
      _integrate(thrust, side.clamp(-1, 1));
    }
  }

  void _integrate(bool thrust, int side) {
    elapsed += step;
    burning = thrust && fuel > 0;
    jet = fuel > 0 ? side : 0;
    final used = (burning ? 100 : 0) + jet.abs() * 30;
    fuel = math.max(0.0, fuel - used * step);
    vy += (site.gravity - (burning ? 135 : 0)) * step;
    // При отпускании бокового двигателя автопилот гасит дрейф контртягой.
    if (jet != 0) {
      vx += jet * 114 * step;
    } else if (fuel > 0 && vx != 0) {
      final brake = math.min(vx.abs(), 75 * step);
      vx -= vx.sign * brake;
      fuel = math.max(0.0, fuel - brake * .18);
    }
    x += vx * step;
    y += vy * step;
    if (x < foot || x > width - foot || y < 34) {
      status = LandingStatus.escaped;
    } else if (y >= deck && x + foot >= left && x - foot <= right) {
      y = deck;
      status = !aligned
          ? LandingStatus.rocks
          : safe
          ? LandingStatus.landed
          : LandingStatus.tooFast;
    } else if (y >= ground(x - foot) || y >= ground(x + foot) || y >= ground(x)) {
      status = LandingStatus.rocks;
    }
    if (!flying) {
      burning = false;
      jet = 0;
    }
  }
}
