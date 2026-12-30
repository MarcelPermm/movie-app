import 'dart:math' as math;
import 'package:flutter/material.dart';

import '../theme.dart';
import 'call_story.dart';

/// A tiny illustrated souvenir for each ending.
class CallPostcard extends StatelessWidget {
  const CallPostcard(this.booking, {super.key});
  final Booking booking;
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(AppRadius.medium),
    child: CustomPaint(
      painter: _Night(booking),
      child: Container(
        constraints: const BoxConstraints(minHeight: 218),
        padding: const EdgeInsets.fromLTRB(18, 148, 18, 20),
        alignment: Alignment.bottomLeft,
        child: Text(booking.title, style: AppText.display(25, color: Colors.white, height: 1.2)),
      ),
    ),
  );
}

class _Night extends CustomPainter {
  const _Night(this.booking);
  final Booking booking;
  @override
  void paint(Canvas canvas, Size size) {
    final sky = Offset.zero & size;
    final paint = Paint();
    final missed = booking == Booking.talk;
    final clear = booking == Booking.tomorrow;
    final solo = booking == Booking.early;
    canvas.drawRect(
      sky,
      paint
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            const Color(0xff141435),
            clear
                ? const Color(0xffef9d80)
                : missed
                ? const Color(0xff36507b)
                : const Color(0xff6253a3),
            const Color(0xff111129),
          ],
          stops: const [0, .44, .68],
        ).createShader(sky),
    );
    paint.shader = null;
    final rand = math.Random(824);
    for (int i = 0; i < 100; i++) {
      final start = Offset(rand.nextDouble() * size.width, rand.nextDouble() * 126);
      paint.color = Color.fromRGBO(236, 232, 255, rand.nextDouble() * .55 + .25);
      if (missed) {
        canvas.drawLine(start, start + const Offset(-3, 7), paint);
      } else {
        canvas.drawCircle(start, rand.nextDouble() * 1.2, paint);
      }
    }
    canvas.save();
    canvas.translate(size.width / 2, 0);
    void block(double x, double y, double w, double h, Color color, [double radius = 0]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(radius)),
        paint..color = color,
      );
    }

    const ink = Color(0xff14142d);
    const gold = Color(0xfffbd095);
    if (missed) {
      block(-73, 56, 5, 90, ink);
      block(23, 56, 5, 90, ink);
      block(-83, 51, 119, 6, ink);
      block(-82, 58, 117, 2, gold);
      block(-55, 105, 62, 6, ink, 1);
      block(-50, 107, 4, 32, ink);
      block(0, 107, 4, 32, ink);
      block(61, 47, 4, 96, ink);
      block(50, 46, 26, 25, ink, 5);
      block(55, 52, 16, 8, gold, 2);
      for (final x in [99.0, 111.0]) {
        canvas.drawCircle(Offset(x, 109), 3, paint..color = const Color(0xffff8a82));
      }
    } else if (clear) {
      canvas.drawCircle(const Offset(53, 55), 26, paint..color = gold);
      canvas.drawCircle(const Offset(62, 48), 23, paint..color = const Color(0xffb87574));
      canvas.drawCircle(const Offset(-37, 122), 48, paint..color = ink);
      block(-91, 116, 108, 36, ink);
      canvas.save();
      canvas.translate(-40, 105);
      canvas.rotate(-.68);
      block(0, -9, 67, 19, ink);
      block(59, -11, 3, 23, gold);
      canvas.restore();
    } else {
      canvas.save();
      canvas.translate(22, 55);
      canvas.rotate(-.30);
      final rings = Rect.fromCenter(center: Offset.zero, width: 147, height: 24);
      void ring(double angle) {
        canvas.drawArc(
          rings,
          angle,
          math.pi,
          false,
          paint
            ..color = gold
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4,
        );
        canvas.drawArc(rings.inflate(5), angle, math.pi, false, paint..strokeWidth = 1);
        paint.style = PaintingStyle.fill;
      }

      ring(math.pi);
      const planet = Rect.fromLTRB(-35, -35, 35, 35);
      canvas.drawOval(
        planet,
        paint
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xffffdba1), Color(0xfff49874), Color(0xff815096)],
          ).createShader(planet),
      );
      paint.shader = null;
      ring(0);
      canvas.restore();
      for (final x in [-26.0, 23.0]) {
        if (!solo || x < 0) {
          canvas.drawCircle(Offset(x, 110), 11, paint..color = ink);
          block(x - 17, 120, 34, 26, ink, 10);
        }
        block(x - 22, 124, 44, 31, ink, 8);
        block(x - 18, 128, 36, 24, const Color(0xff29234b), 5);
      }
    }
    canvas.restore();
    canvas.drawRect(Rect.fromLTRB(0, 141, size.width, size.height), paint..color = ink);
  }

  @override
  bool shouldRepaint(_Night oldDelegate) => booking != oldDelegate.booking;
}

class CallWave extends StatelessWidget {
  const CallWave({super.key, required this.color});
  final Color color;
  @override
  Widget build(BuildContext context) => SizedBox(
    height: 32,
    width: 68,
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        for (final v in [5, 9, 17, 8, 20, 30, 19, 10, 14, 22, 9, 6])
          Container(
            width: 3,
            height: v.toDouble(),
            decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
          ),
      ],
    ),
  );
}
