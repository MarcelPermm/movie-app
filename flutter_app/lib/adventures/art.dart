import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'adventure.dart';

/// Six original scenes, drawn at the target resolution even without a connection.
class AdventureArt extends StatelessWidget {
  const AdventureArt({super.key, required this.kind});
  final Adventure kind;
  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(painter: _Cover(kind), size: Size.infinite),
  );
}

class _Cover extends CustomPainter {
  const _Cover(this.kind);
  final Adventure kind;
  @override
  bool shouldRepaint(_Cover old) => old.kind != kind;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final s = size.height / 160;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.translate(size.width - 360 * s, 0);
    canvas.scale(s);
    final art = _Ink(canvas, 360 - size.width / s);
    switch (kind) {
      case Adventure.mystery:
        art.cinema();
      case Adventure.parallel:
        art.coast();
      case Adventure.alibi:
        art.tram();
      case Adventure.call:
        art.dome();
      case Adventure.twin:
        art.twin();
      case Adventure.rpg:
        art.tower();
    }
    canvas.restore();
  }
}

class _Ink {
  _Ink(this.c, this.left);
  final Canvas c;
  final double left;
  final random = math.Random(771);
  static const night = 0xff111529, ivory = 0xffffe9bd;
  Paint p(int col) => Paint()..color = Color(col);
  void fill(double x, double y, double w, double h, int col, [double r = 0]) {
    final rect = Rect.fromLTWH(x, y, w, h);
    if (r == 0) {
      c.drawRect(rect, p(col));
    } else {
      c.drawRRect(RRect.fromRectAndRadius(rect, Radius.circular(r)), p(col));
    }
  }

  void dot(double x, double y, double r, int col) => c.drawCircle(Offset(x, y), r, p(col));
  void line(double x, double y, double x2, double y2, int col, [double w = 1]) => c.drawLine(
    Offset(x, y),
    Offset(x2, y2),
    p(col)
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round,
  );
  void poly(List<double> a, int col) {
    final path = Path()..moveTo(a[0], a[1]);
    for (int i = 2; i < a.length; i += 2) {
      path.lineTo(a[i], a[i + 1]);
    }
    c.drawPath(path..close(), p(col));
  }

  void gradient(int sky, int ground) {
    final area = Rect.fromLTRB(left, 0, 360, 160);
    c.drawRect(
      area,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(sky), Color(ground)],
        ).createShader(area),
    );
  }

  void glow(double x, double y, double rad, int col) {
    final rect = Rect.fromCircle(center: Offset(x, y), radius: rad);
    c.drawRect(
      rect,
      Paint()..shader = RadialGradient(colors: [Color(col), Color(col).withValues(alpha: 0)]).createShader(rect),
    );
  }

  void sky({int n = 76}) {
    for (int i = 0; i < n; i++) {
      final x = left + random.nextDouble() * (360 - left), y = random.nextDouble() * 105;
      final radius = .25 + random.nextDouble() * .65;
      dot(x, y, radius, 0xaafff8e6);
      if (i % 17 == 0) {
        line(x - 2.3, y, x + 2.3, y, 0x77fff0dc, .7);
        line(x, y - 3.3, x, y + 3.3, 0xaafff0dc, .8);
      }
    }
  }

  void ridge(double h, double range, int col) {
    final points = <double>[left, 165];
    for (double x = left; x < 402; x += 30) {
      points.addAll([x, h + range * (random.nextDouble() - .5)]);
    }
    poly([...points, 400, 165], col);
  }

  void city(double base, int col) {
    for (double x = left - 5; x < 370;) {
      final height = 8 + random.nextDouble() * 34, w = 8 + random.nextDouble() * 15;
      fill(x, base - height, w, height + 1, col);
      for (double y = base - height + 4; y < base - 3; y += 6) {
        for (double dx = 3; dx < w - 2; dx += 4) {
          if (random.nextInt(5) == 0) fill(x + dx, y, 1.7, 2.5, 0x9effc47b);
        }
      }
      x += w - 1;
    }
  }

  void lamp(double x, double y, int col) {
    glow(x, y, 16, col);
    dot(x, y, 2.6, ivory);
  }

  void cinema() {
    gradient(0xff1b1228, 0xff8a3042);
    for (double x = left - 4; x < 360; x += 14) {
      fill(x, 0, 10, 134, 0x401a1026, 4);
      line(x + 12, 0, x + 12, 115, 0x20ff7880, 2);
    }
    glow(244, 58, 116, 0xa0fa9b56);
    fill(151, 13, 183, 102, 0xff261927, 4);
    fill(156, 18, 173, 92, 0xfff6aa68, 2);
    c.save();
    c.clipRect(const Rect.fromLTWH(156, 18, 173, 92));
    glow(266, 61, 70, 0xffFFEAC7);
    dot(263, 57, 23, 0xffffeec9);
    ridge(81, 40, 0xffbc6362);
    ridge(94, 30, 0xff733651);
    for (int i = 0; i < 6; i++) {
      final x = 171 + random.nextDouble() * 144;
      line(x, 20, x + 1, 106, 0x25fff3d6, .8);
    }
    for (final x in [163.0, 317.0]) {
      line(x, 25, x + 7, 25, ivory, 1.4);
      line(x + (x == 163 ? 0 : 7), 25, x + (x == 163 ? 0 : 7), 32, ivory, 1.4);
    }
    c.restore();
    poly([66, 0, 151, 0, 329, 100, 157, 100], 0x1cffe5ac);
    for (int i = 0; i < 90; i++) {
      final x = 60 + random.nextDouble() * 256, y = random.nextDouble() * 95;
      dot(x, y, .68, 0x66ffe9bc);
    }
    for (int row = 0; row < 3; row++) {
      final w = 25.0 + row * 10;
      for (double x = 249 - w * .5; x > left - w; x -= w) {
        _seat(x, 102 + row * 16, w, row);
      }
      for (double x = 249 + w * .5; x < 361; x += w) {
        _seat(x, 102 + row * 16, w, row);
      }
    }
    dot(249, 102, 10, night);
    poly([228, 128, 233, 117, 242, 111, 256, 111, 266, 117, 270, 128], night);
    _seat(226.5, 134, 45, 2);
    line(222, 133, 222, 147, 0xffefa55e, 1.4);
    lamp(94, 86, 0xffe34844);
    lamp(347, 86, 0xffe34844);
  }

  void _seat(double x, double y, double w, int row) {
    fill(x, y, w - 1, 1.2 * w, 0xff180f25, 7);
    fill(x + 2, y + 2, w - 5, w, [0xff983444, 0xff631f38, 0xff32172e][row], 6);
    line(x + 6, y + 3, x + w - 7, y + 3, 0x94ff945a, 1.2);
    fill(x + 4, y + 7, w - 9, w, 0x5214071c, 5);
  }

  void coast() {
    gradient(0xff337e97, 0xfffac383);
    glow(245, 61, 99, 0xefffd181);
    dot(245, 62, 29, 0xfffff1ba);
    for (int i = 0; i < 12; i++) {
      final x = left + random.nextDouble() * (360 - left), y = 10 + random.nextDouble() * 53;
      line(x, y, x + 5 + random.nextDouble() * 48, y, 0x85fff6d2, i % 3 + 1.0);
    }
    ridge(88, 28, 0xff597c87);
    fill(left, 93, 360 - left, 70, 0xff327587);
    for (int i = 0; i < 61; i++) {
      final x = 222 + random.nextDouble() * 51, y = 94 + random.nextDouble() * 51;
      line(x, y, x + random.nextDouble() * 16, y, 0x90ffd694, 1.25);
    }
    for (final x in <double>[53, 88, 112, 144, 164, 188, 336, 357]) {
      final y = 49 + random.nextDouble() * 31;
      fill(x, y, 28, 110, 0xffc46453);
      fill(x + 3, y + 2, 20, 110, 0xffffc989);
      poly([x - 3, y, x + 15, y - 14, x + 31, y], 0xff923d42);
      for (double a = y + 6; a < 115; a += 12) {
        for (final dx in <double>[6, 15]) {
          fill(x + dx, a, 5, 8, 0xff3b4960, 1);
        }
      }
    }
    for (final x in [125.0, 304.0]) {
      final tip = x == 125 ? 25.0 : 36.0;
      line(x + 15, 141, x, tip, 0xff183948, 5);
      for (int j = 0; j < 9; j++) {
        final a = math.pi * 2 * j / 9;
        final dx = math.cos(a) * 39, dy = math.sin(a) * 23;
        c.drawPath(
          Path()
            ..moveTo(x, tip)
            ..quadraticBezierTo(x + dx * .6, tip + dy - 17, x + dx, tip + dy + 9)
            ..quadraticBezierTo(x + dx * .65, tip + dy - 3, x, tip),
          p(j % 2 == 0 ? 0xff194151 : 0xff20615b),
        );
      }
    }
    fill(left, 140, 360 - left, 20, 0xff172c41);
    for (double x = left; x < 375; x += 17) {
      line(x, 118, x, 141, 0xff1b3b4e, 2);
    }
    line(left, 118, 360, 118, 0xff203a47, 3);
    for (final x in [221.0, 265.0]) {
      fill(x, 105, 26, 18, 0xffa04637, 3);
      fill(x, 123, 26, 4, 0xff492741);
      line(x + 3, 123, x, 146, 0xff392941, 3);
      line(x + 23, 123, x + 26, 146, 0xff392941, 3);
      line(x + 3, 107, x + 23, 107, ivory, 1);
    }
  }

  void tram() {
    gradient(0xff3c224a, 0xffde745b);
    sky();
    dot(268, 50, 33, 0xffffbd83);
    city(124, 0xff482342);
    fill(left, 124, 360 - left, 36, 0xff291932);
    for (int i = 0; i < 55; i++) {
      final x = left + random.nextDouble() * (360 - left), y = 126 + random.nextDouble() * 31;
      line(x, y, x + 14, y, 0x59f27074, .8);
    }
    line(left, 7, 360, 31, night);
    line(57, 47, 360, 12, night);
    line(176, 160, 284, 115, 0xffd58b8e, 2);
    line(297, 160, 331, 115, 0xffd58b8e, 2);
    poly([185, 114, 185, 59, 267, 41, 279, 84, 260, 136], 0xff7e2940);
    for (int i = 0; i < 5; i++) {
      final x = 189 + i * 14.0;
      poly([x, 63 - i * 3, x + 11, 61 - i * 3, x + 11, 91 + i * 1.2, x, 90 + i * 1.2], 0xffffbd76);
    }
    line(265, 44, 287, 16, night, 3);
    line(287, 16, 312, 46, night, 3);
    fill(254, 40, 82, 96, 0xffae2444, 12);
    fill(258, 44, 74, 56, 0xffffcb96, 9);
    fill(285, 46, 20, 8, night, 3);
    for (final x in [261.0, 297.0]) {
      fill(x, 56, 32, 35, 0xff36294d, 4);
      line(x + 2, 62, x + 18, 59, 0xffa97878, 2);
    }
    dot(280, 76, 5, night);
    fill(270, 81, 18, 10, night, 4);
    fill(265, 125, 60, 8, night, 3);
    for (final x in [268.0, 319.0]) {
      glow(x, 113, 21, 0xcfff9954);
      dot(x, 113, 5, ivory);
    }
    for (int i = 0; i < 60; i++) {
      final x = left + random.nextDouble() * (360 - left), y = random.nextDouble() * 160;
      line(x, y, x - 2, y + 8, 0x36fcf0fb, .9);
    }
    for (final x in [165.0, 201.0]) {
      dot(x, 95, 7, night);
      fill(x - 10, 102, 20, 33, night, 8);
      line(x - 4, 129, x - 7, 150, night, 5);
      line(x + 4, 129, x + 6, 150, night, 5);
    }
    fill(172, 105, 22, 17, 0xffffc08e, 2);
    line(184, 105, 184, 122, 0xffbe364a, 3);
    line(171, 109, 196, 109, 0xffbb3953, 2);
  }

  void dome() {
    gradient(0xff0b1734, 0xff8069a1);
    glow(243, 69, 111, 0xb35080cb);
    sky(n: 116);
    for (int i = 0; i < 184; i++) {
      final x = 98 + random.nextDouble() * 244, y = 131 - x * .37 + random.nextDouble() * 30;
      dot(x, y, random.nextDouble(), 0x87b6d5fe);
    }
    dot(184, 38, 18, 0xffffeacb);
    dot(192, 32, 18, 0xff303a6a);
    line(286, 37, 324, 12, 0x73fff4da, 1);
    dot(287, 37, 1.7, ivory);
    ridge(112, 31, 0xff383259);
    ridge(130, 30, 0xff181b3e);
    fill(213, 99, 97, 42, 0xff384168);
    fill(218, 102, 64, 35, 0xff899ac9);
    dot(261, 98, 47, 0xff495e9e);
    dot(252, 93, 39, 0xff9cb6d6);
    fill(207, 95, 107, 11, 0xff16223e, 3);
    fill(205, 102, 111, 3, 0xff818fbb, 2);
    for (int i = 0; i < 8; i++) {
      fill(221 + i * 11, 112, 5, 10, 0xffffc281, 1);
    }
    poly([231, 63, 244, 54, 274, 94, 253, 94], 0xff273456);
    line(249, 80, 214, 42, 0xff0d1731, 14);
    line(218, 38, 209, 47, 0xff8bb9fb, 5);
    line(245, 71, 221, 46, 0xff6e83b6, 3);
    ridge(142, 20, night);
    trees(144, 0xff101428);
    for (double x = 100; x < 223; x += 17) {
      lamp(x, 158 - (x - 100) * .2, 0xbbff9756);
    }
  }

  void trees(double y, int col) {
    for (double x = left; x < 366; x += 11) {
      final h = 10 + random.nextDouble() * 37;
      if (x > 190 && x < 306) continue;
      for (int i = 0; i < 3; i++) {
        final top = y - h + h * i * .26;
        poly([x, top, x - 8 - i * 2, top + h * .58, x + 8 + i * 2, top + h * .58], col);
      }
    }
  }

  void twin() {
    gradient(0xff2a1b52, 0xff171730);
    glow(232, 82, 140, 0xb86f46d7);
    sky();
    for (int i = 0; i < 6; i++) {
      c.drawCircle(
        const Offset(233, 80),
        48 + i * 13,
        Paint()
          ..color = const Color(0x408d91f5)
          ..style = PaintingStyle.stroke
          ..strokeWidth = .9,
      );
    }
    for (int k = 0; k < 2; k++) {
      c.save();
      c.translate(233, 0);
      if (k == 1) c.scale(-1, 1);
      final col = k == 0 ? 0xff8ce5e5 : 0xffffa7ca;
      final mid = k == 0 ? 0xff4777b3 : 0xff995296;
      final face = Path()
        ..moveTo(-95, 160)
        ..quadraticBezierTo(-90, 139, -69, 126)
        ..lineTo(-68, 111)
        ..cubicTo(-118, 58, -73, 22, -42, 28)
        ..quadraticBezierTo(-17, 30, -19, 59)
        ..lineTo(-12, 71)
        ..lineTo(-19, 75)
        ..lineTo(-19, 81)
        ..lineTo(-22, 83)
        ..lineTo(-20, 86)
        ..lineTo(-23, 91)
        ..quadraticBezierTo(-22, 99, -39, 98)
        ..lineTo(-41, 119)
        ..quadraticBezierTo(-11, 124, -5, 160)
        ..close();
      c.drawPath(face, p(col));
      c.clipPath(face);
      for (int j = 1; j < 5; j++) {
        c.save();
        c.translate(-3.6 * j, 2.3 * j);
        c.drawPath(face, p(j == 1 ? mid : 0xff1d173d));
        c.restore();
      }
      for (int j = 0; j < 9; j++) {
        line(-100, 37 + j * 11, -21, 70 + j * 8, 0x446e7bdd, .9);
      }
      line(-34, 60, -28, 60, col, 1.8);
      c.restore();
    }
    for (int i = 0; i < 22; i++) {
      final x = 220 + random.nextDouble() * 29, y = 32 + random.nextDouble() * 95;
      fill(x, y, 2, 2, 0x99e4e3ff);
    }
    line(233, 12, 233, 140, 0x66dfccff, .8);
    glow(233, 76, 21, 0x9cbb7dfa);
    poly([233, 64, 235, 74, 241, 76, 235, 78, 233, 88, 231, 78, 225, 76, 231, 74], ivory);
  }

  void tower() {
    gradient(0xff15313c, 0xffacdd90);
    sky();
    glow(201, 75, 91, 0xfff4b760);
    dot(201, 75, 31, ivory);
    ridge(99, 40, 0xff447267);
    ridge(124, 42, 0xff214448);
    trees(135, 0xff153039);
    for (int i = 1; i <= 3; i++) {
      final rect = Rect.fromCircle(center: const Offset(262, 35), radius: i * 12);
      for (final start in [-.80, 2.34]) {
        c.drawArc(
          rect,
          start,
          1.6,
          false,
          Paint()
            ..color = const Color(0x99d9ffab)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6,
        );
      }
    }
    for (int i = 0; i < 5; i++) {
      final w = i * 3.2, y = 33.0 + i * 19;
      line(262 - w, y, 265 + w, y + 19, night, 1.4);
      line(262 + w, y, 259 - w, y + 19, night, 1.4);
    }
    line(262, 34, 244, 135, night, 3);
    line(262, 34, 280, 135, night, 3);
    line(262, 36, 169, 144, 0xaa101d28, .9);
    line(262, 36, 342, 149, 0xaa101d28, .9);
    fill(250, 78, 24, 4, night);
    lamp(262, 32, 0xffff7345);
    fill(174, 110, 65, 26, 0xff34202c);
    poly([164, 111, 196, 91, 233, 91, 247, 111], 0xff151b2b);
    fill(216, 86, 7, 16, night);
    for (int i = 0; i < 4; i++) {
      fill(182 + i * 12, 115, 8, 9, 0xffffc672);
    }
    ridge(138, 12, 0xff111c28);
    trees(162, 0xff0d1823);
  }
}
