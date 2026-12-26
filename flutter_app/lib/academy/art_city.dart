part of 'art.dart';

// Координаты в условных пикселях открытки, ноль по вертикали — у земли.
class _City extends _Art {
  final int chapter;
  final bool spanish;
  final Rect frame;
  _City(super.c, this.chapter, this.spanish, this.frame);

  static const dark = 0xff161636, plum = 0xff392958, berry = 0xff854663;
  static const amber = 0xffffb260, cream = 0xffffedb1, pink = 0xffff686c;
  static const skies = [
    [0xff20194d, 0xff76529e, 0xffee8884, 0xffffc176],
    [0xff182047, 0xff3d6398, 0xffdf839a, 0xffffcbaa],
    [0xff111a40, 0xff49468c, 0xffb4649c, 0xffffae85],
    [0xff235378, 0xff4c91b0, 0xffefb183, 0xffffddab],
    [0xff332455, 0xffc56276, 0xffff945a, 0xffffd778],
    [0xff1a244e, 0xff2b6785, 0xff48b5ac, 0xffffe387],
    [0xff26143c, 0xff945381, 0xffed7285, 0xffffc28c],
    [0xff0b254a, 0xff336890, 0xffd8908e, 0xffffb886],
    [0xff18717b, 0xff55adb8, 0xffa5e3db, 0xfff8dfae],
    [0xff11143d, 0xff333e71, 0xff6161a1, 0xffe6a2a3],
    [0xff233e72, 0xff985a8b, 0xfff78076, 0xffffc966],
    [0xff0d102f, 0xff252460, 0xff763579, 0xfffe756d],
  ];

  double get sunX => chapter == 0 ? -30 : -65;
  double get sunY => chapter == 0 ? -129 : -137;
  void backdrop() {
    final sky = spanish && chapter == 0
        ? const [0xff2f2458, 0xff91518b, 0xfffa875f, 0xffffd381]
        : skies[chapter];
    fade(Rect.fromLTRB(frame.left, frame.top, frame.right, 0), sky);
    final rng = math.Random(135 + chapter);
    final span = frame.width;
    final left = frame.left;
    for (var i = 0; i < 92; i++) {
      dot(
        left + rng.nextDouble() * span,
        frame.top + rng.nextDouble() * frame.height * .55,
        rng.nextDouble() * .85 + .22,
        0xaffff8e1,
      );
    }

    final r = chapter == 0 ? 55.0 : 44.0;
    glow(sunX, sunY, 160, 0x70ff9640);
    dot(sunX, sunY, r + 14, 0x1fffe09e);
    dot(sunX, sunY, r + 4, 0x25ffedae);
    final disc = Rect.fromCircle(center: Offset(sunX, sunY), radius: r);
    fade(disc, const [0xfffff6bf, 0xffffdf86, 0xffff9161], shape: Path()..addOval(disc));
    for (var i = 0; i < 19; i++) {
      final x = left + rng.nextDouble() * span;
      final y = -48 - rng.nextDouble() * 119;
      final width = 50 + rng.nextDouble() * 80;
      path(
        Path()
          ..moveTo(x - width * .7, y)
          ..relativeLineTo(width * .32, -1.4)
          ..relativeQuadraticBezierTo(width * .19, -6, width * .29, -1.7)
          ..lineTo(x + width * .4, y)
          ..close(),
        i.isEven ? 0x50fff4ce : 0x37ff8a82,
      );
    }

    if (!spanish && (chapter == 1 || chapter == 4 || chapter == 10)) {
      for (final (x, h) in [(-169.0, 107.0), (-116.0, 129.0), (83.0, 118.0)]) {
        poly([x - 102, -28, x, -h, x + 91, -28], 0xff775287);
        poly([x - 102, -28, x, -h, x - 14, -h + 37, x - 9, -h + 31, x - 35, -28], 0xff524071);
        poly([
          x - 37,
          -h + 35,
          x,
          -h,
          x + 32,
          -h + 31,
          x + 10,
          -h + 18,
          x + 7,
          -h + 24,
          x + 2,
          -h + 13,
          x - 18,
          -h + 40,
          x - 12,
          -h + 22,
        ], 0xffffceae);
      }
    }
    for (var layer = 0; layer < 2; layer++) {
      final ridge = Path()..moveTo(left, 0);
      for (double x = left; x < frame.right + 64; x += 36) {
        ridge.lineTo(x, -(layer == 0 ? 50 : 26) - rng.nextDouble() * (chapter.isEven ? 46 : 20));
      }
      ridge.lineTo(frame.right, 0);
      path(ridge, layer == 0 ? 0x56634174 : 0x7941356a);
    }
    for (var layer = 0; layer < 2; layer++) {
      double x = left;
      while (x < frame.right) {
        final w = 10 + rng.nextDouble() * 19;
        final h = 16 + rng.nextDouble() * (layer == 0 ? 68 : 29);
        final ink = layer == 0 ? 0x90463265 : 0xff322856;
        box(x, -h, w, h, ink);
        if (rng.nextBool()) {
          box(x + w * .25, -h - 4, w * .5, 5, ink);
          line(x + w * .48, -h - 12, x + w * .48, -h, ink, 1.4);
          dot(x + w * .48, -h - 12, 1, pink);
        }
        if (layer == 1) {
          for (double y = -h + 4; y < -3; y += 7) {
            for (double dx = 3; dx < w - 3; dx += 6) {
              if (rng.nextDouble() < .38) box(x + dx, y, 2.5, 2.8, 0xbbffc074);
            }
          }
        }
        x += w - 1;
      }
    }

    fade(Rect.fromLTRB(frame.left, -1, frame.right, frame.bottom), const [
      0xff664575,
      0xff342151,
      0xff100f2d,
    ]);
    for (final x in [-130.0, -80.0, -35.0, 17.0, 59.0, 108.0]) {
      final ink = x < 0 ? 0x23ffb052 : 0x33ff69ab;
      poly([x - 7, 0, x + 7, 0, x * 1.3 + 15, 55, x * 1.3 - 14, 55], ink);
    }
    for (var i = 0; i < 135; i++) {
      final y = rng.nextDouble() * 64;
      final x = rng.nextDouble() * 360 - 180;
      box(x, y, 2 + rng.nextDouble() * 17, .45 + rng.nextDouble(), i % 4 == 0 ? 0x75ffb379 : 0x4fcb8eda);
    }
    if (chapter == 0) {
      _runway();
    } else {
      if (chapter == 3 || chapter == 5 || chapter == 6 || spanish) {
        _palm(93, -2, 1.02);
        _palm(-101, -3, .69);
      }
      switch (chapter) {
        case 1:
          _cases();
        case 2:
          _hotel();
        case 3:
          _storefront(false);
        case 4:
          _tram();
        case 5:
          _conversation();
        case 6:
          _shopping();
        case 7:
          _payment();
        case 8:
          _storefront(true);
        case 9:
          _office();
        case 10:
          _clock();
        case 11:
          _cinema();
      }
    }
    if (chapter != 0 && chapter != 4) {
      _lamp(-86, 8, .81);
      _lamp(105, 16, 1);
    }
  }

  // Единственный меняющийся слой — световые акценты и самолёт.
  void lights(double angle) {
    if (chapter == 0) {
      _plane(3 + math.sin(angle) * 4, -120 - math.cos(angle) * 3);
      glow(81, -104, 7 + 2 * math.cos(angle * 4), 0xeaee525e);
    } else if (chapter == 11) {
      glow(4, -90, 73 + 4 * math.sin(angle * 2), 0x37ff6464);
    }
    for (var i = 0; i < 5; i++) {
      final x = [-142.0, -92.0, 36.0, 85.0, -178.0][i];
      final y = [-153.0, -194.0, -180.0, -164.0, -120.0][i];
      star(x, y, 4 + 1.55 * math.cos(angle * 2 + i * 4), 0xeefff4c6);
    }
    for (var i = 0; i < 12; i++) {
      final x = ((i * 71) % 187) - 87.0;
      box(x + math.sin(angle + i) * 4, 9 + (i * 17) % 38, 5 + i % 4 * 2, 1, 0x78ffca9c, 1);
    }
  }

  void _runway() {
    poly([-115, frame.bottom, -29, -1, -8, -1, 94, frame.bottom], 0xff2a2149);
    for (final sign in [-1, 1]) {
      line(-18.0 + sign * 11, 1, -19.0 + sign * 108, frame.bottom, 0xffed8890, 1.2);
      for (final d in [1.0, 3.1, 6.1, 11.0, 20.0, 34.0, 54.0]) {
        final x = -18 + sign * (15 + d * 1.73);
        glow(x, d, 3 + d * .13, 0x9fff9961);
        dot(x, d, .8 + d * .03, cream);
      }
    }
    for (final d in [1.0, 3.5, 8.0, 17.0, 33.0, 54.0]) {
      box(-18 - d * .05, d, d * .11 + 1, 1 + d * .2, 0xcffff4cf);
    }

    // Диспетчерская вышка и стеклянная галерея терминала.
    poly([68, 0, 73, -69, 89, -69, 94, 0], dark);
    poly([68, 0, 73, -69, 78, -69, 76, 0], 0xff976284);
    poly([72, -57, 58, -83, 104, -83, 90, -57], dark);
    poly([66, -70, 61, -80, 101, -80, 96, -70], 0xffff9c5f);
    for (var i = 0; i < 6; i++) {
      line(65.0 + i * 6, -80, 68.5 + i * 4.8, -69, dark, 2);
    }
    box(57, -85, 48, 3, dark);
    box(67, -89, 28, 6, dark);
    line(81, -89, 81, -104, dark, 2);
    dot(81, -104, 1.7, cream);
    for (final x in [71.0, 91.0]) {
      line(x, -89, x, -95, dark);
    }
    line(66, -65, 96, -65, pink, 1.8);
    line(68, -62, 94, -62, pink);
    box(18, -20, frame.right - 18, 20, dark);
    poly([18, -13, 9, -24, 70, -19, frame.right, -29, frame.right, -15, 55, -9], dark);
    line(12, -23, 67, -18, amber, 1.3);
    line(68, -18, frame.right, -28, amber, 1.3);
    for (double x = 22; x < frame.right; x += 10) {
      box(x, -13, 6, 9, 0xd1ffb570);
      box(x, -9, 6, 1, dark);
    }
    for (double x = -195; x < 4; x += 27) {
      line(x, -25, x, 0, dark, 2);
      line(x - 4, -24, x + 4, -24, cream, 2);
      glow(x, -24, 11, 0x7bffaf64);
    }
  }

  void _plane(double x, double y) {
    c.save();
    c.translate(x, y);
    c.rotate(-.267);
    // След от турбин и дальнее крыло.
    poly([-30, 6, -253, 21, -360, 22, -30, 4], 0x8ffff5e0);
    poly([-38, -1, -349, 2, -440, 9, -40, 1], 0x55fff8ea);
    poly([21, -3, -28, -50, -39, -50, -14, -5], 0xffc99cbd);
    poly([-28, -50, -39, -50, -36, -44, -22, -44], pink);
    // Киль.
    poly([-76, -4, -97, -42, -85, -42, -44, -5], 0xffc9375f);
    poly([-85, -42, -44, -5, -57, -8, -92, -42], 0xffff8666);
    star(-78, -24, 7, cream);
    // Корпус и иллюминаторы.
    final body = Path()
      ..moveTo(-99, -5)
      ..quadraticBezierTo(-80, -10, 54, -12)
      ..quadraticBezierTo(72, -13, 80, -6)
      ..lineTo(90, -1)
      ..quadraticBezierTo(100, 6, 78, 10)
      ..quadraticBezierTo(-11, 21, -91, 1)
      ..close();
    fade(const Rect.fromLTWH(-100, -11, 198, 29), const [
      0xfffffff3,
      0xffffe6ca,
      0xffba86af,
      0xff402d68,
    ], shape: body);
    path(
      Path()
        ..moveTo(-92, -3)
        ..quadraticBezierTo(-6, 8, 90, 1),
      0xffe96052,
      2.4,
    );
    for (double x = -56; x <= 59; x += 7) {
      box(x, -5 - x * .015, 3.4, 3.5, dark, 1);
    }
    poly([67, -8, 77, -8, 84, -4, 68, -4], dark);
    line(74, -9, 75, -3, cream);
    poly([-76, -2, -103, -13, -111, -13, -92, -1], 0xffffdcaa);
    poly([-80, -2, -108, 9, -101, 10, -61, -1], 0xff934f76);
    // Ближнее крыло и двигатель.
    poly([21, 3, -21, 5, -74, 49, -61, 49], 0xff4e376c);
    poly([21, 3, -17, 3, -73, 46, -62, 46], 0xffffe6c9);
    poly([-64, 39, -73, 46, -62, 46, -50, 39], pink);
    box(-22, 14, 35, 13, 0xffb83f66, 6);
    box(-17, 14, 28, 4, 0xffff9475, 2);
    oval(10, 20.5, 5.5, 7, cream);
    oval(11, 20.5, 3.6, 5.3, dark);
    glow(91, 0, 11, 0x78ffec9d);
    dot(91, 0, 1.7, cream);
    c.restore();
  }

  void _lamp(double x, double y, double k) {
    c.save();
    c.translate(x, y);
    c.scale(k);
    box(-4, -9, 8, 9, dark, 2);
    line(0, -6, 0, -73, dark, 3);
    poly([-6, -82, 6, -82, 4, -69, -4, -69], cream);
    poly([-9, -82, 0, -91, 9, -82], dark);
    glow(0, -76, 25, 0xafffb566);
    glow(0, 4, 11, 0x60ff9064);
    c.restore();
  }

  void _palm(double x, double y, double k) {
    c.save();
    c.translate(x, y);
    c.scale(k);
    path(
      Path()
        ..moveTo(4, 0)
        ..quadraticBezierTo(-4, -60, 2, -107)
        ..quadraticBezierTo(0, -51, 11, 0)
        ..close(),
      dark,
    );
    c.translate(2, -106);
    for (final a in [-2.9, -2.4, -1.85, -1.1, -.43, .12, .7, 1.23, 2.1]) {
      c.save();
      c.rotate(a);
      path(
        Path()
          ..moveTo(0, 0)
          ..quadraticBezierTo(30, -23, 47, 11)
          ..lineTo(32, 2)
          ..lineTo(29, -3)
          ..lineTo(30, 2)
          ..lineTo(18, -1)
          ..lineTo(13, -6)
          ..lineTo(14, -1)
          ..close(),
        dark,
      );
      c.restore();
    }
    c.restore();
  }

  void _sign(String text, double x, double y, double width, double height, int ink) {
    final label = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: 'Jost',
          fontWeight: FontWeight.w700,
          color: Color(ink),
          fontSize: 28,
          letterSpacing: 3.8,
          height: 1,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    c.save();
    c.translate(x, y);
    c.scale(width / label.width, height / label.height);
    label.paint(c, Offset.zero);
    c.restore();
    label.dispose();
  }

  void _windows(double x, double y, int cols, int rows, {double w = 11, double h = 16}) {
    for (int i = 0; i < cols; i++) {
      for (int j = 0; j < rows; j++) {
        final px = x + i * (w + 7), py = y + j * (h + 8);
        box(px - 1, py - 1, w + 2, h + 2, dark);
        final lit = (i * 3 + j * 2 + 1) % 7 > 1;
        box(px, py, w, h, lit ? amber : plum);
        if (lit) box(px, py, w, h * .48, cream);
        box(px + w * .48, py, 1, h, dark);
        box(px - 1, py + h * .5, w + 2, 1, dark);
      }
    }
  }

  void _cinema() {
    for (final d in [-1, 1]) {
      poly([d * 33.0, -130, d * 170.0, -230, d * 57.0, -230, d * 30.0, -130], 0x25ffeac2);
    }
    poly([-68, 0, -68, -125, 52, -125, 92, -95, 92, 0], dark);
    poly([52, -125, 92, -95, 92, 0, 52, 0], plum);
    for (final y in [-123.0, -117.0, -111.0]) {
      line(52, y, 92, y + 30, pink, 2);
      line(-66, y, 52, y, pink, 2);
    }
    for (final w in [46.0, 33.0, 20.0]) {
      box(-w - 7, w - 183, 2 * w, 65, plum);
      line(-w - 7, w - 183, w - 7, w - 183, amber, 2);
      line(-w - 7, w - 183, -w - 7, w - 150, amber, 2);
      line(w - 7, w - 183, w - 7, w - 150, amber, 2);
    }
    star(-7, -141, 16, cream);
    glow(-7, -141, 26, 0x8bff9c50);
    _windows(-57, -52, 6, 1, w: 12, h: 42);
    for (final x in [63.0, 75.0, 87.0]) {
      box(x, -42, 5, 35, berry);
      box(x, -42, 1, 35, pink);
    }
    box(-79, -105, 149, 48, 0xff8e264d, 5);
    box(-79, -109, 149, 47, pink, 5);
    box(-76, -106, 143, 41, dark, 4);
    _sign(spanish ? 'CINE' : 'CINEMA', spanish ? -50 : -65, -103, spanish ? 92 : 123, 32, cream);
    for (int i = 0; i < 22; i++) {
      final x = -72.0 + 6.4 * i;
      dot(x, -105, 1.2, cream);
      dot(x, -66, 1.2, cream);
    }
    for (int i = 0; i < 12; i++) {
      dot(-71 + 12.0 * i, -59, 1.7, amber);
    }
    box(-28, -43, 44, 43, 0xff8b2743, 3);
    box(-25, -40, 38, 21, cream);
    box(-9, -40, 2, 21, berry);
    box(-31, -21, 50, 4, pink);
    box(-70, -5, 122, 5, berry);
    poly([-22, 0, 7, 0, 34, 43, -46, 43], 0xffa03256);
    line(-22, 0, -46, 43, amber, 2);
    line(7, 0, 34, 43, amber, 2);
    for (final side in [-1, 1]) {
      for (int i = 0; i < 3; i++) {
        final x = side * (20 + i * 13.0) - 7, y = 5.0 + i * 14;
        line(x, y, x, y - 25, amber, 2);
        dot(x, y - 25, 3, cream);
        if (i < 2) {
          path(
            Path()
              ..moveTo(x, y - 23)
              ..relativeQuadraticBezierTo(side * 6.0, 18, side * 13.0, 14),
            pink,
            2,
          );
        }
      }
    }
  }

  void _hotel() {
    poly([-56, 0, -56, -131, 29, -131, 82, -103, 82, 0], plum);
    box(-56, -131, 85, 131, berry);
    box(-59, -133, 91, 6, cream);
    _windows(-46, -118, 4, 4);
    _windows(39, -97, 3, 4, w: 7, h: 13);
    box(-25, -32, 24, 32, dark);
    box(-19, -28, 12, 28, amber);
    poly([-28, -37, 3, -37, 18, -26, -42, -26], pink);
    line(-41, -26, -41, 0, dark, 2);
    line(17, -26, 17, 0, dark, 2);
    box(-38, -167, 54, 34, dark);
    for (int i = 0; i < 4; i++) {
      star(-30 + 13.0 * i, -151, 6, cream);
    }
    box(28, -150, 31, 110, 0xffa63760, 5);
    box(31, -147, 25, 104, dark, 3);
    for (int i = 0; i < 5; i++) {
      _sign('HOTEL'[i], 37, -143 + i * 19.0, 14, 17, cream);
    }
  }

  void _storefront(bool clinic) {
    box(-64, -108, 126, 108, berry);
    poly([62, -108, 85, -83, 85, 0, 62, 0], plum);
    box(-60, -64, 118, 64, dark);
    _windows(-51, -56, 5, 1, w: 15, h: 48);
    box(-13, -54, 27, 54, plum);
    box(-9, -49, 19, 42, 0xffe78362);
    if (clinic) {
      box(-64, -105, 126, 36, 0xff155454);
      _sign(spanish ? 'SALUD' : 'CLINIC', -45, -102, 90, 28, cream);
      box(-29, -169, 58, 58, 0xff135260, 12);
      box(-11, -165, 22, 49, 0xff94f9b9, 3);
      box(-24, -151, 48, 21, 0xff94f9b9, 3);
      glow(0, -140, 50, 0x509fffae);
    } else {
      _sign(spanish ? 'CAFÉ' : 'CAFE', -39, -106, 78, 29, cream);
      for (final x in [-11.0, 4.0, 18.0]) {
        path(
          Path()
            ..moveTo(x, -113)
            ..relativeCubicTo(-17, -24, 19, -20, 0, -49),
          0xa9ffefde,
          3,
        );
      }
    }
    for (int i = 0; i < 12; i++) {
      final x = -64 + 10.5 * i;
      final color = i.isEven
          ? cream
          : clinic
          ? 0xff267777
          : pink;
      poly([x, -73, x + 11, -73, x + 1.0 * i, -54, x - 11 + 1.0 * i, -54], color);
      box(x - 11 + i, -56, 11.5, 9, color, 4);
    }
    if (!clinic) {
      for (final x in [-40.0, 40.0]) {
        line(x, 12, x, -13, dark, 3);
        oval(x, -13, 20, 4, plum);
        box(x - 5, -23, 10, 9, cream, 3);
        for (final side in [-1, 1]) {
          final edge = x + side * 21;
          line(edge, 11, edge, -19, dark, 3);
          line(edge, 1, edge - side * 11, 1, dark, 3);
        }
      }
    }
  }

  void _tram() {
    for (final s in [-1, 1]) {
      line(s * 42.0, 0, s * 78.0, 57, 0xffd59998, 3);
      line(s * 25.0, -105, 0, -150, dark, 3);
      line(s * 15.0, -150, 0, -133, dark, 2);
    }
    line(-200, -162, 176, -136, dark, 1.6);
    box(-46, -108, 96, 110, dark, 10);
    poly([-46, -105, -89, -69, -89, -13, -46, 2], berry);
    for (int i = 0; i < 4; i++) {
      final x = -83.0 + 10 * i;
      box(x, -66 - i * 6.0, 7, 30 + i * 4.0, amber);
    }
    box(-49, -112, 102, 105, 0xffff6355, 11);
    box(-46, -108, 96, 66, cream, 9);
    box(-19, -106, 43, 14, dark, 3);
    _sign('07', -7, -105, 20, 12, cream);
    for (final x in [-40.0, 5.0]) {
      box(x, -90, 39, 42, plum, 4);
      poly([x + 2, -86, x + 37, -86, x + 2, -59], 0x537acaff);
      dot(x + 18, -25, 9, dark);
      dot(x + 18, -25, 7, cream);
      glow(x + 18, -25, 21, 0x88ffe97c);
    }
    box(-8, -29, 20, 11, berry, 4);
    box(-44, -8, 93, 6, plum, 3);
  }

  void _clock() {
    box(-38, -128, 78, 128, berry);
    _windows(-27, -70, 3, 3, w: 14, h: 12);
    poly([-51, -125, 1, -186, 52, -125], plum);
    poly([-51, -125, 1, -186, -9, -125], dark);
    line(1, -184, 1, -201, dark, 2);
    dot(1, -201, 3, cream);
    box(-44, -127, 90, 5, amber);
    dot(1, -101, 28, dark);
    dot(1, -101, 24, cream);
    for (int i = 0; i < 12; i++) {
      final a = i * math.pi / 6;
      dot(1 + math.cos(a) * 20, -101 + math.sin(a) * 20, 1.4, berry);
    }
    poly([-9, -110, 1, -101, 13, -116], dark, 3);
    box(-11, -25, 24, 25, plum, 8);
    line(-49, -1, 53, -1, pink, 3);
  }

  void _office() {
    for (final (x, y, floors) in [(-70.0, -107.0, 5), (33.0, -129.0, 6), (-31.0, -173.0, 8)]) {
      poly([x, y, x + 58, y, x + 77, y + 19, x + 77, 0, x, 0], dark);
      box(x, y, 58, -y, plum);
      _windows(x + 6, y + 7, 4, floors, w: 6, h: 12);
      line(x, y, x + 58, y, 0xff92dde6, 2);
      line(x + 58, y, x + 58, 0, 0xff89bdce, 2);
    }
    line(-4, -173, -4, -195, cream, 2);
    dot(-4, -195, 2, pink);
  }

  void _cases() {
    oval(1, 3, 88, 8, 0x890d1330);
    for (final x in [-49.0, -13.0, 24.0, 60.0]) {
      dot(x, 0, 6, dark);
    }
    line(-72, -6, 79, -6, dark, 6);
    line(-69, -6, -69, -78, dark, 6);
    line(-69, -78, -88, -78, dark, 6);
    for (final x in [-29.0, -7.0]) {
      line(x, -70, x, -145, dark, 4);
    }
    line(-29, -145, -7, -145, dark, 7);
    box(-55, -114, 81, 105, dark, 12);
    box(-56, -116, 73, 103, 0xffde4f58, 13);
    box(-56, -116, 73, 88, 0xfff88358, 13);
    for (double x = -45; x < 13; x += 12) {
      line(x, -103, x, -37, 0xffdb5452, 5);
      line(x + 2, -102, x + 2, -37, amber, 1.5);
    }
    dot(-29, -75, 15, cream);
    dot(-29, -75, 12, 0xff298183);
    star(-29, -75, 10, cream);
    box(20, -87, 29, 23, dark, 6);
    box(24, -82, 20, 15, 0xffdf7252, 3);
    box(-2, -71, 76, 63, dark, 9);
    box(-4, -73, 71, 60, 0xff248997, 9);
    for (final x in [6.0, 52.0]) {
      box(x, -73, 7, 60, cream, 1);
    }
    box(18, -50, 25, 14, pink, 2);
    _sign(spanish ? 'ES' : 'EN', 22, -49, 17, 10, cream);
  }

  void _payment() {
    c.save();
    c.rotate(-.19);
    box(-66, -125, 144, 94, dark, 9);
    box(-68, -128, 144, 94, 0xff247886, 9);
    box(-67, -127, 142, 47, 0xff359ba3, 9);
    box(-56, -106, 24, 21, cream, 4);
    line(-56, -95, -32, -95, amber, 2);
    line(-44, -106, -44, -85, amber, 2);
    for (int i = 0; i < 4; i++) {
      line(-54.0 + i * 30, -68, -36.0 + i * 30, -68, cream, 4);
    }
    dot(45, -107, 11, pink);
    dot(56, -107, 11, 0xceffcb76);
    c.restore();
    for (int i = 0; i < 4; i++) {
      final y = -7.0 - i * 7;
      box(-55, y, 61, 8, 0xffba6744);
      oval(-24, y + 7, 30.5, 6, 0xffba6744);
      oval(-24, y, 30.5, 6, amber);
    }
    dot(35, -30, 33, 0xffb86646);
    dot(31, -31, 33, cream);
    dot(31, -31, 29, amber);
    _sign(spanish ? '€' : r'$', 19, -54, 25, 40, dark);
  }

  void _shopping() {
    oval(0, 1, 93, 9, 0x8c11142d);
    for (final (x, y, ink) in [(-20.0, -111.0, 0xff249b91), (35.0, -80.0, 0xffdf506a)]) {
      path(
        Path()
          ..moveTo(x - 21, y)
          ..relativeCubicTo(-6, -56, 48, -56, 42, 0),
        dark,
        5,
      );
      poly([x - 36, y, x + 47, y, x + 61, 0, x - 49, 0], dark);
      poly([x - 36, y, x + 34, y, x + 47, 0, x - 49, 0], ink);
      for (final dx in [-21, 21]) {
        dot(x + dx, y + 7, 2.7, cream);
      }
      star(x, y * .5, 21, cream);
    }
  }

  void _conversation() {
    for (final (x, y, k, ink) in [(-23.0, -107.0, 1.0, cream), (42.0, -53.0, -.87, 0xff61ccc7)]) {
      c.save();
      c.translate(x, y);
      c.scale(k, k.abs());
      box(-61, -38, 122, 76, ink, 27);
      poly([-35, 32, -42, 58, -9, 36], ink);
      for (final d in [-23.0, 0.0, 23.0]) {
        dot(d, 0, 7, plum);
      }
      c.restore();
    }
  }
}
