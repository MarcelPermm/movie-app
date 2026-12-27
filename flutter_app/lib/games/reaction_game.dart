import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';
import 'games_common.dart';
import 'logic.dart';

class ReactionScreen extends StatefulWidget {
  final int players;
  const ReactionScreen({super.key, required this.players});

  @override
  State<ReactionScreen> createState() => _ReactionScreenState();
}

class _ReactionScreenState extends State<ReactionScreen> with WidgetsBindingObserver {
  late var _match = ReactionMatch(players: widget.players);
  final _rng = math.Random();
  final _clock = Stopwatch();
  Timer? _timer;
  String _result = '';
  late final _keys = switch (widget.players) {
    2 => [PhysicalKeyboardKey.keyA, PhysicalKeyboardKey.keyL],
    3 => [PhysicalKeyboardKey.keyA, PhysicalKeyboardKey.keyG, PhysicalKeyboardKey.keyL],
    _ => [
      PhysicalKeyboardKey.keyA,
      PhysicalKeyboardKey.keyF,
      PhysicalKeyboardKey.keyJ,
      PhysicalKeyboardKey.keyL,
    ],
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed || _match.phase == ReactionPhase.matchOver) return;
    _timer?.cancel();
    _clock.stop();
    setState(() => _match.phase = ReactionPhase.waiting);
  }

  void _restart() {
    _timer?.cancel();
    setState(() => _match = ReactionMatch(players: widget.players));
  }

  void _start() {
    _timer?.cancel();
    _clock.stop();
    setState(_match.startRound);
    _timer = Timer(ReactionMatch.randomDelay(_rng), () {
      setState(_match.signal);
      // Начинаем отсчёт только после отрисовки зелёного сигнала.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _match.phase != ReactionPhase.go) return;
        _clock
          ..reset()
          ..start();
        HapticFeedback.mediumImpact();
      });
    });
  }

  void _tap(int i) {
    if (_match.phase == ReactionPhase.go && !_clock.isRunning) return;
    final before = _match.scores[i];
    if (!_match.tap(i)) return;
    _clock.stop();
    _timer?.cancel();
    HapticFeedback.lightImpact();
    final name = playerNames[i];
    if (_match.falseStart == i) {
      _result = '$name · фальстарт${before > 0 ? ' −1' : ''}';
    } else {
      final ms = math.max(1, _clock.elapsedMilliseconds);
      final best = BestScore.submit('reflex', ms, lowerIsBetter: true);
      _result = '$name · $ms мс${best ? ' · рекорд' : ''}';
    }
    setState(() {});
    if (_match.phase == ReactionPhase.matchOver) {
      _timer = Timer(const Duration(milliseconds: 850), () {
        if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
        showResult(
          context,
          title: 'Победил $name!',
          color: playerColors[i],
          subtitle: '${_match.scores.join('  ·  ')}\nЛучшая реакция  ${BestScore.get('reflex')} мс',
          onAgain: _restart,
        );
      });
    } else {
      _timer = Timer(const Duration(milliseconds: 1800), _start);
    }
  }

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    final i = _keys.indexOf(e.physicalKey);
    if (i < 0 && e.physicalKey != PhysicalKeyboardKey.space) return KeyEventResult.ignored;
    if (e is KeyDownEvent) {
      if (i >= 0) {
        _tap(i);
      } else if (_match.phase == ReactionPhase.waiting) {
        _start();
      }
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.players;
    final phase = _match.phase;
    final waiting = phase == ReactionPhase.waiting;
    final go = phase == ReactionPhase.go;
    final desktop =
        MediaQuery.sizeOf(context).width > 600 ||
        switch (Theme.of(context).platform) {
          TargetPlatform.windows || TargetPlatform.linux || TargetPlatform.macOS => true,
          _ => false,
        };
    Widget zone(int p, {bool top = false}) {
      final c = playerColors[p];
      final won = !waiting && _match.roundWinner == p;
      final early = !waiting && _match.falseStart == p;
      final tint = go
          ? const Color(0xFF15D989)
          : early
          ? Colors.redAccent
          : c;
      return Expanded(
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (_) => _tap(p),
            child: Semantics(
              button: true,
              label: playerNames[p],
              onTap: () => _tap(p),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(
                    color: tint.withValues(alpha: go || won ? 1 : .44),
                    width: won ? 3 : 1.4,
                  ),
                  borderRadius: BorderRadius.circular(25),
                  gradient: RadialGradient(
                    radius: 1,
                    colors: [
                      Color.lerp(
                        const Color(0xFF101828),
                        tint,
                        go
                            ? .9
                            : won
                            ? .76
                            : .44,
                      )!,
                      Color.lerp(const Color(0xFF080E1B), tint, go ? .5 : .07)!,
                    ],
                  ),
                ),
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: desktop ? 48 : 39, horizontal: 8),
                  child: RotatedBox(
                    quarterTurns: top && !desktop ? 2 : 0,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            playerNames[p],
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                              fontSize: 19,
                            ),
                          ),
                          const SizedBox(height: 9),
                          Container(
                            width: 132,
                            height: 132,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.black12,
                              boxShadow: [BoxShadow(color: tint.withValues(alpha: .25), blurRadius: 42)],
                              border: Border.all(color: Colors.white30, width: 2),
                            ),
                            child: Text(
                              '${_match.scores[p]}',
                              style: AppText.number(70, color: Colors.white),
                            ),
                          ),
                          const SizedBox(height: 9),
                          if (desktop)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.black26,
                                border: Border.all(color: Colors.white38),
                                borderRadius: BorderRadius.circular(9),
                              ),
                              child: Text(
                                switch (n) {
                                  2 => 'AL',
                                  3 => 'AGL',
                                  _ => 'AFJL',
                                }[p],
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 17,
                                ),
                              ),
                            )
                          else
                            Icon(
                              early
                                  ? Icons.close
                                  : won
                                  ? Icons.check
                                  : Icons.touch_app_outlined,
                              color: Colors.white70,
                              size: 26,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    Widget row(List<Widget> children) => Expanded(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
    return Focus(
      autofocus: true,
      onKeyEvent: _key,
      child: Scaffold(
        backgroundColor: const Color(0xFF080E1B),
        body: SafeArea(
          child: Stack(
            fit: StackFit.expand,
            children: [
              Padding(
                padding: const EdgeInsets.all(4),
                child: desktop && n == 2
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [for (int i = 0; i < n; i++) zone(i)],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          n == 4 ? row([zone(0, top: true), zone(1, top: true)]) : zone(0, top: true),
                          n == 2 ? zone(1) : row([zone(n - 2), zone(n - 1)]),
                        ],
                      ),
              ),
              Center(
                child: IgnorePointer(
                  ignoring: !waiting,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Material(
                        color: const Color(0xFF091329),
                        borderRadius: BorderRadius.circular(22),
                        elevation: 10,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
                          child: waiting
                              ? Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Text(
                                      'Жми на зелёный',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 21,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const Text(
                                      'Фальстарт отнимает очко',
                                      style: TextStyle(color: Colors.white70, fontSize: 14),
                                    ),
                                    const SizedBox(height: 12),
                                    FilledButton.icon(
                                      onPressed: _start,
                                      icon: const Icon(Icons.bolt_rounded),
                                      label: Text('Старт · до ${_match.target} очков'),
                                    ),
                                  ],
                                )
                              : Text(
                                  switch (phase) {
                                    ReactionPhase.ready => 'Ждите зелёного',
                                    ReactionPhase.go => 'ЖМИ!',
                                    _ => _result,
                                  },
                                  style: TextStyle(
                                    color: go ? const Color(0xFF47F6AD) : Colors.white,
                                    fontSize: go ? 30 : 20,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 12,
                left: 12,
                child: IconButton(
                  tooltip: 'Выйти',
                  onPressed: () => Navigator.maybePop(context),
                  icon: const Icon(Icons.close_rounded, color: Colors.white),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
