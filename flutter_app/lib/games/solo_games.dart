import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';
import 'games_common.dart';
import 'logic_solo.dart';
import 'tabletop_controls.dart';

Dir _dirOf(AxisDirection a) => switch (a) {
  AxisDirection.up => Dir.up,
  AxisDirection.down => Dir.down,
  AxisDirection.left => Dir.left,
  AxisDirection.right => Dir.right,
};

/// Плашка «Счёт / Рекорд» над полем.
class _Scores extends StatelessWidget {
  final List<(String, String)> items;

  const _Scores(this.items);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 580),
          child: Row(
            children: [
              for (final (label, value) in items)
                Expanded(
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(AppRadius.small),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Column(
                        children: [
                          Text(
                            label.toUpperCase(),
                            style: TextStyle(color: AppColors.textDim, fontSize: 10.5),
                          ),
                          Text(
                            value,
                            style: TextStyle(
                              color: AppColors.text,
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── 2048 ────────────────────────────────────────────────────────────────

class Game2048Screen extends StatefulWidget {
  const Game2048Screen({super.key});

  @override
  State<Game2048Screen> createState() => _Game2048ScreenState();
}

class _Game2048ScreenState extends State<Game2048Screen> {
  var _game = Game2048();
  int _best = BestScore.get('2048');
  bool _wonShown = false;

  void _restart() => setState(() {
    _game = Game2048();
    _wonShown = false;
  });

  void _swipe(AxisDirection a) {
    if (_game.isOver || !_game.move(_dirOf(a))) return;
    HapticFeedback.selectionClick();
    if (BestScore.submit('2048', _game.score)) _best = _game.score;
    setState(() {});
    if (_game.won && !_wonShown) {
      _wonShown = true;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('2048! Можно играть дальше — до 4096')));
    }
    if (_game.isOver) {
      showResult(context, title: 'Ходов больше нет', subtitle: 'Счёт: ${_game.score}', onAgain: _restart);
    }
  }

  static const _colors = [
    Color(0xffacebf7),
    Color(0xff8fdcca),
    Color(0xff99baff),
    Color(0xffafabff),
    Color(0xffedb7fa),
    Color(0xffffacae),
    Color(0xffffb67c),
    Color(0xffffca69),
    Color(0xffffe375),
    Color(0xff80f8db),
    Color(0xfffff5b3),
  ];

  @override
  Widget build(BuildContext context) => GameScaffold(
    title: '2048',
    canPause: !_game.isOver,
    confirmRestart: !_game.isOver,
    onRestart: _restart,
    body: TableControls(
      handle: (e) {
        final d = gameDirection(e);
        if (d == null) return false;
        _swipe(d);
        return true;
      },
      child: SwipeArea(
        onSwipe: _swipe,
        child: Column(
          children: [
            _Scores([
              ('Счёт', '${_game.score}'),
              ('Рекорд', '${math.max(_best, _game.score)}'),
              ('Ходы', '${_game.moves}'),
            ]),
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(15),
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: TableSurface(
                      shade: const Color(0xff202447),
                      child: LayoutBuilder(
                        builder: (_, box) {
                          final unit = box.maxWidth / 4.2;
                          return TweenAnimationBuilder<double>(
                            key: ValueKey((_game, _game.moves)),
                            tween: Tween(begin: _game.moves == 0 ? 1 : 0, end: 1),
                            duration: gameMotion(context, 195),
                            builder: (_, t, _) => _grid(t, unit),
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const TableHint('Соединяйте одинаковые плитки свайпом или стрелками'),
          ],
        ),
      ),
    ),
  );

  Widget _grid(double t, double unit) {
    final travel = Curves.easeOutCubic.transform((t / .65).clamp(0.0, 1.0));
    final pop = ((t - .65) / .35).clamp(0.0, 1.0);
    final merged = {
      for (final p in _game.trails)
        if (p.merges) p.to,
    };
    Offset pos(int i) => Offset(i % 4 + .15, i ~/ 4 + .15) * unit;
    Widget tile(int value, Offset p, {double scale = 1}) {
      final color = _colors[(value.bitLength - 2).clamp(0, _colors.length - 1)];
      return Positioned(
        left: p.dx,
        top: p.dy,
        width: unit * .9,
        height: unit * .9,
        child: Transform.scale(
          scale: scale,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(unit * .145),
              border: Border.all(color: Colors.white38, width: unit * .012),
              boxShadow: [
                BoxShadow(color: Color.lerp(color, Colors.black, .4)!, offset: Offset(0, unit * .028)),
              ],
              gradient: LinearGradient(
                colors: [Color.lerp(color, Colors.white, .26)!, color],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            padding: EdgeInsets.all(unit * .08),
            alignment: Alignment.center,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '$value',
                style: TextStyle(
                  color: const Color(0xff1a2340),
                  fontWeight: FontWeight.w900,
                  fontSize: unit * .43,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Stack(
      children: [
        for (int i = 0; i < 16; i++)
          Positioned(
            left: pos(i).dx,
            top: pos(i).dy,
            width: unit * .9,
            height: unit * .9,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(unit * .145),
                color: const Color(0xff171933),
                border: Border.all(color: Colors.white10),
              ),
            ),
          ),
        if (travel < 1)
          for (final p in _game.trails) tile(p.value, Offset.lerp(pos(p.from), pos(p.to), travel)!)
        else
          for (int i = 0; i < 16; i++)
            if (_game.grid[i ~/ 4][i % 4] != 0)
              tile(
                _game.grid[i ~/ 4][i % 4],
                pos(i),
                scale: _game.spawned == (i ~/ 4, i % 4)
                    ? Curves.easeOutBack.transform(pop)
                    : merged.contains(i)
                    ? 1 + math.sin(math.pi * pop) * .1
                    : 1,
              ),
      ],
    );
  }
}

class SnakeScreen extends StatefulWidget {
  const SnakeScreen({super.key});
  @override
  State<SnakeScreen> createState() => _SnakeScreenState();
}

class _SnakeScreenState extends State<SnakeScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  var snake = Snake();
  late final glide = AnimationController(
    vsync: this,
    duration: snake.tick,
    value: 1,
    animationBehavior: AnimationBehavior.preserve,
  );
  List<(int, int)>? old;
  bool started = false, paused = false;
  int best = BestScore.get('snake');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    glide.addStatusListener(_advance);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    glide.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && started && !paused && !snake.dead && !snake.won) _pause();
  }

  void _start() {
    setState(() {
      snake = Snake();
      old = null;
      started = true;
      paused = false;
    });
    glide.duration = snake.tick;
    glide.forward(from: 0);
  }

  void _advance(AnimationStatus status) {
    if (status != AnimationStatus.completed || !mounted || paused || !started) return;
    old = snake.body;
    final ate = snake.step();
    if (ate) {
      HapticFeedback.lightImpact();
      if (BestScore.submit('snake', snake.score)) best = snake.score;
    }
    setState(() {});
    if (snake.dead || snake.won) {
      HapticFeedback.heavyImpact();
      showResult(
        context,
        title: snake.won ? 'Поле заполнено!' : 'Столкновение',
        subtitle: 'Счёт  ${snake.score}',
        onAgain: _start,
      );
      return;
    }
    glide.duration = snake.tick;
    glide.forward(from: 0);
  }

  void _steer(Dir d) {
    if (!started) _start();
    if (!paused) snake.steer(d);
  }

  void _pause() {
    if (!started) {
      _start();
      return;
    }
    if (snake.dead || snake.won) return;
    setState(() => paused = !paused);
    if (paused) {
      glide.stop();
    } else {
      glide.forward();
    }
  }

  bool _key(KeyEvent e) {
    final d = gameDirection(e);
    if (d != null) {
      _steer(_dirOf(d));
    } else if (gameActivate(e.logicalKey)) {
      _pause();
    } else {
      return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) => GameScaffold(
    title: 'Змейка',
    beforeRestart: started && !paused && !snake.dead && !snake.won ? _pause : null,
    confirmRestart: started && !snake.dead && !snake.won,
    onRestart: _start,
    body: TableControls(
      handle: _key,
      child: SwipeArea(
        onSwipe: (a) => _steer(_dirOf(a)),
        child: LayoutBuilder(
          builder: (_, box) {
            final landscape = box.maxWidth > box.maxHeight * 1.1;
            final board = Center(
              child: Padding(
                padding: const EdgeInsets.all(9),
                child: AspectRatio(
                  aspectRatio: snake.width / snake.height,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: RepaintBoundary(
                          child: CustomPaint(
                            painter: _SnakePainter(
                              snake,
                              old,
                              glide,
                              MediaQuery.disableAnimationsOf(context),
                            ),
                          ),
                        ),
                      ),
                      if (!started || paused)
                        Align(
                          alignment: const Alignment(0, -.58),
                          child: Padding(
                            padding: const EdgeInsets.all(10),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: FilledButton.icon(
                                onPressed: _pause,
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppColors.gold,
                                  foregroundColor: AppColors.onGold,
                                ),
                                icon: const Icon(Icons.play_arrow_rounded),
                                label: Text(paused ? 'Продолжить' : 'Начать'),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            );
            final controls = Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _Arrows(onTap: _steer),
                SizedBox(
                  height: 48,
                  child: started && !paused
                      ? TextButton.icon(
                          onPressed: _pause,
                          icon: const Icon(Icons.pause_rounded),
                          label: const Text('Пауза'),
                        )
                      : const Center(child: TableHint('Стрелки или свайп · пробел для паузы')),
                ),
              ],
            );
            final scores = _Scores([
              ('Счёт', '${snake.score}'),
              ('Рекорд', '${math.max(best, snake.score)}'),
            ]);
            return landscape
                ? Row(
                    children: [
                      Expanded(flex: 3, child: board),
                      Expanded(
                        flex: 2,
                        child: SingleChildScrollView(child: Column(children: [scores, controls])),
                      ),
                    ],
                  )
                : Column(
                    children: [
                      scores,
                      Expanded(child: board),
                      controls,
                    ],
                  );
          },
        ),
      ),
    ),
  );
}

class _Arrows extends StatelessWidget {
  final ValueChanged<Dir> onTap;
  const _Arrows({required this.onTap});
  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (d, icon) in [
          (Dir.left, Icons.west_rounded),
          (Dir.up, Icons.north_rounded),
          (Dir.down, Icons.south_rounded),
          (Dir.right, Icons.east_rounded),
        ])
          Padding(
            padding: const EdgeInsets.all(4),
            child: Semantics(
              button: true,
              onTap: () => onTap(d),
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: Listener(
                  onPointerDown: (_) => onTap(d),
                  child: Container(
                    width: 58,
                    height: 48,
                    decoration: BoxDecoration(
                      color: AppColors.surfaceHigh,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Icon(icon, color: AppColors.text),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

class _SnakePainter extends CustomPainter {
  final Snake snake;
  final List<(int, int)>? old;
  final Animation<double> glide;
  final bool still;
  _SnakePainter(this.snake, this.old, this.glide, this.still) : super(repaint: glide);
  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.width / snake.width;
    final bounds = Offset.zero & size;
    final field = RRect.fromRectAndRadius(bounds, Radius.circular(unit * .64));
    final paint = Paint();
    canvas.drawRRect(
      field,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xff174541), Color(0xff09292e)],
        ).createShader(bounds),
    );
    canvas.drawRRect(
      field,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = const Color(0x5037dbae)
        ..strokeWidth = unit * .064,
    );
    Offset pos((int, int) cell) => Offset(cell.$1 + .5, cell.$2 + .5) * unit;
    for (int y = 0; y < snake.height; y++) {
      for (int x = 0; x < snake.width; x++) {
        if ((x + y).isEven) canvas.drawCircle(pos((x, y)), unit * .052, paint..color = Colors.white12);
      }
    }
    if (!snake.won) {
      final food = pos(snake.food);
      canvas.drawCircle(
        food,
        unit * .45,
        Paint()
          ..shader = const RadialGradient(
            center: Alignment(-.42, -.48),
            radius: .78,
            colors: [Color(0xffffac84), Color(0xffff4d53), Color(0xffc12745)],
          ).createShader(Rect.fromCircle(center: food, radius: unit * .45)),
      );
      canvas.drawOval(
        Rect.fromCenter(center: food + Offset(unit * .16, -unit * .41), width: unit * .3, height: unit * .13),
        paint..color = const Color(0xff99ef5c),
      );
      canvas.drawCircle(food - Offset(unit * .14, unit * .15), unit * .09, paint..color = Colors.white70);
    }
    final f = still || snake.dead || snake.won ? 1.0 : glide.value;
    final cells = snake.body;
    final start = old ?? cells;
    final head = Offset.lerp(pos(start.first), pos(cells.first), f)!;
    final path = Path()..moveTo(head.dx, head.dy);
    for (final cell in cells.skip(1)) {
      final point = pos(cell);
      path.lineTo(point.dx, point.dy);
    }
    final tail = Offset.lerp(pos(start.last), pos(cells.last), f)!;
    path.lineTo(tail.dx, tail.dy);
    final body = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = unit * .75;
    canvas.drawPath(path.shift(Offset(0, unit * .11)), body..color = Colors.black26);
    body.color = Colors.white;
    body.shader = const LinearGradient(
      colors: [Color(0xffc0ff8f), Color(0xff2fc59f)],
    ).createShader(path.getBounds().inflate(unit));
    canvas.drawPath(path, body);
    canvas.save();
    canvas.translate(head.dx, head.dy);
    canvas.rotate(switch (snake.dir) {
      Dir.up => -math.pi / 2,
      Dir.down => math.pi / 2,
      Dir.left => math.pi,
      Dir.right => 0.0,
    });
    canvas.drawCircle(
      Offset.zero,
      unit * .49,
      paint..color = snake.dead ? Colors.redAccent : const Color(0xffbcfa78),
    );
    for (final s in [-1, 1]) {
      final eye = Offset(unit * .13, s * unit * .205);
      canvas.drawCircle(eye, unit * .155, paint..color = Colors.white);
      canvas.drawCircle(eye + Offset(unit * .035, 0), unit * .09, paint..color = const Color(0xff101f30));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SnakePainter p) => true;
}

/// Занимаем широкое окно полем слева и панелью управления справа.
class _PuzzleLayout extends StatelessWidget {
  final int level;
  final List<String> levels;
  final ValueChanged<int> onLevel;
  final Widget board, scores, controls;
  final double ratio;
  const _PuzzleLayout({
    required this.level,
    required this.levels,
    required this.onLevel,
    required this.board,
    required this.scores,
    required this.controls,
    this.ratio = 1,
  });
  @override
  Widget build(BuildContext context) {
    final selector = Padding(
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 0),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: SegmentedButton<int>(
          segments: [for (final (i, label) in levels.indexed) ButtonSegment(value: i, label: Text(label))],
          selected: {level},
          showSelectedIcon: false,
          style: SegmentedButton.styleFrom(
            selectedBackgroundColor: AppColors.gold,
            selectedForegroundColor: AppColors.onGold,
          ),
          onSelectionChanged: (s) {
            if (s.first != level) onLevel(s.first);
          },
        ),
      ),
    );
    final field = Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 6, 10, 12),
        child: AspectRatio(aspectRatio: ratio, child: board),
      ),
    );
    return LayoutBuilder(
      builder: (context, box) {
        if (box.maxWidth > 550 && box.maxWidth > box.maxHeight * 1.22) {
          final width = math.min(390.0, box.maxWidth * .46);
          return Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: box.maxHeight * ratio + width + 18),
              child: Row(
                children: [
                  Expanded(child: field),
                  SizedBox(
                    width: width,
                    child: SingleChildScrollView(child: Column(children: [selector, scores, controls])),
                  ),
                ],
              ),
            ),
          );
        }
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 700),
            child: Column(
              children: [
                selector,
                scores,
                Expanded(child: field),
                controls,
              ],
            ),
          ),
        );
      },
    );
  }
}

class MinesweeperScreen extends StatefulWidget {
  const MinesweeperScreen({super.key});

  @override
  State<MinesweeperScreen> createState() => _MinesweeperScreenState();
}

class _MinesweeperScreenState extends State<MinesweeperScreen> {
  static const _levels = [('Новичок', 9, 9, 10), ('Любитель', 10, 14, 24), ('Профи', 12, 18, 40)];
  int _level = 0;
  late var _game = _make();
  bool _flagMode = false;
  int _seconds = 0;
  Timer? _clock, _finish;
  int? _cursor;

  Minesweeper _make() {
    final (_, w, h, m) = _levels[_level];
    return Minesweeper(width: w, height: h, mines: m);
  }

  String get _bestKey => 'mines$_level';

  @override
  void dispose() {
    _clock?.cancel();
    _finish?.cancel();
    super.dispose();
  }

  void _restart() {
    _clock?.cancel();
    _clock = null;
    _finish?.cancel();
    _cursor = null;
    _flagMode = false;
    setState(() {
      _game = _make();
      _seconds = 0;
    });
  }

  void _tap(int x, int y, {bool long = false}) {
    if (_game.isOver || long && _game.open[y][x]) return;
    _cursor = null;
    _clock ??= Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && !_game.isOver && ModalRoute.isCurrentOf(context) != false) setState(() => _seconds++);
    });
    setState(() {
      if (_game.open[y][x]) {
        _game.chord(x, y);
      } else if (long || _flagMode) {
        _game.toggleFlag(x, y);
        HapticFeedback.selectionClick();
      } else {
        _game.reveal(x, y);
      }
    });
    if (_game.isOver) {
      _clock?.cancel();
      _clock = null;
      HapticFeedback.heavyImpact();
      final record = _game.won && BestScore.submit(_bestKey, _seconds, lowerIsBetter: true);
      _finish = Timer(const Duration(milliseconds: 600), () {
        if (!mounted) return;
        showResult(
          context,
          title: _game.won ? 'Поле разминировано!' : 'Бабах 💥',
          subtitle: _game.won ? 'Время ${formatSeconds(_seconds)}${record ? ' — новый рекорд!' : ''}' : null,
          onAgain: _restart,
        );
      });
    }
  }

  bool _key(KeyEvent e) {
    final d = gameDirection(e);
    final index = _cursor ?? (_game.height ~/ 2 * _game.width + _game.width ~/ 2);
    if (d != null) {
      setState(() => _cursor = moveCursor(index, _game.width, _game.height, d));
    } else if (gameActivate(e.logicalKey) || e.physicalKey == PhysicalKeyboardKey.keyF) {
      _tap(index % _game.width, index ~/ _game.width, long: e.physicalKey == PhysicalKeyboardKey.keyF);
      setState(() => _cursor = index);
    } else {
      return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final best = BestScore.get(_bestKey);
    return GameScaffold(
      title: 'Сапёр',
      canPause: !_game.isOver,
      confirmRestart: !_game.isOver,
      onRestart: _restart,
      body: TableControls(
        handle: _key,
        child: _PuzzleLayout(
          level: _level,
          levels: [for (final item in _levels) item.$1],
          onLevel: (v) {
            _level = v;
            _restart();
          },
          scores: _Scores([
            ('Мины', '${_game.flagsLeft}'),
            ('Время', formatSeconds(_seconds)),
            ('Рекорд', best == 0 ? '—' : formatSeconds(best)),
          ]),
          ratio: _game.width / _game.height,
          board: TableSurface(
            shade: const Color(0xff17273d),
            radius: 10,
            child: GridView.builder(
              padding: EdgeInsets.zero,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: _game.width),
              itemCount: _game.width * _game.height,
              itemBuilder: (context, i) => _cell(i % _game.width, i ~/ _game.width),
            ),
          ),
          controls: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FilterChip(
                avatar: const Icon(Icons.flag_rounded, size: 18),
                label: const Text('Режим флажков'),
                selected: _flagMode,
                onSelected: (v) => setState(() => _flagMode = v),
              ),
              const TableHint('Флажок — удержание, правая кнопка или F'),
            ],
          ),
        ),
      ),
    );
  }

  static const _numberColors = [
    Colors.transparent,
    Color(0xff85cfff),
    Color(0xff6de9b4),
    Color(0xffff8b86),
    Color(0xffc0a3ff),
    Color(0xffffb45e),
    Color(0xff73f4ec),
    Color(0xffffec8d),
    Color(0xffffaced),
  ];

  Widget _cell(int x, int y) {
    final open = _game.open[y][x];
    final mine = _game.mine[y][x];
    final showMine = _game.lost && mine;
    final hot = _game.boom == (x, y);
    final flag = _game.flag[y][x];
    final selected = _cursor == y * _game.width + x;
    final n = _game.around[y][x];
    final Widget? content;
    if (showMine) {
      content = Icon(
        hot ? Icons.flare_rounded : Icons.brightness_high_rounded,
        color: hot ? Colors.white : const Color(0xffffa293),
      );
    } else if (flag) {
      content = Icon(_game.lost ? Icons.close_rounded : Icons.flag_rounded, color: const Color(0xffffd472));
    } else if (open && n > 0) {
      content = Text(
        '$n',
        style: TextStyle(color: _numberColors[n], fontWeight: FontWeight.w900, fontSize: 22, height: 1),
      );
    } else {
      content = null;
    }
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _cursor = y * _game.width + x),
      onExit: (_) {
        if (mounted && selected) setState(() => _cursor = null);
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _tap(x, y),
        onSecondaryTap: () => _tap(x, y, long: true),
        onLongPress: () => _tap(x, y, long: true),
        child: AnimatedContainer(
          duration: gameMotion(context, 140),
          margin: const EdgeInsets.all(1),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: hot
                  ? const [Color(0xffff8166), Color(0xffc92b53)]
                  : open || showMine
                  ? const [Color(0xff131e31), Color(0xff172539)]
                  : const [Color(0xff48698f), Color(0xff304562)],
            ),
            borderRadius: BorderRadius.circular(5),
            border: Border.all(
              color: selected
                  ? const Color(0xffffd975)
                  : open
                  ? Colors.transparent
                  : const Color(0x24ffffff),
              width: selected ? 2 : 1,
            ),
          ),
          alignment: Alignment.center,
          child: content == null
              ? null
              : FittedBox(
                  child: Padding(padding: const EdgeInsets.all(3), child: content),
                ),
        ),
      ),
    );
  }
}

// ─── Судоку ──────────────────────────────────────────────────────────────

class SudokuScreen extends StatefulWidget {
  const SudokuScreen({super.key});

  @override
  State<SudokuScreen> createState() => _SudokuScreenState();
}

class _SudokuScreenState extends State<SudokuScreen> {
  static const _levelNames = ['Лёгкий', 'Средний', 'Сложный'];
  int _level = 0;
  Sudoku? _puzzle;
  List<int> _grid = List.filled(81, 0);
  final List<Set<int>> _notes = List.generate(81, (_) => <int>{});
  int? _selected;
  bool _notesMode = false;
  int _seconds = 0;
  Timer? _clock;
  bool _done = false;
  int _generation = 0;
  final _history = <(int, int, Set<int>)>[];

  @override
  void initState() {
    super.initState();
    _newGame();
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  Future<void> _newGame() async {
    _clock?.cancel();
    final token = ++_generation;
    _history.clear();
    _notesMode = false;
    setState(() => _puzzle = null);
    // Генерация занимает доли секунды — даём кадру отрисовать «Готовлю…».
    await Future<void>.delayed(const Duration(milliseconds: 30));
    if (!mounted || token != _generation) return;
    final p = Sudoku.generate(level: _level);
    setState(() {
      _puzzle = p;
      _grid = [...p.puzzle];
      for (final n in _notes) {
        n.clear();
      }
      _selected = null;
      _seconds = 0;
      _done = false;
    });
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && !_done && ModalRoute.isCurrentOf(context) != false) setState(() => _seconds++);
    });
  }

  bool _given(int i) => _puzzle!.puzzle[i] != 0;

  void _input(int v) {
    final i = _selected;
    if (_puzzle == null || i == null || _given(i) || _done) return;
    if (v == 0 && _grid[i] == 0 && _notes[i].isEmpty) return;
    _history.add((i, _grid[i], {..._notes[i]}));
    setState(() {
      if (_notesMode && v != 0) {
        _notes[i].contains(v) ? _notes[i].remove(v) : _notes[i].add(v);
        _grid[i] = 0;
      } else {
        _grid[i] = _grid[i] == v ? 0 : v;
        _notes[i].clear();
      }
    });
    if (!_grid.contains(0) && _grid.indexed.every((e) => !Sudoku.conflicts(_grid, e.$1))) {
      _done = true;
      _clock?.cancel();
      HapticFeedback.heavyImpact();
      final record = BestScore.submit('sudoku$_level', _seconds, lowerIsBetter: true);
      showResult(
        context,
        title: 'Решено!',
        subtitle: 'Время ${formatSeconds(_seconds)}${record ? ' — новый рекорд!' : ''}',
        onAgain: _newGame,
      );
    }
  }

  void _undo() {
    if (_history.isEmpty || _done) return;
    final (i, value, notes) = _history.removeLast();
    setState(() {
      _selected = i;
      _grid[i] = value;
      _notes[i] = notes;
    });
  }

  bool _key(KeyEvent e) {
    if (_puzzle == null || _done) return false;
    final d = gameDirection(e);
    final v = gameDigit(e.logicalKey);
    if (d != null) {
      setState(() => _selected = moveCursor(_selected ?? 40, 9, 9, d));
    } else if (v != null) {
      _input(v);
    } else if (e.logicalKey == LogicalKeyboardKey.backspace || e.logicalKey == LogicalKeyboardKey.delete) {
      _input(0);
    } else if (e.physicalKey == PhysicalKeyboardKey.keyN) {
      setState(() => _notesMode = !_notesMode);
    } else if (e.physicalKey == PhysicalKeyboardKey.keyZ) {
      _undo();
    } else {
      return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final best = BestScore.get('sudoku$_level');
    return GameScaffold(
      title: 'Судоку',
      canPause: !_done,
      confirmRestart: !_done,
      onRestart: _newGame,
      body: TableControls(
        handle: _key,
        child: _PuzzleLayout(
          level: _level,
          levels: _levelNames,
          onLevel: (v) {
            _level = v;
            _newGame();
          },
          scores: _Scores([
            ('Время', formatSeconds(_seconds)),
            ('Рекорд', best == 0 ? '—' : formatSeconds(best)),
          ]),
          board: _puzzle == null
              ? Center(
                  child: Text('Готовлю поле…', style: TextStyle(color: AppColors.textDim)),
                )
              : _board(),
          controls: _pad(),
        ),
      ),
    );
  }

  Widget _board() {
    final sel = _selected;
    final selValue = sel == null ? 0 : _grid[sel];
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border, width: 1.5),
      ),
      child: GridView.builder(
        padding: EdgeInsets.zero,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 9),
        itemCount: 81,
        itemBuilder: (context, i) {
          final r = i ~/ 9, c = i % 9;
          final v = _grid[i];
          final related =
              sel != null &&
              (sel ~/ 9 == r || sel % 9 == c || (sel ~/ 27 == i ~/ 27 && (sel % 9) ~/ 3 == c ~/ 3));
          final same = v != 0 && v == selValue;
          final bad = v != 0 && Sudoku.conflicts(_grid, i);
          final thick = BorderSide(color: AppColors.textDim, width: 1.6);
          final thin = BorderSide(color: AppColors.border, width: 0.5);
          return MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: () => setState(() => _selected = i),
              child: AnimatedContainer(
                duration: gameMotion(context, 125),
                decoration: BoxDecoration(
                  color: i == sel
                      ? AppColors.gold
                      : same
                      ? AppColors.gold.withValues(alpha: 0.18)
                      : related
                      ? AppColors.surfaceHigh
                      : AppColors.surface,
                  border: Border(
                    right: c % 3 == 2 && c < 8 ? thick : thin,
                    bottom: r % 3 == 2 && r < 8 ? thick : thin,
                  ),
                ),
                alignment: Alignment.center,
                child: v != 0
                    ? FittedBox(
                        child: Padding(
                          padding: const EdgeInsets.all(3),
                          child: Text(
                            '$v',
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: _given(i) ? FontWeight.w900 : FontWeight.w500,
                              color: i == sel
                                  ? (bad ? const Color(0xff9c0d26) : const Color(0xff142033))
                                  : bad
                                  ? AppColors.red
                                  : (_given(i) ? AppColors.text : AppColors.blue),
                            ),
                          ),
                        ),
                      )
                    : _notes[i].isEmpty
                    ? null
                    : Column(
                        children: [
                          for (int j = 0; j < 3; j++)
                            Expanded(
                              child: Row(
                                children: [
                                  for (int k = 3 * j + 1; k <= 3 * j + 3; k++)
                                    Expanded(
                                      child: Center(
                                        child: FittedBox(
                                          child: Text(
                                            _notes[i].contains(k) ? '$k' : '',
                                            style: TextStyle(
                                              color: i == sel ? Colors.black87 : AppColors.textDim,
                                              fontSize: 13,
                                              height: 1,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                        ],
                      ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _pad() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 14),
      child: Column(
        children: [
          Row(
            children: [
              for (var v = 1; v <= 9; v++)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: Material(
                      color: _selected != null && _grid[_selected!] == v
                          ? AppColors.gold.withValues(alpha: .16)
                          : AppColors.surfaceHigh,
                      borderRadius: BorderRadius.circular(8),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => _input(v),
                        child: SizedBox(
                          height: 48,
                          child: Center(
                            child: Text(
                              '$v',
                              style: TextStyle(
                                color: AppColors.text,
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                tooltip: 'Отменить ход · Z',
                onPressed: _history.isEmpty || _done ? null : _undo,
                icon: const Icon(Icons.undo_rounded),
              ),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Tooltip(
                    message: 'Заметки · N',
                    child: FilterChip(
                      avatar: const Icon(Icons.edit_outlined, size: 18),
                      label: const Text('Заметки'),
                      selected: _notesMode,
                      onSelected: (v) => setState(() => _notesMode = v),
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Стереть · Backspace',
                onPressed: () => _input(0),
                icon: const Icon(Icons.backspace_outlined),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
