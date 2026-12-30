import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';
import 'postcard_press.dart';

/// Три точки обзора в одной долине. Ручной выбор «Горы» всегда показывает
/// канатную дорогу, «Рассвет» — аэростаты, «Вечер» — поезд на виадуке.
class TripLandscape extends PostcardPainter {
  final bool light;
  final bool cable;
  const TripLandscape({required this.light, this.cable = false, AppThemeId edition = AppThemeId.classic})
    : super(edition);

  @override
  void illustrate(PostcardPress p) {
    final sky = cable
        ? p.turquoise
        : light
        ? p.red
        : p.ink(0x302855, 0x344341, 0x271584);
    final horizon = light || cable ? p.pale : p.ink(0xff835b, 0xc98859, 0xff417d);
    final glacier = cable
        ? p.ink(0x7dd4db, 0x9ab4a1, 0x3fdced)
        : light
        ? p.ink(0xe18b63, 0xf2aa51, 0xff9fa5)
        : p.ink(0x995a72, 0x71655e, 0x683dc7);
    final granite = light ? p.ink(0x994558, 0x995c44, 0x67229f) : p.blue;
    p.wash(0, 245, [
      sky,
      cable
          ? glacier
          : light
          ? p.gold
          : glacier,
      horizon,
    ]);
    if (!light && !cable) {
      for (double x = p.left; x < p.right; x += 10) {
        p.disk(p.pale.withAlpha(201), x, p.random.nextDouble() * 75, 1);
      }
      p.stroke(p.pale, Path()..addArc(const Rect.fromLTWH(278, 26, 26, 26), .25, 3.78), 5);
    }
    if (light && !cable) {
      p.disk(p.pale, 331, 139, 62);
    }
    p.poly(horizon.withAlpha(132), [p.left, 82, 109, 70, 62, 85, 303, 89, p.left, 100]);
    p.poly(horizon.withAlpha(172), [466, 64, p.right, 26, p.right, 52]);
    p.poly(horizon.withAlpha(111), [92, 49, 296, 40, 209, 49, 344, 51]);
    for (double x = p.left - 100; x < p.right; x += 115) {
      final y = 80 + p.random.nextDouble() * 67;
      p.poly(glacier, [x, 200, x + 78, y + 12, x + 93, y + 17, x + 113, y, x + 275, 202]);
    }
    void peak(double x, double y, double s) => p.group(x, y, s, () {
      p.poly(granite, [
        -221,
        172,
        -148,
        95,
        -126,
        90,
        -83,
        60,
        -72,
        64,
        -42,
        28,
        -31,
        31,
        0,
        0,
        22,
        9,
        44,
        43,
        53,
        45,
        64,
        69,
        104,
        88,
        125,
        107,
        233,
        164,
      ]);
      p.poly(horizon, [
        -221,
        172,
        -148,
        95,
        -126,
        90,
        -83,
        60,
        -72,
        64,
        -42,
        28,
        -31,
        31,
        0,
        0,
        22,
        9,
        44,
        43,
        22,
        26,
        27,
        46,
        12,
        33,
        13,
        56,
        -3,
        77,
        5,
        54,
        -12,
        62,
        -20,
        95,
        -27,
        73,
        -78,
        110,
        -67,
        87,
        -109,
        115,
        -88,
        83,
        -130,
        124,
        -115,
        102,
      ]);
      p.poly(glacier, [-101, 137, -54, 81, -43, 74, -32, 45, 0, 0, -21, 47, -15, 43, -35, 81]);
      p.poly(glacier, [20, 32, 64, 84, 42, 73, 57, 100, 35, 80, 16, 53]);
      p.poly(p.blue.withAlpha(170), [-65, 151, 3, 78, -10, 119, 22, 70, 45, 96, 59, 102, 66, 122, 118, 138]);
      p.poly(glacier, [52, 45, 74, 77, 93, 84, 112, 106, 69, 81]);
    });
    peak(494, 74, .99);
    peak(197, light ? 71 : 34, 1.24);
    if (p.left < -60) peak(-68, 61, 1.1);
    if (p.right > 715) peak(752, 24, 1.36);
    final ridge = Path()..moveTo(p.left, 305);
    for (double x = p.left; x < p.right + 8; x += 6) {
      ridge.lineTo(x, 164 + 34 * math.sin((x - 150) / 81) + p.random.nextDouble() * 13);
    }
    p.fill(p.blue, ridge..lineTo(p.right + 8, 305));
    p.fill(
      p.dark.withAlpha(120),
      Path()
        ..moveTo(p.left, 109)
        ..quadraticBezierTo(234, 235, 382, 237)
        ..lineTo(p.right, 144)
        ..lineTo(p.right, 304)
        ..lineTo(p.left, 304),
    );
    if (cable) {
      _tram(p);
    } else if (light) {
      _balloon(p, 362, 92, 1.2);
      _balloon(p, 277, 120, .62);
      _balloon(p, 422, 48, .37);
    } else {
      _train(p);
    }
    p.poly(p.dark, [p.left, 168, 192, 229, 343, 295, 416, 258, p.right, 145, p.right, 300, p.left, 300]);
    for (double x = p.left; x < p.right + 33; x += p.detail ? 18 : 31) {
      final edge = (x - 340).abs();
      final h = math.min(edge * .46, 154) + p.random.nextDouble() * 35;
      p.pine(x, 301 - math.min(edge * .26, 96), h, p.dark);
    }
  }

  void _tram(PostcardPress p) {
    for (final y in [39.0, 46.0]) {
      p.line(p.dark, p.left, y + .24 * (p.left - 350), p.right, y + .24 * (p.right - 350), 2.6);
    }
    p.group(350, 41, 1, () {
      p.line(p.dark, -18, -4, 16, 4, 9);
      p.line(p.dark, -4, 0, -11, 25, 7);
      p.line(p.dark, -11, 24, 1, 44, 7);
      p.poly(p.red, [-53, 46, 11, 40, 49, 51, 55, 115, 48, 134, 7, 150, -49, 139, -58, 118]);
      p.poly(p.dark, [11, 40, 49, 51, 55, 115, 48, 134, 7, 150, 14, 116]);
      p.poly(p.red, [13, 111, 55, 105, 48, 130, 9, 143]);
      p.poly(p.pale, [-51, 49, 8, 44, 14, 104, -56, 102]);
      p.poly(p.blue, [-45, 54, 4, 50, 9, 98, -50, 97]);
      p.poly(p.turquoise, [-45, 54, -15, 52, -50, 97]);
      p.line(p.pale, -17, 51, -19, 100, 4);
      p.poly(p.turquoise, [17, 51, 44, 58, 47, 97, 21, 101]);
      p.line(p.dark, 29, 54, 34, 102, 4);
      p.line(p.pale, -57, 110, 13, 114, 4);
      p.disk(p.pale, -20, 124, 6);
      p.poly(p.dark, [-58, 46, -48, 37, 10, 32, 54, 46, 49, 51, 11, 40]);
    });
  }

  void _balloon(PostcardPress p, double x, double y, double s) => p.group(x, y, s, () {
    for (final (w, c) in [(41.0, p.dark), (37.0, p.red), (22.0, p.pale), (10.0, p.red)]) {
      p.fill(
        c,
        Path()
          ..moveTo(-w * .21, 44)
          ..cubicTo(-w * .3, 34, -w, 15, -w, -6)
          ..cubicTo(-w, -57, w, -57, w, -6)
          ..cubicTo(w, 15, w * .3, 34, w * .21, 44),
      );
    }
    p.line(p.dark, -7, 44, -4, 57, 1.5);
    p.line(p.dark, 7, 44, 4, 57, 1.5);
    p.rect(p.dark, -6, 54, 12, 9);
  });

  void _train(PostcardPress p) {
    p.group(350, 167, 1, () {
      p.canvas.rotate(-.087);
      for (double x = -245; x < 240; x += 69) {
        p.fill(
          p.dark,
          Path()
            ..moveTo(x, 140)
            ..lineTo(x, -2)
            ..lineTo(x + 70, -2)
            ..lineTo(x + 70, 140)
            ..lineTo(x + 60, 140)
            ..lineTo(x + 60, 57)
            ..cubicTo(x + 60, -3, x + 7, -3, x + 7, 57)
            ..lineTo(x + 7, 140),
        );
        p.stroke(
          p.gold.withAlpha(120),
          Path()
            ..moveTo(x + 62, 100)
            ..lineTo(x + 62, 57)
            ..cubicTo(x + 62, -6, x + 5, -6, x + 5, 57),
          2,
        );
      }
      p.line(p.red, -225, -6, 240, -6, 4);
      for (double x = 64; x >= -147; x -= 69) {
        p.rect(p.dark, x, -37, 66, 30);
        p.rect(p.red, x, -34, 66, 20);
        for (double u = x + 5; u < x + 62; u += 10) {
          p.rect(p.gold, u, -31, 7, 10);
        }
      }
      p.rect(p.dark, 131, -28, 56, 23);
      p.rect(p.dark, 160, -46, 14, 27);
      p.disk(p.pale, 185, -21, 5);
      p.rect(p.dark, 134, -43, 21, 17);
      p.rect(p.gold, 138, -40, 11, 12);
      p.fill(
        p.pale.withAlpha(214),
        Path()
          ..moveTo(173, -46)
          ..quadraticBezierTo(175, -70, 133, -72)
          ..quadraticBezierTo(98, -98, 60, -85)
          ..quadraticBezierTo(40, -101, -71, -91)
          ..lineTo(4, -85)
          ..quadraticBezierTo(35, -74, 80, -72)
          ..quadraticBezierTo(104, -57, 140, -58)
          ..quadraticBezierTo(159, -55, 161, -46),
      );
    });
  }

  @override
  bool shouldRepaint(TripLandscape old) => old.light != light || old.cable != cable || old.edition != edition;
}
