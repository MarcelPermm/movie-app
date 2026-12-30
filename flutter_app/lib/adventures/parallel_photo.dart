import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'parallel_month.dart';

/// A contact print. Drag the divider to expose the two versions of the evening.
class ParallelPhoto extends StatefulWidget {
  const ParallelPhoto({super.key, required this.month});
  final StoryMonth month;
  @override
  State<ParallelPhoto> createState() => _ParallelPhotoState();
}

class _ParallelPhotoState extends State<ParallelPhoto> {
  double _split = .44;
  @override
  Widget build(BuildContext context) {
    final life = widget.month.life, first = widget.month.original;
    final compare =
        first != null &&
        (first.town != life.town || first.errand != life.errand || first.card?.cost != life.card?.cost);
    void slide(double value) => setState(() => _split = value.clamp(0, 1));
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xfffff3dc),
        borderRadius: BorderRadius.circular(6),
        boxShadow: const [BoxShadow(color: Color(0x30000000), blurRadius: 10, offset: Offset(0, 5))],
      ),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          children: [
            Semantics(
              label:
                  '${life.town!.label}, 23:40. ${life.late ? 'Пустой стул' : 'Ты в кадре'}. ${widget.month.twist.mark}.',
              child: LayoutBuilder(
                builder: (ctx, box) => GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragUpdate: compare ? (d) => slide(d.localPosition.dx / box.maxWidth) : null,
                  child: AspectRatio(
                    aspectRatio: 2.25,
                    child: CustomPaint(
                      painter: _Exhibition(life, compare ? first : null, widget.month.twist, _split),
                    ),
                  ),
                ),
              ),
            ),
            if (compare)
              Slider(
                value: _split,
                onChanged: slide,
                activeColor: const Color(0xff196553),
                inactiveColor: const Color(0x40384e57),
                semanticFormatterCallback: (v) => 'Первая жизнь ${(100 * v).round()} процентов',
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 6, 6, 2),
              child: Text(
                compare
                    ? '← Первая жизнь   ·   Вторая жизнь →'
                    : life.card == Postcard.portrait
                    ? 'Два города · один снимок'
                    : '«${life.card!.label}»',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Color(0xff3f3542),
                  fontStyle: FontStyle.italic,
                  fontWeight: FontWeight.w600,
                  fontSize: 15,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Exhibition extends CustomPainter {
  const _Exhibition(this.life, this.first, this.twist, this.split);
  final Life life;
  final Life? first;
  final PlotTwist twist;
  final double split;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 450, size.height / 200);
    canvas.clipRect(const Rect.fromLTWH(0, 0, 450, 200));
    final x = 450 * split;
    _draw(canvas, life);
    if (first != null) {
      canvas.save();
      canvas.clipRect(Rect.fromLTWH(0, 0, x, 200));
      _draw(canvas, first!);
      canvas.restore();
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, 200),
        Paint()
          ..color = Colors.white
          ..strokeWidth = 2,
      );
      canvas.drawCircle(Offset(x, 100), 10, Paint()..color = Colors.white);
      for (final offset in [-2.0, 2.0]) {
        canvas.drawLine(
          Offset(x + offset, 95),
          Offset(x + offset, 105),
          Paint()
            ..color = Colors.black87
            ..strokeWidth = 1.5,
        );
      }
    }
  }

  void _draw(Canvas c, Life l) {
    final warm = l.town == Town.valencia;
    const ink = Color(0xff231f39), gold = Color(0xffffdf95), cream = Color(0xffffedc9);
    final sky = warm ? const Color(0xff9c4356) : const Color(0xff364870);
    final edge = warm ? const Color(0xffffba74) : const Color(0xff92cfcd);
    final chair = warm ? const Color(0xffdd7047) : const Color(0xff248d87);
    final p = Paint()..strokeCap = StrokeCap.round;
    void rect(num x, num y, num w, num h, Color color) =>
        c.drawRect(Rect.fromLTWH(x.toDouble(), y.toDouble(), w.toDouble(), h.toDouble()), p..color = color);
    void line(num x, num y, num a, num b, num width, Color color) => c.drawLine(
      Offset(x.toDouble(), y.toDouble()),
      Offset(a.toDouble(), b.toDouble()),
      p
        ..strokeWidth = width.toDouble()
        ..color = color,
    );
    void dot(num x, num y, num r, Color color) =>
        c.drawCircle(Offset(x.toDouble(), y.toDouble()), r.toDouble(), p..color = color);

    const bounds = Rect.fromLTWH(0, 0, 450, 200);
    c.drawRect(
      bounds,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [sky, edge],
          stops: const [0, .74],
        ).createShader(bounds),
    );
    dot(warm ? 326 : 98, 58, 23, cream);
    for (int i = 0; i < 20; i++) {
      final x = i * 24, top = 74 + (i * 11 % 29);
      rect(x, top, 26, 85, Color.lerp(sky, ink, .5)!);
      if (i % 3 == 0) rect(x + 5, top - 13, 5, 14, ink);
      for (int j = 0; j < 3; j++) {
        rect(x + 4, top + 6 + j * 12, 6, 7, (i + j) % 3 == 0 ? gold : sky);
      }
    }
    rect(0, 129, 450, 71, ink);
    for (int i = 0; i < 6; i++) {
      line(0, 139 + i * 12, 450, 139 + i * 12, 1, sky.withValues(alpha: .5));
    }
    // Two arches frame the skyline like the two halves of a negative.
    for (final x in [0.0, 225.0]) {
      c.drawPath(
        Path()
          ..moveTo(x, -1)
          ..lineTo(x, 110)
          ..quadraticBezierTo(x + 113, -56, x + 226, 110)
          ..lineTo(x + 226, -1)
          ..close(),
        p..color = ink,
      );
      rect(x - 5, 0, 10, 130, ink);
    }
    for (int i = 0; i < 16; i++) {
      final x = 13 + i * 28, y = 13 + math.sin(i * math.pi / 15) * 22;
      line(x, y - 5, x, y, 1, ink);
      dot(x, y + 2, 7, const Color(0x35ffdf95));
      dot(x, y + 2, 3, gold);
    }
    void figure(int x, int y, Color coat) {
      dot(x, y, 13, ink);
      c.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(x - 21, y + 15, 42, 56), const Radius.circular(20)),
        p..color = coat,
      );
      line(x - 10, y + 60, x - 13, y + 94, 11, ink);
      line(x + 10, y + 60, x + 13, y + 94, 11, ink);
      line(x - 12, y + 17, x + 9, y + 22, 5, gold);
    }

    figure(55, 76, sky);
    figure(92, 85, chair);
    figure(355, 72, sky);
    figure(392, 82, chair);
    void seat(int x) {
      for (final d in [-1, 1]) {
        line(x + 23 * d, 104, x + d * 26, 181, 5, chair);
        line(x + 8 * d, 106, x + d * 8, 148, 3, chair);
      }
      rect(x - 25, 103, 50, 9, chair);
      rect(x - 31, 145, 62, 7, chair);
      line(x - 30, 145, x + 30, 145, 2, cream);
    }

    seat(181);
    seat(269);
    figure(181, 83, sky);
    if (!l.late) {
      figure(269, 81, chair);
      line(253, 113, 233, 131, 8, edge);
      line(285, 113, 300, 131, 8, edge);
      if (l.errand == Errand.film) {
        rect(233, 123, 68, 17, ink);
        for (int j = 0; j < 4; j++) {
          rect(236 + 16 * j, 127, 12, 9, edge);
        }
      }
    } else {
      c.save();
      c.translate(255, 98);
      c.rotate(-.16);
      rect(0, 0, 25, 34, cream);
      dot(12, 11, 7, sky);
      line(4, 23, 20, 23, 2, chair);
      line(4, 27, 15, 27, 2, chair);
      c.restore();
    }
    if (l.card == Postcard.portrait) {
      line(225, 0, 225, 200, 2, const Color(0xaafff3dc));
    } else {
      for (int i = 0; i < 3; i++) {
        line(10, 188 + i * 3, 434 - i * 8, 186 + i * 4, 1, cream.withValues(alpha: .65));
      }
    }
    switch (twist) {
      case PlotTwist.flood:
        for (int i = 0; i < 5; i++) {
          dot(25 * i, 185 + i * 4, 28, const Color(0x3587dbef));
        }
      case PlotTwist.prize:
        dot(414, 32, 21, cream);
        dot(414, 32, 10, const Color(0xffec8535));
        for (int i = 0; i < 10; i++) {
          dot(414 + math.cos(i * .628) * 15, 32 + math.sin(i * .628) * 15, 2, const Color(0xffec8535));
        }
      case PlotTwist.keys:
        dot(417, 32, 10, gold);
        dot(417, 32, 5, ink);
        line(412, 40, 395, 65, 5, gold);
        line(398, 60, 405, 65, 4, gold);
    }
  }

  @override
  bool shouldRepaint(_Exhibition old) =>
      life != old.life || first != old.first || twist != old.twist || split != old.split;
}
