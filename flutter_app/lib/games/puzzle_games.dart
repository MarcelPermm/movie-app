import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';
import 'game_artwork.dart';
import 'games_common.dart';
import 'puzzle_logic.dart';

class _PuzzleBoard extends StatelessWidget {
  final Widget choices, status, footer;
  final int cols, rows;
  final Widget Function(int) tile;
  final double aspect;
  const _PuzzleBoard({
    required this.cols,
    required this.rows,
    required this.tile,
    required this.choices,
    required this.status,
    required this.footer,
    this.aspect = 1,
  });
  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 740),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
        child: LayoutBuilder(
          builder: (context, box) {
            final flat = box.maxHeight < 410 && box.maxWidth >= 520;
            final board = Center(
              child: AspectRatio(
                aspectRatio: cols * aspect / rows,
                child: GridView.builder(
                  primary: false,
                  padding: EdgeInsets.zero,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: cols,
                    childAspectRatio: aspect,
                  ),
                  itemCount: rows * cols,
                  itemBuilder: (_, i) => tile(i),
                ),
              ),
            );
            final selector = FittedBox(fit: BoxFit.scaleDown, child: choices);
            if (flat) {
              return Row(
                children: [
                  Expanded(child: board),
                  const SizedBox(width: 12),
                  SizedBox(
                    width: box.maxWidth * .39,
                    child: SingleChildScrollView(
                      child: Column(
                        children: [
                          selector,
                          const SizedBox(height: 12),
                          status,
                          const SizedBox(height: 12),
                          footer,
                        ],
                      ),
                    ),
                  ),
                ],
              );
            }
            return Column(
              children: [
                selector,
                const SizedBox(height: 8),
                status,
                Expanded(
                  child: Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: board),
                ),
                footer,
              ],
            );
          },
        ),
      ),
    ),
  );
}

class CircuitScreen extends StatefulWidget {
  const CircuitScreen({super.key});
  @override
  State<CircuitScreen> createState() => _CircuitScreenState();
}

class _CircuitScreenState extends State<CircuitScreen> {
  int _side = 4;
  late int _seed = math.Random().nextInt(1 << 30);
  late Circuit _board = Circuit(_side, _seed);
  int? _hint;
  String get _recordKey => 'circuit_$_side';
  void _fresh({int? size, bool repeat = false}) {
    setState(() {
      _hint = null;
      if (!repeat) _seed++;
      if (size != null) _side = size;
      _board = Circuit(_side, _seed);
    });
  }

  void _edit(void Function() change) {
    if (_board.won) return;
    setState(() {
      _hint = null;
      change();
    });
    HapticFeedback.selectionClick();
    if (!_board.won) return;
    final record = _board.hints == 0 && BestScore.submit(_recordKey, _board.moves, lowerIsBetter: true);
    showResult(
      context,
      title: 'Сеть под напряжением!',
      subtitle: 'Ходов  ${_board.moves}   ·   Подсказок  ${_board.hints}${record ? '\nНовый рекорд' : ''}',
      onAgain: _fresh,
    );
  }

  @override
  Widget build(BuildContext context) {
    final b = _board;
    const mint = Color(0xFF56FAD7);
    final best = BestScore.get(_recordKey);
    return GameScaffold(
      title: 'Контакт',
      canPause: !b.won,
      confirmRestart: !b.won,
      onRestart: () => _fresh(repeat: true),
      body: _PuzzleBoard(
        cols: _side,
        rows: _side,
        choices: SegmentedButton<int>(
          showSelectedIcon: false,
          segments: [for (int n = 3; n <= 6; n++) ButtonSegment(value: n, label: Text('$n×$n'))],
          selected: {_side},
          onSelectionChanged: (v) => _fresh(size: v.first),
        ),
        status: Column(
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                'Горит ${b.live.length} из ${b.pieces.length}    ·    Ходов ${b.moves}${best == 0 ? '' : '    ·    Рекорд $best'}',
                style: AppText.number(18),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Поворачивай провода, чтобы зажечь все узлы.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textDim),
            ),
          ],
        ),
        tile: (i) {
          final active = b.live.contains(i);
          return Padding(
            padding: const EdgeInsets.all(1.4),
            child: Semantics(
              label: 'Узел ${i + 1}${active ? ', горит' : ''}',
              child: Material(
                color: active ? const Color(0xFF103E48) : const Color(0xFF17243C),
                borderRadius: BorderRadius.circular(10),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => _edit(() => b.turn(i)),
                  child: TweenAnimationBuilder<double>(
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 180),
                    tween: Tween(end: active ? 1 : 0),
                    builder: (_, t, _) => CustomPaint(
                      painter: _Wire(
                        b.pieces[i],
                        Color.lerp(const Color(0xFF7592B5), mint, t)!,
                        i == b.source,
                        _hint == i,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
        footer: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: 'Отменить ход',
                onPressed: b.moves == 0 ? null : () => _edit(b.undo),
                icon: const Icon(Icons.undo_rounded),
              ),
              TextButton.icon(
                onPressed: () => _edit(() {
                  _hint = b.hint();
                }),
                icon: const Icon(Icons.lightbulb_outline_rounded),
                label: const Text('Подсказка'),
              ),
              const SizedBox(width: 8),
              FilledButton.tonal(onPressed: _fresh, child: const Text('Новая сеть')),
            ],
          ),
        ),
      ),
    );
  }
}

class _Wire extends CustomPainter {
  final int ports;
  final Color color;
  final bool source, hint;
  _Wire(this.ports, this.color, this.source, this.hint);
  @override
  bool shouldRepaint(_Wire old) =>
      ports != old.ports || color != old.color || hint != old.hint || source != old.source;
  @override
  void paint(Canvas c, Size s) {
    final center = s.center(Offset.zero);
    final r = s.shortestSide * .5;
    final p = Paint()
      ..color = color
      ..strokeWidth = r * .19;
    for (int d = 0; d < 4; d++) {
      if ((ports & (1 << d)) == 0) continue;
      final end = [Offset(r, 0), Offset(r * 2, r), Offset(r, r * 2), Offset(0, r)][d];
      c.drawLine(center, end, p);
    }
    c.drawCircle(
      center,
      r * .77,
      Paint()
        ..shader = RadialGradient(
          colors: [color.withValues(alpha: .42), color.withValues(alpha: 0)],
        ).createShader(Rect.fromCircle(center: center, radius: r * .77)),
    );
    if (source) {
      c.drawCircle(center, r * .52, Paint()..color = const Color(0xFFFFD25F));
      c.translate(r, r);
      c.scale(r);
      c.drawPath(
        Path()
          ..moveTo(.07, -.38)
          ..lineTo(-.22, .06)
          ..lineTo(-.03, .06)
          ..lineTo(-.08, .38)
          ..lineTo(.23, -.07)
          ..lineTo(.03, -.07)
          ..close(),
        Paint()..color = const Color(0xFF0D2339),
      );
    } else {
      c.drawCircle(center, r * .31, p);
      c.drawCircle(center, r * .17, Paint()..color = const Color(0xFF102035));
    }
    if (hint) {
      final a = source ? Offset.zero : center;
      c.drawCircle(
        a,
        source ? .68 : r * .52,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = source ? .06 : r * .06
          ..color = Colors.white,
      );
    }
  }
}

class PairsScreen extends StatefulWidget {
  final int players;
  const PairsScreen({super.key, required this.players});
  @override
  State<PairsScreen> createState() => _PairsScreenState();
}

class _PairsScreenState extends State<PairsScreen> {
  int _pairs = 8;
  late PairDeck _deck = _deal();
  Timer? _timer;
  String get _recordKey => 'pairs_$_pairs';
  PairDeck _deal() {
    final symbols = [...Cover.values]..shuffle();
    return PairDeck(widget.players, symbols.take(_pairs).map((a) => a.index).toList());
  }

  void _reset([int? count]) {
    _timer?.cancel();
    setState(() {
      if (count != null) _pairs = count;
      _deck = _deal();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _flip(int i) {
    if (!_deck.flip(i)) return;
    HapticFeedback.selectionClick();
    setState(() {});
    if (!_deck.comparing) return;
    final match = _deck.cards[i] == _deck.cards[_deck.first!];
    _timer = Timer(Duration(milliseconds: match ? 470 : 970), () {
      setState(_deck.resolve);
      if (!_deck.won) return;
      final scores = _deck.scores;
      final solo = widget.players == 1;
      final best = solo && BestScore.submit(_recordKey, _deck.attempts, lowerIsBetter: true);
      final title = solo
          ? 'Все пары найдены!'
          : scores[0] == scores[1]
          ? 'Ничья!'
          : 'Победил ${playerNames[scores[0] > scores[1] ? 0 : 1]}!';
      showResult(
        context,
        title: title,
        subtitle: solo ? 'Попыток  ${_deck.attempts}${best ? '\nНовый рекорд' : ''}' : scores.join('   ·   '),
        onAgain: _reset,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final cols = _pairs == 6
        ? 3
        : _pairs == 8
        ? 4
        : 5;
    final b = _deck;
    final solo = widget.players == 1;
    final best = BestScore.get(_recordKey);
    return GameScaffold(
      title: 'Найди пару',
      canPause: !b.won && !b.comparing,
      confirmRestart: !b.won,
      onRestart: _reset,
      body: _PuzzleBoard(
        cols: cols,
        rows: b.cards.length ~/ cols,
        aspect: 1.15,
        choices: SegmentedButton<int>(
          showSelectedIcon: false,
          selected: {_pairs},
          segments: [
            for (final n in [6, 8, 10, 15]) ButtonSegment(value: n, label: Text('$n пар')),
          ],
          onSelectionChanged: (s) => _reset(s.first),
        ),
        status: solo
            ? FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  'Пары ${b.scores.first}/$_pairs   ·   Попытки ${b.attempts}${best == 0 ? '' : '   ·   Рекорд $best'}',
                  style: AppText.number(17),
                ),
              )
            : ScoreRow(scores: b.scores, active: b.active),
        tile: (i) {
          final face = b.showing(i), matched = b.found.contains(i);
          return Padding(
            padding: const EdgeInsets.all(3),
            child: Semantics(
              label: matched ? 'Пара найдена' : 'Карта ${i + 1}',
              button: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _flip(i),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: face ? 1 : 0),
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 275),
                  curve: Curves.easeInOut,
                  builder: (ctx, t, _) => Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.identity()
                      ..setEntry(3, 2, .0016)
                      ..rotateY(math.pi * (t < .5 ? t : t - 1)),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: t < .5
                          ? DecoratedBox(
                              decoration: const BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [Color(0xFF6650CE), Color(0xFF28255D)],
                                ),
                              ),
                              child: FittedBox(
                                fit: BoxFit.contain,
                                child: Padding(
                                  padding: const EdgeInsets.all(9),
                                  child: Text('${i + 1}', style: AppText.number(18, color: Colors.white70)),
                                ),
                              ),
                            )
                          : Stack(
                              fit: StackFit.expand,
                              children: [
                                GameArtwork(Cover.values[b.cards[i]]),
                                if (matched)
                                  const ColoredBox(
                                    color: Color(0x85091929),
                                    child: Center(
                                      child: Icon(Icons.check_circle_rounded, color: Color(0xFF71FDC6)),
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
        },
        footer: Text(
          solo
              ? 'Открывай по две карты. Найди все пары за минимум попыток.'
              : 'Ходит ${playerNames[b.active]}. Нашёл пару — ходишь ещё раз.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 16, color: AppColors.text),
        ),
      ),
    );
  }
}
