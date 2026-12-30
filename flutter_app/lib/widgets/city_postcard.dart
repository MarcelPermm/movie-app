import 'package:flutter/material.dart';
import '../theme.dart';
import 'postcard_press.dart';

class CityPostcard extends PostcardPainter {
  final bool kazan;
  const CityPostcard({required this.kazan, AppThemeId edition = AppThemeId.classic}) : super(edition);

  static CityPostcard? forName(String name, {AppThemeId edition = AppThemeId.classic}) {
    final s = name.toLowerCase();
    if (s.contains('казан') || s.contains('kazan')) return CityPostcard(kazan: true, edition: edition);
    if (s.contains('москв') || s.contains('moscow')) return CityPostcard(kazan: false, edition: edition);
    return null;
  }

  @override
  void illustrate(PostcardPress p) {
    final sky = kazan ? p.ink(0x106681, 0x6ca59c, 0x392dda) : p.ink(0xaf574f, 0xce654a, 0x7425bf);
    final air = kazan ? p.ink(0x6fcdc8, 0xe9dcad, 0x2998ff) : p.ink(0xffb96d, 0xfbd199, 0xff6494);
    p.wash(0, 215, [sky, air, p.pale]);
    final cloud = p.pale.withAlpha(215);
    void cumulus(double x, double y, double scale) => p.group(x, y, scale, () {
      p.fill(
        cloud,
        Path()
          ..moveTo(-124, 12)
          ..quadraticBezierTo(-109, 5, -91, 4)
          ..quadraticBezierTo(-80, -21, -54, -13)
          ..quadraticBezierTo(-47, -39, -17, -37)
          ..cubicTo(-8, -73, 41, -77, 54, -45)
          ..quadraticBezierTo(72, -42, 78, -25)
          ..quadraticBezierTo(97, -29, 108, -7)
          ..lineTo(166, 1)
          ..lineTo(72, 3)
          ..lineTo(120, 9)
          ..lineTo(3, 8)
          ..lineTo(-20, 13),
      );
      p.fill(
        air.withAlpha(115),
        Path()
          ..moveTo(-85, 7)
          ..quadraticBezierTo(-59, -4, -34, 1)
          ..quadraticBezierTo(-26, -17, -6, -14)
          ..quadraticBezierTo(15, -50, 42, -19)
          ..quadraticBezierTo(72, -16, 78, 2),
      );
      p.poly(cloud, [-35, 18, 49, 15, 97, 18]);
    });
    cumulus(48, 122, 1.62);
    cumulus(561, 98, 1.18);
    if (p.left < -140) cumulus(p.left + 70, 56, .62);
    if (p.right > 740) cumulus(p.right - 80, 128, 1.14);
    p.poly(cloud, [p.left, 36, 128, 29, 84, 37, 174, 36, p.left, 44]);
    p.poly(cloud, [470, 31, p.right, 17, p.right, 24]);
    final distant = p.ink(0x599495, 0x828e72, 0x4467cf);
    p.rect(distant, p.left, 190, p.width, 64);
    for (double x = p.left; x < p.right;) {
      final w = 18 + p.random.nextDouble() * 40;
      final y = 182 - p.random.nextDouble() * 16;
      p.rect(distant, x, y, w, 40);
      p.poly(distant, [x, y, x + 9, y - 7, x + w - 7, y - 7, x + w, y]);
      if (p.detail) {
        for (double i = x + 4; i < x + w - 4; i += 6) {
          p.rect(p.pale.withAlpha(100), i, y + 5, 2, 5);
        }
      }
      x += w + 4;
    }
    p.gull(kazan ? 211 : 144, 49, 1.24, p.dark);
    p.gull(kazan ? 239 : 175, 66, .65, p.dark);
    p.gull(kazan ? 191 : 125, 70, .55, p.blue);
    p.gull(471, 111, .68, p.blue);
    _tower(p, kazan ? 163 : 222);
    if (kazan) {
      _mosque(p);
    } else {
      _cathedral(p);
    }
    // Стены кремля и башни, уходящие к горизонту.
    p.rect(p.dark, p.left, 223, p.width, 80);
    final wall = kazan ? p.pale : p.red;
    for (final side in [-1, 1]) {
      p.group(350, 0, 1, () {
        p.canvas.scale(side.toDouble(), 1);
        final length = side < 0 ? 350 - p.left : p.right - 350;
        p.poly(wall, [65, 204, length + 100, 231, length + 100, 270, 65, 237]);
        p.poly(p.blue, [65, 210, length + 100, 237, length + 100, 241, 65, 215]);
        p.poly(p.blue, [65, 230, length + 100, 255, length + 100, 270, 65, 237]);
        for (double i = 73; i < length; i += 15) {
          final y = 204 + (i - 65) / (length + 35) * 27;
          p.rect(wall, i, y - 6, 10, 9);
          p.rect(p.blue, i + 2, y + 13, 3, 6);
        }
        if (length > 145) {
          p.rect(wall, 144, 184, 45, 54);
          p.rect(p.blue, 144, 184, 13, 54);
          p.poly(p.blue, [139, 186, 166, 150, 193, 186]);
          p.poly(p.turquoise, [159, 186, 166, 150, 193, 186]);
          p.line(p.dark, 166, 144, 166, 153);
          for (final x in [163.0, 172.0, 181.0]) {
            p.rect(p.blue, x, 192, 4, 9);
          }
        }
      });
    }
    p.poly(p.blue, [285, 219, 413, 219, 528, 300, 114, 300]);
    p.poly(p.pale, [289, 220, 397, 220, 484, 300, 161, 300]);
    p.poly(p.blue, [339, 220, 397, 220, 473, 300, 400, 300]);
    for (final y in [224.0, 229.0, 236.0, 246.0, 259.0, 275.0, 296.0]) {
      p.line(p.blue, 284 - (y - 220) * 1.6, y, 406 + (y - 220), y, 1.4);
    }
    for (final side in [-1, 1]) {
      final x = side == 1 ? p.right : p.left;
      for (final i in [0, 1]) {
        for (double u = (i == 0 ? 82 : 119); u < (x - 350).abs() + 40; u += 11) {
          final y = 250 - (u - 80) * .15 + 17 * i;
          final r = 17 + p.random.nextDouble() * 18;
          final cx = 350 + u * side;
          p.disk(i == 0 ? p.turquoise : p.dark, cx, y, r);
          p.rect(p.dark, cx - 11, y, 24, 170);
        }
      }
      final margin = (x - 350).abs();
      if (kazan) {
        _sprig(p, 350.0 + 121 * side, 311, side * (side < 0 ? 1.07 : 1.22));
        if (margin > 176) _sprig(p, 350.0 + side * 238, 326, side * 1.68);
        if (margin > 331) _sprig(p, x - side * 43, 310, side * 2.19);
        if (margin > 495) _sprig(p, 350.0 + side * 410, 321, side * 1.4);
      } else {
        for (double u = 156; u < margin + 90; u += 49) {
          final h = 93 + p.random.nextDouble() * 76;
          final cx = 350 + side * u;
          p.pine(cx, 303, h, p.blue);
          p.pine(cx + 9, 334, h, p.dark);
        }
      }
    }
  }

  void _sprig(PostcardPress p, double x, double y, double scale) => p.group(x, y, scale.abs(), () {
    p.canvas.scale(scale.sign, 1);
    for (final angle in [-.76, -.42, .02, .41, .88]) {
      p.canvas.save();
      p.canvas.rotate(angle);
      final h = (angle > .2 ? 73.0 : 55.0) + p.random.nextDouble() * 25;
      final bend = p.random.nextDouble() * 20 - 10;
      p.stroke(
        p.gold,
        Path()
          ..moveTo(0, 0)
          ..quadraticBezierTo(bend, -h * .55, 0, -h),
        1.1,
      );
      for (int i = 1; i <= 5; i++) {
        final y = -h * i / 6;
        final dx = i.isOdd ? 21.0 : -25.0;
        final leaf = i % 3 == 0 ? p.gold : p.turquoise;
        final x = 2 * bend * i / 6 * (1 - i / 6);
        p.fill(
          leaf,
          Path()
            ..moveTo(x, y)
            ..quadraticBezierTo(dx * .13, y - 15, dx, y - 21)
            ..quadraticBezierTo(dx * .74, y - 4, x, y),
        );
        if (p.detail) p.line(p.dark.withAlpha(82), x, y, dx * .85, y - 17, .65);
      }
      p.fill(
        p.red,
        Path()
          ..moveTo(0, -h + 4)
          ..quadraticBezierTo(-8, -h, -9, -h - 17)
          ..lineTo(-3, -h - 11)
          ..lineTo(0, -h - 20)
          ..lineTo(4, -h - 11)
          ..lineTo(10, -h - 16)
          ..quadraticBezierTo(7, -h + 1, 0, -h + 4),
      );
      p.poly(p.gold, [0, -h + 4, -3, -h - 8, 4, -h - 4]);
      p.canvas.restore();
    }
  });

  void _tower(PostcardPress p, double x) => p.group(x, 202, kazan ? .9 : 1.05, () {
    final brick = p.ink(0x9d4434, 0x993222, 0x8f285f);
    for (int i = 0; i < 5; i++) {
      final y = -24.0 * i;
      final w = 28.0 - 4.4 * i;
      p.rect(brick, -w, y - 24, w * 2, 25);
      p.rect(p.red, -w, y - 24, w * 1.25, 24);
      p.rect(p.gold, -w - 2, y - 25, 2 * w + 4, 2);
      p.rect(brick, -w - 1, y - 22, 2 * w + 2, 4);
      for (double j = -w + 4; j < w - 2; j += 7) {
        p.rect(p.dark, j, y - 15, 3, 10);
      }
    }
    p.poly(p.blue, [-12, -119, 0, -162, 12, -119]);
    p.poly(p.turquoise, [-12, -119, 0, -162, -2, -119]);
    p.line(p.dark, 0, -160, 0, -171);
    p.disk(p.gold, 0, -171, 3);
    if (!kazan) {
      p.disk(p.gold, -5, -50, 15);
      p.disk(p.dark, -5, -50, 13);
      p.line(p.pale, -5, -50, -4, -58, 2);
      p.line(p.pale, -5, -50, 2, -47, 2);
    }
  });

  void _mosque(PostcardPress p) {
    final shade = p.ink(0x7ca8ac, 0xbbaf8b, 0x749afd);
    final tile = p.ink(0x008ca3, 0x257068, 0x033dc0);
    final sunlit = p.ink(0x54d0c9, 0x87b3a4, 0x20eeff);
    void minaret(double x, double scale) => p.group(x, 207, scale, () {
      p.poly(p.blue, [-10, 0, -6, -148, 6, -148, 10, 0]);
      p.poly(p.pale, [-9, 0, -6, -148, 2, -148, 4, 0]);
      for (final y in [-137.0, -91.0]) {
        p.poly(p.blue, [-11, y, 11, y, 6, y + 11, -6, y + 11]);
        p.poly(shade, [-10, y, 1, y, -1, y + 10, -6, y + 10]);
        p.rect(p.gold, -11, y - 3, 22, 4);
        p.rect(p.pale, -10, y - 7, 20, 4);
        for (double i = -8; i < 10; i += 4) {
          p.rect(p.dark, i, y - 7, 2, 3);
        }
        p.rect(p.blue, -3, y + 17, 3, 9);
      }
      p.poly(p.dark, [-8, -145, 0, -179, 8, -145]);
      p.poly(tile, [-8, -145, 0, -179, 0, -145]);
      p.line(p.gold, 0, -179, 0, -188, 1.6);
      p.disk(p.gold, 0, -187, 2.6);
    });
    for (final side in [-1, 1]) {
      minaret(350.0 + side * 83, .89);
      minaret(350.0 + side * 51, 1);
    }
    void arch(double x, double y, double w, double h, Color c) {
      p.fill(
        c,
        Path()
          ..moveTo(x - w, y)
          ..lineTo(x - w, y - h * .6)
          ..quadraticBezierTo(x - w, y - h * .85, x, y - h)
          ..quadraticBezierTo(x + w, y - h * .85, x + w, y - h * .6)
          ..lineTo(x + w, y),
      );
    }

    void dome(double x, double y, double s) => p.group(x, y, s, () {
      p.fill(
        tile,
        Path()
          ..moveTo(-45, 0)
          ..quadraticBezierTo(-46, -38, 0, -54)
          ..quadraticBezierTo(46, -38, 45, 0),
      );
      p.fill(
        sunlit,
        Path()
          ..moveTo(-45, 0)
          ..quadraticBezierTo(-46, -38, 0, -54)
          ..quadraticBezierTo(-29, -34, -24, 0),
      );
      p.fill(
        p.blue,
        Path()
          ..moveTo(45, 0)
          ..quadraticBezierTo(46, -38, 0, -54)
          ..quadraticBezierTo(27, -29, 15, 0),
      );
      for (double i = -4; i < 5; i++) {
        p.stroke(
          p.pale.withAlpha(175),
          Path()
            ..moveTo(0, -54)
            ..quadraticBezierTo(10 * i, -33, 10 * i, 0),
          1,
        );
      }
      p.rect(p.gold, -46, -3, 92, 4);
      p.rect(p.blue, -46, 1, 92, 5);
      p.line(p.gold, 0, -54, 0, -67, 2);
      p.disk(p.gold, 0, -56, 3);
      p.stroke(p.gold, Path()..addArc(const Rect.fromLTWH(-5, -76, 11, 11), .7, 4.7), 2.45);
    });
    dome(350, 132, 1);
    p.rect(shade, 260, 161, 180, 59);
    p.rect(p.pale, 288, 136, 124, 83);
    for (final side in [-1, 1]) {
      final x = 350.0 + side * 67;
      dome(x, 161, .47);
      p.rect(p.pale, x - 18, 165, 36, 54);
      for (double i = -9; i < 10; i += 9) {
        arch(x + i, 203, 3.4, 29, p.blue);
      }
      p.rect(shade, x - 17, 207, 35, 3);
    }
    for (double x = 306; x <= 394; x += 22) {
      p.poly(p.pale, [x - 11, 138, x, 112, x + 11, 138]);
      arch(x, 190, 8.5, 64, p.blue);
      arch(x, 188, 5.5, 55, tile);
      p.line(p.gold, x, 138, x, 188, 1.4);
      p.line(p.gold, x - 6, 152, x + 6, 152);
    }
    arch(350, 220, 40, 73, shade);
    arch(350, 220, 34, 69, p.pale);
    arch(350, 220, 26, 60, p.blue);
    arch(350, 220, 22, 54, p.gold);
    arch(350, 220, 20, 51, p.dark);
    for (final x in [305.0, 395.0]) {
      arch(x, 219, 10, 33, tile);
      arch(x, 219, 7, 29, p.blue);
      p.rect(p.gold, x - 11, 209, 22, 2);
    }
  }

  void _cathedral(PostcardPress p) {
    for (final (x, y, s, roof) in [
      (350.0, 105.0, 1.09, p.gold),
      (276.0, 136.0, .88, p.red),
      (433.0, 121.0, .91, p.turquoise),
      (320.0, 159.0, .93, p.turquoise),
      (385.0, 147.0, 1.04, p.red),
    ]) {
      p.group(x, y, s, () {
        p.rect(p.red, -26, 0, 52, 144);
        p.rect(p.blue, -26, 0, 12, 144);
        p.rect(p.pale, 12, 0, 5, 144);
        p.rect(p.gold, -29, 0, 58, 4);
        for (final i in [-19.0, -4.0, 21.0]) {
          p.rect(p.pale, i - 3, 14, 5, 22);
          p.rect(p.dark, i - 2, 15, 4, 19);
        }
        p.rect(p.pale, -29, 39, 58, 6);
        final bulb = Path()
          ..moveTo(-23, 1)
          ..cubicTo(-59, -27, -7, -50, 0, -64)
          ..cubicTo(7, -50, 59, -27, 23, 1)
          ..close();
        p.fill(roof, bulb);
        p.canvas.save();
        p.canvas.clipPath(bulb);
        for (double i = -65; i <= 35; i += 16) {
          p.stroke(
            p.pale,
            Path()
              ..moveTo(0, -63)
              ..cubicTo(-22, -44, i + 63, -47, i, 0),
            6,
          );
        }
        p.fill(
          p.dark.withAlpha(95),
          Path()
            ..moveTo(-23, 1)
            ..cubicTo(-59, -27, -7, -50, 0, -64)
            ..quadraticBezierTo(-24, -32, 0, 1),
        );
        p.canvas.restore();
        p.line(p.gold, 0, -60, 0, -83, 2);
        p.line(p.gold, -7, -76, 7, -76, 2);
      });
    }
  }

  @override
  bool shouldRepaint(CityPostcard old) => old.kazan != kazan || old.edition != edition;
}
