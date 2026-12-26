import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Плакат в духе старых альпийских открыток. Иллюстрация не привязана к
/// конкретному маршруту и видна сразу, даже если устройство без сети.
class TripLandscape extends CustomPainter {
  final bool light;
  const TripLandscape({required this.light});

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 700;
    final sy = size.height / 300;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.scale(sx, sy);
    const scene = Rect.fromLTWH(0, 0, 700, 300);
    final paint = Paint();
    void shape(int color, List<Offset> points) {
      canvas.drawPath(Path()..addPolygon(points, true), paint..color = Color(color));
    }

    void sky(Rect bounds, List<Color> colors) {
      final gradient = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: colors,
      );
      canvas.drawRect(bounds, Paint()..shader = gradient.createShader(bounds));
    }

    void disc(double radius, int color) {
      canvas.save();
      canvas.translate(455, 112);
      canvas.scale(math.min(sx, sy) / sx, math.min(sx, sy) / sy);
      canvas.drawCircle(Offset.zero, radius, paint..color = Color(color));
      canvas.restore();
    }

    sky(
      scene,
      light
          ? const [Color(0xff9bbadf), Color(0xffffc8ae), Color(0xffffe4ba)]
          : const [Color(0xff423a84), Color(0xffda809f), Color(0xffffb179)],
    );
    final random = math.Random(79);
    if (!light) {
      for (var i = 0; i < 65; i++) {
        canvas.drawCircle(
          Offset(random.nextDouble() * 700, random.nextDouble() * 97),
          0.3 + random.nextDouble() * 0.75,
          paint..color = const Color(0x9ffff5dd),
        );
      }
    }
    disc(98, 0x10ffe6ab);
    disc(75, 0x23ffe6ab);
    disc(56, 0xffffe8ac);
    // Перистые облака, освещённые снизу.
    for (final (x, y, w) in [
      (275.0, 86.0, 118.0),
      (518.0, 70.0, 132.0),
      (485.0, 96.0, 68.0),
      (305.0, 110.0, 45.0),
    ]) {
      canvas.drawPath(
        Path()
          ..moveTo(x, y)
          ..relativeLineTo(w * .46, -3)
          ..relativeQuadraticBezierTo(12, -9, 32, -3)
          ..lineTo(x + w, y)
          ..close(),
        paint..color = const Color(0x67ffdcbe),
      );
    }
    // Дальний хребет и грани снежных вершин.
    shape(0xffbc749a, const [
      Offset(0, 109),
      Offset(188, 68),
      Offset(318, 144),
      Offset(369, 123),
      Offset(387, 129),
      Offset(408, 109),
      Offset(430, 126),
      Offset(460, 141),
      Offset(538, 99),
      Offset(700, 159),
      Offset(700, 222),
      Offset(0, 222),
    ]);
    shape(0xff795e9c, const [
      Offset(0, 181),
      Offset(184, 52),
      Offset(265, 92),
      Offset(295, 84),
      Offset(332, 124),
      Offset(363, 149),
      Offset(406, 166),
      Offset(487, 127),
      Offset(531, 102),
      Offset(558, 76),
      Offset(570, 82),
      Offset(619, 38),
      Offset(700, 107),
      Offset(700, 217),
      Offset(0, 217),
    ]);
    shape(0xffffbfad, const [
      Offset(465, 155),
      Offset(558, 76),
      Offset(570, 82),
      Offset(619, 38),
      Offset(579, 97),
      Offset(567, 96),
      Offset(568, 106),
      Offset(541, 131),
      Offset(554, 102),
      Offset(536, 109),
      Offset(502, 140),
    ]);
    shape(0xfff9a6ab, const [
      Offset(202, 62),
      Offset(265, 92),
      Offset(295, 84),
      Offset(332, 124),
      Offset(363, 149),
      Offset(316, 122),
      Offset(288, 106),
      Offset(295, 118),
      Offset(246, 96),
    ]);
    shape(0xff514982, const [
      Offset(0, 42),
      Offset(161, 110),
      Offset(217, 106),
      Offset(309, 147),
      Offset(352, 154),
      Offset(416, 181),
      Offset(498, 163),
      Offset(596, 102),
      Offset(660, 80),
      Offset(700, 59),
      Offset(700, 216),
      Offset(0, 216),
    ]);
    // Фьорд с отражением солнца и рябью.
    sky(const Rect.fromLTWH(0, 184, 700, 116), const [
      Color(0xffffbe9b),
      Color(0xffa17ab1),
      Color(0xff4b4c88),
    ]);
    for (var i = 0; i < 125; i++) {
      final y = random.nextDouble() * 112;
      final x = 445 + (random.nextDouble() - .5) * (70 + 1.4 * y);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, 184 + y, 4 + random.nextDouble() * 38, 0.8 + random.nextDouble() * 1.6),
          const Radius.circular(1),
        ),
        paint..color = Color(i.isEven ? 0x71ffd395 : 0x44fff1c4),
      );
    }
    shape(0xff3a376b, const [
      Offset(0, 87),
      Offset(235, 143),
      Offset(280, 146),
      Offset(427, 188),
      Offset(345, 190),
      Offset(412, 198),
      Offset(0, 222),
    ]);
    shape(0xff363563, const [
      Offset(474, 196),
      Offset(537, 171),
      Offset(579, 166),
      Offset(700, 91),
      Offset(700, 209),
    ]);
    void pine(double x, double y, double h, int color) {
      final path = Path()..moveTo(x, y - h);
      for (final side in [-1, 1]) {
        path.moveTo(x, y - h);
        for (var i = 1; i <= 4; i++) {
          final bottom = y - h * (1 - i * .24);
          path.lineTo(x + side * h * (.07 + i * .032), bottom);
          path.lineTo(x + side * h * (.018 * i), bottom - h * .055);
        }
        path.lineTo(x, y);
        path.close();
      }
      canvas.drawPath(path, paint..color = Color(color));
    }

    for (var i = 0; i < 110; i++) {
      final x = 493 + random.nextDouble() * 210;
      pine(x, 197 - (x - 493) * .23, random.nextDouble() * 25 + 6, 0xff363563);
    }
    // Домики с тёплым светом на берегу.
    for (final (x, y, k) in [
      (524.0, 192.0, .64),
      (550.0, 188.0, 1.0),
      (582.0, 184.0, .78),
      (631.0, 180.0, .59),
    ]) {
      canvas.save();
      canvas.translate(x, y);
      canvas.scale(k);
      shape(0xffe48989, const [
        Offset(-9, 0),
        Offset(-9, -14),
        Offset(0, -21),
        Offset(9, -14),
        Offset(9, 0),
      ]);
      canvas.drawRect(const Rect.fromLTWH(9, -14, 18, 14), paint..color = const Color(0xff703e70));
      shape(0xff221f46, const [
        Offset(-13, -12),
        Offset(0, -24),
        Offset(20, -24),
        Offset(32, -12),
        Offset(9, -12),
        Offset(0, -20),
      ]);
      for (final x in [-5.0, 1.0, 14.0, 20.0]) {
        canvas.drawRect(Rect.fromLTWH(x, -10, 3, 5), paint..color = const Color(0xffffde86));
      }
      canvas.restore();
    }
    // Первый план.
    shape(0xff211f48, const [
      Offset(0, 125),
      Offset(191, 170),
      Offset(305, 228),
      Offset(387, 245),
      Offset(286, 250),
      Offset(345, 260),
      Offset(431, 300),
      Offset(0, 300),
    ]);
    shape(0xff1e2048, const [
      Offset(700, 178),
      Offset(649, 231),
      Offset(593, 246),
      Offset(546, 265),
      Offset(599, 268),
      Offset(506, 300),
      Offset(700, 300),
    ]);
    for (var i = 0; i < 100; i++) {
      final d = random.nextDouble() * 142;
      pine(548 + d, 266 - d * .27, (6 + random.nextDouble() * d * .8), 0xff1e2048);
      pine(357 - d, 240 - d * .36, (10 + random.nextDouble() * d * .75), 0xff211f48);
    }
    // Дуга полёта.
    final path = Path()
      ..moveTo(118, 148)
      ..quadraticBezierTo(235, 18, 361, 48);
    final arc = path.computeMetrics().first;
    final dash = Paint()
      ..color = const Color(0xbbfff3da)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;
    for (double d = 0; d < arc.length; d += 9) {
      canvas.drawPath(arc.extractPath(d, d + 4), dash);
    }
    canvas.translate(383, 51);
    canvas.rotate(.16);
    shape(0xfffff3df, const [
      Offset(-16, -8),
      Offset(-9, -3),
      Offset(-3, -3),
      Offset(-10, -17),
      Offset(-5, -17),
      Offset(7, -3),
      Offset(16, -3),
      Offset(21, 0),
      Offset(16, 3),
      Offset(7, 3),
      Offset(-5, 17),
      Offset(-10, 17),
      Offset(-3, 3),
      Offset(-9, 3),
      Offset(-16, 8),
      Offset(-19, 8),
      Offset(-16, 0),
      Offset(-19, -8),
    ]);
    canvas.restore();
  }

  @override
  bool shouldRepaint(TripLandscape oldDelegate) => oldDelegate.light != light;
}
