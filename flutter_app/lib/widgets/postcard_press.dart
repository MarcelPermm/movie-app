import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme.dart';

/// Все сюжеты печатаются в координатах листа высотой 300. Расширяем поля
/// панорамы, сохраняя пропорции архитектуры и перспективу даже в миниатюре.
abstract class PostcardPainter extends CustomPainter {
  const PostcardPainter(this.edition);
  final AppThemeId edition;
  void illustrate(PostcardPress press);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final scale = size.height / 300;
    final width = size.width / scale;
    final center = .5 + ((width - 330) / 2000).clamp(0.0, .135);
    final left = 350 - width * center;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.scale(scale);
    canvas.translate(-left, 0);
    final press = PostcardPress(canvas, left, width, edition, size.shortestSide >= 90);
    illustrate(press);
    if (press.detail) press.finish();
    canvas.restore();
  }
}

class PostcardPress {
  PostcardPress(this.canvas, this.left, this.width, this.edition, this.detail);
  final Canvas canvas;
  final AppThemeId edition;
  final double left, width;
  final bool detail;
  final random = math.Random(813);
  final _paint = Paint();
  double get right => left + width;
  bool get paper => edition == AppThemeId.paper;
  bool get pulse => edition == AppThemeId.bento;

  Color ink(int film, int print, int neon) => Color(
    0xff000000 |
        (paper
            ? print
            : pulse
            ? neon
            : film),
  );

  Color get dark => ink(0x092a36, 0x1b3737, 0x0d1439);
  Color get blue => ink(0x164957, 0x365852, 0x283999);
  Color get turquoise => ink(0x13939e, 0x618c80, 0x126aff);
  Color get pale => ink(0xfff6d8, 0xfff5d5, 0xe9feff);
  Color get gold => ink(0xffc351, 0xf2ab4d, 0xd6ff50);
  Color get red => ink(0xe85432, 0xc74624, 0xff4079);

  void group(double x, double y, double scale, void Function() draw) {
    canvas.save();
    canvas.translate(x, y);
    canvas.scale(scale);
    draw();
    canvas.restore();
  }

  void fill(Color color, Path path) => canvas.drawPath(path, _paint..color = color);

  void poly(Color color, List<double> points) {
    final path = Path()..moveTo(points[0], points[1]);
    for (int i = 2; i < points.length; i += 2) {
      path.lineTo(points[i], points[i + 1]);
    }
    fill(color, path..close());
  }

  void rect(Color color, double x, double y, double w, double h) =>
      canvas.drawRect(Rect.fromLTWH(x, y, w, h), _paint..color = color);

  void disk(Color color, double x, double y, double r) => canvas.drawCircle(Offset(x, y), r, _paint..color = color);

  void line(Color color, double x, double y, double x2, double y2, [double weight = 1]) => canvas.drawLine(
    Offset(x, y),
    Offset(x2, y2),
    _paint
      ..color = color
      ..strokeWidth = weight,
  );

  void stroke(Color color, Path p, double weight) {
    canvas.drawPath(
      p,
      _paint
        ..style = PaintingStyle.stroke
        ..color = color
        ..strokeWidth = weight,
    );
    _paint.style = PaintingStyle.fill;
  }

  void wash(double top, double bottom, List<Color> colors, [Path? path]) {
    final rect = Rect.fromLTRB(left, top, right, bottom);
    _paint.color = const Color(0xffffffff);
    _paint.shader = ui.Gradient.linear(
      rect.topLeft,
      rect.bottomLeft,
      colors,
      List.generate(colors.length, (i) => i / (colors.length - 1)),
    );
    if (path == null) {
      canvas.drawRect(rect, _paint);
    } else {
      canvas.drawPath(path, _paint);
    }
    _paint.shader = null;
  }

  void gull(double x, double y, double scale, Color color) => group(x, y, scale, () {
    fill(
      color,
      Path()
        ..moveTo(-18, -7)
        ..quadraticBezierTo(-5, -9, 0, -1)
        ..quadraticBezierTo(6, -6, 18, -2)
        ..quadraticBezierTo(7, -4, 0, 3)
        ..quadraticBezierTo(-7, -5, -18, -7),
    );
  });

  void pine(double x, double y, double h, Color color) => group(x, y, h / 100, () {
    final p = Path()
      ..moveTo(-1.5, 0)
      ..lineTo(0, -100)
      ..lineTo(1.5, 0);
    for (var i = 1; i <= 8; i++) {
      final w = i * 2.3;
      final t = -102 + i * 10;
      for (final side in [-1, 1]) {
        final dx = side * w * (.8 + random.nextDouble() * .4);
        p
          ..moveTo(0, t - 7)
          ..quadraticBezierTo(dx * .36, t + 5, dx, t + 11)
          ..lineTo(dx * .62, t + 10)
          ..lineTo(dx * 1.04, t + 15)
          ..lineTo(dx * .31, t + 12)
          ..lineTo(dx * .4, t + 15)
          ..lineTo(0, t + 13);
      }
    }
    fill(color, p);
  });

  /// Совмещённые мазки света на воде.
  void ripples(Color color, double top, double bottom, {double? x, double? span}) {
    final length = span ?? width;
    final count = (length * (bottom - top) / (detail ? 370 : 1400)).round().clamp(1, 360);
    final marks = Float32List(count * 4);
    for (var i = 0; i < marks.length; i += 4) {
      final depth = random.nextDouble();
      final dx = (x ?? left) + length * random.nextDouble();
      marks[i] = dx;
      marks[i + 1] = marks[i + 3] = top + depth * (bottom - top);
      marks[i + 2] = dx + (3 + 22 * depth) * random.nextDouble();
    }
    canvas.drawRawPoints(
      ui.PointMode.lines,
      marks,
      _paint
        ..color = color
        ..strokeWidth = 1.3,
    );
  }

  /// Сухая краска. Переиспользуем два растра точек, не создавая новый
  /// слой, изображение или отдельную команду рисования для каждого зерна.
  static final _grains = Float32List.fromList(List<double>.generate(4800, (_) => _seed.nextDouble() * 300));
  static final _seed = math.Random(717);

  void finish() {
    if (paper) {
      final lines = Path();
      for (var x = left; x < right + 125; x += 4) {
        lines
          ..moveTo(x, 0)
          ..relativeLineTo(-125, 300);
      }
      stroke(const Color(0x22103331), lines, .72);
    }
    for (double x = left; x < right; x += 300) {
      canvas.save();
      canvas.translate(x, 0);
      canvas.drawRawPoints(
        ui.PointMode.points,
        _grains,
        _paint
          ..color = const Color(0x31fff9d6)
          ..strokeWidth = 1.2,
      );
      canvas.rotate(math.pi);
      canvas.translate(-300, -300);
      canvas.drawRawPoints(
        ui.PointMode.points,
        _grains,
        _paint
          ..color = const Color(0x27112938)
          ..strokeWidth = 1.25,
      );
      canvas.restore();
    }
  }
}
