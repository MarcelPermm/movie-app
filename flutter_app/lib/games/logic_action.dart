import 'dart:math' as math;
import 'dart:ui' show Offset;

/// Стол измеряется в его ширинах, время в секундах.
/// Игрок сверху защищает y = 0, игрок снизу — y = length.
class AirHockey {
  static const puckR = 0.04;
  static const malletR = 0.075;
  static const goalWidth = 0.38;
  static const postR = .011;
  static const maxSpeed = 3.2;
  static const friction = 0.31;
  static const wallBounce = 0.91;
  static const _mouth = (1 - goalWidth) / 2;
  static const _maxMalletSpeed = 4.6;

  final double length;
  final int target;
  Offset puck;
  Offset puckVel = Offset.zero;
  final List<Offset> mallets;
  final List<Offset?> _starts = [null, null];
  final List<int> scores = [0, 0];
  int lastGoal = -1;
  int impacts = 0;
  Offset impactPoint = Offset.zero;

  AirHockey({this.length = 1.6, this.target = 7})
    : puck = Offset(0.5, length / 2),
      mallets = [Offset(0.5, length * 0.15), Offset(0.5, length * 0.85)];

  int get winner {
    for (var i = 0; i < 2; i++) {
      if (scores[i] >= target) return i;
    }
    return -1;
  }

  Offset _onTable(int player, Offset p) => Offset(
    p.dx.clamp(malletR, 1 - malletR),
    p.dy.clamp(
      player == 0 ? malletR : length / 2 + malletR,
      player == 0 ? length / 2 - malletR : length - malletR,
    ),
  );

  static Offset _limit(Offset vector, double max) =>
      vector.distanceSquared > max * max ? vector * (max / vector.distance) : vector;

  /// Даже при прыжке указателя бита проходит путь до цели, не телепортируется.
  void moveMallet(int player, Offset to, double dt) {
    if (dt <= 0 || !dt.isFinite || !to.isFinite || winner >= 0) return;
    final start = _starts[player] ??= mallets[player];
    mallets[player] = start + _limit(_onTable(player, to) - start, dt * _maxMalletSpeed);
  }

  /// Скорость биты существует только в течение движения. Делим траектории
  /// биты и шайбы на общие подшаги с интервалом не больше 1/240 секунды.
  int step(double dt) {
    if (dt <= 0 || !dt.isFinite || winner >= 0) return -1;
    final elapsed = math.min(.25, dt);
    final top = _starts[0] ?? mallets[0];
    final bottom = _starts[1] ?? mallets[1];
    final v0 = _limit((mallets[0] - top) / elapsed, _maxMalletSpeed);
    final v1 = _limit((mallets[1] - bottom) / elapsed, _maxMalletSpeed);
    _starts[0] = _starts[1] = null;
    final sub = (elapsed * 240).ceil();
    final h = elapsed / sub;
    final damping = math.pow(1 - friction, h).toDouble();
    for (var i = 1; i <= sub; i++) {
      mallets[0] = top + v0 * (h * i);
      mallets[1] = bottom + v1 * (h * i);
      puck += puckVel * h;
      puckVel *= damping;
      _strike(0, v0);
      _strike(1, v1);
      final scorer = _rails();
      if (scorer >= 0) return _goal(scorer);
    }
    if (puckVel.distanceSquared < .000064 && puck.dy > puckR && puck.dy < length - puckR) {
      puckVel = Offset.zero;
    }
    return -1;
  }

  void _impact(double incoming) {
    if (incoming < .22) return;
    impacts++;
    impactPoint = puck;
  }

  /// Нормальная составляющая меняется при ударе, касательная сохраняется.
  void _bounce(Offset normal, Offset surface, double restitution) {
    final relative = puckVel - surface;
    final approach = -(normal.dx * relative.dx + normal.dy * relative.dy);
    if (approach <= 0) return;
    _impact(approach);
    puckVel = _limit(puckVel + normal * ((1 + restitution) * approach), maxSpeed);
  }

  void _strike(int p, Offset velocity) {
    const separation = puckR + malletR;
    final d = puck - mallets[p];
    if (d.distanceSquared >= separation * separation) return;
    final n = d.distanceSquared > 1e-14
        ? d / d.distance
        : velocity.distance > 0
        ? velocity / velocity.distance
        : Offset(0, p == 0 ? 1 : -1);
    puck = mallets[p] + n * separation;
    _bounce(n, velocity, .88);
  }

  int _rails() {
    if (puck.dx < puckR || puck.dx > 1 - puckR) {
      final left = puck.dx < puckR;
      puck = Offset(left ? puckR : 1 - puckR, puck.dy);
      _bounce(Offset(left ? 1 : -1, 0), Offset.zero, wallBounce);
    }
    final top = puck.dy < length / 2;
    final end = top ? 0.0 : length;
    final y = top ? puck.dy : length - puck.dy;
    const radius = puckR + postR;
    if (y >= radius) return -1;
    final left = puck.dx <= .5;
    final x = left ? puck.dx : 1 - puck.dx;
    if (x < _mouth && y < puckR) {
      puck = Offset(puck.dx, top ? puckR : length - puckR);
      _bounce(Offset(0, top ? 1 : -1), Offset.zero, wallBounce);
    } else {
      // Стойки ворот — круглые препятствия, засчитывается только
      // полностью пересёкшая линию шайба.
      final post = Offset(left ? _mouth : 1 - _mouth, end);
      final d = puck - post;
      if (d.distanceSquared < radius * radius) {
        final n = d.distance > 1e-7 ? d / d.distance : Offset(0, top ? 1 : -1);
        puck = post + n * radius;
        _bounce(n, Offset.zero, wallBounce);
      }
      if ((top ? puck.dy : length - puck.dy) < -puckR) return top ? 1 : 0;
    }
    return -1;
  }

  int _goal(int scorer) {
    scores[scorer]++;
    lastGoal = scorer;
    puck = Offset(.5, length * (scorer == 1 ? .3 : .7));
    puckVel = Offset.zero;
    mallets[0] = Offset(.5, length * .15);
    mallets[1] = Offset(.5, length * .85);
    return scorer;
  }
}

/// Соперник играет той же битой, с конечной скоростью и временем реакции.
/// Учитывает отражение от бокового борта, временами ошибается в выборе угла.
class HockeyBot {
  double _untilThink = 0, _time = 0;
  Offset _aim = Offset.zero;
  int _lastGoal = -1;

  void move(AirHockey g, double dt) {
    if (dt <= 0 || g.winner >= 0) return;
    _time += dt;
    _untilThink -= dt;
    final p = g.puck;
    final v = g.puckVel;
    final m = g.mallets[0];
    if (_untilThink <= 0 || g.lastGoal != _lastGoal) {
      _lastGoal = g.lastGoal;
      _untilThink = .075;
      final error = .032 * math.sin(_time * 5.7);
      if (p.dy < g.length * .52 && v.dy < .28 && v.dy > -.85) {
        // Пытаться обойти шайбу сзади, если она уже за битой.
        final side = p.dx < .5 ? 1.0 : -1.0;
        if (m.dy > p.dy + .025 && p.dy > .15) {
          _aim = Offset(p.dx + side * .16, p.dy - .14);
        } else {
          _aim = Offset(p.dx + error + (p.dx - .5) * .09, p.dy + .08);
        }
      } else if (v.dy < -.15) {
        final ahead = ((p.dy - .16) / -v.dy).clamp(0.0, .38);
        const span = 1 - 2 * AirHockey.puckR;
        final pos = (p.dx + v.dx * ahead - AirHockey.puckR) % (span * 2);
        final x = AirHockey.puckR + math.min(pos, 2 * span - pos);
        _aim = Offset(x.clamp(.22, .78) + error, .15);
      } else {
        _aim = Offset(.5 + (p.dx - .5) * .45, .18);
      }
    }
    final diff = _aim - m;
    final speed = p.dy < g.length * .52 ? 1.24 : .89;
    g.moveMallet(0, m + AirHockey._limit(diff, speed * dt), dt);
  }
}

// ─── Световые мотоциклы ──────────────────────────────────────────────────

enum Heading { up, right, down, left }

extension on Heading {
  (int, int) get delta => switch (this) {
    Heading.up => (0, -1),
    Heading.right => (1, 0),
    Heading.down => (0, 1),
    Heading.left => (-1, 0),
  };

  Heading turned(bool clockwise) => Heading.values[(index + (clockwise ? 1 : 3)) % 4];
}

class Cycle {
  int x, y;
  Heading heading;
  bool alive = true;

  /// Поворот, который применится на следующем шаге (одно нажатие — один
  /// поворот, даже если тапнули между шагами дважды по-разному).
  Heading? _pending;

  Cycle(this.x, this.y, this.heading);
}

/// Мотоциклы едут сами и оставляют стену. Врезался в стену, чужой или
/// свой след — выбыл. Последний оставшийся берёт раунд.
class LightCycles {
  final int width;
  final int height;
  final int players;
  final int target;

  /// Владелец клетки (след) или -1.
  late List<List<int>> trail;
  late List<Cycle> cycles;
  late final List<int> scores = List.filled(players, 0);
  int roundWinner = -1;
  bool roundOver = false;

  LightCycles({this.width = 40, this.height = 64, this.players = 2, this.target = 3}) {
    newRound();
  }

  void newRound() {
    trail = List.generate(height, (_) => List.filled(width, -1));
    // Стартуют с середин сторон, носом к центру.
    final starts = [
      Cycle(width ~/ 2, 2, Heading.down),
      Cycle(width ~/ 2, height - 3, Heading.up),
      Cycle(2, height ~/ 2, Heading.right),
      Cycle(width - 3, height ~/ 2, Heading.left),
    ];
    cycles = starts.take(players).toList();
    for (var i = 0; i < players; i++) {
      trail[cycles[i].y][cycles[i].x] = i;
    }
    roundWinner = -1;
    roundOver = false;
  }

  void turn(int player, {required bool clockwise}) {
    final c = cycles[player];
    if (!c.alive || roundOver) return;
    c._pending = (c._pending ?? c.heading).turned(clockwise);
  }

  int get champion {
    for (var i = 0; i < players; i++) {
      if (scores[i] >= target) return i;
    }
    return -1;
  }

  /// Один шаг всех. Возвращает true, если раунд закончился.
  bool step() {
    if (roundOver) return true;
    final next = <int, (int, int)>{};
    for (var i = 0; i < players; i++) {
      final c = cycles[i];
      if (!c.alive) continue;
      if (c._pending != null) {
        // Разворот на 180° запрещён — это мгновенное самоубийство.
        if ((c._pending!.index - c.heading.index).abs() != 2) c.heading = c._pending!;
        c._pending = null;
      }
      final (dx, dy) = c.heading.delta;
      next[i] = (c.x + dx, c.y + dy);
    }

    // Лобовые: двое в одну клетку — выбывают оба.
    final crowd = <(int, int), int>{};
    for (final p in next.values) {
      crowd[p] = (crowd[p] ?? 0) + 1;
    }

    for (final e in next.entries) {
      final (x, y) = e.value;
      final c = cycles[e.key];
      final out = x < 0 || y < 0 || x >= width || y >= height;
      if (out || trail[y][x] != -1 || crowd[e.value]! > 1) {
        c.alive = false;
      }
    }
    for (final e in next.entries) {
      final c = cycles[e.key];
      if (!c.alive) continue;
      c.x = e.value.$1;
      c.y = e.value.$2;
      trail[c.y][c.x] = e.key;
    }

    final alive = [
      for (var i = 0; i < players; i++)
        if (cycles[i].alive) i,
    ];
    if (alive.length <= 1) {
      roundOver = true;
      roundWinner = alive.length == 1 ? alive.first : -1;
      if (roundWinner >= 0) scores[roundWinner]++;
    }
    return roundOver;
  }
}

// ─── Тап-гонка ───────────────────────────────────────────────────────────

/// Кто быстрее натапает [taps] нажатий, тот первым доехал.
class TapRace {
  final int players;
  final int taps;
  late final List<int> progress = List.filled(players, 0);
  int winner = -1;

  TapRace({this.players = 2, this.taps = 50});

  double share(int p) => progress[p] / taps;

  bool tap(int p) {
    if (winner >= 0) return false;
    progress[p]++;
    if (progress[p] >= taps) winner = p;
    return true;
  }
}

// ─── Морской бой ─────────────────────────────────────────────────────────

enum Shot { miss, hit, sunk, repeat }

class Ship {
  final List<(int, int)> cells;
  final Set<(int, int)> hits = {};

  Ship(this.cells);

  bool get sunk => hits.length == cells.length;
}

class Fleet {
  static const size = 10;

  /// Классический набор: 1×4, 2×3, 3×2, 4×1.
  static const lengths = [4, 3, 3, 2, 2, 2, 1, 1, 1, 1];

  final List<Ship> ships;

  /// Куда уже стреляли по этому флоту.
  final Set<(int, int)> shots = {};

  Fleet(this.ships);

  bool get defeated => ships.every((s) => s.sunk);

  Ship? shipAt(int x, int y) {
    for (final s in ships) {
      if (s.cells.contains((x, y))) return s;
    }
    return null;
  }

  /// Случайная расстановка по правилам: корабли не касаются даже углами.
  factory Fleet.random(math.Random rng) {
    while (true) {
      final taken = <(int, int)>{};
      final ships = <Ship>[];
      var ok = true;
      for (final len in lengths) {
        var placed = false;
        for (var attempt = 0; attempt < 200 && !placed; attempt++) {
          final horizontal = rng.nextBool();
          final x = rng.nextInt(horizontal ? size - len + 1 : size);
          final y = rng.nextInt(horizontal ? size : size - len + 1);
          final cells = [for (var i = 0; i < len; i++) horizontal ? (x + i, y) : (x, y + i)];
          if (cells.any((c) => _nearTaken(c, taken))) continue;
          taken.addAll(cells);
          ships.add(Ship(cells));
          placed = true;
        }
        if (!placed) {
          ok = false;
          break;
        }
      }
      if (ok) return Fleet(ships);
    }
  }

  static bool _nearTaken((int, int) c, Set<(int, int)> taken) {
    for (var dx = -1; dx <= 1; dx++) {
      for (var dy = -1; dy <= 1; dy++) {
        if (taken.contains((c.$1 + dx, c.$2 + dy))) return true;
      }
    }
    return false;
  }

  /// Выстрел. Потопленный корабль обводится промахами — туда стрелять
  /// бессмысленно, и все так делают на бумаге.
  Shot fire(int x, int y) {
    if (shots.contains((x, y))) return Shot.repeat;
    shots.add((x, y));
    final ship = shipAt(x, y);
    if (ship == null) return Shot.miss;
    ship.hits.add((x, y));
    if (!ship.sunk) return Shot.hit;
    for (final (cx, cy) in ship.cells) {
      for (var dx = -1; dx <= 1; dx++) {
        for (var dy = -1; dy <= 1; dy++) {
          final nx = cx + dx, ny = cy + dy;
          if (nx >= 0 && ny >= 0 && nx < size && ny < size) shots.add((nx, ny));
        }
      }
    }
    return Shot.sunk;
  }
}

class Battleship {
  final List<Fleet> fleets;
  int turn = 0;

  Battleship(math.Random rng) : fleets = [Fleet.random(rng), Fleet.random(rng)];

  /// Флот, по которому стреляет текущий игрок.
  Fleet get target => fleets[1 - turn];

  int get winner {
    if (fleets[1].defeated) return 0;
    if (fleets[0].defeated) return 1;
    return -1;
  }

  /// Попал — стреляешь ещё; промах — ход переходит.
  Shot fire(int x, int y) {
    final r = target.fire(x, y);
    if (r == Shot.miss) turn = 1 - turn;
    return r;
  }
}
