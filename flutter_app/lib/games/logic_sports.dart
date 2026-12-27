import 'dart:math' as math;
import 'dart:ui' show Offset, Rect;

/// Спортивные игры: дартс, боулинг, мини-гольф, пенальти. Без виджетов.

// ─── Дартс ───────────────────────────────────────────────────────────────

class Darts {
  /// Сектора по часовой стрелке, начиная с верхнего.
  static const sectors = [20, 1, 18, 4, 13, 6, 10, 15, 2, 17, 3, 19, 7, 16, 8, 11, 14, 9, 12, 5];

  /// Радиусы колец в долях радиуса внешнего края удвоения (как у настоящей
  /// мишени: 6,35 / 15,9 / 99 / 107 / 162 / 170 мм).
  static const bull = 6.35 / 170;
  static const outerBull = 15.9 / 170;
  static const tripleIn = 99 / 170;
  static const tripleOut = 107 / 170;
  static const doubleIn = 162 / 170;

  /// Очки за попадание в точку [p] (центр мишени — 0,0, край удвоения — 1).
  /// Ось y — вниз, как на экране.
  static ({int points, String label}) score(Offset p) {
    final r = p.distance;
    if (r > 1) return (points: 0, label: 'мимо');
    if (r <= bull) return (points: 50, label: 'яблочко');
    if (r <= outerBull) return (points: 25, label: '25');
    // Угол от вертикали вверх, по часовой; сектор 20 занимает ±9°.
    var deg = math.atan2(p.dx, -p.dy) * 180 / math.pi;
    if (deg < 0) deg += 360;
    final base = sectors[((deg + 9) ~/ 18) % 20];
    if (r >= tripleIn && r <= tripleOut) return (points: base * 3, label: 'T$base');
    if (r >= doubleIn) return (points: base * 2, label: 'D$base');
    return (points: base, label: '$base');
  }
}

enum DartsMode { x301, rounds }

/// Партия: каждый бросает по 3 дротика за ход.
///
/// «301»: очки вычитаются; перебор (ниже нуля) сгорает — счёт возвращается к
/// началу хода. Кто первым дошёл ровно до нуля — победил.
/// «На очки»: 5 ходов, у кого сумма больше.
class DartsMatch {
  final int players;
  final DartsMode mode;
  static const rounds = 5;

  late final List<int> totals = List.filled(players, mode == DartsMode.x301 ? 301 : 0);
  int turn = 0;
  int round = 1;
  final List<int> thisTurn = [];
  int _turnStart = 0;
  bool bust = false;
  int winner = -1;

  DartsMatch({this.players = 2, this.mode = DartsMode.x301}) {
    _turnStart = totals[0];
  }

  bool get isOver => winner >= 0 || (mode == DartsMode.rounds && round > rounds);

  /// Засчитать дротик. Возвращает true, если ход закончился.
  bool throwDart(int points) {
    if (isOver) return true;
    thisTurn.add(points);
    if (mode == DartsMode.x301) {
      final left = totals[turn] - points;
      if (left < 0) {
        bust = true;
        totals[turn] = _turnStart;
        return true;
      }
      totals[turn] = left;
      if (left == 0) {
        winner = turn;
        return true;
      }
    } else {
      totals[turn] += points;
    }
    return thisTurn.length >= 3;
  }

  void nextTurn() {
    thisTurn.clear();
    bust = false;
    if (winner >= 0) return;
    turn = (turn + 1) % players;
    if (turn == 0) round++;
    _turnStart = totals[turn];
    if (mode == DartsMode.rounds && round > rounds) {
      final best = totals.reduce(math.max);
      winner = totals.indexOf(best);
    }
  }
}

// ─── Боулинг: счёт ───────────────────────────────────────────────────────

/// Счёт по правилам: 10 фреймов, страйк — +2 следующих броска, спэр — +1,
/// в десятом фрейме до трёх бросков.
class BowlingCard {
  final List<int> rolls = [];

  /// Сбитые за каждый бросок → счёт по фреймам (null — ещё не известен).
  List<int?> get frameTotals {
    final out = <int?>[];
    var i = 0;
    var total = 0;
    for (var f = 0; f < 10; f++) {
      if (i >= rolls.length) {
        out.add(null);
        continue;
      }
      int? frame;
      if (rolls[i] == 10) {
        if (i + 2 < rolls.length) frame = 10 + rolls[i + 1] + rolls[i + 2];
        i += 1;
      } else if (i + 1 < rolls.length && rolls[i] + rolls[i + 1] == 10) {
        if (i + 2 < rolls.length) frame = 10 + rolls[i + 2];
        i += 2;
      } else if (i + 1 < rolls.length) {
        frame = rolls[i] + rolls[i + 1];
        i += 2;
      } else {
        i += 2;
      }
      if (frame == null) {
        out.add(null);
        // Дальше без бонуса не посчитать.
        while (out.length < 10) {
          out.add(null);
        }
        break;
      }
      total += frame;
      out.add(total);
    }
    return out;
  }

  int get total => frameTotals.whereType<int>().fold(0, math.max);

  /// Текущий фрейм (0..9) и бросок в нём (0..2).
  (int, int) get position {
    var i = 0;
    for (var f = 0; f < 9; f++) {
      if (i >= rolls.length) return (f, 0);
      if (rolls[i] == 10) {
        i += 1;
      } else {
        if (i + 1 >= rolls.length) return (f, 1);
        i += 2;
      }
    }
    return (9, rolls.length - i);
  }

  bool get isComplete {
    final (frame, roll) = position;
    if (frame < 9) return false;
    final tenth = rolls.sublist(rolls.length - roll);
    if (roll < 2) return false;
    if (roll == 2) return tenth[0] + tenth[1] < 10; // без страйка и спэра — 2 броска
    return true; // три броска
  }

  /// Нужно ли перед следующим броском поставить все кегли заново.
  bool get freshRack {
    final (frame, roll) = position;
    if (roll == 0) return true;
    if (frame < 9) return false;
    final tenth = rolls.sublist(rolls.length - roll);
    if (roll == 1) return tenth[0] == 10;
    return tenth[0] == 10 ? tenth[1] == 10 : tenth[0] + tenth[1] == 10;
  }

  void add(int pins) => rolls.add(pins);
}

// ─── Боулинг: дорожка ────────────────────────────────────────────────────

class Pin {
  Offset pos;
  Offset vel = Offset.zero;
  bool down = false;
  final Offset home;
  double fall = 0, angle = 0, angularVelocity = 0;

  Pin(this.home) : pos = home;

  void topple(Offset impulse) {
    if (!down) {
      down = true;
      angle = impulse.direction + math.pi / 2;
      angularVelocity = impulse.dx.clamp(-4.0, 4.0) * 2;
    }
  }
}

/// Кривая свайпа с произвольным числом точек в координатах дорожки.
class BowlingShot {
  final double x, spin;
  final Offset velocity;
  const BowlingShot(this.x, this.velocity, this.spin);

  static BowlingShot? fromPath(List<Offset> samples) {
    if (samples.length < 2) return null;
    final a = samples.first, d = samples.last - a;
    if (!d.isFinite || d.dy > -.25) return null;
    // Перпендикулярное отклонение на середине жеста, а не индекс
    // события. На прямой нет подкрутки даже при неравномерной скорости.
    double bend = 0;
    for (int i = 1; i < samples.length; i++) {
      final b = samples[i] - a;
      if (b.dy > d.dy * .5) continue;
      final prev = samples[i - 1] - a;
      final offset = Offset.lerp(prev, b, (d.dy * .5 - prev.dy) / (b.dy - prev.dy))!;
      bend = d.dx * .5 - offset.dx;
      break;
    }
    final speed = (2.45 - d.dy * 1.32).clamp(2.6, 6.5);
    final slope = (d.dx / -d.dy).clamp(-.55, .55);
    return BowlingShot(
      a.dx.clamp(BowlingLane.ballR, 1 - BowlingLane.ballR),
      Offset(slope, -1) * (speed / math.sqrt(1 + slope * slope)),
      (bend * 2.2).clamp(-.66, .66),
    );
  }

  void launch(BowlingLane lane) => lane.launch(aimX: x, velocity: velocity, spin: spin);
}

/// Дорожка сверху: шар катится снизу вверх. Ширина 1, длина [length].
class BowlingLane {
  static const length = 6.0;
  static const ballR = 0.085;
  static const pinR = 0.045;

  late List<Pin> pins;
  Offset ball = const Offset(0.5, length - 0.3);
  Offset ballVel = Offset.zero;

  /// Подкрутка: поперечное ускорение, пока шар катится.
  double spin = 0;
  bool rolling = false;
  double _time = 0;

  BowlingLane() {
    pins = _rack();
  }

  /// Треугольник из 10 кеглей, первая — ближе всех к игроку.
  static List<Pin> _rack() {
    const gap = 0.16;
    const headY = 0.95;
    return [
      for (var row = 0; row < 4; row++)
        for (var k = 0; k <= row; k++) Pin(Offset(0.5 + (k - row / 2) * gap, headY - row * gap * 0.87)),
    ];
  }

  static const _h = 1 / 360;
  double _carry = 0;
  int _gutter = 0;
  bool get inGutter => _gutter != 0;

  void _ready() {
    _gutter = 0;
    ball = const Offset(.5, length - .3);
    ballVel = Offset.zero;
    rolling = false;
    spin = 0;
  }

  void resetRack() {
    pins = _rack();
    _ready();
  }

  void clearFallen() {
    pins = pins.where((p) => !p.down).map((p) => Pin(p.home)).toList();
    _ready();
  }

  int get standing => pins.where((p) => !p.down).length;

  void launch({required double aimX, required Offset velocity, double spin = 0}) {
    if (rolling || !aimX.isFinite || !velocity.isFinite || !spin.isFinite) return;
    ball = Offset(aimX.clamp(ballR, 1 - ballR), length - 0.3);
    ballVel = velocity.distance > 9 ? velocity * (9 / velocity.distance) : velocity;
    this.spin = spin;
    rolling = true;
    _gutter = 0;
    _time = _carry = 0;
  }

  /// Фиксированный шаг исключает зависимость результата от кадров в секунду.
  bool step(double dt) {
    if (!rolling) return true;
    if (!dt.isFinite || dt <= 0) return false;
    _carry += dt;
    while (_carry + 1e-12 >= _h) {
      _carry -= _h;
      _time += _h;
      _sub(_h);
      if (_time > 5 ||
          ((ballVel.distanceSquared < .0004 || ball.dy < -.5) &&
              !pins.any((p) => p.vel.distanceSquared > .001 || (p.down && p.fall < 1)))) {
        rolling = false;
        return true;
      }
    }
    return false;
  }

  void _sub(double dt) {
    if (ball.dy > -.5) {
      if (!inGutter) {
        // На сухой части дорожки сцепление сильнее и подкрутка заметнее.
        final grip = ((length - ball.dy) / length).clamp(0.0, 1.0);
        if (ball.dy > 1.2) ballVel += Offset(spin * (.25 + 2 * grip * grip) * dt, 0);
        ballVel *= 1 - .058 * dt;
      }
      ball += ballVel * dt;
      if (ball.dx < ballR * .5 || ball.dx > 1 - ballR * .5) {
        _gutter = ball.dx < .5 ? -1 : 1;
        ballVel = Offset(0, ballVel.dy);
        final edge = _gutter < 0 ? -.055 : 1.055;
        ball = Offset(ball.dx + (edge - ball.dx) * dt * 30, ball.dy);
      }
    }
    for (final p in pins) {
      if (!p.down) continue;
      p.pos += p.vel * dt;
      p.vel *= 1 - 3.2 * dt;
      p.fall = math.min(1.0, p.fall + dt * 7);
      p.angle += p.angularVelocity * dt;
      p.angularVelocity *= 1 - 3 * dt;
      // Низкий бортик позади желобов возвращает только часть энергии.
      if (p.pos.dx < -.08 && p.vel.dx < 0 || p.pos.dx > 1.08 && p.vel.dx > 0) {
        p.vel = Offset(-p.vel.dx * .38, p.vel.dy * .83);
      }
      if (p.pos.dy < .05 && p.vel.dy < 0) p.vel = Offset(p.vel.dx * .75, -p.vel.dy * .24);
    }
    // Удар по нормали. Коэффициент восстановления меньше единицы,
    // масса шара около пяти масс кегли.
    if (!inGutter && ball.dy > -.2) {
      for (final p in pins) {
        final d = p.pos - ball;
        final contact = ballR + pinR;
        if (d.distanceSquared >= contact * contact) continue;
        final n = d.distance < 1e-8 ? const Offset(0, -1) : d / d.distance;
        final rel = ballVel - p.vel;
        final vn = rel.dx * n.dx + rel.dy * n.dy;
        if (vn <= .04) continue;
        final j = vn * (p.down ? 1.38 : 1.77) / 1.2;
        ballVel -= n * (j * .2);
        p.vel += n * j;
        p.pos = ball + n * contact;
        p.topple(p.vel);
      }
    }
    // Каждую пару проверяем один раз. При падении площадь контакта
    // кегли увеличивается. Нужен минимальный импульс для опрокидывания.
    for (int i = 0; i < pins.length; i++) {
      final a = pins[i];
      for (int k = i + 1; k < pins.length; k++) {
        final b = pins[k];
        if (!a.down && !b.down) continue;
        final d = b.pos - a.pos;
        final contact = pinR * (2 + .32 * (a.fall + b.fall));
        if (d.distanceSquared >= contact * contact) continue;
        final n = d.distance < 1e-8 ? const Offset(1, 0) : d / d.distance;
        final rel = a.vel - b.vel;
        final vn = rel.dx * n.dx + rel.dy * n.dy;
        if (vn <= 0) continue;
        final j = n * (.84 * vn);
        if (vn > .19) {
          a.topple(j * -1);
          b.topple(j);
        }
        if (a.down) a.vel -= j;
        if (b.down) b.vel += j;
        final depth = contact - d.distance;
        if (a.down) a.pos -= n * (b.down ? depth * .5 : depth);
        if (b.down) b.pos += n * (a.down ? depth * .5 : depth);
      }
    }
  }
}

// ─── Мини-гольф ──────────────────────────────────────────────────────────

class GolfHole {
  final String name;
  final double length;
  final Offset start;
  final Offset cup;

  /// Стены-препятствия (прямоугольники) и песок, где мяч вязнет.
  final List<Rect> walls;
  final List<Rect> sand;
  final int par;

  const GolfHole({
    required this.name,
    required this.start,
    required this.cup,
    this.length = 1.6,
    this.walls = const [],
    this.sand = const [],
    this.par = 3,
  });

  static const all = <GolfHole>[
    GolfHole(name: 'Прямая', start: Offset(0.5, 1.4), cup: Offset(0.5, 0.25), par: 2),
    GolfHole(
      name: 'Стенка',
      start: Offset(0.5, 1.4),
      cup: Offset(0.5, 0.25),
      walls: [Rect.fromLTWH(0.18, 0.75, 0.64, 0.06)],
    ),
    GolfHole(
      name: 'Зигзаг',
      start: Offset(0.2, 1.4),
      cup: Offset(0.8, 0.22),
      walls: [Rect.fromLTWH(0.0, 1.0, 0.65, 0.06), Rect.fromLTWH(0.35, 0.55, 0.65, 0.06)],
      par: 4,
    ),
    GolfHole(
      name: 'Песочница',
      start: Offset(0.5, 1.4),
      cup: Offset(0.5, 0.3),
      sand: [Rect.fromLTWH(0.15, 0.55, 0.7, 0.3)],
    ),
    GolfHole(
      name: 'Ворота',
      start: Offset(0.15, 1.4),
      cup: Offset(0.85, 0.25),
      walls: [
        Rect.fromLTWH(0.0, 0.8, 0.4, 0.06),
        Rect.fromLTWH(0.6, 0.8, 0.4, 0.06),
        Rect.fromLTWH(0.46, 0.35, 0.08, 0.3),
      ],
      sand: [Rect.fromLTWH(0.6, 0.1, 0.4, 0.12)],
      par: 4,
    ),
    GolfHole(
      name: 'Лабиринт',
      start: Offset(0.15, 1.45),
      cup: Offset(0.15, 0.2),
      walls: [
        Rect.fromLTWH(0.0, 1.15, 0.75, 0.05),
        Rect.fromLTWH(0.25, 0.85, 0.75, 0.05),
        Rect.fromLTWH(0.0, 0.55, 0.75, 0.05),
      ],
      par: 5,
    ),
  ];
}

class GolfBall {
  static const r = 0.025;
  static const cupR = 0.045;
  static const maxSpeed = 2.4;

  final GolfHole hole;
  Offset pos;
  Offset vel = Offset.zero;
  bool sunk = false;

  GolfBall(this.hole) : pos = hole.start;

  static const _h = 1 / 240;
  double _carry = 0;
  bool get moving => vel.distanceSquared > 1e-6;

  void hit(Offset v) {
    if (sunk || !v.isFinite) return;
    _carry = 0;
    final speed = v.distance;
    vel = speed > maxSpeed ? v * (maxSpeed / speed) : v;
  }

  bool step(double dt) {
    if (sunk || !moving) return true;
    if (dt <= 0 || !dt.isFinite) return false;
    _carry += dt;
    while (_carry + 1e-12 >= _h) {
      _carry -= _h;
      _sub(_h);
      if (sunk || !moving) {
        vel = Offset.zero;
        return true;
      }
    }
    return false;
  }

  /// Прогноз проходит через те же столкновения и участки песка, что и удар.
  List<Offset> preview(Offset velocity) {
    final probe = GolfBall(hole)..pos = pos;
    probe.hit(velocity);
    final path = <Offset>[];
    for (int i = 0; i < 26; i++) {
      final done = probe.step(1 / 35);
      path.add(probe.pos);
      if (done) break;
    }
    return path;
  }

  void _bounce(Offset n, double penetration) {
    pos += n * penetration;
    final dot = vel.dx * n.dx + vel.dy * n.dy;
    if (dot < 0) vel = (vel - n * (1.81 * dot)) * .985;
  }

  void _sub(double dt) {
    final sand = hole.sand.any((s) => s.contains(pos));
    // Сопротивление качению останавливает мяч за конечное время.
    final v = vel.distance;
    final next = math.max(0.0, v - (sand ? 1.48 + 2.55 * v : .41 + .49 * v) * dt);
    pos += vel * (dt * (1 + next / v) * .5);
    vel *= next / v;
    if (pos.dx < r) _bounce(const Offset(1, 0), r - pos.dx);
    if (pos.dx > 1 - r) _bounce(const Offset(-1, 0), pos.dx - 1 + r);
    if (pos.dy < r) _bounce(const Offset(0, 1), r - pos.dy);
    if (pos.dy > hole.length - r) _bounce(const Offset(0, -1), pos.dy - hole.length + r);
    for (final wall in hole.walls) {
      // Ближайшая точка прямоугольника даёт плавную нормаль на углах.
      final contact = Offset(pos.dx.clamp(wall.left, wall.right), pos.dy.clamp(wall.top, wall.bottom));
      final d = pos - contact;
      if (d.distanceSquared >= r * r) continue;
      if (d.distanceSquared > 1e-15) {
        _bounce(d / d.distance, r - d.distance);
      } else {
        final faces = [
          (pos.dx - wall.left, const Offset(-1, 0)),
          (wall.right - pos.dx, const Offset(1, 0)),
          (pos.dy - wall.top, const Offset(0, -1)),
          (wall.bottom - pos.dy, const Offset(0, 1)),
        ];
        final nearest = faces.reduce((a, b) => a.$1 < b.$1 ? a : b);
        _bounce(nearest.$2, r + nearest.$1);
      }
    }
    final delta = hole.cup - pos;
    final gap = delta.distance;
    if (gap < cupR) {
      // Касательный удар о край при большой скорости не засчитывается.
      final capture = 1.1 * math.sqrt(1 - gap * gap / (cupR * cupR));
      if (vel.distance < capture) {
        pos = hole.cup;
        vel = Offset.zero;
        sunk = true;
      } else {
        vel += delta * (dt * 48);
      }
    }
  }
}

/// Партия: лунки по очереди, на каждой все игроки бьют до попадания
/// (не больше [maxStrokes] — дальше ставится максимум).
class GolfMatch {
  static const maxStrokes = 8;
  final int players;
  final List<GolfHole> holes;
  late final List<List<int>> strokes = List.generate(players, (_) => []);
  int hole = 0;
  int turn = 0;

  GolfMatch({this.players = 2, this.holes = GolfHole.all});

  bool get isOver => hole >= holes.length;

  int total(int p) => strokes[p].fold(0, (a, b) => a + b);

  /// Игрок закончил лунку за [n] ударов.
  void finish(int n) {
    strokes[turn].add(math.min(n, maxStrokes));
    turn++;
    if (turn >= players) {
      turn = 0;
      hole++;
    }
  }

  List<int> get leaders {
    final best = [for (var p = 0; p < players; p++) total(p)].reduce(math.min);
    return [
      for (var p = 0; p < players; p++)
        if (total(p) == best) p,
    ];
  }
}

// ─── Пенальти ────────────────────────────────────────────────────────────

/// Ворота делятся на 6 зон: 3 по ширине × 2 по высоте.
/// Вратарь выбирает зону заранее, бьющий — точку удара.
class Penalty {
  /// Куда ударили: x от -1 до 1 (края ворот), y от 0 (низ) до 1 (перекладина).
  /// За пределами — мимо.
  static int zoneOf(double x, double y) {
    final col = x < -1 / 3 ? 0 : (x > 1 / 3 ? 2 : 1);
    final row = y < 0.5 ? 1 : 0; // 0 — верх, 1 — низ
    return row * 3 + col;
  }

  static ({bool goal, String label}) resolve({
    required double x,
    required double y,
    required int keeperZone,
  }) {
    if (x.abs() > 1 || y > 1 || y < 0) return (goal: false, label: 'Мимо!');
    if (zoneOf(x, y) == keeperZone) return (goal: false, label: 'Вратарь взял!');
    return (goal: true, label: 'ГОЛ!');
  }
}

class PenaltyShootout {
  static const kicks = 5;
  final List<List<bool>> results = [[], []];

  /// Бьёт игрок [shooter], вратарь — другой.
  int get shooter => results[0].length > results[1].length ? 1 : 0;

  int goals(int p) => results[p].where((g) => g).length;

  void record(bool goal) => results[shooter].add(goal);

  /// Победитель или -1. После 5 ударов при равенстве — по удару до первой
  /// разницы (пара ударов).
  int get winner {
    final a = results[0], b = results[1];
    final left0 = math.max(0, kicks - a.length), left1 = math.max(0, kicks - b.length);
    final g0 = goals(0), g1 = goals(1);
    if (a.length <= kicks && b.length <= kicks) {
      if (g0 > g1 + left1) return 0;
      if (g1 > g0 + left0) return 1;
      if (a.length < kicks || b.length < kicks) return -1;
    }
    if (a.length == b.length && g0 != g1) return g0 > g1 ? 0 : 1;
    return -1;
  }
}
