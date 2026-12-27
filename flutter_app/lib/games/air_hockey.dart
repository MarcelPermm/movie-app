import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'action_widgets.dart';
import 'games_common.dart';
import 'logic_action.dart';

part 'action_rink.dart';

class AirHockeyScreen extends StatefulWidget {
  final bool vsBot;
  const AirHockeyScreen({super.key, this.vsBot = false});

  @override
  State<AirHockeyScreen> createState() => _AirHockeyScreenState();
}

class _AirHockeyScreenState extends State<AirHockeyScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final Ticker _ticker;
  var _game = AirHockey();
  var _bot = HockeyBot();
  final _repaint = ValueNotifier<int>(0);
  final _keys = <PhysicalKeyboardKey>{};
  final _fingers = <int, int>{};
  final List<Offset?> _targets = [null, null];
  final _fx = _RinkEffects();
  Duration? _last;
  double _goalPause = 0;
  bool _paused = false;
  bool _started = false;
  bool _fxEnabled = true;
  double _width = 1;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ticker = createTicker(_tick);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _fxEnabled = !MediaQuery.disableAnimationsOf(context);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && _started && !_paused && _game.winner < 0) _toggle();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker.dispose();
    _repaint.dispose();
    super.dispose();
  }

  void _release() {
    _targets[0] = _targets[1] = null;
    _keys.clear();
    _fingers.clear();
  }

  void _begin() {
    if (_ticker.isActive || _game.winner >= 0) return;
    _last = null;
    setState(() {
      _paused = false;
      _started = true;
    });
    _ticker.start();
  }

  void _toggle() {
    if (_paused || !_started) {
      _begin();
      return;
    }
    if (_game.winner >= 0) return;
    _release();
    _ticker.stop();
    setState(() => _paused = true);
  }

  void _restart() {
    _release();
    _fx.reset();
    setState(() {
      _game = AirHockey();
      _bot = HockeyBot();
      _goalPause = 0;
      _started = false;
      _paused = false;
    });
  }

  String _name(int p) => widget.vsBot ? (p == 0 ? 'Бот' : 'Вы') : playerNames[p];

  void _finish() {
    _ticker.stop();
    final w = _game.winner;
    showResult(
      context,
      title: widget.vsBot ? (w == 0 ? 'Бот победил' : 'Вы победили!') : 'Победил ${_name(w)}!',
      color: arcadeColor(w),
      subtitle: 'Счёт ${_game.scores[0]} : ${_game.scores[1]}',
      onAgain: _restart,
    );
  }

  static final _movement = [
    [PhysicalKeyboardKey.keyW, PhysicalKeyboardKey.keyD, PhysicalKeyboardKey.keyS, PhysicalKeyboardKey.keyA],
    [
      PhysicalKeyboardKey.arrowUp,
      PhysicalKeyboardKey.arrowRight,
      PhysicalKeyboardKey.arrowDown,
      PhysicalKeyboardKey.arrowLeft,
    ],
  ];
  KeyEventResult _key(FocusNode node, KeyEvent e) {
    if (e.physicalKey == PhysicalKeyboardKey.space) {
      if (e is KeyDownEvent) _toggle();
      return KeyEventResult.handled;
    }
    if (!_movement.any((keys) => keys.contains(e.physicalKey))) return KeyEventResult.ignored;
    if (e is KeyUpEvent) {
      _keys.remove(e.physicalKey);
    } else if (!_paused && e is KeyDownEvent) {
      _keys.add(e.physicalKey);
      _begin();
    }
    return KeyEventResult.handled;
  }

  void _steer(int p, double dt) {
    final keys = _movement[p];
    double active(int i) =>
        _keys.contains(keys[i]) || (widget.vsBot && _keys.contains(_movement[0][i])) ? 1 : 0;
    final delta = Offset(active(1) - active(3), active(2) - active(0));
    if (delta.distanceSquared > 0) {
      _game.moveMallet(p, _game.mallets[p] + delta * (1.43 * dt / delta.distance), dt);
    } else if (_targets[p] != null) {
      _game.moveMallet(p, _targets[p]!, dt);
    }
  }

  void _tick(Duration now) {
    final previous = _last;
    _last = now;
    if (previous == null || previous >= now) return;
    final elapsed = math.min((now - previous).inMicroseconds / 1e6, .075);
    if (_goalPause > 0) {
      _goalPause -= elapsed;
      if (_goalPause <= 0) {
        setState(() => _goalPause = 0);
        if (_game.winner >= 0) _finish();
      }
      return;
    }
    // Управление ботом и клавиатурой идёт с частотой не ниже 120 Гц
    // даже при перерисовке окна в 30 FPS.
    final samples = (elapsed * 120).ceil();
    final dt = elapsed / samples;
    final before = _game.impacts;
    for (int i = 0; i < samples; i++) {
      if (widget.vsBot) {
        _bot.move(_game, dt);
      } else {
        _steer(0, dt);
      }
      _steer(1, dt);
      final score = _game.step(dt);
      if (score >= 0) {
        HapticFeedback.heavyImpact();
        _fx.reset();
        _release();
        setState(() => _goalPause = .92);
        break;
      }
    }
    if (_game.impacts != before && _goalPause <= 0) {
      _fx.flash = 1;
      HapticFeedback.selectionClick();
    }
    if (_fxEnabled && _goalPause <= 0) _fx.advance(_game, elapsed);
    _repaint.value++;
  }

  void _down(PointerDownEvent e) {
    if (_paused || _game.winner >= 0 || _goalPause > 0) return;
    final pos = e.localPosition / _width;
    final p = pos.dy < _game.length / 2 ? 0 : 1;
    if ((p == 0 && widget.vsBot) || _fingers.containsValue(p)) return;
    _fingers[e.pointer] = p;
    _targets[p] = pos;
    _begin();
  }

  void _move(PointerMoveEvent e) {
    final p = _fingers[e.pointer];
    if (p != null) _targets[p] = e.localPosition / _width;
  }

  void _up(PointerEvent e) {
    final p = _fingers.remove(e.pointer);
    if (p != null) _targets[p] = null;
  }

  Widget _score() => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final p in [0, 1]) ...[
        if (p == 1)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              'ДО 7',
              style: TextStyle(
                color: arcadeDim,
                fontSize: 11,
                letterSpacing: 1.2,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        Row(
          mainAxisSize: MainAxisSize.min,
          textDirection: p == 0 ? TextDirection.ltr : TextDirection.rtl,
          children: [
            Text(
              _name(p),
              style: TextStyle(color: arcadeColor(p), fontSize: 14, fontWeight: FontWeight.w700),
            ),
            const SizedBox(width: 10),
            Text(
              '${_game.scores[p]}',
              style: const TextStyle(color: arcadeText, fontSize: 23, fontWeight: FontWeight.w900),
            ),
          ],
        ),
      ],
    ],
  );

  String get _help {
    if (arcadeDesktop) {
      return widget.vsBot
          ? 'Синяя бита · ведите мышью с зажатой кнопкой или двигайтесь стрелками'
          : 'Красный · W A S D     /     Синий · стрелки     /     Пауза · пробел';
    }
    return widget.vsBot
        ? 'Двигайте синюю биту по своей половине'
        : 'Каждый ведёт биту по своей половине поля';
  }

  @override
  Widget build(BuildContext context) => Focus(
    autofocus: true,
    onKeyEvent: _key,
    onFocusChange: (hasFocus) {
      if (!hasFocus) _release();
    },
    child: ActionFrame(
      center: _score(),
      instruction: _help,
      paused: _paused,
      onPause: _game.winner < 0 && _started ? _toggle : null,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: AspectRatio(
            aspectRatio: 1 / _game.length,
            child: LayoutBuilder(
              builder: (context, box) {
                _width = math.max(1, box.maxWidth);
                return Stack(
                  fit: StackFit.expand,
                  clipBehavior: Clip.none,
                  children: [
                    RepaintBoundary(child: CustomPaint(painter: _SurfacePainter())),
                    Listener(
                      behavior: HitTestBehavior.opaque,
                      onPointerDown: _down,
                      onPointerMove: _move,
                      onPointerUp: _up,
                      onPointerCancel: _up,
                      child: RepaintBoundary(
                        child: CustomPaint(
                          painter: _PlayPainter(
                            _game,
                            _fx,
                            _repaint,
                            reverseTop: !widget.vsBot && !arcadeDesktop,
                          ),
                        ),
                      ),
                    ),
                    if (_goalPause > 0 && !_paused)
                      IgnorePointer(
                        child: Center(
                          child: Container(
                            decoration: BoxDecoration(
                              color: arcadeInk,
                              borderRadius: BorderRadius.circular(24),
                              border: Border.all(color: arcadeColor(_game.lastGoal)),
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
                            child: Text(
                              'Гол · ${_name(_game.lastGoal)}',
                              style: TextStyle(
                                color: arcadeColor(_game.lastGoal),
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (_paused)
                      ColoredBox(
                        color: Colors.black54,
                        child: Center(
                          child: ArcadeButton(title: 'Продолжить', onTap: _toggle),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    ),
  );
}
