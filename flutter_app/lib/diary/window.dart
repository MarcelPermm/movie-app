part of 'diary_screen.dart';

/// The window is an illustration of the chosen mood, never a weather report.
/// It has no clock and no idle ticker. Every transition lands on a still print.
class _Window extends StatelessWidget {
  const _Window(this.mood);
  final int mood;

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return RepaintBoundary(
      key: const ValueKey('diary-window'),
      child: TweenAnimationBuilder<double>(
        key: ValueKey(mood),
        tween: Tween(begin: mood < 0 || reduced ? 1 : 0, end: 1),
        duration: Duration(milliseconds: reduced ? 0 : 430),
        curve: Curves.easeOutCubic,
        builder: (_, t, _) => CustomPaint(painter: _WindowPrint(AppTheme.spec.id, mood, t)),
      ),
    );
  }
}

class _WindowPrint extends CustomPainter {
  const _WindowPrint(this.theme, this.mood, this.t, {this.skyline = false});
  final bool skyline;
  final AppThemeId theme;
  final int mood;
  final double t;
  bool get paper => theme == AppThemeId.paper;
  bool get neon => theme == AppThemeId.bento;
  bool get rain => mood == 0 || mood == 1;

  Color get ink => paper
      ? const Color(0xff243e3b)
      : neon
      ? const Color(0xff131437)
      : const Color(0xff231e38);
  Color get light => neon ? const Color(0xffedffac) : const Color(0xffffe8ad);
  Color get sky => switch (mood) {
    0 => const Color(0xff685989),
    1 => const Color(0xff7290ac),
    2 => const Color(0xff44a69c),
    3 => const Color(0xffe58965),
    4 => const Color(0xffffb74e),
    _ =>
      paper
          ? const Color(0xff81aea1)
          : neon
          ? const Color(0xff6658ee)
          : const Color(0xff9962a1),
  };

  @override
  void paint(Canvas c, Size size) {
    c.save();
    c.clipRect(Offset.zero & size);
    c.scale(size.width / 600, size.height / (skyline ? 151 : 284));
    if (skyline) c.translate(0, -54);
    const bounds = Rect.fromLTWH(0, 0, 600, 284);
    final dusk = paper
        ? const Color(0xffffe6b4)
        : neon
        ? const Color(0xffff8bac)
        : const Color(0xffffaa77);
    final horizon = Color.lerp(sky, dusk, rain ? .3 : .93)!;
    final top = Color.lerp(ink, sky, paper ? .9 : .43)!;
    c.drawRect(
      bounds,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [top, sky, horizon, horizon],
          stops: const [0, .32, .66, 1],
        ).createShader(bounds),
    );
    final random = math.Random(141);
    if (!rain) {
      final sun = skyline ? const Offset(474, 99) : Offset(mood == 2 ? 425 : 449, (mood == 4 ? 53 : 74) + 19 * (1 - t));
      c.drawCircle(
        sun,
        150,
        Paint()
          ..shader = RadialGradient(
            colors: [light.withValues(alpha: .64), light.withValues(alpha: 0)],
          ).createShader(Rect.fromCircle(center: sun, radius: 150)),
      );
      if (neon) {
        for (var i = 0; i < 4; i++) {
          c.drawCircle(
            sun,
            43 + i * 9,
            Paint()
              ..color = light.withValues(alpha: .28)
              ..style = PaintingStyle.stroke,
          );
        }
      }
      if (mood == 2) {
        c.drawPath(
          Path.combine(
            PathOperation.difference,
            Path()..addOval(Rect.fromCircle(center: sun, radius: 36)),
            Path()..addOval(Rect.fromCircle(center: sun.translate(16, -13), radius: 33)),
          ),
          Paint()..color = light,
        );
      } else {
        c.drawCircle(sun, mood == 4 ? 44 : 34, Paint()..color = light);
      }
      for (var i = 0; i < 32; i++) {
        final point = Offset(220 + random.nextDouble() * 375, random.nextDouble() * 125);
        if ((point - sun).distance < 50) continue;
        final r = i % 6 == 0 ? 4.0 : 1.0;
        c.drawLine(
          point.translate(0, -r),
          point.translate(0, r),
          Paint()
            ..color = light
            ..strokeCap = StrokeCap.round
            ..strokeWidth = 1.2,
        );
        c.drawLine(point.translate(-r, 0), point.translate(r, 0), Paint()..color = light);
      }
    }
    for (var i = 0; i < (rain ? 13 : 6); i++) {
      final x = random.nextDouble() * 540 - (1 - t) * 16,
          y = rain ? random.nextDouble() * 119 : 94 + random.nextDouble() * 40;
      final rise = rain ? 54.0 : 10.0;
      c.drawPath(
        Path()
          ..moveTo(x, y)
          ..quadraticBezierTo(x + 57, y - rise * .4, x + 73, y - rise * .28)
          ..quadraticBezierTo(x + 110, y - rise, x + 128, y - 4)
          ..lineTo(x + 188, y)
          ..close(),
        Paint()..color = rain ? ink.withValues(alpha: .16) : light.withValues(alpha: .28),
      );
    }
    // Staggered roofs, warm windows and cast chimney shadows.
    for (var layer = 0; layer < 2; layer++) {
      var x = -28.0;
      while (x < 600) {
        final w = layer == 0 ? 13 + random.nextDouble() * 31 : 40 + random.nextDouble() * 48;
        final y = layer == 0 ? 130 + random.nextDouble() * 37 : 165 + random.nextDouble() * 41;
        final roof = y - w * .36;
        final shade = Color.lerp(horizon, ink, (layer == 0 ? .36 : .71) + random.nextDouble() * .18)!;
        final roofPaint = Paint()..color = Color.lerp(shade, ink, layer == 0 ? .09 : .5)!;
        c.drawRect(Rect.fromLTWH(x, y, w, 240 - y), Paint()..color = shade);
        c.drawRect(Rect.fromLTWH(x + w * .7, roof - 5, w * .1, y - roof + 5), roofPaint);
        c.drawPath(
          Path()
            ..moveTo(x - 1, y + 1)
            ..lineTo(x + w * .18, roof)
            ..lineTo(x + w * .83, roof)
            ..lineTo(x + w + 1, y + 1)
            ..close(),
          roofPaint,
        );
        if (layer == 1) {
          c.drawLine(
            Offset(x + w * .18, roof),
            Offset(x + w * .83, roof),
            Paint()
              ..color = horizon
              ..strokeWidth = 1.5,
          );
          for (var j = x + 9; j < x + w - 4; j += 14) {
            for (var k = y + 7; k < 214; k += 17) {
              final lit = random.nextInt(4) == 1;
              c.drawRect(Rect.fromLTWH(j, k, 5, 9), Paint()..color = lit ? light : roofPaint.color);
              if (lit) c.drawLine(Offset(j, k + 3), Offset(j + 5, k + 3), roofPaint);
            }
          }
        }
        x += w;
      }
    }
    if (rain) {
      final line = Paint()
        ..color = Colors.white38
        ..strokeWidth = 1.2
        ..strokeCap = StrokeCap.round;
      for (var i = 0; i < (mood == 0 ? 115 : 53); i++) {
        final p = Offset(220 + random.nextDouble() * 390, (random.nextDouble() * 235 + t * 41) % 235);
        c.drawLine(p, p.translate(-3, 5 + random.nextDouble() * 13), line);
      }
      if (mood == 0) {
        c.drawPath(
          Path()
            ..moveTo(457, 0)
            ..lineTo(412, 66)
            ..lineTo(436, 61)
            ..lineTo(396, 119)
            ..lineTo(453, 51)
            ..lineTo(427, 55)
            ..lineTo(469, 0),
          Paint()..color = light,
        );
      }
    }
    if (paper) {
      final hatch = Paint()
        ..color = ink.withValues(alpha: .18)
        ..strokeWidth = .7;
      for (var i = 0.0; i < 800; i += 4) {
        c.drawLine(Offset(i, 0), Offset(i - 150, 240), hatch);
      }
    }
    if (!skyline) {
      for (final x in [286.0, 565.0]) {
        c.drawRect(Rect.fromLTWH(x, 0, 10, 227), Paint()..color = ink);
        c.drawRect(Rect.fromLTWH(x + 10, 0, 3, 227), Paint()..color = horizon);
      }
    }
    final base = paper ? const Color(0xfff5ecd0) : ink;
    c.drawRect(
      bounds,
      Paint()
        ..shader = LinearGradient(
          colors: [base, base, base.withValues(alpha: 0)],
          stops: skyline ? const [0, .51, .74] : const [0, .28, .58],
        ).createShader(bounds),
    );
    if (skyline) {
      c.restore();
      return;
    }
    final wood = paper
        ? const Color(0xffa66647)
        : neon
        ? const Color(0xff5842ac)
        : const Color(0xff8e5059);
    c.drawRect(const Rect.fromLTWH(0, 220, 600, 64), Paint()..color = wood);
    c.drawRect(const Rect.fromLTWH(0, 220, 600, 4), Paint()..color = horizon);
    c.drawRect(const Rect.fromLTWH(0, 263, 600, 21), Paint()..color = ink);
    for (var i = 0; i < 42; i++) {
      final x = random.nextDouble() * 600, y = 226 + random.nextDouble() * 36;
      c.drawLine(
        Offset(x, y),
        Offset(x + 10 + random.nextDouble() * 72, y),
        Paint()..color = horizon.withValues(alpha: .3),
      );
    }
    _plant(c);
    _books(c);
    _cat(c);
    c.restore();
  }

  void _plant(Canvas c) {
    final dark = neon ? const Color(0xff145272) : const Color(0xff164042);
    final mint = neon ? const Color(0xff68f6ce) : const Color(0xff65a98c);
    for (final (x, y) in [
      (537.0, 76.0),
      (580.0, 95.0),
      (493.0, 118.0),
      (601.0, 135.0),
      (517.0, 152.0),
      (556.0, 126.0),
    ]) {
      const root = Offset(550, 185);
      final tip = Offset(x, y);
      final edge = Offset((x + 550) / 2 - 11, (y + 185) / 2);
      c.drawPath(
        Path()
          ..moveTo(550, 185)
          ..quadraticBezierTo(edge.dx, edge.dy, x, y),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = dark,
      );
      final mid = Offset.lerp(edge, tip, .28)!;
      c.drawPath(
        Path()
          ..moveTo(mid.dx, mid.dy)
          ..quadraticBezierTo(x - 26, y + 6, x, y)
          ..quadraticBezierTo(x + 22, y + 28, mid.dx, mid.dy),
        Paint()..color = dark,
      );
      c.drawPath(
        Path()
          ..moveTo(mid.dx, mid.dy)
          ..quadraticBezierTo(x + 22, y + 28, x, y)
          ..quadraticBezierTo(x + 3, y + 10, mid.dx, mid.dy),
        Paint()..color = mint,
      );
      c.drawCircle(root, 4, Paint()..color = dark);
    }
    c.drawPath(
      Path()
        ..moveTo(511, 177)
        ..lineTo(587, 177)
        ..lineTo(578, 232)
        ..lineTo(522, 232)
        ..close(),
      Paint()..color = ink,
    );
    c.drawPath(
      Path()
        ..moveTo(511, 177)
        ..lineTo(554, 177)
        ..lineTo(559, 232)
        ..lineTo(522, 232)
        ..close(),
      Paint()..color = const Color(0xffdd6e47),
    );
    c.drawRect(const Rect.fromLTWH(507, 174, 84, 9), Paint()..color = const Color(0xfff6a16c));
    for (var x = 523.0; x < 550; x += 8) {
      c.drawLine(
        Offset(x, 192),
        Offset(x + 4, 222),
        Paint()
          ..color = light
          ..strokeWidth = 2,
      );
    }
  }

  void _books(Canvas c) {
    for (final (x, y, color) in [
      (21.0, 224.0, ink),
      (37.0, 206.0, const Color(0xffab4c43)),
      (28.0, 188.0, const Color(0xff34726b)),
    ]) {
      c.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(x, y, 137, 19), const Radius.circular(5)),
        Paint()..color = color,
      );
      c.drawRect(Rect.fromLTWH(x + 66, y + 3, 68, 13), Paint()..color = light);
      c.drawRect(Rect.fromLTWH(x + 10, y + 2, 3, 15), Paint()..color = light);
      c.drawRect(Rect.fromLTWH(x + 18, y + 2, 1, 15), Paint()..color = light);
      c.drawLine(Offset(x + 72, y + 9), Offset(x + 134, y + 9), Paint()..color = color.withValues(alpha: .5));
    }
    c.drawPath(
      Path()
        ..moveTo(123, 216)
        ..lineTo(141, 216)
        ..lineTo(136, 263)
        ..lineTo(128, 253)
        ..lineTo(118, 261)
        ..close(),
      Paint()..color = const Color(0xfff38a58),
    );
    c.drawOval(const Rect.fromLTWH(157, 234, 124, 12), Paint()..color = ink.withValues(alpha: .75));
    c.drawOval(
      const Rect.fromLTWH(182, 193, 34, 29),
      Paint()
        ..color = light
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7,
    );
    c.drawPath(
      Path()
        ..moveTo(199, 186)
        ..lineTo(262, 186)
        ..quadraticBezierTo(263, 240, 232, 240)
        ..quadraticBezierTo(199, 240, 199, 186),
      Paint()..color = light,
    );
    c.drawOval(const Rect.fromLTRB(202, 181, 259, 191), Paint()..color = ink);
    for (final x in [219.0, 231.0]) {
      c.drawPath(
        Path()
          ..moveTo(x, 177)
          ..cubicTo(x + 15, 160, x - 11, 157, x + 11 * t, 140),
        Paint()
          ..color = (paper ? ink : light).withValues(alpha: .65)
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 2
          ..style = PaintingStyle.stroke,
      );
    }
    c.drawPath(
      Path()
        ..moveTo(215, 208)
        ..quadraticBezierTo(219, 197, 228, 209)
        ..quadraticBezierTo(238, 199, 240, 209)
        ..quadraticBezierTo(240, 217, 228, 223)
        ..quadraticBezierTo(215, 217, 215, 208),
      Paint()..color = const Color(0xffce5846),
    );
  }

  void _cat(Canvas c) {
    final fur = Paint()..color = const Color(0xfff49a4b);
    final shade = Paint()..color = const Color(0xffba522f);
    final cream = Paint()..color = const Color(0xffffe9bf);
    final lift =
        (mood == 4
            ? 31.0
            : mood == 3
            ? 18.0
            : mood == 2
            ? 7.0
            : 0.0) *
        t;
    c.drawOval(const Rect.fromLTRB(258, 230, 535, 261), Paint()..color = ink.withValues(alpha: .8));
    final body = Path()
      ..moveTo(334, 247)
      ..cubicTo(330, 176 - lift, 413, 132, 474, 175)
      ..cubicTo(507, 198, 501, 238, 462, 246)
      ..close();
    c.drawPath(body, fur);
    c.save();
    c.clipPath(body);
    for (var i = 0; i < 4; i++) {
      final x = 394 + 22.0 * i;
      c.drawPath(
        Path()
          ..moveTo(x, 149)
          ..quadraticBezierTo(x + 22, 170, x + 12, 195)
          ..quadraticBezierTo(x + 6, 169, x - 14, 147)
          ..close(),
        shade,
      );
    }
    c.drawOval(const Rect.fromLTWH(304, 211, 123, 60), cream);
    c.restore();
    final tail = Path()
      ..moveTo(473, 207)
      ..cubicTo(534, 203, 538, 245, 493, 248)
      ..quadraticBezierTo(460, 252, 425, 239 + 8 * t);
    c.drawPath(
      tail,
      Paint()
        ..color = shade.color
        ..strokeWidth = 24
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round,
    );
    c.drawCircle(Offset(422, 239 + 8 * t), 12, cream);
    for (final x in [322.0, 363.0]) {
      c.drawOval(Rect.fromLTWH(x - 22, 232, 44, 19), cream);
    }
    c.save();
    c.translate(346 - lift * .2, 209 - lift);
    c.rotate((rain ? -.21 : .05) - lift * .01);
    c.drawPath(
      Path()
        ..moveTo(-42, -4)
        ..lineTo(-43, -52)
        ..lineTo(-16, -31)
        ..lineTo(13, -31)
        ..lineTo(43, -52)
        ..lineTo(42, 0)
        ..close(),
      fur,
    );
    for (final s in [-1.0, 1.0]) {
      c.drawPath(
        Path()
          ..moveTo(36 * s, -40)
          ..lineTo(19 * s, -24)
          ..lineTo(35 * s, -13)
          ..close(),
        shade,
      );
    }
    c.drawOval(const Rect.fromLTRB(-46, -33, 45, 34), fur);
    for (var i = -1; i < 2; i++) {
      final x = i * 10.0;
      c.drawPath(
        Path()
          ..moveTo(x - 5, -30)
          ..lineTo(x, -12 - i.abs() * 6)
          ..lineTo(x + 5, -30)
          ..close(),
        shade,
      );
    }
    c.drawOval(const Rect.fromLTRB(-32, 5, 30, 35), cream);
    final pen = Paint()
      ..color = ink
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (final s in [-1.0, 1.0]) {
      if (mood == 4) {
        c.drawOval(Rect.fromCenter(center: Offset(20 * s, 0), width: 9, height: 14), Paint()..color = ink);
      } else {
        c.drawPath(
          Path()
            ..moveTo(12 * s, 0)
            ..quadraticBezierTo(19 * s, mood >= 3 ? -8 : 8, 26 * s, 0),
          pen,
        );
      }
      c.drawPath(
        Path()
          ..moveTo(0, 14)
          ..quadraticBezierTo(6 * s, 21, 11 * s, 15),
        pen,
      );
      for (var y = 0.0; y < 3; y++) {
        c.drawLine(
          Offset(28 * s, 11 + 4 * y),
          Offset(55 * s, 8 + 9 * y),
          Paint()
            ..color = ink
            ..strokeWidth = 1.45,
        );
      }
    }
    c.drawPath(
      Path()
        ..moveTo(-6, 9)
        ..lineTo(6, 9)
        ..lineTo(0, 16)
        ..close(),
      Paint()..color = ink,
    );
    c.restore();
  }

  @override
  bool shouldRepaint(_WindowPrint old) =>
      old.skyline != skyline || old.theme != theme || old.mood != mood || old.t != t;
}

/// Five contours are kept even at calendar size. Rain and lightning have
/// different baselines, the two suns differ by a cloud and a crown of rays.
class _WeatherMark extends CustomPainter {
  _WeatherMark(this.mood) : paper = AppTheme.spec.id == AppThemeId.paper;
  final int mood;
  final bool paper;
  @override
  void paint(Canvas c, Size size) {
    c.save();
    c.scale(size.width / 56, size.height / 56);
    Color mark(Color color) => paper && size.width < 30 ? Color.lerp(color, const Color(0xff191629), .38)! : color;
    final fill = Paint()..color = mark(_colors[mood]);
    final dark = Paint()
      ..color = const Color(0xff292337)
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    if (mood == 4 || mood == 3) {
      final r = mood == 4 ? 18.0 : 15.0;
      final at = mood == 4 ? const Offset(28, 28) : const Offset(33, 22);
      for (var i = 0; i < 12; i++) {
        final v = Offset.fromDirection(i * math.pi / 6);
        c.drawLine(
          at + v * (r + 3),
          at + v * (r + 8),
          Paint()
            ..color = fill.color
            ..strokeWidth = 3.5
            ..strokeCap = StrokeCap.round,
        );
      }
      c.drawCircle(at, r, fill);
    }
    if (mood == 0 || mood == 1 || mood == 3) {
      if (mood == 3) {
        c.translate(0, 13);
        fill.color = mark(const Color(0xff9accea));
      }
      c.drawPath(
        Path()
          ..moveTo(15, 36)
          ..cubicTo(-1, 36, -2, 15, 13, 15)
          ..cubicTo(17, -4, 46, 1, 44, 17)
          ..cubicTo(59, 17, 56, 36, 44, 36)
          ..close(),
        fill,
      );
      if (mood == 0) {
        c.drawPath(
          Path()
            ..moveTo(24, 33)
            ..lineTo(35, 33)
            ..lineTo(29, 40)
            ..lineTo(35, 40)
            ..lineTo(18, 55)
            ..lineTo(24, 44)
            ..lineTo(17, 44)
            ..close(),
          Paint()..color = mark(const Color(0xffffb341)),
        );
      }
      if (mood == 1) {
        for (final x in [15.0, 29.0, 43.0]) {
          c.drawLine(
            Offset(x, 41),
            Offset(x - 4, x == 29 ? 53 : 48),
            fill
              ..strokeWidth = 4
              ..strokeCap = StrokeCap.round,
          );
        }
      }
      c.translate(0, -6);
    }
    if (mood == 2) {
      c.drawPath(
        Path.combine(
          PathOperation.difference,
          Path()..addOval(const Rect.fromLTRB(4, 5, 53, 52)),
          Path()..addOval(const Rect.fromLTRB(28, -5, 65, 33)),
        ),
        fill,
      );
      c.drawPath(
        Path()
          ..moveTo(43, 4)
          ..lineTo(46, 12)
          ..lineTo(54, 15)
          ..lineTo(46, 18)
          ..lineTo(43, 26)
          ..lineTo(40, 18)
          ..lineTo(32, 15)
          ..lineTo(40, 12)
          ..close(),
        fill,
      );
      c.translate(-8, 7);
    }
    if (size.width >= 30) {
      for (final x in [21.0, 35.0]) {
        if (mood == 1 || mood == 3) {
          c.drawCircle(Offset(x, 25), 1.8, Paint()..color = dark.color);
        } else {
          c.drawPath(
            Path()
              ..moveTo(x - 3, 25)
              ..quadraticBezierTo(
                x,
                mood == 2
                    ? 25
                    : mood == 0
                    ? 29
                    : 19,
                x + 3,
                25,
              ),
            dark,
          );
        }
      }
      c.drawPath(
        Path()
          ..moveTo(23, 34)
          ..quadraticBezierTo(
            28,
            mood < 2
                ? 27
                : mood == 2
                ? 34
                : 40,
            33,
            34,
          ),
        dark,
      );
    }
    c.restore();
  }

  @override
  bool shouldRepaint(_WeatherMark old) => old.mood != mood || old.paper != paper;
}
