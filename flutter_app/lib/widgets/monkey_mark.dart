import 'package:flutter/material.dart';

import '../theme.dart';

/// Эмблема в боковом меню не зависит от набора эмодзи операционной системы.
class MonkeyMark extends StatelessWidget {
  final bool inverted;
  const MonkeyMark({super.key, this.inverted = false});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size.square(36),
      painter: inverted ? _Mark(AppColors.onGold, AppColors.gold) : _Mark(AppColors.gold, AppColors.bg),
    );
  }
}

class _Mark extends CustomPainter {
  final Color fur;
  final Color ink;
  const _Mark(this.fur, this.ink);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 36, size.height / 36);
    final paint = Paint()..color = fur;
    for (final x in [5.5, 30.5]) {
      canvas.drawCircle(Offset(x, 18), 5.5, paint);
    }
    canvas.drawCircle(const Offset(18, 17.5), 13.5, paint);
    paint.color = ink;
    canvas.drawCircle(const Offset(13.4, 16.8), 6.1, paint);
    canvas.drawCircle(const Offset(22.6, 16.8), 6.1, paint);
    canvas.drawOval(const Rect.fromLTWH(9, 15, 18, 12.8), paint);
    paint.color = fur;
    for (final x in [13.5, 22.5]) {
      canvas.drawCircle(Offset(x, 16.7), 1.65, paint);
    }
    paint
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.65;
    canvas.drawArc(const Rect.fromLTWH(13, 15, 10, 9), .65, 1.84, false, paint);
  }

  @override
  bool shouldRepaint(_Mark oldDelegate) => oldDelegate.fur != fur || oldDelegate.ink != ink;
}
