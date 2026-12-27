import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Small, self-contained scenes rendered in local coordinates. No image
/// requests and no idle tickers while the library is behind another section.
enum Cover {
  hockey,
  cycles,
  sprint,
  fleet,
  darts,
  bowling,
  golf,
  goal,
  reflex,
  words,
  squares,
  connect,
  crosses,
  tiles,
  snake,
  mine,
  sudoku,
  orbit,
  ricochet,
  spy,
  identity,
  pairs,
  circuit,
  lander,
  daily,
  hoops,
}

class GameArtwork extends StatelessWidget {
  final Cover cover;
  final bool featured;
  const GameArtwork(this.cover, {super.key, this.featured = false});
  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: ClipRect(
      child: CustomPaint(painter: _CoverArt(cover, featured), size: Size.infinite),
    ),
  );
}

const _white = Color(0xFFFFFFFF);
const _ink = Color(0xFF09112B);
const _coral = Color(0xFFFF4956);
const _ice = Color(0xFF42EDFF);
const _sun = Color(0xFFFFC950);
const _mint = Color(0xFF49F0AE);
const _indigo = Color(0xFF5650EB);
const _pi = math.pi;

class _CoverArt extends CustomPainter {
  final Cover kind;
  final bool featured;
  _CoverArt(this.kind, this.featured);
  @override
  bool shouldRepaint(_CoverArt old) => kind != old.kind || featured != old.featured;

  @override
  void paint(Canvas c, Size size) {
    if (size.isEmpty) return;
    final (base, light) = switch (kind) {
      Cover.hockey => (const Color(0xFF061632), const Color(0xFF106989)),
      Cover.cycles => (const Color(0xFF170E40), const Color(0xFF7142BF)),
      Cover.sprint => (const Color(0xFF711732), const Color(0xFFEC5138)),
      Cover.fleet => (const Color(0xFF05254D), const Color(0xFF108AAB)),
      Cover.darts => (const Color(0xFF14362F), const Color(0xFF289668)),
      Cover.bowling => (const Color(0xFF291550), const Color(0xFF9167DE)),
      Cover.golf => (const Color(0xFF04463F), const Color(0xFF3CBF73)),
      Cover.goal => (const Color(0xFF11314B), const Color(0xFF408FD8)),
      Cover.reflex => (const Color(0xFF43103F), const Color(0xFFE34677)),
      Cover.words => (const Color(0xFF42235F), const Color(0xFFBD79DC)),
      Cover.squares => (const Color(0xFF0A435A), const Color(0xFF309C9E)),
      Cover.connect => (const Color(0xFF142459), const Color(0xFF3D73E4)),
      Cover.crosses => (const Color(0xFF711D4A), const Color(0xFFEF6872)),
      Cover.tiles => (const Color(0xFFAE4327), const Color(0xFFFF9F3B)),
      Cover.snake => (const Color(0xFF073545), const Color(0xFF17826E)),
      Cover.mine => (const Color(0xFF402141), const Color(0xFFAA527B)),
      Cover.sudoku => (const Color(0xFF2B2860), const Color(0xFF707CCA)),
      Cover.orbit => (const Color(0xFF0D1030), const Color(0xFF603DAD)),
      Cover.ricochet => (const Color(0xFF021939), const Color(0xFF214996)),
      Cover.spy => (const Color(0xFF33152D), const Color(0xFFE34565)),
      Cover.identity => (const Color(0xFF005069), const Color(0xFF27B7BE)),
      Cover.pairs => (const Color(0xFF1D1146), const Color(0xFF9065DC)),
      Cover.circuit => (const Color(0xFF06243C), const Color(0xFF147071)),
      Cover.lander => (const Color(0xFF13162D), const Color(0xFF405899)),
      Cover.daily => (const Color(0xFF095349), const Color(0xFF32B686)),
      Cover.hoops => (const Color(0xFF461238), const Color(0xFFE76144)),
    };
    final w = size.width, h = size.height;
    final large = featured && w > 540;
    final zoom = featured ? math.min(w / (large ? 440 : 318), h / 192) : math.min(w / 245, h / 176);
    final x = featured ? w * (large ? 0.724 : .806) : w * .5;
    final y = h * (featured ? 0.51 : .50);
    c.save();
    c.translate(x, y);
    c.scale(zoom);
    final bounds = Rect.fromLTWH(-x / zoom, -y / zoom, w / zoom, h / zoom);
    final s = _Scene(c, bounds);
    c.drawRect(bounds, s.solid(base));
    s.glow(18, -32, 252, light);
    s.glow(-130, 114, 166, light.withValues(alpha: .54));
    switch (kind) {
      case Cover.hockey:
        s.hockey();
      case Cover.golf:
        s.golf();
      case Cover.bowling:
        s.bowling();
      case Cover.darts:
        s.darts();
      case Cover.goal:
        s.goal();
      case Cover.fleet:
        s.fleet();
      case Cover.sprint:
        s.sprint();
      case Cover.cycles:
        s.cycles();
      case Cover.words:
        s.words();
      case Cover.reflex:
        s.reflex();
      case Cover.squares:
      case Cover.connect:
      case Cover.crosses:
      case Cover.tiles:
      case Cover.sudoku:
        s.board(kind);
      case Cover.snake:
        s.snake();
      case Cover.mine:
        s.mine();
      case Cover.orbit:
        s.orbit();
      case Cover.ricochet:
        s.ricochet();
      case Cover.spy:
        s.spy();
      case Cover.identity:
      case Cover.pairs:
        s.cards(kind);
      case Cover.circuit:
        s.circuit();
      case Cover.lander:
        s.lander();
      case Cover.daily:
        s.daily();
      case Cover.hoops:
        s.hoops();
    }
    c.restore();
  }
}

class _Scene {
  final Canvas c;
  final Rect bounds;
  _Scene(this.c, this.bounds);
  Paint solid(Color color) => Paint()..color = color;
  Paint ramp(Rect rect, List<Color> colors, {bool vertical = false}) => Paint()
    ..shader = LinearGradient(
      begin: vertical ? Alignment.topCenter : Alignment.centerLeft,
      end: vertical ? Alignment.bottomCenter : Alignment.centerRight,
      colors: colors,
    ).createShader(rect);
  Paint stroke(Color color, double width) => solid(color)
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  void line(double x, double y, double a, double b, Color color, double width) =>
      c.drawLine(Offset(x, y), Offset(a, b), stroke(color, width));
  Rect box(double x, double y, double w, double h) =>
      Rect.fromCenter(center: Offset(x, y), width: w, height: h);
  void oval(double x, double y, double w, double h, Color col) => c.drawOval(box(x, y, w, h), solid(col));
  void glow(double x, double y, double radius, Color color) {
    final r = box(x, y, 2 * radius, 2 * radius);
    c.drawOval(
      r,
      Paint()..shader = RadialGradient(colors: [color, color.withValues(alpha: 0)]).createShader(r),
    );
  }

  void shadow(double x, double y, double w, double h, {double intensity = .7}) {
    c.save();
    c.translate(x, y);
    c.scale(1, h / w);
    glow(0, 0, w / 2, Colors.black.withValues(alpha: intensity));
    c.restore();
  }

  void at(double x, double y, double angle, void Function() draw, {double scale = 1}) {
    c.save();
    c.translate(x, y);
    c.rotate(angle);
    c.scale(scale);
    draw();
    c.restore();
  }

  void tile(Rect r, double round, Paint p) =>
      c.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(round)), p);
  void poly(List<double> pts, Color col) {
    final path = Path()..moveTo(pts[0], pts[1]);
    for (int i = 2; i < pts.length; i += 2) {
      path.lineTo(pts[i], pts[i + 1]);
    }
    c.drawPath(path..close(), solid(col));
  }

  void label(String value, double x, double y, double size, Color col) {
    final t = TextPainter(
      text: TextSpan(
        text: value,
        style: TextStyle(
          fontFamily: 'Manrope',
          fontSize: size,
          height: 1,
          fontWeight: FontWeight.w800,
          color: col,
          letterSpacing: -size * .05,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    t.paint(c, Offset(x - t.width / 2, y - t.height / 2));
    t.dispose();
  }

  void ball(double x, double y, double radius, List<Color> colors) {
    final r = box(x, y, 2 * radius, 2 * radius);
    c.drawOval(
      r,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-.45, -.57),
          radius: .82,
          colors: colors,
        ).createShader(r),
    );
    c.drawOval(r.deflate(.6), stroke(const Color(0x40FFFFFF), 1));
  }

  void streaks(Color hue) {
    final rng = math.Random(24);
    for (int i = 0; i < 36; i++) {
      final x = rng.nextDouble() * 610 - 305, y = rng.nextDouble() * 250 - 125, w = (i % 4 + 1) * 18.0;
      line(x, y, x + w, y - w * .2, hue.withValues(alpha: .04 + .025 * (i % 6)), i % 5 == 0 ? 2 : 1);
    }
  }

  void lander() {
    final rng = math.Random(421);
    for (int i = 0; i < 100; i++) {
      final r = rng.nextDouble() * 2.4 + .5;
      oval(rng.nextDouble() * 500 - 250, rng.nextDouble() * 210 - 105, r, r, Colors.white70);
    }
    ball(96, -39, 29, const [_white, _ice, _indigo, _ink]);
    poly([
      -330,
      45,
      -148,
      25,
      -96,
      50,
      -75,
      38,
      -34,
      63,
      54,
      63,
      132,
      31,
      310,
      46,
      310,
      192,
      -330,
      192,
    ], const Color(0xFF8893B4));
    poly([
      -330,
      57,
      -155,
      49,
      -88,
      69,
      54,
      66,
      133,
      50,
      310,
      55,
      310,
      192,
      -330,
      192,
    ], const Color(0xFF566682));
    shadow(0, 62, 161, 16);
    line(-63, 60, 63, 60, _mint, 4);
    at(-15, -19, -.21, () {
      glow(0, 64, 51, _coral);
      poly([-14, 28, 0, 86, 14, 28], _sun);
      poly([-7, 28, 0, 68, 7, 28], _white);
      for (final d in [-1.0, 1.0]) {
        line(23 * d, 3, 48 * d, 36, _ink, 10);
        line(23 * d, 3, 48 * d, 36, _white, 5);
        line(39 * d, 38, 57 * d, 38, _sun, 7);
      }
      tile(box(0, 26, 34, 17), 5, solid(_ink));
      tile(
        box(0, -14, 70, 62),
        21,
        ramp(box(0, -14, 70, 62), const [_white, Color(0xFFEBF7FF), Color(0xFF708AC8)]),
      );
      tile(box(0, 15, 76, 15), 4, solid(_sun));
      oval(0, -16, 46, 39, _ink);
      ball(0, -16, 15, const [_white, _ice, _indigo, _ink]);
    });
  }

  void daily() {
    at(0, 0, -.16, () {
      for (int j = -1; j <= 1; j++) {
        for (int i = -2; i <= 2; i++) {
          final x = 47.0 * i, y = 47.0 * j;
          final r = box(x, y, 42, 42);
          if (j != 0) {
            tile(r, 9, solid(Colors.white12));
            tile(r, 9, stroke(Colors.white30, 1));
            continue;
          }
          tile(r.shift(const Offset(0, 4)), 8, solid(const Color(0xFF164239)));
          tile(
            r,
            8,
            solid(
              i == 0
                  ? _sun
                  : i == -1
                  ? _mint
                  : _white,
            ),
          );
          label('СЛОВО'[i + 2], x, y, 28, _ink);
        }
      }
    });
  }

  void hoops() {
    streaks(_sun);
    at(47, 4, -.07, () {
      tile(box(0, -29, 130, 84), 8, solid(_white));
      tile(box(0, -29, 120, 74), 5, solid(const Color(0xFF412445)));
      c.drawRect(box(0, -20, 49, 38), stroke(_white, 4));
      for (int i = -4; i <= 4; i++) {
        line(i * 12.0, 1, (i + 2).clamp(-4, 4) * 7.0, 62, Colors.white70, 2.6);
        line(i * 12.0, 1, (i - 2).clamp(-4, 4) * 7.0, 62, Colors.white70, 2.6);
      }
      line(-50, 0, 50, 0, _coral, 9);
      line(-50, -2, 50, -2, _sun, 3);
    });
    at(-49, 4, .45, () {
      shadow(0, 62, 116, 18);
      ball(0, 0, 57, const [Color(0xFFFFD467), Color(0xFFFF8131), Color(0xFFC23A1B), Color(0xFF622133)]);
      final p = stroke(const Color(0xFF46202E), 4);
      line(-55, 0, 55, 0, const Color(0xFF46202E), 4);
      c.drawPath(
        Path()
          ..moveTo(0, -55)
          ..quadraticBezierTo(-20, 0, 0, 55),
        p,
      );
      for (final d in [-1.0, 1.0]) {
        c.drawPath(
          Path()
            ..moveTo(38 * d, -39)
            ..quadraticBezierTo(4 * d, 0, 38 * d, 39),
          p,
        );
      }
    });
  }

  void orbit() {
    final rng = math.Random(18);
    for (int i = 0; i < 120; i++) {
      final r = rng.nextDouble() * 2.7 + .25;
      oval(rng.nextDouble() * 520 - 260, rng.nextDouble() * 220 - 110, r, r, Colors.white70);
    }
    at(0, 0, -.38, () {
      final ring = box(0, 0, 216, 59);
      c.drawOval(ring, stroke(_ice.withValues(alpha: .38), 4));
      ball(0, 0, 58, const [Color(0xFFFFE7AF), Color(0xFFFF8964), Color(0xFFAA285E), Color(0xFF251646)]);
      c.drawArc(ring, 0, _pi, false, stroke(_ice, 5));
      c.drawArc(ring.deflate(7), 0, _pi, false, stroke(_white, 1));
      at(-87, -18, -.3, () {
        glow(-17, 0, 30, _ice);
        poly([-22, -16, 21, 0, -22, 16, -14, 0], _white);
        poly([-14, 0, 21, 0, -22, 16], _ice);
        poly([-7, -6, 9, 0, -7, 6], _ink);
      });
      glow(88, 15, 30, _sun);
      oval(88, 15, 13, 13, _white);
    });
  }

  void star(double x, double y, double size, Color color) {
    final pts = <double>[];
    for (int i = 0; i < 10; i++) {
      final a = i * _pi / 5 - _pi / 2;
      final r = i.isEven ? size : size * .49;
      pts.addAll([x + r * math.cos(a), y + r * math.sin(a)]);
    }
    poly(pts, color);
  }

  void ricochet() {
    at(0, 0, -.16, () {
      for (double x = -250; x < 250; x += 24) {
        line(x, -150, x, 150, Colors.white10, 1);
      }
      for (double y = -150; y < 150; y += 24) {
        line(-250, y, 250, y, Colors.white10, 1);
      }
      c.drawOval(box(-112, 2, 20, 93), stroke(const Color(0xFFAF68FF), 6));
      tile(box(-18, -54, 127, 13), 6, solid(_ice));
      tile(box(23, 57, 96, 13), 6, solid(_indigo));
      for (int k = 0; k < 3; k++) {
        final a = [
          const Offset(-78, 25),
          const Offset(-23, -42),
          const Offset(26, 45),
          const Offset(87, -19),
        ];
        for (int j = 0; j < 9; j++) {
          final p = Offset.lerp(a[k], a[k + 1], j / 9)!;
          oval(p.dx, p.dy, 5, 5, _white);
        }
      }
      glow(85, -22, 60, _sun);
      star(85, -22, 34, _sun);
      star(85, -23, 23, const Color(0xFFFFF5BD));
      glow(-78, 25, 53, _ice);
      ball(-78, 28, 29, const [_ice, Color(0xFF067FB2), _ink]);
      ball(-78, 21, 29, const [_white, _ice, Color(0xFF09B693)]);
      c.drawOval(box(-78, 21, 44, 44), stroke(_white, 2.6));
    });
  }

  void spy() {
    at(0, 0, -.12, () {
      for (int i = 0; i < 5; i++) {
        c.drawOval(box(0, 0, 112 + i * 61, 112 + i * 61), stroke(Colors.white12, 2));
      }
      oval(0, 0, 140, 140, const Color(0xFFFFB170));
      poly([-98, 41, -49, 39, -43, 23, 43, 23, 49, 39, 98, 41, 61, 83, -61, 83], _ink);
      poly([-53, -11, -34, -68, -3, -61, 35, -68, 53, -11], _ink);
      poly([-49, -29, 48, -29, 52, -15, -52, -15], _coral);
      tile(box(0, -11, 180, 13), 7, solid(_ink));
      oval(0, 7, 87, 78, _ink);
      for (final d in [-1.0, 1.0]) {
        at(19 * d, 10, -.19 * d, () => oval(0, 0, 24, 10, _white));
      }
    });
  }

  void cards(Cover kind) {
    streaks(_white);
    shadow(0, 68, 215, 48);
    for (final d in [-1.0, 1.0]) {
      at(d * 44, 2, d * .22, () {
        tile(box(0, 7, 88, 115), 12, solid(_ink));
        tile(box(0, 0, 88, 115), 12, solid(_white));
        final pair = kind == Cover.pairs;
        tile(
          box(0, 0, 76, 103),
          8,
          solid(
            pair
                ? const Color(0xFF6639BD)
                : d < 0
                ? _sun
                : _coral,
          ),
        );
        if (pair) {
          star(0, 0, 35, _sun);
          star(0, 0, 23, const Color(0xFFFFF3B0));
        } else if (d < 0) {
          oval(0, -14, 35, 35, _ink);
          tile(box(0, 19, 58, 28), 13, solid(_ink));
        } else {
          label('?', 0, -3, 76, _white);
        }
      });
    }
    if (kind == Cover.pairs) {
      glow(0, 43, 36, _mint);
      oval(0, 43, 42, 42, _mint);
      line(-10, 42, -3, 49, _ink, 5);
      line(-3, 49, 10, 36, _ink, 5);
    }
  }

  void circuit() {
    at(0, 0, -.2, () {
      for (int y = -1; y <= 1; y++) {
        for (int x = -2; x <= 2; x++) {
          tile(box(x * 58, y * 58, 54, 54), 8, solid(const Color(0xA00C243B)));
        }
      }
      for (final d in [-1.0, 1.0]) {
        line(0, 0, d * 58, 0, _mint, 8);
        line(d * 58, 0, d * 58, d * 58, _mint, 8);
        line(d * 58, d * 58, d * 152, d * 58, _mint, 8);
        line(-d * 152, 0, -d * 116, 0, _mint, 8);
        line(-d * 116, 0, -d * 116, d * 58, _mint, 8);
        line(-d * 116, d * 58, 0, d * 58, _mint, 8);
        for (final x in [-116.0, 0.0, 58.0]) {
          glow(x * d, d * 58, 25, _mint);
          oval(x * d, d * 58, 23, 23, _mint);
          oval(x * d, d * 58, 10, 10, _ink);
        }
      }
      glow(0, 0, 62, _sun);
      oval(0, 0, 69, 69, _sun);
      poly([10, -26, -17, 3, 0, 3, -8, 26, 17, -4, 3, -4], _ink);
    });
  }

  void hockey() {
    // Raked, perforated tabletop with an illuminated centre line.
    at(0, 0, -.28, () {
      for (int i = -22; i <= 18; i++) {
        for (int j = -11; j <= 11; j++) {
          oval(i * 13.0, j * 11.0, 1.65, 1.1, const Color(0x5502081D));
        }
      }
      for (final (x, col) in [(-160.0, _ice), (157.0, _coral)]) {
        glow(x, 0, 142, col.withValues(alpha: .31));
        c.drawOval(box(x, 0, 116, 78), stroke(col.withValues(alpha: .52), 1.4));
        oval(x, 0, 9, 6, col.withValues(alpha: .6));
      }
      const dim = Color(0x699BE6FF);
      c.drawOval(box(0, 0, 134, 92), stroke(dim, 2));
      c.drawOval(box(0, 0, 120, 82), stroke(dim, 1));
      line(0, -180, 0, 180, dim, 2);
      for (final y in [-97.0, 97.0]) {
        line(-370, y, 320, y, const Color(0x7706EFFC), 10);
        line(-370, y, 320, y, const Color(0xFFA2FFFF), 1.6);
      }
      for (int i = 0; i < 6; i++) {
        final y = i * 3.2 + 3;
        final r = Rect.fromLTRB(-104 + i * 9, y, 14, y + 2);
        c.drawRect(r, ramp(r, [const Color(0x0020DBFF), const Color(0xCC89F9FF)]));
      }
      _striker(-64, 17, _ice, const Color(0xFF026DF7), const Color(0xFF062197));
      _striker(70, -19, const Color(0xFFFF9483), _coral, const Color(0xFF890035));
      shadow(12, 26, 70, 19);
      glow(10, 12, 42, _sun.withValues(alpha: .50));
      oval(12, 17, 43, 27, const Color(0xFFBD510B));
      oval(12, 15, 43, 27, _sun);
      oval(12, 11, 43, 27, const Color(0xFFFFED97));
      c.drawOval(box(12, 11, 35, 21), stroke(const Color(0xFFE49C1B), 1.3));
      oval(12, 11, 17, 10, _sun);
      for (int i = 0; i < 11; i++) {
        final a = i * .36 + 1.55;
        final cos = math.cos(a), sin = math.sin(a);
        line(
          12 + 24 * cos,
          11 + 17 * sin,
          12 + (27 + i % 3 * 5) * cos,
          11 + (20 + i % 3 * 6) * sin,
          _sun,
          1.3,
        );
      }
    });
  }

  void _striker(double x, double y, Color light, Color mid, Color deep) {
    at(x, y, 0, () {
      shadow(6, 22, 146, 55);
      glow(0, 4, 77, mid.withValues(alpha: .48));
      oval(0, 8, 98, 67, deep);
      oval(0, 4, 98, 67, light);
      final base = box(0, 0, 98, 67);
      c.drawOval(base, ramp(base, [light, mid, deep, mid]));
      c.drawOval(base.deflate(1), stroke(light, 1.6));
      c.drawOval(box(0, -1, 80, 54), stroke(deep, 3));
      c.drawOval(box(0, -2, 75, 50), stroke(light.withValues(alpha: .65), 1.3));
      final handle = Path()
        ..moveTo(-29, 0)
        ..quadraticBezierTo(-17, -10, -20, -35)
        ..lineTo(20, -35)
        ..quadraticBezierTo(17, -10, 29, 0)
        ..cubicTo(29, 21, -29, 21, -29, 0);
      c.drawPath(handle, ramp(handle.getBounds(), [mid, light, mid, deep, mid]));
      oval(0, -33, 41, 26, deep);
      oval(0, -35, 41, 26, mid);
      final top = box(0, -36, 39, 25);
      c.drawOval(top, ramp(top, [light, mid], vertical: true));
      c.drawOval(top, stroke(light, 1.6));
      c.drawArc(top.deflate(3), -3, 1.5, false, stroke(const Color(0xAFFCFFFF), 1.6));
      glow(-11, -45, 15, const Color(0x75FFFFFF));
    });
  }

  void bowling() {
    streaks(_white);
    for (int i = -6; i <= 6; i++) {
      line(i * 14.0, -40, i * 43.0, 111, const Color(0x36DBBBFF), 1.2);
    }
    void pin(double x, double y, double rot, double scale) {
      at(x, y, rot, () {
        shadow(4, 51, 62, 20);
        final p = Path()
          ..moveTo(-11, 48)
          ..cubicTo(-30, 24, -8, 2, -8, -15)
          ..cubicTo(-8, -28, -15, -37, -10, -48)
          ..cubicTo(-6, -57, 6, -57, 10, -48)
          ..cubicTo(15, -37, 8, -28, 8, -15)
          ..cubicTo(8, 2, 30, 24, 11, 48)
          ..quadraticBezierTo(0, 53, -11, 48);
        c.drawPath(
          p,
          ramp(p.getBounds(), [
            const Color(0xFFADA3DD),
            _white,
            const Color(0xFFE5E3FF),
            const Color(0xFF615596),
          ]),
        );
        c.save();
        c.clipPath(p);
        for (final yy in [-22.0, -12.0]) {
          line(-12, yy, 12, yy, _coral, 6);
        }
        c.restore();
      }, scale: scale);
    }

    pin(-70, -14, -.54, .93);
    pin(0, -25, -.15, .98);
    pin(82, -12, .68, .96);
    pin(44, 6, .25, 1.14);
    shadow(-18, 65, 152, 26);
    ball(-24, 21, 48, const [Color(0xFFE2C8FF), Color(0xFF9954EF), Color(0xFF4D14AA), Color(0xFF17084B)]);
    for (final p in [const Offset(-34, -3), const Offset(-14, -9), const Offset(-12, 10)]) {
      oval(p.dx, p.dy + 1.4, 11, 10, const Color(0xFFBB7BFF));
      oval(p.dx, p.dy, 11, 10, const Color(0xFF170941));
    }
    c.drawArc(box(-24, 21, 83, 83), 2.95, .9, false, stroke(const Color(0x77FFFFFF), 3));
  }

  void golf() {
    for (int i = -9; i <= 9; i++) {
      line(i * 54 - 55, -105, i * 54 + 55, 105, const Color(0x1CACFFA2), 25);
    }
    oval(8, 27, 250, 95, const Color(0x75165D35));
    oval(8, 24, 250, 95, const Color(0xFF32B879));
    oval(0, 24, 204, 78, const Color(0xFF6ED17E));
    oval(25, 24, 49, 18, const Color(0xFFDAFDCF));
    oval(25, 26, 48, 17, const Color(0xFF102B3A));
    line(27, 23, 27, -70, const Color(0xFF15746A), 5);
    line(25, 23, 25, -71, _white, 3);
    final flag = Path()
      ..moveTo(26, -71)
      ..cubicTo(53, -84, 61, -55, 101, -58)
      ..quadraticBezierTo(63, -28, 26, -32);
    c.drawPath(
      flag,
      ramp(flag.getBounds(), [_coral, const Color(0xFFFF735C), const Color(0xFFDE164C), _coral]),
    );
    shadow(-42, 57, 104, 22);
    ball(-43, 28, 31, const [_white, Color(0xFFFCFAEB), Color(0xFFAEDEDB), Color(0xFF4B9295)]);
    for (int j = -4; j <= 4; j++) {
      for (int i = -4; i <= 4; i++) {
        final x = i * 6.4 + (j.isEven ? 3.2 : 0), y = j * 6.1;
        if (x * x + y * y < 781) oval(x - 43, y + 28, 2.9, 2.5, const Color(0x40195E7C));
      }
    }
    for (int i = 0; i < 6; i++) {
      line(50 + i * 5, 66, 42 + i * 8, 61.0 - i % 3 * 4, _mint, 2);
    }
  }

  void darts() {
    at(-19, 3, -.12, () {
      shadow(6, 68, 230, 42);
      oval(6, 5, 164, 164, _ink);
      oval(0, 0, 164, 164, const Color(0xFF26263B));
      c.drawOval(box(0, 0, 164, 164), stroke(const Color(0xFFDDCBC0), 1.8));
      for (int i = 0; i < 20; i++) {
        final a = i * _pi / 10 - _pi * .55;
        for (final (r, t) in [(70.0, true), (63.0, false), (44.0, true), (37.0, false)]) {
          c.drawArc(
            box(0, 0, r * 2, r * 2),
            a,
            _pi / 10 + .002,
            true,
            solid(t ? (i.isEven ? _coral : _mint) : (i.isEven ? _ink : const Color(0xFFFFEDCD))),
          );
        }
        oval(math.cos(a + .157) * 76, math.sin(a + .157) * 76, 2.8, 2.8, _white);
      }
      oval(0, 0, 26, 26, _mint);
      oval(0, 0, 14, 14, _coral);
    });
    at(-19, 3, -.53, () {
      line(6, 4, 112, 8, const Color(0x70000000), 6);
      line(0, 0, 109, 0, _white, 2);
      line(26, 0, 65, 0, _sun, 9);
      line(68, 0, 102, 0, _ink, 5);
      for (int i = 0; i < 8; i++) {
        line(30 + i * 4, -3, 30 + i * 4, 3, const Color(0xFFAB5222), 1.5);
      }
      poly([86, 0, 106, -19, 139, -19, 123, 0], _coral);
      poly([86, 0, 116, 0, 140, 15, 109, 15], const Color(0xFFFF8D61));
      line(91, 0, 135, 0, _sun, 3);
    });
  }

  void goal() {
    at(-4, -5, -.12, () {
      for (int i = -10; i <= 10; i++) {
        line(i * 17.0, -120, i * 17.0, 115, const Color(0x4773DFFF), 1.4);
        line(-200, i * 17.0, 200, i * 17.0, const Color(0x4773DFFF), 1.4);
      }
      line(-207, -52, 105, -52, _white, 6);
      line(105, -52, 105, 130, _white, 6);
    });
    streaks(_white);
    shadow(0, 72, 177, 19);
    ball(-4, 1, 66, const [_white, Color(0xFFF3F6FF), Color(0xFFC0DCF6), Color(0xFF2B4A75)]);
    at(-4, 1, -.35, () {
      for (int i = 0; i < 5; i++) {
        at(0, 0, i * _pi * .4, () {
          line(0, -12, 0, -42, const Color(0xFF798FB2), 1.2);
          line(0, -42, 31, -44, const Color(0xFF798FB2), 1.2);
          line(0, -42, -31, -44, const Color(0xFF798FB2), 1.2);
          poly([-19, -52, 0, -62, 19, -52, 13, -34, -13, -34], _ink);
          poly([-12, -63, 0, -65, 12, -63, 19, -52, -19, -52], _ink);
        });
      }
      poly([0, -24, 23, -7, 14, 20, -14, 20, -23, -7], _ink);
    });
  }

  void cycles() {
    // Two sweeping trails laid over a perspective grid.
    for (int i = -10; i <= 10; i++) {
      line(i * 13.0, -100, i * 62.0, 110, const Color(0x448784FF), 1);
      line(-295, i * 18.0, 295, i * 18.0, const Color(0x448784FF), 1);
    }
    for (final (x, y, rot, col) in [
      (-27.0, -26.0, -.22, _ice),
      (28.0, 21.0, -.28, const Color(0xFFFF8B31)),
    ]) {
      at(x, y, rot, () {
        final path = Path()
          ..moveTo(-380, 47)
          ..lineTo(-158, 47)
          ..quadraticBezierTo(-108, 47, -108, 29)
          ..quadraticBezierTo(-108, 0, -64, 0)
          ..lineTo(-20, 0);
        for (final width in [23.0, 12.0, 5.0, 1.4]) {
          c.drawPath(path, stroke(width < 2 ? _white : col.withValues(alpha: width < 7 ? 0.94 : .16), width));
        }
        shadow(4, 19, 108, 21);
        glow(2, 0, 66, col.withValues(alpha: .43));
        for (final xx in [-22.0, 24.0]) {
          oval(xx, 5, 36, 36, _ink);
          c.drawOval(box(xx, 5, 26, 26), stroke(col, 3));
          c.drawOval(box(xx, 5, 18, 18), stroke(col.withValues(alpha: .5), 1.4));
        }
        poly([-34, -7, -4, -13, 18, -24, 38, -6, 11, 7, -4, 8], _ink);
        line(-34, -7, 1, 3, col, 3);
        line(1, 3, 14, -7, col, 3);
        line(19, -22, 36, -8, col, 2);
        oval(3, -23, 16, 16, _ink);
        line(6, -24, 11, -24, _white, 1.8);
        glow(40, -5, 12, _white);
      }, scale: col == _ice ? 0.88 : 1.27);
    }
  }

  void sprint() {
    streaks(_sun);
    at(0, 0, -.37, () {
      for (int i = -2; i <= 2; i++) {
        line(-260, i * 68 - 29, 260, i * 68 - 29, const Color(0x44FFF8AD), 2);
      }
      for (int i = -12; i <= 12; i++) {
        for (int j = 0; j < 3; j++) {
          c.drawRect(box(84 + j * 10, i * 10.0, 10, 10), solid((i + j).isEven ? _white : _ink));
        }
      }
      for (final (x, y, col, shade) in [
        (-54.0, -59.0, _ice, const Color(0xFF0061B5)),
        (4.0, 10.0, _sun, const Color(0xFFE05E16)),
      ]) {
        at(x, y, 0, () {
          for (int i = -1; i <= 1; i++) {
            line(-212, 11 * i.toDouble(), -40, 11 * i.toDouble(), col.withValues(alpha: .58), 3);
          }
          shadow(-4, 10, 178, 63);
          for (final a in [-35.0, 36.0]) {
            for (final b in [-21.0, 21.0]) {
              tile(box(a, b, 26, 14), 4, solid(_ink));
              line(a - 9, b - 4, a + 9, b - 4, const Color(0xFF566488), 1.4);
            }
          }
          tile(box(-52, 0, 11, 60), 3, solid(shade));
          tile(box(-54, -2, 8, 59), 3, solid(col));
          tile(box(53, 0, 9, 53), 3, solid(col));
          tile(box(-8, 0, 76, 37), 12, ramp(box(-8, 0, 76, 37), [col, _white, col, shade], vertical: true));
          poly([26, -9, 55, -5, 55, 5, 26, 9], col);
          oval(1, 0, 34, 20, _ink);
          oval(3, -2, 13, 13, _white);
          line(-39, 0, -22, 0, shade, 3);
          line(17, -10, 17, 10, shade, 4);
        }, scale: x == 4 ? 1.18 : .83);
      }
    });
  }

  void fleet() {
    for (int i = -9; i <= 9; i++) {
      line(i * 28.0, -120, i * 28.0, 120, const Color(0x25C4F3FF), 1);
      line(-230, i * 28.0, 230, i * 28.0, const Color(0x25C4F3FF), 1);
    }
    at(-4, 2, -.44, () {
      for (int i = 0; i < 8; i++) {
        final w = (i * 3.5 + 14.0);
        line(-156 - i * 7, w, 72, 0, const Color(0x4BCDFBFF), 2.4);
        line(-156 - i * 7, -w, 72, 0, const Color(0x4BCDFBFF), 2.4);
      }
      poly([-85, -15, 53, -15, 96, 0, 55, 28, -85, 28], const Color(0xFF063961));
      poly([-87, -23, 53, -23, 96, 0, 53, 20, -87, 20], const Color(0xFF84A9C9));
      poly([-83, -19, 50, -19, 85, 0, 50, 15, -83, 15], const Color(0xFFCDE0EE));
      for (final x in [-63.0, 43.0]) {
        oval(x, -1, 32, 27, const Color(0xFF526991));
        oval(x, -5, 28, 25, _white);
        for (final y in [-9.0, -2.0]) {
          line(x + 4, y, x + 30, y, _ink, 3);
        }
      }
      tile(box(-10, -6, 57, 33), 5, solid(const Color(0xFF475C83)));
      tile(box(-10, -12, 57, 30), 4, solid(_white));
      tile(box(1, -14, 19, 26), 4, solid(_ink));
      tile(box(1, -19, 13, 23), 3, solid(_coral));
      line(-13, -16, -8, -50, _ink, 3);
      line(-22, -38, 2, -38, _ink, 2);
      poly([-8, -51, 13, -48, -9, -40], _sun);
    });
    for (final q in [const Offset(-85, -44), const Offset(82, 47)]) {
      c.drawCircle(q, 14, stroke(_ice, 2));
      c.drawCircle(q, 4, solid(_ice));
      c.drawCircle(q, 20, stroke(_ice.withValues(alpha: .44), 1));
    }
  }

  void words() {
    streaks(_white);
    for (final (x, y, a, col, t) in [
      (-59.0, 5.0, -.34, _sun, 'А'),
      (58.0, 5.0, .31, _mint, 'Я'),
      (0.0, 0.0, -.05, _white, '?'),
    ]) {
      at(x, y, a, () {
        shadow(5, 49, 127, 36);
        tile(box(0, 5, 81, 109), 13, solid(_ink.withValues(alpha: .53)));
        tile(box(0, 0, 81, 109), 13, solid(col));
        tile(box(0, 0, 70, 98), 9, stroke(const Color(0x33532686), 1.6));
        label(t, 0, -1, 60, const Color(0xFF54247E));
      });
    }
  }

  void reflex() {
    streaks(_sun);
    for (int i = 0; i < 3; i++) {
      c.drawCircle(Offset.zero, 48.0 + 17 * i, stroke(const Color(0x66FFB1BC), 1.6));
    }
    glow(0, 0, 93, const Color(0xB8FF681B));
    at(
      0,
      8,
      .1,
      () => poly([-2, -68, 49, -68, 11, -13, 51, -13, -33, 72, -16, 9, -48, 9], const Color(0xFF841F44)),
    );
    at(0, 0, .1, () {
      poly([-2, -68, 49, -68, 11, -13, 51, -13, -33, 72, -16, 9, -48, 9], _sun);
      poly([-2, -68, 49, -68, -12, -5, -48, 9], const Color(0xFFFFEF9A));
      line(-4, -58, -37, 0, _white, 3);
    });
  }

  void board(Cover k) {
    final count = k == Cover.connect ? 5 : 3;
    final rows = k == Cover.connect ? 4 : 3;
    final step = k == Cover.connect ? 34.0 : 44.0;
    final w = step * count + 17, h = step * rows + 17;
    at(0, 0, k == Cover.crosses ? 0.19 : -.15, () {
      shadow(12, h * .43, w * 1.6, 77);
      final bg = box(0, 0, w, h);
      final boardColor = switch (k) {
        Cover.connect => const Color(0xFF4E8FFF),
        Cover.sudoku => const Color(0xFFFFF3DC),
        _ => const Color(0x99211D48),
      };
      tile(bg.shift(const Offset(3, 6)), 15, solid(_ink));
      tile(bg, 15, solid(boardColor));
      tile(bg.deflate(.7), 15, stroke(const Color(0x66FFFFFF), 1.5));
      for (int i = 0; i < rows; i++) {
        for (int j = 0; j < count; j++) {
          final a = i * count + j;
          final x = (j - (count - 1) / 2) * step, y = (i - (rows - 1) / 2) * step;
          at(x, y, 0, () {
            switch (k) {
              case Cover.sudoku:
                tile(box(0, 0, 43.0, 43.0), 4, solid(a == 4 ? _indigo : const Color(0xFFFCEDD4)));
                tile(box(0, 0, 43.0, 43.0), 3, stroke(const Color(0x70836A70), 1));
                if (![0, 5, 7].contains(a)) label('819357642'[a], 0, 0, 29, a == 4 ? _white : _ink);
              case Cover.connect:
                oval(0, 0, 29, 29, _ink);
                if ([0, 1, 3, 4, 5, 8, 9].contains(a)) return;
                final color = [2, 6, 7, 11, 15, 17, 19].contains(a) ? _sun : _coral;
                oval(0, 2, 27, 27, const Color(0xFF822546));
                oval(0, -1, 27, 27, color);
                c.drawCircle(const Offset(0, -1), 10, stroke(const Color(0x61FFFFFF), 1));
              case Cover.squares:
                if (a.isEven) {
                  tile(box(0, 0, 40, 40), 3, solid((a % 4 == 0 ? _mint : _sun).withValues(alpha: .45)));
                }
                for (final f in [-22.0, 22.0]) {
                  line(-22, f, 22, f, a.isEven ? _mint : _sun, 3);
                  line(f, -22, f, 22, a.isEven ? _sun : _mint, 3);
                }
              case Cover.crosses:
                if (i < 2) line(-22, 22, 22, 22, const Color(0x4DFFFFFF), 2);
                if (j < 2) line(22, -22, 22, 22, const Color(0x4DFFFFFF), 2);
                if (i == j) {
                  line(-11, -11, 11, 11, _ice, 7);
                  line(-11, 11, 11, -11, _ice, 7);
                } else if (a == 1 || a == 5 || a == 6) {
                  c.drawCircle(Offset.zero, 13, stroke(_sun, 6));
                }
              case Cover.tiles:
                final value = [2, 0, 4, 16, 64, 8, 4, 2, 16][a];
                final color = switch (value) {
                  0 => const Color(0x22FFFFFF),
                  2 => _white,
                  4 => const Color(0xFFFFD6A4),
                  8 => _sun,
                  16 => const Color(0xFFFF924E),
                  _ => _coral,
                };
                tile(box(0, 0, 40, 40), 7, solid(color));
                if (value != 0) label('$value', 0, 0, 22, value >= 16 ? _white : _ink);
              default:
                break;
            }
          });
        }
      }
      if (k == Cover.squares) {
        for (int i = 0; i < 4; i++) {
          for (int j = 0; j < 4; j++) {
            oval(i * 44 - 66, j * 44 - 66, 11, 11, _white);
          }
        }
      }
    }, scale: .91);
  }

  void snake() {
    for (int i = -8; i <= 8; i++) {
      for (int j = -4; j <= 4; j++) {
        oval(i * 21.0, j * 21.0, 2.5, 2.5, const Color(0x66A1FFE6));
      }
    }
    final body = Path()
      ..moveTo(-115, 56)
      ..lineTo(23, 56)
      ..arcToPoint(const Offset(23, 1), radius: const Radius.circular(28), clockwise: false)
      ..lineTo(-52, 1)
      ..arcToPoint(const Offset(-52, -54), radius: const Radius.circular(28))
      ..lineTo(17, -54);
    c.drawPath(body.shift(const Offset(0, 6)), stroke(const Color(0xFF013640), 29));
    c.drawPath(body, stroke(const Color(0xFF70E574), 28));
    c.drawPath(body.shift(const Offset(0, -7)), stroke(const Color(0xFFA3FB69), 10));
    for (int i = 0; i < 4; i++) {
      oval(i * 21 - 57, 52, 7, 7, const Color(0xFF32945A));
    }
    tile(box(22, -53, 51, 40), 17, solid(const Color(0xFFBCF15C)));
    for (final y in [-65.0, -44.0]) {
      oval(31, y, 15, 15, _white);
      oval(34, y, 8, 8, _ink);
    }
    line(46, -54, 61, -54, _coral, 4);
    line(59, -54, 65, -58, _coral, 2);
    line(59, -54, 65, -50, _coral, 2);
    glow(90, -39, 42, _coral.withValues(alpha: .65));
    line(90, -54, 94, -69, _ink, 4);
    oval(99, -64, 15, 10, _mint);
    ball(91, -40, 18, const [Color(0xFFFFA08F), _coral, Color(0xFFB20945)]);
  }

  void mine() {
    streaks(_sun);
    shadow(6, 66, 170, 32);
    for (int i = 0; i < 9; i++) {
      at(-13, 2, i * 2 * _pi / 9, () {
        line(0, -35, 0, -69, _ink, 10);
        oval(0, -69, 19, 10, const Color(0xFF8090B9));
      });
    }
    ball(-13, 2, 53, const [Color(0xFF8691AF), Color(0xFF465173), Color(0xFF121731), _ink]);
    glow(-34, -28, 12, const Color(0x76FFFFFF));
    at(65, 3, .13, () {
      line(20, -60, 20, 59, _white, 5);
      poly([18, -60, -43, -32, 18, -10], _coral);
      line(0, 59, 40, 59, _ink, 7);
    });
  }
}
