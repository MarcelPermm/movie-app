import 'dart:ui';

class HoopsMatch {
  static const spots = [
    Offset(129, 305),
    Offset(187, 335),
    Offset(71, 292),
    Offset(222, 292),
    Offset(116, 350),
    Offset(70, 340),
    Offset(178, 270),
    Offset(42, 314),
  ];
  final int players;
  final List<int> scores;
  HoopsMatch(this.players) : assert(players == 1 || players == 2), scores = List.filled(players, 0);
  int throws = 0, combo = 0;
  int get turn => throws % players;
  int get round => throws ~/ players;
  bool get over => round >= spots.length;
  int get winner => !over || players == 1 || scores[0] == scores[1]
      ? -1
      : scores[0] > scores[1]
      ? 0
      : 1;
  int record(bool made) {
    if (over) return 0;
    combo = made && players == 1 ? combo + 1 : 0;
    final points = made ? 2 + (combo - 1).clamp(0, 2) : 0;
    scores[turn] += points;
    throws++;
    return points;
  }
}

class HoopsBall {
  static const gravity = 840.0, radius = 16.0, hoop = Offset(390, 195), halfWidth = 39.0;
  static const boardX = 438.0, boardTop = 74.0, boardBottom = 216.0, floor = 393.0;
  static const dt = 1 / 360, maxSpeed = 680.0;
  Offset pos, velocity;
  double time = 0, spin = 0, _carry = 0;
  int rimHits = 0, boards = 0;
  bool done = false;
  double? goalTime, floorTime;
  bool get made => goalTime != null;
  HoopsBall(this.pos, this.velocity);

  static List<Offset> preview(Offset p, Offset v) {
    final copy = HoopsBall(p, v);
    final dots = <Offset>[];
    while (copy.time < 1.05 && !copy.done) {
      copy.step(1 / 36);
      if (copy.boards + copy.rimHits > 0 || copy.made || copy.floorTime != null) break;
      if (dots.isEmpty || (dots.last - copy.pos).distance > 13) dots.add(copy.pos);
    }
    return dots;
  }

  void step(double seconds) {
    if (done || !seconds.isFinite || seconds <= 0) return;
    _carry += seconds;
    while (_carry + 1e-12 >= dt && !done) {
      _carry -= dt;
      time += dt;
      final last = pos;
      spin -= velocity.dx * dt / 64;
      pos += velocity * dt + const Offset(0, gravity * dt * dt / 2);
      velocity += const Offset(0, gravity * dt);
      if (_collide(Offset(boardX, pos.dy.clamp(boardTop, boardBottom)), 4, .68)) boards++;
      for (final x in [hoop.dx - halfWidth, hoop.dx + halfWidth]) {
        if (_collide(Offset(x, hoop.dy), 3.5, .64)) rimHits++;
      }
      // Только пересечение сверху, мяч полностью внутри и ещё не касался пола.
      if (!made && floorTime == null && last.dy < hoop.dy && pos.dy >= hoop.dy && velocity.dy > 0) {
        final x = last.dx + (pos.dx - last.dx) * (hoop.dy - last.dy) / (pos.dy - last.dy);
        if ((x - hoop.dx).abs() <= halfWidth - radius - 3.5) {
          goalTime = time;
          velocity = Offset(velocity.dx * .32, velocity.dy * .68);
        }
      }
      if (made && pos.dy < hoop.dy + 76) {
        velocity += Offset((hoop.dx - pos.dx) * dt * 125, -velocity.dy * dt * 1.4);
      }
      if (pos.dy >= floor - radius && velocity.dy > 0) {
        pos = Offset(pos.dx, floor - radius);
        velocity = Offset(velocity.dx * .82, -velocity.dy * .53);
        floorTime ??= time;
      }
      done =
          pos.dx > 525 ||
          pos.dx < -25 ||
          time > 4 ||
          (floorTime != null && time - floorTime! > .35) ||
          (made && time - goalTime! > .68);
    }
  }

  bool _collide(Offset center, double thickness, double restitution) {
    final d = pos - center;
    final reach = radius + thickness;
    if (d.distanceSquared >= reach * reach) return false;
    final n = d.distance < 1e-8 ? const Offset(-1, 0) : d / d.distance;
    pos = center + n * reach;
    final normal = velocity.dx * n.dx + velocity.dy * n.dy;
    if (normal >= 0) return false;
    velocity -= n * ((1 + restitution) * normal);
    return true;
  }
}
