import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

part 'art_city.dart';
part 'art_monkey.dart';

/// Фон карточки урока. Открытки в списках можно рисовать с animate: false.
class ChapterArt extends StatefulWidget {
  final int chapter;
  final bool spanish;
  final bool animate;
  const ChapterArt({super.key, required this.chapter, this.spanish = false, this.animate = true});

  @override
  State<ChapterArt> createState() => _ChapterArtState();
}

class _ChapterArtState extends State<ChapterArt> with SingleTickerProviderStateMixin {
  late final _loop = AnimationController(vsync: this, duration: const Duration(seconds: 9));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motion();
  }

  @override
  void didUpdateWidget(ChapterArt oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animate != widget.animate) _motion();
  }

  void _motion() {
    final play = widget.animate && !MediaQuery.disableAnimationsOf(context);
    if (play && !_loop.isAnimating) {
      _loop.repeat();
    } else if (!play) {
      _loop.reset();
    }
  }

  @override
  void dispose() {
    _loop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final chapter = widget.chapter % 12;
    return Stack(
      fit: StackFit.expand,
      children: [
        // Небо, дома и отражения не нужно рисовать заново на каждом кадре.
        RepaintBoundary(child: CustomPaint(painter: _ChapterPainter(chapter, widget.spanish))),
        RepaintBoundary(child: CustomPaint(painter: _ChapterPainter(chapter, widget.spanish, _loop))),
      ],
    );
  }
}

class _ChapterPainter extends CustomPainter {
  final int chapter;
  final bool spanish;
  final Animation<double>? motion;
  const _ChapterPainter(this.chapter, this.spanish, [this.motion]) : super(repaint: motion);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    // На узких миниатюрах нет надписи. В шапках смещаем сцену вправо,
    // чтобы самолёт не перекрывал текст даже при небольшой высоте.
    final miniature = size.width < 242;
    final scale = math.min(size.height / 276, size.width / (miniature ? 318 : 460));
    final anchor = miniature ? .56 : .749;
    final w = size.width / scale;
    final h = size.height / scale;
    final ground = h * .79;
    final scene = Rect.fromLTWH(-anchor * w, -ground, w, h);
    final city = _City(canvas, chapter, spanish, scene);
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.translate(size.width * anchor, ground * scale);
    canvas.scale(scale);
    final t = motion;
    if (t == null) {
      city.backdrop();
    } else {
      city.lights(t.value * math.pi * 2);
      if (!miniature) {
        final wash = Paint()
          ..shader = ui.Gradient.linear(
            scene.centerLeft,
            scene.centerRight,
            const [Color(0xf20f0b28), Color(0xd9181235), Color(0x801b1335), Color(0x001b1335)],
            const [0, .32, .52, .705],
          );
        canvas.drawRect(scene, wash);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ChapterPainter old) =>
      old.chapter != chapter || old.spanish != spanish || old.motion != motion;
}

class _Art {
  final Canvas c;
  final Paint _fill = Paint();
  final Paint _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  _Art(this.c);

  void dot(double x, double y, double radius, int ink) =>
      c.drawCircle(Offset(x, y), radius, _fill..color = Color(ink));

  void oval(double x, double y, double rx, double ry, int ink) => c.drawOval(
    Rect.fromCenter(center: Offset(x, y), width: 2 * rx, height: 2 * ry),
    _fill..color = Color(ink),
  );

  void box(double x, double y, double w, double h, int ink, [double r = 0]) {
    final bounds = Rect.fromLTWH(x, y, w, h);
    _fill.color = Color(ink);
    if (r == 0) {
      c.drawRect(bounds, _fill);
    } else {
      c.drawRRect(RRect.fromRectAndRadius(bounds, Radius.circular(r)), _fill);
    }
  }

  void line(double x, double y, double x2, double y2, int ink, [double weight = 1]) => c.drawLine(
    Offset(x, y),
    Offset(x2, y2),
    _stroke
      ..color = Color(ink)
      ..strokeWidth = weight,
  );

  void path(Path p, int ink, [double weight = 0]) => c.drawPath(
    p,
    weight == 0
        ? (_fill..color = Color(ink))
        : (_stroke
            ..color = Color(ink)
            ..strokeWidth = weight),
  );

  void poly(List<double> points, int ink, [double weight = 0]) {
    final shape = Path()..moveTo(points[0], points[1]);
    for (var i = 2; i < points.length; i += 2) {
      shape.lineTo(points[i], points[i + 1]);
    }
    if (weight == 0) shape.close();
    path(shape, ink, weight);
  }

  void fade(Rect bounds, List<int> colors, {Path? shape}) {
    final paint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: colors.map(Color.new).toList(),
      ).createShader(bounds);
    if (shape == null) {
      c.drawRect(bounds, paint);
    } else {
      c.drawPath(shape, paint);
    }
  }

  void glow(double x, double y, double r, int ink) {
    final center = Offset(x, y);
    c.drawCircle(
      center,
      r,
      Paint()..shader = ui.Gradient.radial(center, r, [Color(ink), Color(ink & 0xffffff)]),
    );
  }

  void star(double x, double y, double r, int ink) {
    final p = Path()..moveTo(x, y - r);
    for (final (dx, dy) in [(1, 0), (0, 1), (-1, 0), (0, -1)]) {
      p.quadraticBezierTo(x, y, x + dx * r * .74, y + dy * r);
    }
    path(p, ink);
  }
}
