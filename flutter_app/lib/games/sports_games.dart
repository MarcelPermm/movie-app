import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../theme.dart';
import 'games_common.dart';
import 'logic_sports.dart';

part 'sports_art.dart';

/// Игровые часы спят во время ожидания игрока. После выхода из фона
/// не проигрываем накопленный за минуты шаг за один кадр.
mixin _RollClock<T extends StatefulWidget> on State<T>, SingleTickerProviderStateMixin<T> {
  late final Ticker _timer = createTicker(_onFrame);
  Duration _last = Duration.zero;
  Timer? delay;
  bool advance(double dt);
  void run() {
    _last = Duration.zero;
    _timer.start();
  }

  void _onFrame(Duration now) {
    final dt = (now - _last).inMicroseconds / 1e6;
    _last = now;
    if (dt <= 0) return;
    if (advance(math.min(.15, dt))) _timer.stop();
    setState(() {});
  }

  void halt() {
    _timer.stop();
    delay?.cancel();
  }

  @override
  void dispose() {
    delay?.cancel();
    _timer.dispose();
    super.dispose();
  }
}

// ═════════════════════════════════════════════════════════════════════════
//  Дартс
// ═════════════════════════════════════════════════════════════════════════

class DartsScreen extends StatefulWidget {
  final int players;
  final DartsMode mode;

  const DartsScreen({super.key, required this.players, required this.mode});

  @override
  State<DartsScreen> createState() => _DartsScreenState();
}

class _DartsScreenState extends State<DartsScreen> with SingleTickerProviderStateMixin {
  late var _match = DartsMatch(players: widget.players, mode: widget.mode);
  late final Ticker _ticker;
  int? _pointer;
  bool _touch = false;
  double _t = 0;
  Offset? _finger, _hover, _flying;
  Timer? _delay;
  final List<(Offset, String)> _darts = [];
  bool _turnDone = false;
  double _radius = 1;
  Offset _center = Offset.zero;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((d) {
      setState(() => _t = d.inMicroseconds / 1e6);
      if (_flying != null && _t >= .2) _impact();
    });
  }

  @override
  void dispose() {
    _delay?.cancel();
    _ticker.dispose();
    super.dispose();
  }

  void _restart() => setState(() {
    _ticker.stop();
    _delay?.cancel();
    _match = DartsMatch(players: widget.players, mode: widget.mode);
    _darts.clear();
    _turnDone = false;
    _pointer = null;
    _finger = _flying = _hover = null;
  });

  // В первые доли секунды прицел стабилизируется, затем рука устаёт.
  // Точка попадания в точности совпадает с последним видимым прицелом.
  Offset get _aim {
    final sway = .013 + .054 * math.exp(-_t * 4) + .035 * (_t - 1).clamp(0.0, 1.0);
    final move =
        Offset(math.sin(_t * 4.6) + .42 * math.sin(_t * 9), math.cos(_t * 3.7) + .55 * math.sin(_t * 7)) *
        sway;
    final shift = _touch ? math.min(.22, 34 / _radius) : 0.0;
    return _finger! - Offset(0, shift) + move;
  }

  Offset _toBoard(Offset local) => (local - _center) / _radius;

  void _release() {
    if (_finger == null || _turnDone || _match.isOver) return;
    _pointer = null;
    _ticker.stop();
    setState(() {
      _flying = _aim;
      _finger = _hover = null;
      _t = 0;
    });
    if (MediaQuery.disableAnimationsOf(context)) {
      _impact();
    } else {
      _ticker.start();
    }
  }

  void _impact() {
    _ticker.stop();
    final hit = _flying!;
    final s = Darts.score(hit);
    HapticFeedback.mediumImpact();
    setState(() {
      _turnDone = _match.throwDart(s.points);
      _darts.add((hit, s.label));
      _flying = null;
    });
    if (_match.winner >= 0) {
      final w = _match.winner;
      _delay = Timer(const Duration(milliseconds: 700), () {
        if (!mounted) return;
        showResult(
          context,
          title: widget.players == 1 ? 'Готово!' : 'Победил ${playerNames[w]}!',
          subtitle: _summary(),
          color: playerColors[w],
          onAgain: _restart,
        );
      });
    }
  }

  void _next() {
    setState(() {
      _match.nextTurn();
      _darts.clear();
      _turnDone = false;
    });
    if (_match.isOver && _match.winner >= 0) {
      final w = _match.winner;
      showResult(
        context,
        title: widget.players == 1 ? 'Итог: ${_match.totals[0]}' : 'Победил ${playerNames[w]}!',
        subtitle: _summary(),
        color: playerColors[w],
        onAgain: _restart,
      );
    }
  }

  String _summary() =>
      [for (var p = 0; p < widget.players; p++) '${playerNames[p]}: ${_match.totals[p]}'].join(' · ');

  @override
  Widget build(BuildContext context) {
    final m = _match;
    final turnSum = m.thisTurn.fold(0, (a, b) => a + b);
    final status = m.bust
        ? 'Перебор! Ход сгорел'
        : _turnDone
        ? 'За ход — $turnSum'
        : 'Дротик ${m.thisTurn.length + 1} из 3 · зажми и отпусти';
    return GameScaffold(
      title: widget.mode == DartsMode.x301 ? 'Дартс · 301' : 'Дартс · на очки',
      onRestart: _restart,
      body: Column(
        children: [
          ScoreRow(scores: m.totals, active: m.turn),
          if (widget.mode == DartsMode.rounds)
            Text(
              'Раунд ${math.min(m.round, DartsMatch.rounds)} из ${DartsMatch.rounds}',
              style: TextStyle(color: AppColors.textDim, fontSize: 12.5),
            ),
          TurnBanner(player: m.turn, text: '${playerNames[m.turn]} · $status'),
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) {
                final size = box.biggest;
                _radius = math.max(1, size.shortestSide * .393);
                _center = size.center(Offset.zero);
                return MouseRegion(
                  cursor: SystemMouseCursors.precise,
                  onExit: (_) {
                    if (_hover != null) setState(() => _hover = null);
                  },
                  child: Listener(
                    behavior: HitTestBehavior.opaque,
                    onPointerHover: (e) {
                      if (_pointer == null && !_turnDone && !m.isOver && _flying == null) {
                        setState(() => _hover = _toBoard(e.localPosition));
                      }
                    },
                    onPointerDown: (e) {
                      if (_turnDone || m.isOver || _pointer != null || _flying != null) return;
                      _pointer = e.pointer;
                      _touch = e.kind == PointerDeviceKind.touch;
                      _t = 0;
                      setState(() => _finger = _toBoard(e.localPosition));
                      _ticker.start();
                    },
                    onPointerMove: (e) {
                      if (_pointer == e.pointer) _finger = _toBoard(e.localPosition);
                    },
                    onPointerUp: (e) {
                      if (_pointer == e.pointer) _release();
                    },
                    onPointerCancel: (e) {
                      if (_pointer != e.pointer) return;
                      _ticker.stop();
                      _pointer = null;
                      setState(() => _finger = null);
                    },
                    child: CustomPaint(
                      foregroundPainter: _DartsLayer(
                        _center,
                        _radius,
                        _finger == null ? _hover : _aim,
                        _darts,
                        _flying,
                        (_t / .2).clamp(0.0, 1.0),
                        playerColors[m.turn],
                      ),
                      willChange: true,
                      child: RepaintBoundary(
                        child: CustomPaint(
                          size: size,
                          painter: _BoardPainter(_center, _radius),
                          isComplex: true,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: SizedBox(
              width: double.infinity,
              height: 52,
              child: _turnDone && !m.isOver
                  ? FilledButton(
                      onPressed: _next,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.gold,
                        foregroundColor: AppColors.bg,
                      ),
                      child: Text(
                        widget.players == 1
                            ? 'Следующий ход'
                            : 'Передать: ${playerNames[(m.turn + 1) % widget.players]}',
                      ),
                    )
                  : Center(
                      child: Text(
                        _darts.isEmpty
                            ? 'Дождись, пока прицел успокоится'
                            : _darts.map((d) => d.$2).join('  ·  '),
                        style: TextStyle(color: AppColors.text, fontSize: 16, fontWeight: FontWeight.w700),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

// Боулинг

class BowlingScreen extends StatefulWidget {
  final int players;

  const BowlingScreen({super.key, required this.players});

  @override
  State<BowlingScreen> createState() => _BowlingScreenState();
}

class _BowlingScreenState extends State<BowlingScreen>
    with SingleTickerProviderStateMixin, _RollClock<BowlingScreen> {
  late List<BowlingCard> _cards = List.generate(widget.players, (_) => BowlingCard());
  var _lane = BowlingLane();
  int _turn = 0, _standingBefore = 10;
  String? _flash;
  final _swipe = <Offset>[];
  int? _pointer;
  BowlingShot? _aim;

  void _restart() => setState(() {
    halt();
    _swipe.clear();
    _pointer = null;
    _aim = null;
    _cards = List.generate(widget.players, (_) => BowlingCard());
    _lane = BowlingLane();
    _turn = 0;
    _standingBefore = 10;
    _flash = null;
  });

  @override
  bool advance(double dt) {
    final pins = _lane.standing;
    final done = _lane.step(dt);
    if (pins != _lane.standing) HapticFeedback.lightImpact();
    if (done) _afterRoll();
    return done;
  }

  void _afterRoll() {
    final card = _cards[_turn];
    final (frameBefore, _) = card.position;
    final knocked = _standingBefore - _lane.standing;
    card.add(knocked);
    HapticFeedback.mediumImpact();
    final (frameAfter, rollAfter) = card.position;
    _flash = knocked == 10 && _standingBefore == 10
        ? 'СТРАЙК!'
        : _lane.standing == 0
        ? 'Спэр!'
        : knocked == 0
        ? 'Мимо'
        : 'Сбито: $knocked';

    final frameDone = card.isComplete || frameAfter != frameBefore || (frameAfter == 9 && rollAfter == 0);
    delay = Timer(const Duration(milliseconds: 900), () {
      if (!mounted) return;
      setState(() {
        _flash = null;
        if (frameDone) {
          _turn = (_turn + 1) % widget.players;
          _lane.resetRack();
        } else if (card.freshRack) {
          _lane.resetRack();
        } else {
          _lane.clearFallen();
        }
        _standingBefore = _lane.standing;
      });
      if (_cards.every((c) => c.isComplete)) {
        final totals = [for (final c in _cards) c.total];
        final best = totals.reduce(math.max);
        final w = totals.indexOf(best);
        final tie = totals.where((v) => v == best).length > 1;
        showResult(
          context,
          title: widget.players == 1
              ? 'Итог · $best'
              : tie
              ? 'Ничья'
              : 'Победил ${playerNames[w]}!',
          subtitle: [for (int p = 0; p < widget.players; p++) '${playerNames[p]} · ${totals[p]}'].join('  '),
          color: tie ? null : playerColors[w],
          onAgain: _restart,
        );
      }
    });
  }

  void _drag(Offset p) {
    _swipe.add(p);
    _aim = BowlingShot.fromPath(_swipe);
    setState(() {});
  }

  void _release() {
    final shot = _aim;
    _pointer = null;
    _aim = null;
    _swipe.clear();
    if (shot != null) {
      shot.launch(_lane);
      run();
      HapticFeedback.lightImpact();
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final (frame, roll) = _cards[_turn].position;
    final aim = _aim;
    final status =
        _flash ??
        (aim != null
            ? 'Сила ${(aim.velocity.distance / 6.5 * 100).round()}% · ${aim.spin.abs() < .04
                  ? 'прямой бросок'
                  : aim.spin > 0
                  ? 'подкрутка вправо'
                  : 'подкрутка влево'}'
            : _lane.rolling
            ? 'Сбито ${_standingBefore - _lane.standing} из $_standingBefore'
            : 'Фрейм ${frame + 1} · бросок ${roll + 1} · потяни вверх');
    return GameScaffold(
      title: 'Боулинг',
      onRestart: _restart,
      body: Column(
        children: [
          _ScoreSheet(cards: _cards, turn: _turn),
          TurnBanner(player: _turn, text: status),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Center(
                child: AspectRatio(
                  aspectRatio: .69,
                  child: LayoutBuilder(
                    builder: (context, box) {
                      final size = box.biggest;
                      final lane = _Projection(size);
                      Offset toLane(Offset p) => Offset(
                        .5 + (p.dx - size.width / 2) / lane.widthAt(5.7),
                        p.dy / size.height * BowlingLane.length,
                      );
                      return ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: Listener(
                          behavior: HitTestBehavior.opaque,
                          onPointerDown: (e) {
                            if (_pointer != null ||
                                _lane.rolling ||
                                _flash != null ||
                                _cards.every((c) => c.isComplete)) {
                              return;
                            }
                            _pointer = e.pointer;
                            _drag(toLane(e.localPosition));
                          },
                          onPointerMove: (e) {
                            if (e.pointer == _pointer) _drag(toLane(e.localPosition));
                          },
                          onPointerUp: (e) {
                            if (e.pointer != _pointer) return;
                            _drag(toLane(e.localPosition));
                            _release();
                          },
                          onPointerCancel: (e) {
                            if (e.pointer != _pointer) return;
                            _aim = null;
                            _release();
                          },
                          child: CustomPaint(
                            size: size,
                            painter: _LaneSurface(),
                            foregroundPainter: _LanePainter(
                              _lane,
                              aim,
                              _swipe.firstOrNull?.dx,
                              playerColors[_turn],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ScoreSheet extends StatelessWidget {
  final List<BowlingCard> cards;
  final int turn;

  const _ScoreSheet({required this.cards, required this.turn});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
      child: Column(
        children: [
          for (var p = 0; p < cards.length; p++)
            Container(
              margin: const EdgeInsets.only(bottom: 3),
              decoration: BoxDecoration(
                color: playerColors[p].withValues(alpha: p == turn ? 0.22 : 0.08),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(
                children: [
                  Container(width: 6, height: 26, color: playerColors[p]),
                  for (final t in cards[p].frameTotals)
                    Expanded(
                      child: Text(
                        t == null ? '·' : '$t',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppColors.text, fontSize: 11.5),
                      ),
                    ),
                  SizedBox(
                    width: 40,
                    child: Text(
                      '${cards[p].total}',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.text, fontWeight: FontWeight.w900),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

// Мини-гольф

class MiniGolfScreen extends StatefulWidget {
  final int players;

  const MiniGolfScreen({super.key, required this.players});

  @override
  State<MiniGolfScreen> createState() => _MiniGolfScreenState();
}

class _MiniGolfScreenState extends State<MiniGolfScreen>
    with SingleTickerProviderStateMixin, _RollClock<MiniGolfScreen> {
  late var _match = GolfMatch(players: widget.players);
  late GolfBall _ball = GolfBall(_match.holes[0]);
  int _strokes = 0;
  Offset? _anchor, _pull;
  int? _pointer;
  bool _waiting = false;
  final _trail = <Offset>[];

  void _restart() => setState(() {
    halt();
    _trail.clear();
    _match = GolfMatch(players: widget.players);
    _ball = GolfBall(_match.holes[0]);
    _strokes = 0;
    _waiting = false;
    _anchor = _pull = null;
    _pointer = null;
  });

  @override
  bool advance(double dt) {
    _trail.add(_ball.pos);
    if (_trail.length > 9) _trail.removeAt(0);
    final stopped = _ball.step(dt);
    if (stopped) {
      _stopped();
      _trail.clear();
    }
    return stopped;
  }

  void _release() {
    final pull = _pull;
    _pointer = null;
    _anchor = _pull = null;
    if (pull != null && pull.distance >= .06) {
      _strokes++;
      _ball.hit(pull);
      HapticFeedback.lightImpact();
      run();
    }
    setState(() {});
  }

  void _stopped() {
    if (!_ball.sunk && _strokes < GolfMatch.maxStrokes) return;
    HapticFeedback.mediumImpact();
    _waiting = true;
    final strokes = _strokes;
    delay = Timer(const Duration(milliseconds: 900), () {
      if (!mounted) return;
      setState(() {
        _match.finish(strokes);
        _strokes = 0;
        _waiting = false;
        if (!_match.isOver) _ball = GolfBall(_match.holes[_match.hole]);
      });
      if (_match.isOver) {
        final leaders = _match.leaders;
        showResult(
          context,
          title: widget.players == 1
              ? 'Ударов: ${_match.total(0)}'
              : leaders.length == 1
              ? 'Победил ${playerNames[leaders.first]}!'
              : 'Ничья',
          subtitle: [
            for (var p = 0; p < widget.players; p++) '${playerNames[p]}: ${_match.total(p)}',
          ].join(' · '),
          color: leaders.length == 1 ? playerColors[leaders.first] : null,
          onAgain: _restart,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final hole = _ball.hole;
    final count = math.min(_match.hole + 1, _match.holes.length);
    final hint = _ball.sunk
        ? (_strokes == 1 ? 'С первого удара!' : 'В лунке · ударов $_strokes')
        : _waiting
        ? 'Лимит ударов'
        : '$count/${_match.holes.length}  ${hole.name}  ·  пар ${hole.par}  ·  удар ${_strokes + (_ball.moving ? 0 : 1)}';
    final power = ((_pull?.distance ?? 0) / GolfBall.maxSpeed).clamp(0.0, 1.0);
    return GameScaffold(
      title: 'Мини-гольф',
      onRestart: _restart,
      body: Column(
        children: [
          ScoreRow(
            scores: [for (int p = 0; p < widget.players; p++) _match.total(p)],
            active: _match.isOver ? -1 : _match.turn,
          ),
          TurnBanner(player: _match.isOver ? -1 : _match.turn, text: hint),
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) {
                final scale = math.max(1.0, math.min(box.maxWidth - 32, (box.maxHeight - 32) / hole.length));
                final origin = box.biggest.center(Offset.zero) - Offset(scale, scale * hole.length) / 2;
                void adjust(PointerEvent e) {
                  if (e.pointer != _pointer) return;
                  setState(() => _pull = (_anchor! - e.localPosition) * (6.45 / scale));
                }

                return Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (e) {
                    if (_pointer != null || _ball.moving || _waiting || _ball.sunk || _match.isOver) return;
                    _pointer = e.pointer;
                    _anchor = e.localPosition;
                    adjust(e);
                  },
                  onPointerMove: adjust,
                  onPointerUp: (e) {
                    if (e.pointer != _pointer) return;
                    adjust(e);
                    _release();
                  },
                  onPointerCancel: (e) {
                    if (e.pointer != _pointer) return;
                    _pull = null;
                    _release();
                  },
                  child: CustomPaint(
                    size: box.biggest,
                    painter: _CoursePainter(hole, origin, scale),
                    foregroundPainter: _GolfLayer(_ball, origin, scale, _pull, _trail),
                  ),
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 2, bottom: 12, left: 10, right: 10),
            child: Text(
              _pull == null
                  ? 'Потяни назад в любом месте поля и отпусти'
                  : 'Сила ${(power * 100).round()}%  ·  верни к началу для отмены',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textDim, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

enum _KickStage { keeper, shooter, flight }

class PenaltyScreen extends StatefulWidget {
  const PenaltyScreen({super.key});

  @override
  State<PenaltyScreen> createState() => _PenaltyScreenState();
}

class _PenaltyScreenState extends State<PenaltyScreen> with SingleTickerProviderStateMixin {
  var _series = PenaltyShootout();
  var _stage = _KickStage.keeper;
  int _keeperZone = 4;
  Offset? _target, _preview;
  int? _pointer;
  String? _result;
  Timer? _delay;
  late final AnimationController _flight = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 530),
  );

  int get _shooter => _series.shooter;
  int get _keeper => 1 - _shooter;
  @override
  void dispose() {
    _flight.dispose();
    _delay?.cancel();
    super.dispose();
  }

  void _restart() => setState(() {
    _delay?.cancel();
    _flight.reset();
    _series = PenaltyShootout();
    _stage = _KickStage.keeper;
    _target = _preview = null;
    _pointer = null;
    _result = null;
  });
  void _pickZone(int z) => setState(() {
    _keeperZone = z;
    _stage = _KickStage.shooter;
  });

  void _shoot(Offset end, Rect goal) {
    _pointer = null;
    if (end.dy > goal.bottom + goal.height * .28) {
      setState(() => _preview = null);
      return;
    }
    final x = (end.dx - goal.center.dx) / (goal.width * .5);
    final y = (goal.bottom - end.dy) / goal.height;
    final outcome = Penalty.resolve(x: x, y: y, keeperZone: _keeperZone);
    setState(() {
      _preview = null;
      _target = Offset(x.clamp(-1.35, 1.35), y.clamp(-.25, 1.4));
      _stage = _KickStage.flight;
    });
    _flight.forward(from: 0).then((_) {
      if (!mounted || _stage != _KickStage.flight) return;
      HapticFeedback.mediumImpact();
      setState(() => _result = outcome.label);
      _delay = Timer(const Duration(milliseconds: 920), () {
        if (!mounted) return;
        setState(() {
          _series.record(outcome.goal);
          _stage = _KickStage.keeper;
          _target = null;
          _result = null;
          _flight.reset();
        });
        final w = _series.winner;
        if (w >= 0) {
          showResult(
            context,
            title: 'Победил ${playerNames[w]}!',
            subtitle: 'Голов · ${_series.goals(0)} – ${_series.goals(1)}',
            color: playerColors[w],
            onAgain: _restart,
          );
        }
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    return GameScaffold(
      title: 'Пенальти',
      onRestart: _restart,
      body: Column(
        children: [
          _Kicks(series: _series),
          TurnBanner(
            player: _stage == _KickStage.keeper ? _keeper : _shooter,
            text: switch (_stage) {
              _KickStage.keeper => '${playerNames[_keeper]} · тайно выбери зону защиты',
              _KickStage.shooter => '${playerNames[_shooter]} · тяни к воротам или нажми на цель',
              _KickStage.flight => _result ?? 'Удар!',
            },
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Center(
                child: AspectRatio(
                  aspectRatio: 1.12,
                  child: LayoutBuilder(
                    builder: (context, box) {
                      final size = box.biggest;
                      final g = _goalRect(size);
                      return ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            RepaintBoundary(child: CustomPaint(painter: _Stadium())),
                            Listener(
                              behavior: HitTestBehavior.opaque,
                              onPointerDown: (e) {
                                if (_pointer != null || _stage != _KickStage.shooter) return;
                                _pointer = e.pointer;
                                setState(() => _preview = e.localPosition);
                              },
                              onPointerMove: (e) {
                                if (e.pointer == _pointer) setState(() => _preview = e.localPosition);
                              },
                              onPointerUp: (e) {
                                if (e.pointer == _pointer) _shoot(e.localPosition, g);
                              },
                              onPointerCancel: (e) {
                                if (e.pointer == _pointer) {
                                  setState(() {
                                    _pointer = null;
                                    _preview = null;
                                  });
                                }
                              },
                              child: CustomPaint(
                                painter: _PitchPainter(
                                  _stage == _KickStage.flight ? _keeperZone : null,
                                  _target,
                                  _preview,
                                  playerColors[_keeper],
                                  _flight,
                                ),
                              ),
                            ),
                            if (_stage == _KickStage.keeper && _series.winner < 0)
                              _ZonePicker(onPick: _pickZone, size: size),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

Rect _goalRect(Size size) =>
    Rect.fromLTWH(size.width * .09, size.height * .18, size.width * .82, size.height * .315);

class _ZonePicker extends StatelessWidget {
  final ValueChanged<int> onPick;
  final Size size;

  const _ZonePicker({required this.onPick, required this.size});

  @override
  Widget build(BuildContext context) {
    final g = _goalRect(size);
    return Stack(
      children: [
        for (var z = 0; z < 6; z++)
          Positioned(
            left: g.left + (z % 3) * g.width / 3,
            top: g.top + (z ~/ 3) * g.height / 2,
            width: g.width / 3,
            height: g.height / 2,
            child: Padding(
              padding: const EdgeInsets.all(3),
              child: Material(
                color: Colors.white.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(8),
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => onPick(z),
                  child: Center(
                    child: Icon(
                      Icons.sports_handball_rounded,
                      color: Colors.white.withValues(alpha: .85),
                      size: (g.height * .21).clamp(15.0, 32.0),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _Kicks extends StatelessWidget {
  final PenaltyShootout series;
  const _Kicks({required this.series});
  @override
  Widget build(BuildContext context) {
    final first = math.max(0, series.results[0].length - PenaltyShootout.kicks);
    Widget row(int p) {
      final results = series.results[p];
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: [
            Expanded(
              child: Text(
                playerNames[p],
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: playerColors[p], fontWeight: FontWeight.bold),
              ),
            ),
            for (int i = first; i < first + PenaltyShootout.kicks; i++)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: Icon(
                  i >= results.length
                      ? Icons.circle_outlined
                      : results[i]
                      ? Icons.check_circle_rounded
                      : Icons.cancel_rounded,
                  color: i >= results.length
                      ? AppColors.textDim
                      : results[i]
                      ? AppColors.green
                      : AppColors.red,
                  size: 17,
                ),
              ),
            SizedBox(
              width: 38,
              child: Text(
                '${series.goals(p)}',
                textAlign: TextAlign.end,
                style: TextStyle(color: AppColors.text, fontWeight: FontWeight.w800, fontSize: 17),
              ),
            ),
          ],
        ),
      );
    }

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 520),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18),
        child: Column(children: [row(0), row(1)]),
      ),
    );
  }
}

/// Перед дартсом: режим игры.
Future<DartsMode?> pickDartsMode(BuildContext context) {
  return showModalBottomSheet<DartsMode>(
    context: context,
    backgroundColor: AppColors.sheet,
    showDragHandle: true,
    builder: (sheetContext) => Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Text('🎯', style: TextStyle(fontSize: 26)),
            title: const Text('301'),
            subtitle: const Text('Сбей 301 очко ровно до нуля. Перебор — ход сгорает'),
            onTap: () => Navigator.pop(sheetContext, DartsMode.x301),
          ),
          ListTile(
            leading: const Text('🏅', style: TextStyle(fontSize: 26)),
            title: const Text('На очки'),
            subtitle: const Text('5 ходов по 3 дротика — у кого больше'),
            onTap: () => Navigator.pop(sheetContext, DartsMode.rounds),
          ),
        ],
      ),
    ),
  );
}
