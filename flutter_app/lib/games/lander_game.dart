import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'action_widgets.dart';
import 'lander_logic.dart';

part 'lander_art.dart';

const _aqua = Color(0xff63f0cc);
const _hot = Color(0xffff9561);

class LanderScreen extends StatefulWidget {
  const LanderScreen({super.key});
  @override
  State<LanderScreen> createState() => _LanderScreenState();
}

class _LanderScreenState extends State<LanderScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final Ticker ticker;
  var ship = Lander();
  final keys = <PhysicalKeyboardKey>{};
  final touches = <int, int>{};
  Duration? last;
  bool paused = false;
  int? pilot;
  double target = 0;
  double flash = 0;
  bool get started => ticker.isActive || paused;
  static final directions = {
    PhysicalKeyboardKey.arrowLeft: -1,
    PhysicalKeyboardKey.keyA: -1,
    PhysicalKeyboardKey.arrowRight: 1,
    PhysicalKeyboardKey.keyD: 1,
    PhysicalKeyboardKey.arrowUp: 0,
    PhysicalKeyboardKey.keyW: 0,
    PhysicalKeyboardKey.space: 0,
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ticker = createTicker(_tick);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    ticker.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && ticker.isActive && ship.flying) _pause();
  }

  void _clear() {
    pilot = null;
    keys.clear();
    touches.clear();
  }

  void _pause() {
    if (!ship.flying || !started) return;
    setState(() {
      paused = !paused;
      _clear();
      if (paused) {
        ticker.stop();
      } else {
        last = null;
        ticker.start();
      }
    });
  }

  void _start() {
    if (started || !ship.flying) return;
    last = null;
    ticker.start();
    setState(() {});
  }

  bool _pressed(int value) => touches.containsValue(value) || keys.any((k) => directions[k] == value);

  void _tick(Duration now) {
    final prior = last;
    last = now;
    if (prior == null || prior >= now) return;
    final dt = math.min(.10, (now - prior).inMicroseconds / 1e6);
    if (ship.flying) {
      int side = (_pressed(1) ? 1 : 0) - (_pressed(-1) ? 1 : 0);
      if (pilot != null && side == 0) {
        final dx = target - ship.x;
        if (dx.abs() > 7 && dx.sign * ship.vx < math.sqrt(dx.abs() * 125)) side = dx.sign.toInt();
      }
      ship.update(dt, thrust: _pressed(0) || pilot != null, side: side);
      if (!ship.flying) {
        _clear();
        flash = 0;
      }
    } else {
      flash += dt;
      if (flash >= .53) ticker.stop();
    }
    setState(() {});
  }

  void _retry() {
    if (ship.flying || ticker.isActive) return;
    setState(() {
      final next = ship.status == LandingStatus.landed;
      ship = Lander(next ? (ship.level + 1) % landingSites.length : ship.level);
      flash = 0;
    });
  }

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    final key = event.physicalKey;
    if (key == PhysicalKeyboardKey.keyP) {
      if (event is KeyDownEvent) _pause();
    } else if (!directions.containsKey(key) && key != PhysicalKeyboardKey.enter) {
      return KeyEventResult.ignored;
    } else if (event is KeyUpEvent) {
      keys.remove(key);
    } else if (event is KeyDownEvent) {
      if (paused) {
        _pause();
      } else if (!ship.flying) {
        _retry();
      } else {
        keys.add(key);
        _start();
      }
    }
    return KeyEventResult.handled;
  }

  Widget _jet(int direction, IconData icon, String tooltip) {
    final active = _pressed(direction);
    final paint = direction == 0 ? _aqua : arcadeText;
    return Expanded(
      flex: direction == 0 ? 3 : 2,
      child: Semantics(
        label: tooltip,
        button: true,
        child: Listener(
          key: ValueKey('jet$direction'),
          behavior: HitTestBehavior.opaque,
          onPointerDown: (e) {
            if (paused || !ship.flying) return;
            touches[e.pointer] = direction;
            _start();
          },
          onPointerUp: (e) => touches.remove(e.pointer),
          onPointerCancel: (e) => touches.remove(e.pointer),
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(
              color: active ? paint : paint.withAlpha(29),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: paint.withAlpha(110)),
            ),
            child: Center(
              child: FittedBox(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, color: active ? arcadeInk : paint, size: 26),
                    if (direction == 0)
                      Text(
                        'Тяга',
                        style: TextStyle(
                          color: active ? arcadeInk : paint,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _indicator(IconData icon, String value, bool ok) => Expanded(
    child: Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18, color: ok ? _aqua : _hot),
            const SizedBox(width: 4),
            Text(
              value,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: ok ? arcadeText : _hot,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _panel() {
    final won = ship.status == LandingStatus.landed;
    final finished = won && ship.level == landingSites.length - 1;
    final message = switch (ship.status) {
      LandingStatus.escaped => 'Вы за пределами сектора',
      LandingStatus.tooFast => 'Слишком быстро',
      LandingStatus.rocks => 'Мимо площадки',
      LandingStatus.landed => finished ? 'Все посадки выполнены!' : 'Мягкая посадка!',
      _ => 'Пауза',
    };
    return ColoredBox(
      color: Colors.black54,
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                message,
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: won ? _aqua : arcadeText),
              ),
              const SizedBox(height: 12),
              ArcadeButton(
                title: paused
                    ? 'Продолжить'
                    : finished
                    ? 'Сначала'
                    : won
                    ? 'Дальше'
                    : 'Повторить',
                onTap: paused ? _pause : _retry,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _field() => LayoutBuilder(
    builder: (context, box) {
      return Listener(
        key: const Key('landing-field'),
        onPointerDown: (e) {
          if (!started || paused || !ship.flying || pilot != null) return;
          pilot = e.pointer;
          target = e.localPosition.dx * 800 / box.maxWidth;
          _start();
        },
        onPointerMove: (e) {
          if (e.pointer == pilot) target = e.localPosition.dx * 800 / box.maxWidth;
        },
        onPointerUp: (e) {
          if (e.pointer == pilot) pilot = null;
        },
        onPointerCancel: (e) {
          if (e.pointer == pilot) pilot = null;
        },
        behavior: HitTestBehavior.opaque,
        child: Stack(
          fit: StackFit.expand,
          children: [
            RepaintBoundary(child: CustomPaint(painter: _Moon(ship), isComplex: true)),
            CustomPaint(painter: _Rocket(ship, flash)),
            if (!started && ship.flying)
              Align(
                alignment: const Alignment(0, .18),
                child: ArcadeButton(title: 'Старт', onTap: _start),
              ),
            if (paused || (!ship.flying && !ticker.isActive)) _panel(),
          ],
        ),
      );
    },
  );

  @override
  Widget build(BuildContext context) => Focus(
    autofocus: true,
    onKeyEvent: _key,
    child: ActionFrame(
      paused: paused,
      onPause: started && ship.flying ? _pause : null,
      center: Text(
        '${ship.level + 1} / ${landingSites.length}   ·   ${ship.site.name}',
        style: const TextStyle(color: arcadeText, fontWeight: FontWeight.w800, fontSize: 17),
      ),
      instruction: arcadeDesktop
          ? 'Управляй стрелками или зажми мышь на поле и веди в сторону. Сажай модуль, когда обе стрелки зелёные.'
          : 'Тормози короткими нажатиями на тягу. Сажай модуль, когда обе стрелки зелёные.',
      child: LayoutBuilder(
        builder: (context, box) {
          final small = box.maxHeight < 380;
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    height: small ? 28 : 40,
                    child: Row(
                      children: [
                        _indicator(
                          Icons.local_gas_station_rounded,
                          '${(ship.fill * 100).ceil()}%',
                          ship.fill > .18,
                        ),
                        _indicator(
                          ship.vy < 0 ? Icons.north_rounded : Icons.south_rounded,
                          '${ship.vy.abs().ceil()} / 52',
                          ship.vy <= Lander.verticalLimit,
                        ),
                        _indicator(
                          Icons.swap_horiz_rounded,
                          '${ship.vx.abs().ceil()} / 36',
                          ship.vx.abs() <= Lander.sideLimit,
                        ),
                      ],
                    ),
                  ),
                  Flexible(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: AspectRatio(
                        aspectRatio: 800 / 680,
                        child: ClipRRect(borderRadius: BorderRadius.circular(18), child: _field()),
                      ),
                    ),
                  ),
                  SizedBox(height: small ? 4 : 12),
                  SizedBox(
                    height: small ? 42 : 64,
                    child: Row(
                      children: [
                        _jet(-1, Icons.arrow_back_rounded, 'Влево'),
                        _jet(0, Icons.keyboard_double_arrow_up_rounded, 'Тяга'),
                        _jet(1, Icons.arrow_forward_rounded, 'Вправо'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 5),
                ],
              ),
            ),
          );
        },
      ),
    ),
  );
}
