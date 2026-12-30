import 'dart:math' as math;
import 'package:flutter/material.dart';

import '../theme.dart';
import 'postcard_press.dart';

class NorthernPostcard extends PostcardPainter {
  const NorthernPostcard({required this.castle, required this.dusk, AppThemeId edition = AppThemeId.classic})
    : super(edition);
  final bool castle, dusk;

  static NorthernPostcard? forName(String name, {required bool dusk, AppThemeId edition = AppThemeId.classic}) {
    final city = name.toLowerCase();
    if (city.contains('выборг') || city.contains('vyborg')) {
      return NorthernPostcard(castle: true, dusk: dusk, edition: edition);
    }
    if (city.contains('карели') || city.contains('kareli') || city.contains('ладог')) {
      return NorthernPostcard(castle: false, dusk: dusk, edition: edition);
    }
    return null;
  }

  @override
  void illustrate(PostcardPress p) {
    if (castle) {
      _vyborg(p);
    } else {
      _ladoga(p);
    }
  }

  void _vyborg(PostcardPress p) {
    final cloud = p.ink(0xffce84, 0xf1c681, 0xff9fc3);
    final sky = dusk ? p.blue : p.ink(0x9b5250, 0xbd4e2a, 0x552dca);
    final shadow = p.ink(0x583844, 0x5a4638, 0x2f2371);
    final stone = p.ink(0xb46142, 0xb24027, 0xb3387d);
    p.wash(0, 196, [sky, cloud, p.pale]);
    p.fill(
      cloud.withAlpha(155),
      Path()
        ..moveTo(p.left, 42)
        ..lineTo(169, 27)
        ..lineTo(96, 42)
        ..lineTo(265, 32)
        ..lineTo(182, 47)
        ..lineTo(212, 48)
        ..lineTo(p.left, 79),
    );
    p.poly(p.pale.withAlpha(146), [436, 79, 652, 48, 589, 64, p.right, 56, p.right, 81]);
    p.poly(cloud, [378, 92, p.right, 67, p.right, 99]);
    p.gull(263, 46, 1.23, shadow);
    p.gull(230, 72, .64, shadow);
    p.gull(300, 75, .47, shadow);
    p.gull(463, 54, .86, p.pale);
    for (int i = 0; i < 2; i++) {
      final line = Path()..moveTo(p.left, 200);
      for (double x = p.left; x <= p.right + 64; x += 64) {
        line.lineTo(x, 145.0 + 23 * i + p.random.nextDouble() * 20);
      }
      p.fill(i == 0 ? stone.withAlpha(110) : shadow.withAlpha(180), line..lineTo(p.right, 200));
    }
    p.wash(194, 300, [cloud, p.ink(0xa47461, 0xc69865, 0xb63092), p.blue]);
    p.poly(shadow.withAlpha(152), [253, 198, 519, 196, 528, 241, 428, 225, 357, 299, 341, 252]);
    p.ripples(p.pale.withAlpha(135), 193, 291);
    p.ripples(shadow.withAlpha(180), 211, 300, x: 311, span: 133);
    // Замковый остров. Косой свет падает на гранитную кладку и белую башню.
    p.poly(p.dark, [208, 201, 248, 175, 301, 171, 312, 158, 488, 154, 538, 202]);
    p.poly(shadow, [223, 191, 243, 160, 317, 143, 453, 148, 498, 181, 478, 196, 253, 197]);
    p.poly(stone, [236, 186, 253, 151, 322, 144, 326, 193, 246, 191]);
    p.poly(cloud, [246, 174, 262, 152, 309, 146, 282, 152, 274, 168]);
    p.poly(p.pale, [274, 166, 283, 111, 331, 98, 456, 117, 466, 165]);
    p.poly(stone, [363, 156, 362, 109, 455, 110, 469, 164]);
    p.poly(shadow, [260, 121, 291, 86, 350, 81, 445, 94, 469, 122, 338, 111]);
    p.poly(p.red, [260, 121, 291, 86, 350, 81, 338, 111]);
    p.poly(cloud, [266, 114, 291, 86, 346, 81, 292, 89]);
    for (double x = 288; x < 457; x += 14) {
      p.rect(shadow, x, 122, 5, 13);
      p.rect(shadow, x, 144, 5, 11);
      if (p.detail) p.rect(cloud, x + 3, 123, 2, 11);
    }
    p.poly(shadow, [325, 156, 325, 73, 341, 63, 391, 66, 399, 75, 399, 153]);
    p.rect(p.pale, 330, 68, 47, 87);
    p.rect(stone, 373, 70, 20, 85);
    p.poly(p.pale, [326, 74, 326, 50, 343, 42, 391, 44, 395, 50, 395, 74]);
    p.poly(stone, [367, 74, 367, 45, 387, 46, 395, 52, 395, 74]);
    for (final x in [331.0, 350.0, 373.0, 388.0]) {
      p.rect(shadow, x, 53, 5, 12);
      p.disk(shadow, x + 2.5, 53, 2.5);
      p.rect(cloud, x + 3, 57, 2, 8);
    }
    for (double y = 86; y < 150; y += 18) {
      p.rect(shadow, 354, y, 5, 9);
      p.rect(shadow, 383, y + 3, 6, 9);
      p.rect(cloud, 333, y - 2, 12, 3);
    }
    p.rect(shadow, 321, 70, 79, 4);
    p.rect(cloud, 321, 70, 48, 2);
    p.fill(
      p.dark,
      Path()
        ..moveTo(316, 48)
        ..cubicTo(343, 47, 323, 25, 355, 23)
        ..lineTo(360, 14)
        ..lineTo(365, 23)
        ..cubicTo(397, 25, 377, 47, 404, 48)
        ..lineTo(361, 44),
    );
    p.fill(
      p.blue,
      Path()
        ..moveTo(326, 46)
        ..quadraticBezierTo(338, 23, 359, 23)
        ..lineTo(345, 45),
    );
    p.line(shadow, 360, 5, 360, 25, 1.6);
    p.poly(p.red, [360, 5, 381, 8, 360, 12]);
    p.poly(shadow, [269, 185, 281, 166, 355, 141, 407, 149, 448, 138, 475, 168, 472, 199]);
    p.poly(cloud, [282, 169, 356, 141, 358, 190, 268, 196]);
    p.poly(stone, [268, 195, 282, 169, 355, 145, 309, 165, 294, 183]);
    for (int i = 0; i < 7; i++) {
      p.rect(shadow, 292 + 9.0 * i, 168 - 2.8 * i, 4, 8);
    }
    p.rect(stone, 425, 142, 48, 50);
    p.rect(cloud, 425, 142, 13, 50);
    p.poly(shadow, [418, 144, 448, 107, 482, 144]);
    p.poly(p.red, [418, 144, 448, 107, 436, 144]);
    p.rect(shadow, 449, 156, 7, 11);
    // Отражение в канале и паруса на переднем плане.
    p.poly(p.dark, [275, 201, 328, 189, 402, 180, 443, 193, 483, 190, 525, 202]);
    p.ripples(cloud.withAlpha(181), 201, 225, x: 260, span: 111);
    _yacht(p, 210, 251, 1.17);
    _yacht(p, 131, 212, .5);
    p.fill(
      p.dark,
      Path()
        ..moveTo(p.right, 172)
        ..lineTo(520, 189)
        ..quadraticBezierTo(466, 208, 399, 217)
        ..lineTo(501, 220)
        ..lineTo(460, 245)
        ..lineTo(356, 273)
        ..lineTo(262, 300)
        ..lineTo(p.right, 300),
    );
    for (double x = 495; x < p.right + 51; x += 22) {
      p.pine(x, 208, 63 + p.random.nextDouble() * 103, p.dark);
    }
    for (double x = 470; x < p.right + 80; x += 42) {
      p.pine(x, 288, 108 + p.random.nextDouble() * 94, p.blue);
    }
    for (double x = p.left - 5; x < math.min(p.left + 130, 155); x += 18) {
      p.pine(x, 329, 290 - (x - p.left) * 1.3 + p.random.nextDouble() * 30, p.dark);
    }
    p.poly(p.dark, [p.left, 249, 192, 280, 327, 300, p.left, 300]);
  }

  void _yacht(PostcardPress p, double x, double y, double scale) => p.group(x, y, scale, () {
    p.fill(
      p.red,
      Path()
        ..moveTo(-34, -9)
        ..lineTo(-4, -90)
        ..quadraticBezierTo(-10, -39, -5, -15)
        ..close(),
    );
    p.fill(
      p.pale,
      Path()
        ..moveTo(0, -78)
        ..quadraticBezierTo(6, -45, 28, -14)
        ..lineTo(0, -12),
    );
    p.line(p.dark, -3, 0, -3, -93, 1.5);
    p.poly(p.dark, [-38, -9, 32, -9, 17, 1, -28, 1]);
    p.poly(p.pale, [-71, 3, 56, 0, 12, 5]);
    p.poly(p.red.withAlpha(150), [-29, 7, -3, 9, -10, 35, -12, 23, -17, 26]);
  });
  void _ladoga(PostcardPress p) {
    final night = p.ink(0x0b1a3b, 0x284039, 0x231052);
    final sky = p.ink(0x255776, 0x566f64, 0x4129be);
    final glow = p.ink(0x62f1bd, 0xc4d496, 0x66ffcd);
    final haze = p.ink(0xa2e5ce, 0xfedba1, 0x41d1fa);
    final shade = p.ink(0x133351, 0x374e49, 0x19126a);
    p.wash(0, 191, [dusk ? night : sky, sky, haze]);
    for (double x = p.left; x < p.right; x += 6) {
      final y = p.random.nextDouble() * 126;
      p.disk(p.pale.withAlpha(186), x, y, p.random.nextDouble() * 1.25);
    }
    for (final shift in [-26.0, 0.0, 36.0]) {
      final lights = Path()
        ..moveTo(p.left, -30)
        ..lineTo(p.left, 36 + shift)
        ..cubicTo(118, 177 + shift, 166, 14 + shift, 298, 82 + shift)
        ..cubicTo(396, 130 + shift, 328, 18 + shift, p.right, 40 + shift)
        ..lineTo(p.right, -30);
      p.wash(-8, 119 + shift, [glow.withAlpha(0), glow.withAlpha(51), glow.withAlpha(208)], lights);
      p.canvas.save();
      p.canvas.clipPath(lights);
      if (p.detail) {
        for (double x = p.left; x < p.right; x += 3) {
          p.line(glow.withAlpha(p.random.nextInt(45)), x, 0, x - 30, 141, 2);
        }
      }
      p.canvas.restore();
    }
    final distant = p.ink(0x3d7783, 0x81906d, 0x4132be);
    p.fill(
      distant,
      Path()
        ..moveTo(p.left, 197)
        ..lineTo(p.left, 121)
        ..quadraticBezierTo(128, 104, 210, 146)
        ..quadraticBezierTo(285, 163, 371, 141)
        ..quadraticBezierTo(451, 108, p.right, 136)
        ..lineTo(p.right, 200),
    );
    final coast = Path()..moveTo(p.left, 188);
    for (double x = p.left; x < p.right + 5; x += 3) {
      coast.lineTo(x, 157 + math.sin(x / 71) * 12 + p.random.nextDouble() * 11);
    }
    p.fill(sky, coast..lineTo(p.right + 5, 189));
    p.wash(184, 300, [haze, sky, night]);
    p.poly(glow.withAlpha(55), [189, 187, 324, 187, 452, 300, 267, 300]);
    p.ripples(haze.withAlpha(109), 182, 299);
    p.poly(shade, [209, 205, 269, 181, 361, 180, 489, 145, p.right, 158, p.right, 236]);
    for (double x = 260; x < p.right; x += 16) {
      p.pine(x, 194, 37 + p.random.nextDouble() * 75 + (x > 455 ? 42 : 0), shade);
    }
    // Рубленый дом. Отражённое тепло сруба и дорожка в озере.
    p.poly(night, [221, 207, 297, 179, p.right, 177, p.right, 241]);
    p.poly(p.red, [304, 194, 304, 157, 339, 126, 374, 157, 374, 194]);
    p.poly(p.gold, [304, 163, 339, 130, 372, 159, 369, 165, 339, 140]);
    p.rect(p.blue, 374, 157, 57, 37);
    p.poly(night, [296, 165, 339, 120, 394, 120, 437, 161, 372, 161, 339, 130, 302, 168]);
    p.poly(haze, [296, 163, 339, 117, 394, 117, 437, 158, 397, 124, 339, 122]);
    p.rect(night, 379, 104, 11, 24);
    p.fill(
      haze.withAlpha(137),
      Path()
        ..moveTo(379, 103)
        ..cubicTo(378, 71, 440, 76, 472, 53)
        ..cubicTo(455, 86, 395, 79, 390, 103),
    );
    for (double y = 163; y < 195; y += 5) {
      p.line(night.withAlpha(125), 305, y, 429, y);
    }
    for (final x in [313.0, 352.0, 382.0, 408.0]) {
      p.rect(night, x - 2, 162, 17, 23);
      p.rect(p.gold, x, 164, 13, 18);
      p.rect(p.pale, x + 1, 165, 8, 14);
      p.line(p.red, x + 6, 164, x + 6, 182, 1.4);
      p.line(p.red, x, 170, x + 14, 170, 1.4);
    }
    p.rect(night, 331, 163, 14, 30);
    p.disk(p.gold, 338, 151, 5);
    p.poly(shade, [237, 203, 320, 190, 426, 188, 477, 176, 512, 224, 362, 208]);
    p.poly(haze, [245, 203, 320, 189, 410, 192, 312, 195]);
    p.ripples(p.gold, 211, 257, x: 311, span: 54);
    p.ripples(p.red.withAlpha(213), 213, 273, x: 338, span: 42);
    p.ripples(night, 198, 264, x: 165, span: 141);
    for (final side in [-1, 1]) {
      final edge = side > 0 ? p.right : p.left;
      final start = 350.0 + side * (side > 0 ? 108 : 159);
      p.poly(night, [edge, 206, start, 245, 350.0 + 55 * side, 300, edge, 300]);
      for (double x = start; (edge - x) * side > -42; x += side * 34) {
        final height = 134 + math.sin(x / 23) * 68 + p.random.nextDouble() * 98;
        p.pine(x, 269, height, night);
      }
      p.poly(shade, [edge, 232, start, 245, start + side * 31, 251, start + side * 7, 262, edge, 301]);
      p.poly(distant, [edge, 232, start, 245, start + side * 31, 251]);
    }
  }

  @override
  bool shouldRepaint(NorthernPostcard old) => old.castle != castle || old.dusk != dusk || old.edition != edition;
}
