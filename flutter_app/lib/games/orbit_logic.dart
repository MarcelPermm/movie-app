import 'dart:math' as math;
import 'dart:ui';

class OrbitPlanet {
  final Offset center;
  final double radius;
  final int tint;
  const OrbitPlanet(this.center, this.radius, this.tint);

  Offset gravity(Offset at) {
    final d = center - at;
    final r2 = d.distanceSquared + radius * radius * .065;
    return d * (2600 * radius * radius / (r2 * math.sqrt(r2)));
  }
}

class OrbitSector {
  final String title;
  final double altitude;
  final double angle;
  final List<OrbitPlanet> planets;
  const OrbitSector(this.title, this.altitude, this.angle, this.planets);
  Offset ship(int player) => player == 0 ? Offset(88, altitude) : Offset(872, 600 - altitude);
}

// Центральная симметрия даёт обоим пилотам одинаковые условия.
const orbitSectors = [
  OrbitSector('Аврора', 300, 24, [OrbitPlanet(Offset(480, 300), 94, 0)]),
  OrbitSector('Близнецы', 406, 21, [
    OrbitPlanet(Offset(414, 150), 67, 1),
    OrbitPlanet(Offset(546, 450), 67, 2),
  ]),
  OrbitSector('Каскад', 190, -33, [
    OrbitPlanet(Offset(276, 162), 47, 0),
    OrbitPlanet(Offset(480, 300), 64, 1),
    OrbitPlanet(Offset(684, 438), 47, 0),
  ]),
  OrbitSector('Перигей', 438, 31, [
    OrbitPlanet(Offset(480, 300), 84, 2),
    OrbitPlanet(Offset(226, 146), 35, 1),
    OrbitPlanet(Offset(734, 454), 35, 1),
  ]),
  OrbitSector('Затмение', 268, -15, [
    OrbitPlanet(Offset(367, 330), 61, 2),
    OrbitPlanet(Offset(593, 270), 61, 1),
  ]),
  OrbitSector('Плеяды', 300, 20, [
    OrbitPlanet(Offset(327, 186), 53, 1),
    OrbitPlanet(Offset(633, 414), 53, 0),
    OrbitPlanet(Offset(327, 414), 53, 0),
    OrbitPlanet(Offset(633, 186), 53, 1),
  ]),
];

enum OrbitResult { hit, planet, lost, timeout }

class OrbitFlight {
  final List<Offset> path;
  final OrbitResult result;
  const OrbitFlight(this.path, this.result);
  double get duration => (path.length - 1) / 240;

  Offset at(double fraction) {
    final i = fraction.clamp(0.0, 1.0) * (path.length - 1);
    return Offset.lerp(path[i.floor()], path[i.ceil()], i - i.floor())!;
  }
}

class OrbitMatch {
  int sectorIndex;
  int turn;
  int winner = -1;
  static const target = 3;
  final scores = [0, 0];
  final previous = <OrbitFlight?>[null, null];
  final misses = [0, 0];
  final _angles = [0.0, 0.0], _powers = [68.0, 68.0];
  OrbitFlight? flight;
  OrbitMatch({this.sectorIndex = 0, this.turn = 0}) {
    _resetAim();
  }

  OrbitSector get sector => orbitSectors[sectorIndex];
  double get angle => _angles[turn];
  double get power => _powers[turn];
  bool get ready => flight == null && winner < 0;
  double get bearing => turn * math.pi - angle * math.pi / 180;
  Offset get origin => sector.ship(turn);
  Offset get direction => Offset.fromDirection(bearing);
  double get range => 80 + power * 3;
  double get previewLength => math.min(735, 375 + misses[turn] * 90.0);

  void _resetAim() {
    for (int i = 0; i < 2; i++) {
      _angles[i] = sector.angle;
      _powers[i] = 68;
      previous[i] = null;
      misses[i] = 0;
    }
  }

  void aim(double degrees, double strength) {
    if (!ready) return;
    _angles[turn] = degrees.clamp(-78.0, 78.0);
    _powers[turn] = strength.clamp(10.0, 100.0);
  }

  void point(Offset target) {
    final v = (target - origin) * (turn == 0 ? 1 : -1);
    if (v.distance < 10) return;
    aim(-v.direction * 180 / math.pi, (v.distance - 80) / 3);
  }

  // Velocity Verlet с постоянным шагом. Одна и та же траектория для
  // прицела и полёта, на экране интерполируется только положение.
  OrbitFlight simulate({double? limit}) {
    const dt = 1 / 240;
    final planets = sector.planets;
    final enemy = sector.ship(1 - turn);
    Offset accel(Offset p) {
      var a = Offset.zero;
      for (final planet in planets) {
        a += planet.gravity(p);
      }
      return a;
    }

    var p = origin + direction * 32;
    var v = direction * (180 + power * 5.1);
    var a = accel(p);
    final path = [p];
    var traveled = 0.0;
    for (int i = 0; i < 240 * 5; i++) {
      final delta = v * dt + a * (.5 * dt * dt);
      p += delta;
      path.add(p);
      if ((p - enemy).distanceSquared <= 36 * 36) return OrbitFlight(path, OrbitResult.hit);
      for (final planet in planets) {
        final radius = planet.radius + 5;
        if ((p - planet.center).distanceSquared <= radius * radius) {
          return OrbitFlight(path, OrbitResult.planet);
        }
      }
      if (p.dx < 0 || p.dx > 960 || p.dy < 0 || p.dy > 600) return OrbitFlight(path, OrbitResult.lost);
      if (limit != null && (traveled += delta.distance) >= limit) break;
      final next = accel(p);
      v += (a + next) * (.5 * dt);
      a = next;
    }
    return OrbitFlight(path, OrbitResult.timeout);
  }

  void fire() {
    if (ready) flight = simulate();
  }

  void finish() {
    final shot = flight;
    if (shot == null) return;
    flight = null;
    if (shot.result == OrbitResult.hit) {
      if (++scores[turn] == target) {
        winner = turn;
        return;
      }
      sectorIndex = (sectorIndex + 1) % orbitSectors.length;
      _resetAim();
    } else {
      previous[turn] = shot;
      misses[turn]++;
    }
    turn = 1 - turn;
  }
}
