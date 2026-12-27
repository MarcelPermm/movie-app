part of 'air_hockey.dart';

class _RinkEffects {
  final history = <Offset>[];
  double flash = 0;
  double _sample = 0;
  void advance(AirHockey game, double dt) {
    flash = math.max(0, flash - dt * 5);
    _sample += dt;
    if (_sample < .012) return;
    _sample = 0;
    if (history.length >= 8) history.removeAt(0);
    history.add(game.puck);
  }

  void reset() {
    history.clear();
    flash = 0;
  }
}

/// Неподвижная часть стола кэшируется отдельно от движущихся предметов.
class _SurfacePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    if (w <= 0 || size.height <= 0) return;
    final h = size.height;
    final bb = Offset.zero & size;
    final mid = bb.center;
    final bounds = RRect.fromRectAndRadius(bb, Radius.circular(w * .036));
    final brush = Paint()..isAntiAlias = true;
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * .003;
    void line(Offset a, Offset b, Color color, double width) {
      canvas.drawLine(
        a,
        b,
        pen
          ..color = color
          ..strokeWidth = width,
      );
    }

    canvas.drawRRect(bounds.inflate(w * .022), Paint()..color = const Color(0xff050914));
    canvas.drawRRect(
      bounds.inflate(w * .016),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xff567892), Color(0xff192d40), Color(0xff55738b), Color(0xff102034)],
        ).createShader(bb),
    );
    canvas.drawRRect(
      bounds,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0xff143653), Color(0xff102843), Color(0xff0b192e)],
          stops: [0, .7, 1],
          radius: .97,
        ).createShader(bb),
    );

    canvas.save();
    canvas.clipRRect(bounds);
    final dots = Path();
    for (int y = 1; y < h / (w * .025); y++) {
      for (int x = 1; x < 40; x++) {
        dots.addOval(Rect.fromCircle(center: Offset(w * .025 * x, w * .025 * y), radius: w * .00195));
      }
    }
    canvas.drawPath(dots, brush..color = const Color(0x5b051421));
    const dim = Color(0x4ce1f9ff);
    pen
      ..color = dim
      ..strokeWidth = w * .003;
    canvas.drawCircle(mid, w * .157, pen);
    canvas.drawCircle(mid, w * .174, pen..color = Colors.white12);
    canvas.drawCircle(mid, w * .053, pen);
    for (final s in [-1, 1]) {
      line(mid + Offset(s * w * .157, 0), mid + Offset(s * w * .5, 0), dim, w * .0035);
      for (int i = 1; i <= 4; i++) {
        final p = mid + Offset(w * (.22 + i * .054) * s, 0);
        line(p - Offset(0, w * .008), p + Offset(0, w * .008), dim, w * .0025);
      }
    }
    for (final i in [0, 1]) {
      final c = arcadeColor(i);
      final origin = Offset(w / 2, i == 0 ? 0 : h);
      final dy = i == 0 ? 1 : -1;
      canvas.drawCircle(
        origin,
        w * .44,
        Paint()
          ..shader = RadialGradient(
            colors: [c.withValues(alpha: .24), c.withValues(alpha: 0)],
          ).createShader(Rect.fromCircle(center: origin, radius: w * .44)),
      );
      canvas.drawCircle(origin, w * .267, brush..color = c.withValues(alpha: .08));
      canvas.drawCircle(
        origin,
        w * .267,
        pen
          ..color = c.withValues(alpha: .66)
          ..strokeWidth = w * .004,
      );
      canvas.drawCircle(
        origin,
        w * .285,
        pen
          ..color = c.withValues(alpha: .26)
          ..strokeWidth = w * .002,
      );
      for (final s in [-1, 1]) {
        final face = origin + Offset(s * w * .315, dy * w * .392);
        canvas.drawCircle(face, w * .059, pen..color = c.withValues(alpha: .37));
        canvas.drawCircle(face, w * .013, brush..color = c.withValues(alpha: .5));
        for (int k = 0; k < 3; k++) {
          final x = w * (.04 + k * .027) * s;
          line(
            origin + Offset(x, w * .308 * dy),
            origin + Offset(x, w * .322 * dy),
            c.withValues(alpha: .7),
            w * .006,
          );
        }
        for (int k = 0; k < 7; k++) {
          final p = origin + Offset(s * w * .488, dy * w * (.075 + k * .095));
          line(p, p + Offset(0, dy * w * .034), c.withValues(alpha: .46), w * .004);
        }
      }
    }
    canvas.restore();
    canvas.drawRRect(
      bounds,
      pen
        ..color = const Color(0x6049a1c7)
        ..strokeWidth = w * .003,
    );
    for (final i in [0, 1]) {
      final c = arcadeColor(i);
      final dy = i == 0 ? 1 : -1;
      final origin = Offset(w / 2, i == 0 ? 0 : h);
      final goal = w * AirHockey.goalWidth / 2;
      final a = origin - Offset(goal, 0);
      final b = origin + Offset(goal, 0);
      line(a, b, const Color(0xff040a12), w * .03);
      line(a - Offset(0, dy * w * .012), b - Offset(0, dy * w * .012), c, w * .006);
      for (int j = 1; j < 19; j++) {
        final p = a + Offset(goal * j / 9, 0);
        line(p, p - Offset(w * .008, dy * w * .011), c.withValues(alpha: .44), w * .002);
      }
      for (final s in [-1, 1]) {
        final railStart = origin + Offset(s * .47 * w, 0);
        final railEnd = origin + Offset(s * goal, 0);
        line(railStart, railEnd, c.withValues(alpha: .2), w * .018);
        line(railStart, railEnd, c, w * .006);
        canvas.drawCircle(railEnd, AirHockey.postR * w, brush..color = c);
        canvas.drawCircle(railEnd, AirHockey.postR * w * .47, brush..color = Colors.white);
      }
    }
  }

  @override
  bool shouldRepaint(_SurfacePainter old) => false;
}

class _PlayPainter extends CustomPainter {
  final AirHockey game;
  final _RinkEffects fx;
  final bool reverseTop;
  _PlayPainter(this.game, this.fx, Listenable ticker, {required this.reverseTop}) : super(repaint: ticker);

  // Световые сегменты табло остаются чёткими на любом масштабе.
  void _digit(Canvas canvas, int player) {
    const masks = [0x3f, 0x06, 0x5b, 0x4f, 0x66, 0x6d, 0x7d, 0x07];
    const segments = [
      (Offset(-9, -20), Offset(9, -20)),
      (Offset(11, -18), Offset(11, -2)),
      (Offset(11, 2), Offset(11, 18)),
      (Offset(-9, 20), Offset(9, 20)),
      (Offset(-11, 2), Offset(-11, 18)),
      (Offset(-11, -18), Offset(-11, -2)),
      (Offset(-9, 0), Offset(9, 0)),
    ];
    final mask = masks[game.scores[player]];
    final pen = Paint()..strokeWidth = 4.4;
    for (final (i, s) in segments.indexed) {
      pen.color = arcadeColor(player).withValues(alpha: (mask & (1 << i)) == 0 ? .06 : .51);
      canvas.drawLine(s.$1, s.$2, pen);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    if (w <= 0) return;
    for (final i in [0, 1]) {
      canvas.save();
      canvas.translate(w * .5, size.height * (i == 0 ? .308 : .692));
      if (i == 0 && reverseTop) canvas.rotate(math.pi);
      canvas.scale(w / 370);
      _digit(canvas, i);
      canvas.restore();
    }
    final puck = game.puck * w;
    final r = AirHockey.puckR * w;
    final trail = fx.history;
    final paint = Paint()..strokeCap = StrokeCap.round;
    for (int i = 0; i < trail.length; i++) {
      final weight = (i + 1) / trail.length;
      canvas.drawLine(
        trail[i] * w,
        i + 1 < trail.length ? trail[i + 1] * w : puck,
        paint
          ..color = arcadeText.withValues(alpha: .15 * weight)
          ..strokeWidth = r * weight * 1.45,
      );
    }
    if (fx.flash > 0) {
      canvas.drawCircle(
        game.impactPoint * w,
        r * (1.3 + (1 - fx.flash) * 1.6),
        Paint()
          ..color = arcadeText.withValues(alpha: fx.flash * .54)
          ..style = PaintingStyle.stroke
          ..strokeWidth = .005 * w * fx.flash,
      );
    }
    for (final i in [0, 1]) {
      _disc(canvas, game.mallets[i] * w, w * AirHockey.malletR, arcadeColor(i), false);
    }
    _disc(canvas, puck, r, const Color(0xffeaf8ff), true);
  }

  void _disc(Canvas canvas, Offset center, double radius, Color tint, bool puck) {
    final dark = Color.lerp(tint, const Color(0xff051222), .68)!;
    final light = Color.lerp(tint, Colors.white, .62)!;
    final rim = Paint()..style = PaintingStyle.stroke;
    final solid = Paint();
    void bevel(Offset pos, double r, List<Color> colors) {
      canvas.drawCircle(
        pos,
        r,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(-.32, -.44),
            radius: .79,
            colors: colors,
          ).createShader(Rect.fromCircle(center: pos, radius: r)),
      );
    }

    final offset = Offset(0, radius * .098);
    canvas.drawCircle(center + offset * 2, radius * 1.06, solid..color = Colors.black38);
    canvas.drawCircle(center + offset, radius, solid..color = dark);
    bevel(center, radius, [light, tint, dark]);
    canvas.drawCircle(
      center,
      radius * .975,
      rim
        ..color = light
        ..strokeWidth = radius * .049,
    );
    if (puck) {
      canvas.drawCircle(
        center,
        radius * .72,
        rim
          ..color = dark
          ..strokeWidth = radius * .11,
      );
      canvas.drawCircle(center, radius * .37, solid..color = Colors.white70);
    } else {
      canvas.drawCircle(
        center,
        radius * .78,
        rim
          ..color = dark.withValues(alpha: .55)
          ..strokeWidth = radius * .046,
      );
      canvas.drawCircle(center, radius * .55, solid..color = dark);
      bevel(center - offset * 1.48, radius * .51, [light, tint, dark]);
      canvas.drawCircle(
        center - offset * 1.48,
        radius * .475,
        rim
          ..color = light.withValues(alpha: .75)
          ..strokeWidth = radius * .038,
      );
    }
  }

  @override
  bool shouldRepaint(_PlayPainter old) => true;
}
