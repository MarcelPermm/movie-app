part of 'art.dart';

/// Обезьянка из шапки Monkey в цвете, с реакцией на верную реплику.
class MonkeyBuddy extends StatelessWidget {
  final double size;
  final bool happy;
  final int accessory;
  const MonkeyBuddy({super.key, this.size = 72, this.happy = false, this.accessory = 0});

  @override
  Widget build(BuildContext context) {
    final motion = !MediaQuery.disableAnimationsOf(context);
    return RepaintBoundary(
      child: SizedBox.square(
        dimension: size,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: happy ? 1 : 0),
          duration: motion ? const Duration(milliseconds: 580) : Duration.zero,
          builder: (_, t, _) =>
              CustomPaint(painter: _MonkeyPainter(accessory, happy, motion && happy ? t : 0)),
        ),
      ),
    );
  }
}

class _MonkeyPainter extends CustomPainter {
  final int accessory;
  final bool happy;
  final double progress;
  const _MonkeyPainter(this.accessory, this.happy, this.progress);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.save();
    canvas.scale(size.width / 160, size.height / 160);
    final lift = 8 * math.sin(progress * math.pi);
    canvas.translate(80, 87 - lift);
    canvas.rotate(-lift * .021);
    _Monkey(canvas).portrait(accessory, happy);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MonkeyPainter old) =>
      old.accessory != accessory || old.happy != happy || old.progress != progress;
}

class _Monkey extends _Art {
  _Monkey(super.c);
  static const ink = 0xff331d36, caramel = 0xffe18543, honey = 0xffffca6f;
  static const light = 0xffffebad, coral = 0xffff715d, teal = 0xff37cbbf;
  void portrait(int accessory, bool happy) {
    if (happy) {
      star(-61, -46, 12, honey);
      star(62, -37, 8, light);
      star(58, 43, 10, honey);
      star(-51, 50, 7, light);
    }
    for (final side in [-1, 1]) {
      final x = side * 54.0;
      dot(x, 4, 22, ink);
      dot(x, 3, 19, honey);
      dot(x, 5, 17, caramel);
      dot(x, 5, 11, 0xffa34141);
      oval(x, 7, 10, 7, 0xfff47b55);
    }
    dot(0, 3, 57, ink);
    dot(0, 2, 54, 0xffa44637);
    dot(0, -3, 51, honey);
    oval(0, 0, 51, 48, caramel);
    path(
      Path()
        ..moveTo(-22, -45)
        ..quadraticBezierTo(-30, -51, -20, -64)
        ..quadraticBezierTo(-16, -51, 9, -52)
        ..lineTo(15, -43)
        ..close(),
      caramel,
    );
    path(
      Path()
        ..moveTo(-24, -49)
        ..quadraticBezierTo(-27, -56, -20, -64)
        ..quadraticBezierTo(-17, -53, 7, -52),
      ink,
      3,
    );
    final mask = Path()
      ..moveTo(0, -25)
      ..cubicTo(-31, -52, -54, -15, -39, 10)
      ..cubicTo(-48, 37, -19, 50, 0, 50)
      ..cubicTo(20, 50, 48, 37, 39, 10)
      ..cubicTo(54, -15, 31, -52, 0, -25);
    fade(const Rect.fromLTWH(-43, -35, 86, 86), const [light, 0xfffcb769], shape: mask);
    for (final side in [-1, 1]) {
      final x = side * 19.0;
      oval(x * 1.55, 14, 7, 4, 0xfffa9467);
      if (happy) {
        path(
          Path()
            ..moveTo(x - 9, 0)
            ..relativeQuadraticBezierTo(9, -15, 18, 0),
          ink,
          5.5,
        );
      } else {
        oval(x, -1, 7.2, 10, ink);
        dot(x - 2, -5, 2.7, 0xffffffff);
        dot(x + 2, 3, 1.3, 0xffffbe75);
      }
      oval(side * 3.4, 10, 1.8, 2.4, 0xff834339);
    }
    if (happy) {
      path(
        Path()
          ..moveTo(-17, 20)
          ..quadraticBezierTo(0, 26, 17, 20)
          ..cubicTo(14, 46, -14, 46, -17, 20),
        ink,
      );
      path(
        Path()
          ..moveTo(-10, 32)
          ..quadraticBezierTo(0, 26, 10, 32)
          ..quadraticBezierTo(0, 44, -10, 32),
        coral,
      );
    } else {
      path(
        Path()
          ..moveTo(-15, 22)
          ..quadraticBezierTo(0, 37, 15, 22),
        ink,
        4.5,
      );
    }
    switch (accessory) {
      case 1:
        line(-50, -10, 50, -10, ink, 4);
        for (final x in [-21.0, 21.0]) {
          dot(x, -3, 18, ink);
          dot(x, -3, 15, 0xff265174);
          path(
            Path()
              ..moveTo(x - 14, -6)
              ..quadraticBezierTo(x - 8, -22, x + 10, -13)
              ..lineTo(x - 11, 5)
              ..close(),
            teal,
          );
          line(x + 8, -10, x - 5, 3, 0x94ffffff, 3);
          c.drawCircle(
            Offset(x, -3),
            18,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2
              ..color = const Color(light),
          );
        }
        line(-3, -6, 3, -6, ink, 6);
      case 2:
        final band = Path()
          ..moveTo(-60, 0)
          ..cubicTo(-62, -85, 62, -85, 60, 0);
        path(band, ink, 12);
        path(band, teal, 6);
        for (final x in [-59.0, 59.0]) {
          box(x - 12, -17, 24, 45, ink, 11);
          box(x - 9, -14, 18, 38, 0xff199193, 9);
          box(x - 8, -14, 16, 31, teal, 8);
          line(x, -6, x, 9, light, 3);
        }
      case 3:
        c.save();
        c.translate(4, -42);
        c.rotate(-.12);
        final crown = Path()
          ..moveTo(-24, 1)
          ..lineTo(-32, -22)
          ..lineTo(-10, -11)
          ..lineTo(0, -29)
          ..lineTo(10, -11)
          ..lineTo(30, -22)
          ..lineTo(24, 1)
          ..close();
        path(crown, ink, 6);
        path(crown, honey);
        poly([-22, -5, 22, -5, 23, 1, -23, 1], 0xffed8c24);
        dot(0, -9, 5, coral);
        dot(-1, -10, 1.5, light);
        for (final (x, y) in [(-32.0, -22.0), (0.0, -29.0), (30.0, -22.0)]) {
          dot(x, y, 3.5, light);
        }
        c.restore();
    }
  }
}
