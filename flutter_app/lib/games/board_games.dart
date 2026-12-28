import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';
import 'games_common.dart';
import 'logic.dart';
import 'tabletop_controls.dart';

class TicTacToeScreen extends StatefulWidget {
  final bool vsBot;
  const TicTacToeScreen({super.key, this.vsBot = false});
  @override
  State<TicTacToeScreen> createState() => _TicTacToeScreenState();
}

class ConnectFourScreen extends StatefulWidget {
  final bool vsBot;
  const ConnectFourScreen({super.key, this.vsBot = false});
  @override
  State<ConnectFourScreen> createState() => _ConnectFourScreenState();
}

abstract class _Duel<T extends StatefulWidget> extends State<T> {
  final wins = [0, 0];
  int starter = 0;
  Timer? _pending;
  late bool bot;
  int get winner;
  int get turn;
  bool get over;
  bool get thinking => bot && turn == 1 && !over;
  void newBoard();
  void reply();
  String get instruction;

  void restart() {
    _pending?.cancel();
    setState(newBoard);
    _schedule();
  }

  void _mode(bool next) {
    if (next == bot) return;
    bot = next;
    starter = 0;
    wins.fillRange(0, 2, 0);
    restart();
  }

  void _schedule() {
    if (thinking) _pending = Timer(const Duration(milliseconds: 510), reply);
  }

  void played() {
    HapticFeedback.selectionClick();
    if (!over) {
      setState(() {});
      _schedule();
      return;
    }
    if (winner >= 0) wins[winner]++;
    starter = winner >= 0 ? 1 - winner : 1 - starter;
    setState(() {});
    _pending = Timer(const Duration(milliseconds: 850), () {
      if (!mounted || ModalRoute.of(context)?.isCurrent == false) return;
      showResult(
        context,
        title: winner < 0
            ? 'Ничья'
            : bot
            ? (winner == 0 ? 'Победа!' : 'Бот победил')
            : 'Победил ${playerNames[winner]}!',
        color: winner < 0 ? null : playerColors[winner],
        subtitle: 'Счёт серии  ${wins[0]} : ${wins[1]}',
        onAgain: restart,
      );
    });
  }

  @override
  void dispose() {
    _pending?.cancel();
    super.dispose();
  }

  Widget duel(
    BuildContext context, {
    required String title,
    required Widget board,
    required bool Function(KeyEvent) handle,
    required String hint,
  }) {
    return GameScaffold(
      title: title,
      canPause: !over && !thinking,
      confirmRestart: !over,
      onRestart: restart,
      body: TableControls(
        handle: handle,
        child: LayoutBuilder(
          builder: (ctx, box) {
            final short = box.maxHeight < 480;
            final score = ScoreRow(
              scores: wins,
              active: over ? -1 : turn,
              names: bot ? const ['Вы', 'Бот'] : null,
            );
            final status = TurnBanner(
              player: over ? -1 : turn,
              text: over
                  ? 'Партия окончена'
                  : thinking
                  ? 'Бот думает…'
                  : instruction,
            );
            final mode = FittedBox(
              fit: BoxFit.scaleDown,
              child: SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(
                    value: false,
                    icon: Icon(Icons.people_outline_rounded, size: 17),
                    label: Text('Вдвоём'),
                  ),
                  ButtonSegment(
                    value: true,
                    icon: Icon(Icons.smart_toy_outlined, size: 17),
                    label: Text('С ботом'),
                  ),
                ],
                showSelectedIcon: false,
                selected: {bot},
                onSelectionChanged: (v) => _mode(v.first),
                style: SegmentedButton.styleFrom(
                  selectedBackgroundColor: AppColors.gold,
                  selectedForegroundColor: AppColors.onGold,
                ),
              ),
            );
            final side = Column(mainAxisAlignment: MainAxisAlignment.center, children: [mode, score, status]);
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: short && box.maxWidth > 510
                  ? Row(
                      children: [
                        Flexible(flex: 4, child: SingleChildScrollView(child: side)),
                        Expanded(flex: 6, child: board),
                      ],
                    )
                  : Column(
                      children: [
                        if (!short) mode,
                        score,
                        if (!short) status,
                        Expanded(child: board),
                        if (!short) TableHint(hint),
                      ],
                    ),
            );
          },
        ),
      ),
    );
  }
}

class _TicTacToeScreenState extends _Duel<TicTacToeScreen> {
  var game = TicTacToe();
  int? cursor;
  @override
  void initState() {
    super.initState();
    bot = widget.vsBot;
  }

  @override
  int get winner => game.winner;
  @override
  int get turn => game.turn;
  @override
  bool get over => game.isOver;
  @override
  String get instruction => bot
      ? 'Ваш ход · крестики'
      : turn == 0
      ? 'Ходят крестики'
      : 'Ходят нолики';
  @override
  void newBoard() {
    game = TicTacToe()..turn = starter;
    cursor = null;
  }

  @override
  void reply() {
    final result = game.botMove();
    if (result != null && game.play(result)) played();
  }

  void place(int i) {
    if (!thinking && game.play(i)) played();
  }

  bool _key(KeyEvent event) {
    final d = gameDirection(event), digit = gameDigit(event.logicalKey);
    if (d != null) {
      setState(() => cursor = moveCursor(cursor ?? 4, 3, 3, d));
    } else if (digit != null) {
      place(digit - 1);
    } else if (gameActivate(event.logicalKey)) {
      place(cursor ?? 4);
    } else {
      return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) => duel(
    context,
    title: 'Крестики-нолики',
    handle: _key,
    hint: 'Нажмите на клетку или выберите её клавишами 1–9',
    board: Center(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: AspectRatio(
          aspectRatio: 1,
          child: TableSurface(
            child: LayoutBuilder(
              builder: (ctx, box) {
                final gap = box.maxWidth * .018;
                return Padding(
                  padding: EdgeInsets.all(gap * 1.4),
                  child: GridView.count(
                    padding: EdgeInsets.zero,
                    crossAxisCount: 3,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: gap,
                    crossAxisSpacing: gap,
                    children: [for (int i = 0; i < 9; i++) _cell(i)],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    ),
  );

  Widget _cell(int i) {
    final p = game.cells[i];
    final win = game.winLine.contains(i);
    final available = p < 0 && !over && !thinking;
    final color = playerColors[p < 0 ? turn : p];
    return Semantics(
      label:
          'Клетка ${i + 1}, ${p < 0
              ? 'пусто'
              : p == 0
              ? 'крестик'
              : 'нолик'}',
      button: available,
      child: MouseRegion(
        onEnter: (_) => setState(() => cursor = i),
        onExit: (_) {
          if (cursor == i) setState(() => cursor = null);
        },
        cursor: available ? SystemMouseCursors.click : SystemMouseCursors.basic,
        child: GestureDetector(
          onTap: available ? () => place(i) : null,
          child: AnimatedContainer(
            duration: gameMotion(context, 135),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              color: Color.alphaBlend(
                color.withValues(
                  alpha: win
                      ? .32
                      : cursor == i && available
                      ? .16
                      : p >= 0
                      ? .09
                      : 0,
                ),
                const Color(0xff121d32),
              ),
              border: Border.all(
                color: win || (cursor == i && available) ? color : const Color(0x23ffffff),
                width: 1.6,
              ),
            ),
            child: p < 0 && (cursor != i || !available)
                ? const SizedBox.expand()
                : TweenAnimationBuilder<double>(
                    key: ValueKey((game, i, p)),
                    tween: Tween(begin: p < 0 ? 1 : 0, end: 1),
                    duration: gameMotion(context, 240),
                    curve: Curves.easeOutCubic,
                    builder: (_, t, _) => CustomPaint(painter: _MarkPainter(p < 0 ? turn : p, t, p < 0, win)),
                  ),
          ),
        ),
      ),
    );
  }
}

/// Ink draws along the actual stroke path instead of scaling a font glyph.
class _MarkPainter extends CustomPainter {
  final int player;
  final double progress;
  final bool ghost, win;
  const _MarkPainter(this.player, this.progress, this.ghost, this.win);
  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final side = size.shortestSide;
    canvas.translate(center.dx, center.dy);
    final color = Color.lerp(playerColors[player], Colors.white, .2)!;
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = side * .073;
    void stroke(Path path) {
      pen.color = color.withValues(alpha: ghost ? .24 : 1);
      if (!ghost) {
        canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = pen.strokeWidth * 1.2
            ..color = color.withValues(alpha: win ? .7 : .31)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, side * .052),
        );
      }
      canvas.drawPath(path, pen);
    }

    if (player == 0) {
      final v = side * .215;
      for (int i = 0; i < 2; i++) {
        final t = (progress * 2 - i).clamp(0.0, 1.0);
        if (t <= 0) continue;
        final x = i == 0 ? -v : v;
        stroke(
          Path()
            ..moveTo(x, -v)
            ..lineTo(x * (1 - 2 * t), v * (2 * t - 1)),
        );
      }
    } else {
      stroke(
        Path()..addArc(
          Rect.fromCircle(center: Offset.zero, radius: side * .26),
          -math.pi * .5,
          math.pi * 2 * progress,
        ),
      );
    }
  }

  @override
  bool shouldRepaint(_MarkPainter old) =>
      old.progress != progress || old.win != win || old.player != player || old.ghost != ghost;
}

class _ConnectFourScreenState extends _Duel<ConnectFourScreen> with SingleTickerProviderStateMixin {
  var game = ConnectFour();
  int? hover;
  (int, int)? dropped;
  late final fall = AnimationController(vsync: this, value: 1, duration: const Duration(milliseconds: 340));
  @override
  void initState() {
    super.initState();
    bot = widget.vsBot;
  }

  @override
  void dispose() {
    fall.dispose();
    super.dispose();
  }

  @override
  int get winner => game.winner;
  @override
  int get turn => game.turn;
  @override
  bool get over => game.isOver;
  @override
  String get instruction => bot ? 'Ваш ход · выберите столбец' : 'Ходит ${playerNames[turn]}';
  @override
  void newBoard() {
    game = ConnectFour()..turn = starter;
    hover = null;
    dropped = null;
    fall.value = 1;
  }

  @override
  void reply() {
    final col = game.botMove();
    if (col != null) _drop(col, computer: true);
  }

  void _drop(int col, {bool computer = false}) {
    if (!computer && (thinking || fall.isAnimating)) return;
    final row = game.drop(col);
    if (row == null) return;
    dropped = (row, col);
    if (!MediaQuery.disableAnimationsOf(context)) {
      fall.duration = Duration(milliseconds: (135 + 88 * math.sqrt(row + 1)).round());
      fall.forward(from: 0);
    }
    played();
  }

  bool _key(KeyEvent event) {
    final d = gameDirection(event), digit = gameDigit(event.logicalKey);
    if (d == AxisDirection.left || d == AxisDirection.right) {
      setState(() => hover = moveCursor(hover ?? 3, 7, 1, d!));
    } else if (digit != null && digit <= 7) {
      _drop(digit - 1);
    } else if (gameActivate(event.logicalKey) || d == AxisDirection.down) {
      _drop(hover ?? 3);
    } else {
      return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) => duel(
    context,
    title: 'Четыре в ряд',
    handle: _key,
    hint: 'Нажмите на столбец или используйте клавиши 1–7',
    board: Center(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: AspectRatio(
          aspectRatio: 7 / 6,
          child: TableSurface(
            shade: const Color(0xff244c88),
            child: LayoutBuilder(
              builder: (context, box) {
                final gap = box.maxWidth * .02;
                return Padding(
                  padding: EdgeInsets.all(gap),
                  child: AnimatedBuilder(
                    animation: fall,
                    builder: (_, child) => CustomPaint(
                      painter: _RackPainter(game, dropped, fall.value, thinking || over ? null : hover),
                      child: child,
                    ),
                    child: Row(
                      children: [
                        for (var col = 0; col < 7; col++)
                          Expanded(
                            child: Semantics(
                              label: 'Столбец ${col + 1}',
                              button: true,
                              child: MouseRegion(
                                cursor: game.canDrop(col) && !thinking
                                    ? SystemMouseCursors.click
                                    : SystemMouseCursors.basic,
                                onEnter: (_) => setState(() => hover = col),
                                onExit: (_) {
                                  if (hover == col) setState(() => hover = null);
                                },
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () => _drop(col),
                                  child: const SizedBox.expand(),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    ),
  );
}

class _RackPainter extends CustomPainter {
  final ConnectFour game;
  final (int, int)? dropped;
  final double progress;
  final int? hover;
  const _RackPainter(this.game, this.dropped, this.progress, this.hover);

  // Uniform acceleration until contact. Two shorter ballistic arcs settle
  // the token without ever letting it penetrate its supporting neighbour.
  double _fall(double t, double distance) {
    if (t <= .7) return distance * (1 - (t / .7) * (t / .7));
    final f = t < .9 ? (t - .7) / .2 : (t - .9) / .1;
    return (t < .9 ? .19 : .035) * 4 * f * (1 - f);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width / 7, h = size.height / 6, r = math.min(w, h) * .414;
    final ink = Paint();
    Offset center(int row, int col) => Offset((col + .5) * w, (row + .5) * h);
    void disc(Offset p, int who, bool win) {
      final color = playerColors[who];
      final bounds = Rect.fromCircle(center: p, radius: r);
      final fill = RadialGradient(
        center: const Alignment(-.36, -.54),
        radius: .78,
        colors: [Color.lerp(color, Colors.white, .42)!, color, Color.lerp(color, Colors.black, .36)!],
        stops: const [0, .6, 1],
      );
      canvas.drawCircle(p, r, Paint()..shader = fill.createShader(bounds));
      final ring = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * .06;
      canvas.drawCircle(p, r * .73, ring..color = const Color(0x50000000));
      canvas.drawArc(
        bounds.deflate(r * .23),
        math.pi * .12,
        math.pi * .75,
        false,
        ring..color = Colors.white38,
      );
      canvas.drawArc(
        bounds.deflate(r * .12),
        math.pi * 1.12,
        math.pi * .47,
        false,
        ring..color = Colors.white54,
      );
      if (win) {
        canvas.drawCircle(
          p,
          r * .94,
          ring
            ..color = Colors.white
            ..strokeWidth = r * .11,
        );
      }
    }

    if (hover != null && progress == 1 && game.canDrop(hover!)) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(hover! * w, 0, w, size.height), Radius.circular(r * .34)),
        ink..color = Colors.white12,
      );
    }
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    final slots = Path();
    for (int row = 0; row < 6; row++) {
      for (int col = 0; col < 7; col++) {
        final p = center(row, col);
        final owner = game.grid[row][col];
        canvas.drawCircle(p.translate(0, r * .06), r * 1.03, ink..color = const Color(0x447fb7f3));
        canvas.drawCircle(p, r, ink..color = const Color(0xff101c32));
        canvas.drawCircle(p.translate(0, r * .045), r * .88, ink..color = const Color(0xff162843));
        if (owner >= 0 && ((row, col) != dropped || progress == 1)) {
          disc(p, owner, progress == 1 && game.winCells.contains((row, col)));
        } else if (progress < 1 && col == dropped?.$2) {
          slots.addOval(Rect.fromCircle(center: p, radius: r));
        } else if (owner < 0 &&
            hover == col &&
            progress == 1 &&
            game.canDrop(col) &&
            (row == 5 || game.grid[row + 1][col] != -1)) {
          canvas.drawCircle(p, r * .9, ink..color = playerColors[game.turn].withValues(alpha: .42));
          canvas.drawCircle(
            p,
            r * .88,
            Paint()
              ..color = playerColors[game.turn]
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2,
          );
        }
      }
    }
    if (dropped != null && progress < 1) {
      final (row, col) = dropped!;
      canvas.clipPath(slots);
      disc(center(row, col).translate(0, -h * _fall(progress, row + 1.0)), game.grid[row][col], false);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RackPainter old) => true;
}

class DotsAndBoxesScreen extends StatefulWidget {
  final int players;
  const DotsAndBoxesScreen({super.key, required this.players});
  @override
  State<DotsAndBoxesScreen> createState() => _DotsAndBoxesScreenState();
}

typedef _Edge = ({bool horizontal, int r, int c});

class _DotsAndBoxesScreenState extends State<DotsAndBoxesScreen> {
  int get size => widget.players <= 2 ? 4 : 5;
  late var game = DotsAndBoxes(size: size, players: widget.players);
  _Edge? hover;
  int bonus = 0;
  Timer? pending;
  @override
  void dispose() {
    pending?.cancel();
    super.dispose();
  }

  void _restart() {
    pending?.cancel();
    setState(() {
      game = DotsAndBoxes(size: size, players: widget.players);
      hover = null;
      bonus = 0;
    });
  }

  void _draw(_Edge edge) {
    final closed = game.draw(isHorizontal: edge.horizontal, r: edge.r, c: edge.c);
    if (closed < 0) return;
    if (closed > 0) {
      HapticFeedback.mediumImpact();
    } else {
      HapticFeedback.selectionClick();
    }
    setState(() => bonus = closed);
    if (!game.isOver) return;
    final leaders = game.leaders;
    pending = Timer(const Duration(milliseconds: 630), () {
      if (!mounted) return;
      showResult(
        context,
        title: leaders.length == 1
            ? 'Победил ${playerNames[leaders.first]}!'
            : 'Ничья · ${leaders.map((p) => playerNames[p]).join(' и ')}',
        subtitle: 'Квадратов  ${game.scores.join(' : ')}',
        onAgain: _restart,
      );
    });
  }

  bool _key(KeyEvent event) {
    final d = gameDirection(event);
    final e = hover ?? (horizontal: true, r: 0, c: 0);
    if (gameActivate(event.logicalKey)) {
      _draw(e);
    } else if (event.logicalKey == LogicalKeyboardKey.keyR) {
      setState(
        () => hover = (
          horizontal: !e.horizontal,
          r: math.min(e.r, e.horizontal ? size - 1 : size),
          c: math.min(e.c, e.horizontal ? size : size - 1),
        ),
      );
    } else if (d != null) {
      final width = e.horizontal ? size : size + 1;
      final index = moveCursor(e.r * width + e.c, width, e.horizontal ? size + 1 : size, d);
      setState(() => hover = (horizontal: e.horizontal, r: index ~/ width, c: index % width));
    } else {
      return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) => GameScaffold(
    title: 'Точки и квадраты',
    canPause: !game.isOver,
    confirmRestart: !game.isOver,
    onRestart: _restart,
    body: TableControls(
      handle: _key,
      child: Column(
        children: [
          ScoreRow(scores: game.scores, active: game.isOver ? -1 : game.turn),
          TurnBanner(
            player: game.isOver ? -1 : game.turn,
            text: game.isOver
                ? 'Поле заполнено'
                : bonus > 0
                ? '+$bonus · ${playerNames[game.turn]} ходит ещё'
                : 'Ходит ${playerNames[game.turn]} · соедините две точки',
          ),
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: AspectRatio(
                  aspectRatio: 1,
                  child: TableSurface(
                    shade: const Color(0xff1b2c40),
                    child: LayoutBuilder(builder: (_, box) => _board(box.maxWidth)),
                  ),
                ),
              ),
            ),
          ),
          if (MediaQuery.sizeOf(context).height > 510)
            const TableHint('Выберите ребро · R меняет направление, Enter ставит линию'),
        ],
      ),
    ),
  );

  Widget _board(double side) {
    final unit = side / (size + .56), inset = .28 * unit;
    final hit = .46 * unit, dot = .14 * unit;
    Widget line(_Edge e) {
      final owner = (e.horizontal ? game.horizontal : game.vertical)[e.r][e.c];
      final available = owner < 0;
      final active = e == hover && available;
      final height = (available && !active ? .032 : .082) * unit;
      return Positioned(
        left: inset + e.c * unit - (e.horizontal ? -hit / 2 : hit / 2),
        top: inset + e.r * unit - (e.horizontal ? hit / 2 : -hit / 2),
        width: e.horizontal ? unit - hit : hit,
        height: e.horizontal ? hit : unit - hit,
        child: MouseRegion(
          cursor: available ? SystemMouseCursors.click : SystemMouseCursors.basic,
          onEnter: (_) => setState(() => hover = e),
          onExit: (_) {
            if (hover == e) setState(() => hover = null);
          },
          child: GestureDetector(
            onTap: available ? () => _draw(e) : null,
            behavior: HitTestBehavior.opaque,
            child: OverflowBox(
              minWidth: 0,
              minHeight: 0,
              maxWidth: unit,
              maxHeight: unit,
              child: AnimatedContainer(
                duration: gameMotion(context, 140),
                width: e.horizontal ? unit : height,
                height: e.horizontal ? height : unit,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(unit * .1),
                  color: available
                      ? (active ? playerColors[game.turn].withValues(alpha: .66) : Colors.white24)
                      : playerColors[owner],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Stack(
      children: [
        for (int r = 0; r < size; r++)
          for (int c = 0; c < size; c++)
            if (game.boxes[r][c] >= 0)
              Positioned(
                key: ValueKey((game, r, c)),
                left: inset + (c + .08) * unit,
                top: inset + (r + .08) * unit,
                width: unit * .84,
                height: unit * .84,
                child: IgnorePointer(
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: 1),
                    duration: gameMotion(context, 260),
                    curve: Curves.easeOutBack,
                    builder: (_, t, child) => Transform.scale(scale: t, child: child),
                    child: Container(
                      decoration: BoxDecoration(
                        color: playerColors[game.boxes[r][c]].withValues(alpha: .28),
                        borderRadius: BorderRadius.circular(unit * .08),
                      ),
                      child: Center(
                        child: Text(
                          '${game.boxes[r][c] + 1}',
                          style: TextStyle(
                            fontSize: unit * .28,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
        for (int r = 0; r <= size; r++)
          for (int c = 0; c < size; c++) line((horizontal: true, r: r, c: c)),
        for (int r = 0; r < size; r++)
          for (int c = 0; c <= size; c++) line((horizontal: false, r: r, c: c)),
        for (int r = 0; r <= size; r++)
          for (int c = 0; c <= size; c++)
            Positioned(
              left: inset + c * unit - dot / 2,
              top: inset + r * unit - dot / 2,
              width: dot,
              height: dot,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white38, width: dot * .12),
                    gradient: const LinearGradient(
                      colors: [Colors.white, Color(0xffa9c6e9)],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    ),
                  ),
                ),
              ),
            ),
      ],
    );
  }
}
