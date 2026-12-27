import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/scheduler.dart';

import 'action_widgets.dart';
import 'games_common.dart';
import 'logic_action.dart';

part 'action_tracks.dart';

/// Игровое время обоих заездов останавливается на паузе и в фоне.
abstract class _RaceState<T extends StatefulWidget> extends State<T>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final Ticker _ticker;
  Duration? _last;
  Timer? _finishTimer;
  int countdown = 0;
  double _countdownLeft = 0;
  double elapsed = 0;
  bool running = false;
  bool paused = false;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    _finishTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _ticker.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && (running || countdown > 0) && !paused) _toggle();
  }

  void begin() {
    if (running || countdown > 0) return;
    _finishTimer?.cancel();
    _last = null;
    elapsed = 0;
    setState(() {
      countdown = 3;
      _countdownLeft = 2.1;
      paused = false;
    });
    _ticker.start();
  }

  void _toggle() {
    if (!running && countdown == 0) return;
    setState(() => paused = !paused);
    if (paused) {
      _ticker.stop();
    } else {
      _last = null;
      _ticker.start();
    }
  }

  void _tick(Duration now) {
    final last = _last ?? Duration.zero;
    _last = now;
    final dt = (now - last).inMicroseconds / 1e6;
    if (dt <= 0) return;
    if (countdown > 0) {
      _countdownLeft -= dt;
      final n = math.max(0, (_countdownLeft / .7).ceil());
      if (n == countdown) return;
      HapticFeedback.selectionClick();
      setState(() {
        countdown = n;
        if (countdown == 0) running = true;
      });
    } else if (running) {
      elapsed += dt;
      advance(math.min(dt, .15));
    }
  }

  void advance(double dt) {}
  void finish({VoidCallback? onResult}) {
    _ticker.stop();
    running = false;
    HapticFeedback.heavyImpact();
    if (onResult != null) {
      _finishTimer = Timer(const Duration(milliseconds: 440), () {
        if (mounted) onResult();
      });
    }
  }

  void startRace();
  bool input(PhysicalKeyboardKey key);
  Widget layout({required Widget score, required String help, required Widget race, required Widget? start}) {
    return Focus(
      autofocus: true,
      onKeyEvent: (node, event) {
        final k = event.physicalKey;
        if (event is! KeyDownEvent) return KeyEventResult.ignored;
        if (k == PhysicalKeyboardKey.space) {
          if (running || countdown > 0) {
            _toggle();
          } else if (start != null) {
            startRace();
          }
          return KeyEventResult.handled;
        }
        if (running && !paused && input(k)) return KeyEventResult.handled;
        return KeyEventResult.ignored;
      },
      child: ActionFrame(
        center: score,
        instruction: help,
        paused: paused,
        onPause: running || countdown > 0 ? _toggle : null,
        child: Stack(
          fit: StackFit.expand,
          children: [
            race,
            if (paused)
              ColoredBox(
                color: Colors.black54,
                child: Center(
                  child: ArcadeButton(title: 'Продолжить', onTap: _toggle),
                ),
              )
            else if (countdown > 0)
              Center(
                child: IgnorePointer(
                  child: Container(
                    width: 82,
                    height: 82,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: arcadeInk,
                      border: Border.all(color: arcadeText, width: 2),
                    ),
                    child: Text(
                      '$countdown',
                      style: const TextStyle(color: arcadeText, fontSize: 50, fontWeight: FontWeight.w900),
                    ),
                  ),
                ),
              )
            else if (!running && start != null)
              Center(
                child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: start),
              ),
          ],
        ),
      ),
    );
  }
}

/// Верхние зоны на общем сенсорном экране повёрнуты к соперникам.
Widget playerZones(int n, Widget Function(int player) zone) {
  Widget z(int p, {bool flipped = false}) => Expanded(
    child: RotatedBox(quarterTurns: flipped ? 2 : 0, child: zone(p)),
  );
  return switch (n) {
    2 => Column(children: [z(0, flipped: true), z(1)]),
    3 => Column(
      children: [
        z(0, flipped: true),
        Expanded(child: Row(children: [z(1), z(2)])),
      ],
    ),
    _ => Column(
      children: [
        Expanded(child: Row(children: [z(0, flipped: true), z(1, flipped: true)])),
        Expanded(child: Row(children: [z(2), z(3)])),
      ],
    ),
  };
}

class TapRaceScreen extends StatefulWidget {
  final int players;
  const TapRaceScreen({super.key, required this.players});
  @override
  State<TapRaceScreen> createState() => _TapRaceScreenState();
}

class _TapRaceScreenState extends _RaceState<TapRaceScreen> {
  late var _race = TapRace(players: widget.players);
  static const _keyLabels = ['A', 'L', 'V', 'N'];
  static const _bindings = [
    PhysicalKeyboardKey.keyA,
    PhysicalKeyboardKey.keyL,
    PhysicalKeyboardKey.keyV,
    PhysicalKeyboardKey.keyN,
  ];

  @override
  void startRace() {
    if (running || countdown > 0) return;
    _race = TapRace(players: widget.players, taps: _race.taps);
    begin();
  }

  @override
  bool input(PhysicalKeyboardKey key) {
    final p = _bindings.indexOf(key);
    if (p < 0 || p >= widget.players) return false;
    _tap(p);
    return true;
  }

  void _tap(int p) {
    if (!running || paused || !_race.tap(p)) return;
    setState(() {});
    if (_race.winner < 0) return;
    final w = _race.winner;
    final seconds = elapsed.toStringAsFixed(2).replaceFirst('.', ',');
    finish(
      onResult: () => showResult(
        context,
        title: 'Первым финишировал ${playerNames[w]}!',
        subtitle: '${_race.taps} нажатий за $seconds с',
        color: arcadeColor(w),
        onAgain: startRace,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final waiting = !running && countdown == 0 && _race.winner < 0;
    Widget lane(int p) => _Lane(
      player: p,
      running: running,
      count: _race.progress[p],
      share: _race.share(p),
      keyLabel: _keyLabels[p],
      onTap: () => _tap(p),
    );
    return layout(
      score: Text(
        'Тап-гонка   ·   ${_race.taps} нажатий',
        style: const TextStyle(color: arcadeText, fontSize: 17, fontWeight: FontWeight.w800),
      ),
      help: arcadeDesktop
          ? 'Жмите клавишу своей дорожки или нажимайте на неё мышью. Пробел — старт и пауза.'
          : 'Жмите на свою дорожку быстрее соперников',
      race: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1240),
          child: Padding(
            padding: const EdgeInsets.all(7),
            child: arcadeDesktop
                ? Column(children: [for (int i = 0; i < widget.players; i++) Expanded(child: lane(i))])
                : playerZones(widget.players, lane),
          ),
        ),
      ),
      start: waiting
          ? Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: arcadeInk,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: Colors.white24),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final n in [30, 50, 80])
                        TextButton(
                          style: TextButton.styleFrom(
                            backgroundColor: _race.taps == n ? const Color(0xff283c56) : Colors.transparent,
                            foregroundColor: _race.taps == n ? arcadeText : arcadeDim,
                            minimumSize: const Size(54, 40),
                          ),
                          onPressed: () => setState(() => _race = TapRace(players: widget.players, taps: n)),
                          child: Text('$n'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ArcadeButton(title: 'Старт', onTap: startRace),
                ],
              ),
            )
          : null,
    );
  }
}

class _Lane extends StatelessWidget {
  final int player, count;
  final double share;
  final bool running;
  final String keyLabel;
  final VoidCallback onTap;
  const _Lane({
    required this.player,
    required this.count,
    required this.share,
    required this.running,
    required this.keyLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = arcadeColor(player);
    return Padding(
      padding: const EdgeInsets.all(4),
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (_) => onTap(),
        child: LayoutBuilder(
          builder: (context, box) {
            final compact = box.maxHeight < 112;
            final label = arcadeDesktop ? '${playerNames[player]}  ·  $keyLabel' : playerNames[player];
            return Stack(
              fit: StackFit.expand,
              children: [
                TweenAnimationBuilder<double>(
                  duration: Duration(milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 110),
                  tween: Tween<double>(begin: 0, end: share),
                  curve: Curves.easeOutCubic,
                  builder: (context, v, child) =>
                      CustomPaint(painter: _TrackPainter(player, v, running && v < share - .0001)),
                ),
                Positioned(
                  left: 10,
                  right: 10,
                  top: arcadeDesktop ? (compact ? 2 : 9) : null,
                  bottom: arcadeDesktop ? null : (compact ? 2 : 9),
                  child: Row(
                    children: [
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              label,
                              style: TextStyle(
                                color: color,
                                fontSize: compact ? 12 : 15,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        '$count',
                        style: TextStyle(
                          color: arcadeText,
                          fontSize: compact ? 13 : 18,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class LightCyclesScreen extends StatefulWidget {
  final int players;
  const LightCyclesScreen({super.key, required this.players});
  @override
  State<LightCyclesScreen> createState() => _LightCyclesScreenState();
}

class _LightCyclesScreenState extends _RaceState<LightCyclesScreen> {
  late var _game = _newGame();
  final _interpolation = ValueNotifier<double>(1);
  double _timer = 0;
  late List<List<Offset>> _paths = _startPaths();
  static const _keys = [
    [PhysicalKeyboardKey.keyA, PhysicalKeyboardKey.keyD],
    [PhysicalKeyboardKey.arrowLeft, PhysicalKeyboardKey.arrowRight],
    [PhysicalKeyboardKey.keyJ, PhysicalKeyboardKey.keyL],
    [PhysicalKeyboardKey.keyV, PhysicalKeyboardKey.keyN],
  ];

  LightCycles _newGame() => widget.players == 2
      ? LightCycles(players: widget.players, width: 36, height: 56)
      : LightCycles(players: widget.players, width: 44, height: 44);

  List<List<Offset>> _startPaths() => [
    for (final c in _game.cycles) [Offset(c.x + .5, c.y + .5)],
  ];

  @override
  void dispose() {
    _interpolation.dispose();
    super.dispose();
  }

  @override
  void startRace() {
    if (running || countdown > 0) return;
    if (_game.champion >= 0) {
      _game = _newGame();
    } else if (_game.roundOver) {
      _game.newRound();
    }
    _paths = _startPaths();
    _timer = 0;
    _interpolation.value = 1;
    begin();
  }

  @override
  bool input(PhysicalKeyboardKey key) {
    for (int i = 0; i < widget.players; i++) {
      final which = _keys[i].indexOf(key);
      if (which < 0) continue;
      _turn(i, which == 1);
      return true;
    }
    return false;
  }

  void _turn(int p, bool clockwise) {
    if (!running || paused || !_game.cycles[p].alive) return;
    _game.turn(p, clockwise: clockwise);
    HapticFeedback.selectionClick();
  }

  @override
  void advance(double dt) {
    final interval = .098 - math.min(.037, elapsed * .0015);
    _timer += dt;
    while (_timer >= interval) {
      _timer -= interval;
      final alive = _game.cycles.where((c) => c.alive).length;
      final over = _game.step();
      for (int i = 0; i < _game.players; i++) {
        final c = _game.cycles[i];
        if (c.alive) _paths[i].add(Offset(c.x + .5, c.y + .5));
      }
      if (_game.cycles.where((c) => c.alive).length != alive) setState(() {});
      if (!over) continue;
      final champion = _game.champion;
      _interpolation.value = 1;
      finish(
        onResult: champion < 0
            ? null
            : () => showResult(
                context,
                title: 'Победил ${playerNames[champion]}!',
                color: arcadeColor(champion),
                subtitle: 'Раунды  ${_game.scores.join(' · ')}',
                onAgain: startRace,
              ),
      );
      setState(() {});
      return;
    }
    _interpolation.value = _timer / interval;
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.players;
    final board = AspectRatio(
      aspectRatio: _game.width / _game.height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(child: CustomPaint(painter: _GridPainter(_game.width, _game.height))),
          RepaintBoundary(child: CustomPaint(painter: _TrailsPainter(_game, _paths, _interpolation))),
        ],
      ),
    );
    Widget pad(int p) => _TurnPad(player: p, alive: _game.cycles[p].alive, onTurn: (cw) => _turn(p, cw));
    Widget middle = Center(child: board);
    if (n >= 3) {
      middle = Row(
        children: [
          RotatedBox(quarterTurns: 1, child: pad(2)),
          Expanded(child: middle),
          if (n >= 4) RotatedBox(quarterTurns: 3, child: pad(3)) else const SizedBox(width: 56),
        ],
      );
    }
    final label = _game.roundOver
        ? (_game.roundWinner >= 0
              ? 'Раунд выиграл ${playerNames[_game.roundWinner]} · дальше'
              : 'Ничья · ещё раунд')
        : 'Старт · до ${_game.target} побед';
    return layout(
      score: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (int i = 0; i < n; i++)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  Icon(Icons.two_wheeler_rounded, color: arcadeColor(i), size: 22),
                  const SizedBox(width: 7),
                  Text(
                    '${_game.scores[i]}',
                    style: const TextStyle(color: arcadeText, fontWeight: FontWeight.w900, fontSize: 20),
                  ),
                ],
              ),
            ),
        ],
      ),
      help: 'Поворачивайте влево или вправо по ходу движения. Со временем скорость растёт.',
      race: Column(
        children: [
          RotatedBox(quarterTurns: arcadeDesktop ? 0 : 2, child: pad(0)),
          Expanded(
            child: Padding(padding: const EdgeInsets.all(6), child: middle),
          ),
          pad(1),
        ],
      ),
      start: !running && countdown == 0 && _game.champion < 0
          ? ArcadeButton(title: label, onTap: startRace)
          : null,
    );
  }
}

class _TurnPad extends StatelessWidget {
  final int player;
  final bool alive;
  final ValueChanged<bool> onTurn;
  const _TurnPad({required this.player, required this.alive, required this.onTurn});
  static const _labels = [
    ['A', 'D'],
    ['←', '→'],
    ['J', 'L'],
    ['V', 'N'],
  ];

  @override
  Widget build(BuildContext context) {
    final color = arcadeColor(player);
    return SizedBox(
      width: 300,
      height: 56,
      child: Opacity(
        opacity: alive ? 1 : .25,
        child: Row(
          children: [
            for (final cw in [false, true])
              Expanded(
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (_) => onTurn(cw),
                  child: Container(
                    margin: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: .12),
                      border: Border.all(color: color.withValues(alpha: .6)),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              cw ? Icons.rotate_right_rounded : Icons.rotate_left_rounded,
                              color: color,
                              size: 29,
                            ),
                            if (arcadeDesktop) ...[
                              const SizedBox(width: 9),
                              if (player == 1)
                                Icon(
                                  cw ? Icons.arrow_forward_rounded : Icons.arrow_back_rounded,
                                  color: color,
                                  size: 17,
                                )
                              else
                                Text(
                                  _labels[player][cw ? 1 : 0],
                                  style: TextStyle(color: color, fontSize: 15, fontWeight: FontWeight.w800),
                                ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
