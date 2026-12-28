import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';
import 'games_common.dart';
import 'logic_action.dart';
import 'tabletop_controls.dart';

enum _Stage { setup, cover, aim }

class BattleshipScreen extends StatefulWidget {
  const BattleshipScreen({super.key});
  @override
  State<BattleshipScreen> createState() => _BattleshipScreenState();
}

class _BattleshipScreenState extends State<BattleshipScreen> {
  final rng = math.Random();
  late var game = Battleship(rng);
  int holder = 0;
  _Stage stage = _Stage.setup;
  bool ready = false;
  String? flash;
  Timer? pending;
  (int, int)? last;
  int? cursor;
  bool get locked => pending?.isActive ?? false;

  @override
  void dispose() {
    pending?.cancel();
    super.dispose();
  }

  void _restart() {
    pending?.cancel();
    setState(() {
      game = Battleship(rng);
      holder = 0;
      stage = _Stage.setup;
      ready = false;
      flash = null;
      cursor = null;
      last = null;
    });
  }

  void _reshuffle() => setState(() {
    game.fleets[holder] = Fleet.random(rng);
    flash = null;
  });
  void _setupReady() => setState(() {
    if (holder == 1) ready = true;
    holder = 1 - holder;
    flash = null;
    stage = _Stage.cover;
  });
  void _uncover() => setState(() => stage = ready ? _Stage.aim : _Stage.setup);
  void _fire(int x, int y) {
    if (locked || stage != _Stage.aim || holder != game.turn || game.winner >= 0) return;
    final r = game.fire(x, y);
    if (r == Shot.repeat) return;
    HapticFeedback.mediumImpact();
    setState(() {
      last = (x, y);
      flash = switch (r) {
        Shot.miss => 'Мимо · ход соперника',
        Shot.hit => 'Попадание! Стреляйте ещё',
        Shot.sunk => 'Потоплен! Стреляйте ещё',
        Shot.repeat => null,
      };
    });
    final winner = game.winner;
    if (winner >= 0) {
      pending = Timer(const Duration(milliseconds: 740), () {
        if (mounted) {
          showResult(
            context,
            title: 'Победил ${playerNames[winner]}!',
            color: playerColors[winner],
            onAgain: _restart,
          );
        }
      });
    } else if (r == Shot.miss) {
      // The logical turn already changed. The player must see only their own
      // fleet until the transfer screen completely covers both boards.
      pending = Timer(const Duration(milliseconds: 900), () {
        if (!mounted) return;
        setState(() {
          holder = game.turn;
          last = null;
          flash = null;
          cursor = null;
          stage = _Stage.cover;
        });
      });
    }
  }

  bool _key(KeyEvent e) {
    if (locked || e is KeyRepeatEvent && stage != _Stage.aim) return false;
    final k = e.logicalKey;
    if (stage == _Stage.aim) {
      final d = gameDirection(e);
      if (d != null) {
        setState(() => cursor = moveCursor(cursor ?? 44, 10, 10, d));
      } else if (gameActivate(k) && cursor != null) {
        _fire(cursor! % 10, cursor! ~/ 10);
      } else {
        return false;
      }
    } else if (stage == _Stage.setup && e.physicalKey == PhysicalKeyboardKey.keyR) {
      _reshuffle();
    } else if (gameActivate(k)) {
      if (stage == _Stage.cover) {
        _uncover();
      } else {
        _setupReady();
      }
    } else {
      return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) => GameScaffold(
    title: 'Морской бой',
    canPause: !locked && game.winner < 0,
    confirmRestart: game.winner < 0,
    onRestart: _restart,
    body: TableControls(
      handle: _key,
      child: switch (stage) {
        _Stage.cover => _cover(),
        _Stage.setup => _setup(),
        _Stage.aim => _aim(),
      },
    ),
  );

  Widget _cover() {
    final color = playerColors[holder];
    return InkWell(
      onTap: _uncover,
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          gradient: RadialGradient(radius: .88, colors: [color.withValues(alpha: .16), AppColors.bg]),
        ),
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: color.withValues(alpha: .33)),
                    color: color.withValues(alpha: .09),
                  ),
                  child: Icon(Icons.visibility_off_outlined, size: 42, color: color),
                ),
                const SizedBox(height: 20),
                Text('Передай телефон', style: TextStyle(color: AppColors.textDim, fontSize: 16)),
                Text(
                  playerNames[holder],
                  style: TextStyle(color: color, fontSize: 32, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 14),
                Text(
                  ready
                      ? 'Откройте поле, когда соперник отвернётся'
                      : 'Проверьте расстановку, пока соперник не видит',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textDim),
                ),
                const SizedBox(height: 16),
                FilledButton(onPressed: _uncover, child: const Text('Открыть поле')),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _relocate((int, int) from, (int, int) to) {
    final fleet = game.fleets[holder];
    final ship = fleet.shipAt(from.$1, from.$2);
    if (ship == null) return;
    final cells = [
      for (final (x, y) in ship.cells)
        if (from == to)
          (from.$1 - (y - from.$2), from.$2 + (x - from.$1))
        else
          (x + to.$1 - from.$1, y + to.$2 - from.$2),
    ];
    for (final (x, y) in cells) {
      if (x < 0 ||
          y < 0 ||
          x >= 10 ||
          y >= 10 ||
          fleet.ships.any(
            (s) => s != ship && s.cells.any((p) => (p.$1 - x).abs() <= 1 && (p.$2 - y).abs() <= 1),
          )) {
        setState(() => flash = 'Оставьте зазор в одну клетку');
        HapticFeedback.selectionClick();
        return;
      }
    }
    setState(() {
      fleet.ships[fleet.ships.indexOf(ship)] = Ship(cells);
      flash = null;
    });
  }

  Widget _setup() => Column(
    children: [
      TurnBanner(player: holder, text: '${playerNames[holder]} · твои корабли'),
      Expanded(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: _Grid(fleet: game.fleets[holder], showShips: true, onMove: _relocate),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: TableHint(flash ?? 'Перетащите корабль или нажмите, чтобы повернуть'),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _reshuffle,
                  style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8)),
                  child: const FittedBox(fit: BoxFit.scaleDown, child: Text('Перемешать')),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: _setupReady,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.gold,
                    foregroundColor: AppColors.onGold,
                  ),
                  child: const Text('Готово'),
                ),
              ),
            ],
          ),
        ),
      ),
    ],
  );

  Widget _aim() {
    final enemy = game.fleets[1 - holder];
    final left = enemy.ships.where((s) => !s.sunk).length;
    final target = _Grid(
      key: ValueKey('target-$holder'),
      fleet: enemy,
      showShips: false,
      onTap: locked ? null : _fire,
      last: last,
      cursor: cursor,
    );
    final home = _Grid(key: ValueKey('home-$holder'), fleet: game.fleets[holder], showShips: true);
    return Column(
      children: [
        TurnBanner(player: holder, text: flash ?? 'Стреляет ${playerNames[holder]} · целей осталось $left'),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 2, 12, 12),
            child: LayoutBuilder(
              builder: (_, box) {
                final wide = box.maxWidth > box.maxHeight * 1.1;
                return Flex(
                  direction: wide ? Axis.horizontal : Axis.vertical,
                  children: [
                    Expanded(
                      flex: wide ? 5 : 3,
                      child: Center(child: target),
                    ),
                    SizedBox(width: wide ? 18 : 0, height: wide ? 0 : 5),
                    Expanded(
                      flex: wide ? 3 : 1,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text('Твоё поле', style: TextStyle(color: AppColors.textDim, fontSize: 12)),
                          const SizedBox(height: 4),
                          Flexible(child: home),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _Grid extends StatefulWidget {
  final Fleet fleet;
  final bool showShips;
  final void Function(int, int)? onTap;
  final void Function((int, int), (int, int))? onMove;
  final (int, int)? last;
  final int? cursor;
  const _Grid({
    super.key,
    required this.fleet,
    required this.showShips,
    this.onTap,
    this.onMove,
    this.last,
    this.cursor,
  });
  @override
  State<_Grid> createState() => _GridState();
}

class _GridState extends State<_Grid> {
  (int, int)? hover, start;
  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: 1,
    child: LayoutBuilder(
      builder: (_, box) {
        final side = box.maxWidth;
        final cell = side / 11;
        (int, int)? locate(Offset pos) {
          final x = (pos.dx / cell - .8).floor(), y = (pos.dy / cell - .8).floor();
          return x < 0 || y < 0 || x >= 10 || y >= 10 ? null : (x, y);
        }

        final keyboard = widget.cursor;
        return MouseRegion(
          cursor: widget.onTap != null
              ? SystemMouseCursors.precise
              : widget.onMove != null
              ? SystemMouseCursors.grab
              : SystemMouseCursors.basic,
          onHover: (e) {
            final next = locate(e.localPosition);
            if (hover != next) setState(() => hover = next);
          },
          onExit: (_) => setState(() => hover = null),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (e) {
              final p = locate(e.localPosition);
              if (p == null) return;
              widget.onTap?.call(p.$1, p.$2);
              widget.onMove?.call(p, p);
            },
            onPanDown: widget.onMove == null ? null : (e) => start = locate(e.localPosition),
            onPanUpdate: widget.onMove == null
                ? null
                : (e) => setState(() => hover = locate(e.localPosition)),
            onPanEnd: widget.onMove == null
                ? null
                : (e) {
                    final from = start, to = hover;
                    if (from != null && to != null && from != to) widget.onMove!(from, to);
                    setState(() {
                      start = null;
                      hover = null;
                    });
                  },
            child: TweenAnimationBuilder<double>(
              key: ValueKey((widget.fleet, widget.last)),
              tween: Tween(begin: 0, end: 1),
              duration: gameMotion(context, 440),
              builder: (_, progress, _) => CustomPaint(
                painter: _Sea(
                  widget.fleet,
                  widget.showShips,
                  widget.last,
                  progress,
                  widget.onTap == null && widget.onMove == null
                      ? null
                      : hover ?? (keyboard == null ? null : (keyboard % 10, keyboard ~/ 10)),
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}

/// A ship is one continuous silhouette. Never draw an undamaged enemy cell.
class _Sea extends CustomPainter {
  final Fleet fleet;
  final bool show;
  final (int, int)? last, hover;
  final double t;
  const _Sea(this.fleet, this.show, this.last, this.t, this.hover);
  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.width / 11;
    final area = Offset.zero & size;
    final frame = RRect.fromRectAndRadius(area, Radius.circular(cell * .4));
    canvas.drawRRect(
      frame,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xff183b54), Color(0xff102e49), Color(0xff0b1a35)],
        ).createShader(area),
    );
    canvas.drawRRect(
      frame,
      Paint()
        ..color = const Color(0x4436b9de)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
    canvas.save();
    canvas.translate(cell * .8, cell * .8);
    Offset center(int x, int y) => Offset((x + .5) * cell, (y + .5) * cell);
    final normal = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = cell * .02
      ..color = const Color(0x3355b6d6);
    for (var i = 0; i <= 10; i++) {
      canvas.drawLine(Offset(0, i * cell), Offset(cell * 10, i * cell), normal);
      canvas.drawLine(Offset(i * cell, 0), Offset(i * cell, cell * 10), normal);
    }
    if (cell >= 11) {
      void label(String text, Offset p) {
        final tp = TextPainter(
          text: TextSpan(
            text: text,
            style: TextStyle(
              color: const Color(0xff97c5de),
              fontFamily: AppTheme.spec.bodyFont,
              fontSize: cell * .36,
              fontWeight: FontWeight.bold,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, p - Offset(tp.width / 2, tp.height / 2));
        tp.dispose();
      }

      for (int i = 0; i < 10; i++) {
        label('АБВГДЕЖЗИК'[i], Offset((i + .5) * cell, -cell * .37));
        label('${i + 1}', Offset(-cell * .39, (i + .5) * cell));
      }
    }
    const foam = Color(0xff88f2ff);
    final fill = Paint();
    for (int y = 0; y < 10; y++) {
      for (int x = 0; x < 10; x++) {
        if ((3 * x + 7 * y) % 8 == 1) {
          final mid = center(x, y);
          for (final v in [-.06, .06]) {
            final offset = mid.translate(0, cell * v);
            canvas.drawLine(
              offset.translate(-.14 * cell, 0),
              offset.translate(.14 * cell, 0),
              Paint()
                ..color = const Color(0x255ac2e2)
                ..strokeCap = StrokeCap.round
                ..strokeWidth = cell * .039,
            );
          }
        }
      }
    }
    for (final s in fleet.ships) {
      if (!show && !s.sunk) continue;
      final a = s.cells.first, b = s.cells.last;
      final vertical = a.$1 == b.$1 && s.cells.length > 1;
      canvas.save();
      final origin = center(math.min(a.$1, b.$1), math.min(a.$2, b.$2));
      canvas.translate(origin.dx, origin.dy);
      if (vertical) canvas.rotate(math.pi * .5);
      canvas.scale(cell);
      final length = s.cells.length - .22;
      final hull = Path()
        ..moveTo(-.36, -.22)
        ..quadraticBezierTo(-.33, -.33, -.20, -.33)
        ..lineTo(length - .74, -.33)
        ..quadraticBezierTo(length - .50, -.28, length - .36, 0)
        ..quadraticBezierTo(length - .50, .28, length - .74, .33)
        ..lineTo(-.20, .33)
        ..quadraticBezierTo(-.33, .33, -.36, .22)
        ..close();
      canvas.drawPath(hull.shift(const Offset(0, .07)), fill..color = Colors.black38);
      canvas.drawPath(
        hull,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: s.sunk
                ? const [Color(0xffa44156), Color(0xff692334)]
                : const [Color(0xffeafaff), Color(0xff79a8c6)],
          ).createShader(hull.getBounds()),
      );
      for (int i = 0; i < s.cells.length; i++) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(i.toDouble() - .045, 0), width: .28, height: .375),
            const Radius.circular(.06),
          ),
          fill..color = const Color(0x8a1e3f52),
        );
        canvas.drawCircle(Offset(i - .045, 0), .068, fill..color = Colors.white60);
      }
      canvas.restore();
    }
    for (final (x, y) in fleet.shots) {
      final mid = center(x, y);
      final s = fleet.shipAt(x, y);
      if (s == null) {
        canvas.drawCircle(mid, cell * .087, fill..color = const Color(0xff9bc3dc));
      } else {
        canvas.drawCircle(mid, cell * .255, fill..color = const Color(0xfffb6154));
        final d = cell * .104;
        for (final sign in [-1, 1]) {
          canvas.drawLine(
            mid + Offset(-d, d * sign),
            mid + Offset(d, -d * sign),
            Paint()
              ..color = Colors.white
              ..strokeWidth = cell * .065
              ..strokeCap = StrokeCap.round,
          );
        }
      }
    }
    if (hover != null && !fleet.shots.contains(hover)) {
      final (x, y) = hover!;
      canvas.drawRect(Rect.fromLTWH(0, y * cell, 10 * cell, cell), fill..color = foam.withValues(alpha: .07));
      canvas.drawRect(Rect.fromLTWH(x * cell, 0, cell, 10 * cell), fill);
      canvas.drawCircle(
        center(x, y),
        cell * .38,
        normal
          ..color = foam
          ..strokeWidth = cell * .045,
      );
    }
    if (last != null && t < 1) {
      canvas.drawCircle(
        center(last!.$1, last!.$2),
        cell * (.15 + t * .8),
        normal
          ..color = foam.withValues(alpha: 1 - t)
          ..strokeWidth = cell * .076,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Sea old) => true;
}
