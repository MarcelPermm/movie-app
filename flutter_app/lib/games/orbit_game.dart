import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'action_widgets.dart';
import 'games_common.dart';
import 'orbit_logic.dart';

part 'orbit_art.dart';

class OrbitScreen extends StatefulWidget {
  const OrbitScreen({super.key});
  @override
  State<OrbitScreen> createState() => _OrbitScreenState();
}

class _OrbitScreenState extends State<OrbitScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  var game = OrbitMatch();
  late final AnimationController playback;
  bool paused = false;
  int? finger;
  int opener = 0;
  String? outcome;
  Offset? impact;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    playback = AnimationController(vsync: this, animationBehavior: AnimationBehavior.preserve)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) _resolve();
      });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    playback.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && playback.isAnimating) _pause();
  }

  void _pause() {
    setState(() {
      finger = null;
      paused = !paused;
      if (paused) {
        playback.stop();
      } else if (game.flight != null) {
        playback.forward();
      }
    });
  }

  void _launch() {
    if (!game.ready || paused) return;
    setState(() {
      finger = null;
      outcome = null;
      impact = null;
      game.fire();
    });
    playback.duration = Duration(microseconds: (game.flight!.duration * 1e6).round());
    playback.forward(from: 0);
  }

  void _resolve() {
    final shot = game.flight;
    if (shot == null) return;
    setState(() {
      outcome = switch (shot.result) {
        OrbitResult.hit => 'Попадание!',
        OrbitResult.planet => 'Удар о планету',
        OrbitResult.lost => 'Мимо',
        OrbitResult.timeout => 'Потеря сигнала',
      };
      if (shot.result == OrbitResult.planet || shot.result == OrbitResult.hit) {
        impact = shot.path.last;
      }
      game.finish();
    });
    if (game.winner < 0) return;
    showResult(
      context,
      title: 'Победил ${playerNames[game.winner]}!',
      color: arcadeColor(game.winner),
      subtitle: 'Счёт ${game.scores.join(' : ')}',
      onAgain: () => setState(() {
        opener = 1 - opener;
        game = OrbitMatch(sectorIndex: (game.sectorIndex + 1) % orbitSectors.length, turn: opener);
        outcome = null;
        impact = null;
      }),
    );
  }

  void _aim(double degrees, double power) {
    if (!game.ready || paused) return;
    setState(() {
      game.aim(degrees, power);
      outcome = null;
    });
  }

  KeyEventResult _key(FocusNode node, KeyEvent e) {
    final key = e.physicalKey;
    if (e is KeyUpEvent || game.winner >= 0) return KeyEventResult.ignored;
    if (key == PhysicalKeyboardKey.space || key == PhysicalKeyboardKey.enter) {
      if (e is KeyDownEvent) {
        if (paused) {
          _pause();
        } else {
          _launch();
        }
      }
    } else if (key == PhysicalKeyboardKey.keyP) {
      if (e is KeyDownEvent) _pause();
    } else if (key == PhysicalKeyboardKey.arrowRight || key == PhysicalKeyboardKey.arrowLeft) {
      _aim(game.angle + (key == PhysicalKeyboardKey.arrowLeft ? 1 : -1), game.power);
    } else if (key == PhysicalKeyboardKey.arrowUp || key == PhysicalKeyboardKey.arrowDown) {
      _aim(game.angle, game.power + (key == PhysicalKeyboardKey.arrowUp ? 1 : -1));
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  Widget _score(int player) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(Icons.rocket_launch_rounded, color: arcadeColor(player), size: 19),
      const SizedBox(width: 7),
      for (int i = 0; i < OrbitMatch.target; i++)
        Padding(
          padding: const EdgeInsets.all(2),
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: arcadeColor(player), width: 1.5),
              color: i < game.scores[player] ? arcadeColor(player) : Colors.transparent,
            ),
            child: const SizedBox.square(dimension: 10),
          ),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final accent = arcadeColor(game.turn);
    final who = playerNames[game.turn];
    final message = game.flight != null ? 'Выстрел' : 'Ходит $who';
    return Focus(
      autofocus: true,
      onKeyEvent: _key,
      child: ActionFrame(
        onPause: game.winner >= 0 ? null : _pause,
        paused: paused,
        center: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _score(0),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    game.sector.title,
                    style: const TextStyle(
                      color: arcadeText,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      height: 1.1,
                    ),
                  ),
                  const Text('До 3 попаданий', style: TextStyle(color: arcadeDim, fontSize: 11)),
                ],
              ),
            ),
            _score(1),
          ],
        ),
        instruction: arcadeDesktop
            ? 'Наводи мышью или стрелками. Пробел — выстрел. Планеты притягивают снаряд.'
            : 'Веди пальцем по полю. Чем дальше от корабля, тем сильнее выстрел. Планеты притягивают снаряд.',
        child: LayoutBuilder(
          builder: (context, box) {
            final low = box.maxHeight < 410;
            final portrait = box.maxWidth < box.maxHeight * .93;
            return Column(
              children: [
                if (!low)
                  SizedBox(
                    height: 30,
                    child: Center(
                      child: FittedBox(
                        child: Text(
                          outcome == null ? message : '$outcome   ·   $message',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: accent),
                        ),
                      ),
                    ),
                  ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Center(
                      child: AspectRatio(
                        aspectRatio: portrait ? 600 / 960 : 960 / 600,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(19),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              RotatedBox(quarterTurns: portrait ? 3 : 0, child: _board()),
                              if (paused)
                                ColoredBox(
                                  color: Colors.black54,
                                  child: Center(
                                    child: ArcadeButton(title: 'Продолжить', onTap: _pause),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: low ? 730 : 680),
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(10, low ? 1 : 8, 10, low ? 1 : 6),
                      child: Row(
                        children: [
                          Expanded(
                            child: low && box.maxWidth > 440
                                ? Row(
                                    children: [
                                      Expanded(child: _angle()),
                                      Expanded(child: _power()),
                                    ],
                                  )
                                : Column(children: [_angle(), _power()]),
                          ),
                          const SizedBox(width: 6),
                          FilledButton(
                            key: const Key('orbit-launch'),
                            style: FilledButton.styleFrom(
                              backgroundColor: accent,
                              disabledBackgroundColor: accent.withValues(alpha: .22),
                              foregroundColor: arcadeInk,
                              disabledForegroundColor: arcadeText,
                              minimumSize: Size(0, low ? 40 : 54),
                              padding: const EdgeInsets.symmetric(horizontal: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(17)),
                            ),
                            onPressed: game.ready && !paused ? _launch : null,
                            child: SizedBox(
                              width: 80,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  paused
                                      ? 'Пауза'
                                      : game.flight != null
                                      ? 'Полёт'
                                      : low
                                      ? '$who · Пуск'
                                      : 'Выстрел',
                                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _angle() => _control(
    'Угол',
    Icons.rotate_left_rounded,
    '${game.angle.round()}°',
    game.angle,
    -78,
    78,
    (v) => _aim(v, game.power),
  );
  Widget _power() => _control(
    'Сила',
    Icons.bolt_rounded,
    '${game.power.round()}%',
    game.power,
    10,
    100,
    (v) => _aim(game.angle, v),
  );

  Widget _control(
    String title,
    IconData icon,
    String label,
    double value,
    double min,
    double max,
    ValueChanged<double> change,
  ) => SizedBox(
    height: 40,
    child: Row(
      children: [
        Icon(icon, semanticLabel: title, size: 22, color: arcadeDim),
        SizedBox(
          width: 49,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              style: const TextStyle(color: arcadeText, fontWeight: FontWeight.w800, fontSize: 15),
            ),
          ),
        ),
        Expanded(
          child: Slider(
            value: value,
            min: min,
            max: max,
            activeColor: arcadeColor(game.turn),
            inactiveColor: const Color(0xff36445d),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            onChanged: game.ready && !paused ? change : null,
          ),
        ),
      ],
    ),
  );

  Widget _board() => LayoutBuilder(
    builder: (context, box) {
      void aimAt(Offset p) {
        if (!game.ready || paused) return;
        setState(() {
          outcome = null;
          game.point(p * (960 / box.maxWidth));
        });
      }

      return MouseRegion(
        cursor: game.ready ? SystemMouseCursors.precise : MouseCursor.defer,
        child: Listener(
          key: const Key('orbit-board'),
          behavior: HitTestBehavior.opaque,
          onPointerDown: (e) {
            if (finger == null && game.ready) {
              finger = e.pointer;
              aimAt(e.localPosition);
            }
          },
          onPointerMove: (e) {
            if (e.pointer == finger) aimAt(e.localPosition);
          },
          onPointerUp: (e) {
            if (e.pointer == finger) finger = null;
          },
          onPointerCancel: (e) {
            if (e.pointer == finger) finger = null;
          },
          child: Stack(
            fit: StackFit.expand,
            children: [
              RepaintBoundary(child: CustomPaint(painter: _SectorPainter(game.sector), isComplex: true)),
              RepaintBoundary(child: CustomPaint(painter: _FlightPainter(game, playback))),
              if (impact case final at? when !MediaQuery.disableAnimationsOf(context))
                RepaintBoundary(
                  child: TweenAnimationBuilder<double>(
                    duration: const Duration(milliseconds: 460),
                    tween: Tween(begin: 0, end: 1),
                    builder: (_, t, _) => CustomPaint(painter: _Burst(at, t)),
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}
