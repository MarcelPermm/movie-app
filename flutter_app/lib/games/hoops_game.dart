import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show kPrimaryButton;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../theme.dart';
import 'games_common.dart';
import 'hoops_physics.dart';

part 'hoops_art.dart';

class HoopsScreen extends StatefulWidget {
  final int players;
  const HoopsScreen({super.key, required this.players}) : assert(players == 1 || players == 2);
  @override
  State<HoopsScreen> createState() => _HoopsScreenState();
}

class _HoopsScreenState extends State<HoopsScreen> with SingleTickerProviderStateMixin {
  late HoopsMatch match = HoopsMatch(widget.players);
  late final Ticker ticker = createTicker(frame);
  HoopsBall? ball;
  Timer? interval;
  Duration previous = Duration.zero;
  int? pointer, points;
  Offset start = Offset.zero, aim = Offset.zero;
  List<Offset> dots = [];
  final trail = <Offset>[];
  int best = BestScore.get('hoops');
  bool newBest = false;
  bool get solo => widget.players == 1;
  int get current => match.throws - (points == null ? 0 : 1);
  int get player => current % widget.players;
  int get round => current ~/ widget.players;
  Offset get spot => HoopsMatch.spots[round];

  @override
  void dispose() {
    ticker.dispose();
    interval?.cancel();
    super.dispose();
  }

  void clear() {
    pointer = null;
    dots = [];
    aim = Offset.zero;
  }

  void restart() => setState(() {
    interval?.cancel();
    ticker.stop();
    match = HoopsMatch(widget.players);
    points = null;
    ball = null;
    newBest = false;
    trail.clear();
    clear();
  });

  void frame(Duration elapsed) {
    final b = ball!;
    b.step(math.min(.15, (elapsed - previous).inMicroseconds / 1e6));
    previous = elapsed;
    trail.add(b.pos);
    if (trail.length > 8) trail.removeAt(0);
    if (points == null && (b.made || b.done || b.floorTime != null)) {
      points = match.record(b.made);
      if (b.made) HapticFeedback.mediumImpact();
      if (solo && match.scores.first > best) {
        newBest = true;
        best = match.scores.first;
        BestScore.submit('hoops', best);
      }
    }
    if (b.done) {
      ticker.stop();
      interval = Timer(Duration(milliseconds: b.made ? 280 : 640), next);
    }
    setState(() {});
  }

  void next() {
    if (!mounted) return;
    if (match.over) {
      final w = match.winner;
      showResult(
        context,
        title: solo
            ? (newBest ? 'Новый рекорд!' : 'Серия завершена')
            : w < 0
            ? 'Ничья'
            : 'Победил ${playerNames[w]}!',
        subtitle: solo
            ? 'Очки  ${match.scores.first}   ·   Рекорд  $best'
            : '${playerNames[0]}  ${match.scores.first} — ${match.scores.last}  ${playerNames[1]}',
        onAgain: restart,
      );
      return;
    }
    setState(() {
      points = null;
      ball = null;
      trail.clear();
    });
  }

  String get label {
    if (points == 0) return 'Мимо';
    if (points != null) {
      final how = ball!.boards > 0
          ? 'От щита'
          : ball!.rimHits > 0
          ? 'В корзине'
          : 'Чистое попадание';
      return '$how  +$points${match.combo > 1 ? "  ·  Серия ${match.combo}" : ""}';
    }
    final who = solo ? 'Бросок' : playerNames[player];
    return '$who  ${round + 1} из ${HoopsMatch.spots.length}';
  }

  Widget court(BuildContext context, BoxConstraints box) {
    final scale = math.max(.01, math.min((box.maxWidth - 24) / 500, (box.maxHeight - 12) / 442));
    final distance = math.min(186.0, 164 * scale);
    void adjust(Offset p) {
      final d = p - start;
      aim = d * (HoopsBall.maxSpeed / math.max(distance, d.distance));
      dots = aim.dy < -90 ? HoopsBall.preview(spot, aim) : [];
    }

    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) {
        if (pointer != null || ball != null || e.buttons != kPrimaryButton) return;
        pointer = e.pointer;
        start = e.localPosition;
      },
      onPointerMove: (e) {
        if (pointer == e.pointer) setState(() => adjust(e.localPosition));
      },
      onPointerCancel: (e) {
        if (pointer == e.pointer) setState(clear);
      },
      onPointerUp: (e) {
        if (pointer != e.pointer) return;
        adjust(e.localPosition);
        if (dots.isNotEmpty) {
          ball = HoopsBall(spot, aim);
          previous = Duration.zero;
          ticker.start();
          HapticFeedback.lightImpact();
        }
        setState(clear);
      },
      child: Center(
        child: SizedBox(
          key: const ValueKey('hoops-court'),
          width: 500 * scale,
          height: 442 * scale,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(19),
            child: CustomPaint(
              foregroundPainter: _Shot(spot, ball, trail, dots, aim),
              child: RepaintBoundary(child: CustomPaint(isComplex: true, painter: _Sunset())),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final small = MediaQuery.sizeOf(context).height < 500;
    final hint = pointer != null
        ? (dots.isEmpty
              ? 'Потяни вверх для броска'
              : 'Сила ${(100 * aim.distance / HoopsBall.maxSpeed).round()}%   ·   Отпусти для броска')
        : ball == null
        ? 'Веди вверх к кольцу и отпусти. Начни в любой точке'
        : solo
        ? 'За попадания подряд  +2, +3, затем +4'
        : 'По 2 очка за попадание. Позиции одинаковые';
    return GameScaffold(
      title: 'Баскетбол',
      onRestart: restart,
      body: Column(
        children: [
          ScoreRow(
            scores: solo ? [match.scores.first, best] : match.scores,
            active: player,
            names: solo ? ['Очки', 'Рекорд'] : null,
          ),
          TurnBanner(player: player, text: label),
          Expanded(child: LayoutBuilder(builder: court)),
          Padding(
            padding: EdgeInsets.fromLTRB(12, 2, 12, small ? 3 : 15),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                hint,
                style: TextStyle(color: pointer != null ? AppColors.gold : AppColors.text, fontSize: 15),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
