part of 'racing_games.dart';

class _TrackPainter extends CustomPainter {
  final int player;
  final double position;
  final bool accelerating;
  _TrackPainter(this.player, this.position, this.accelerating);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    if (w < 12 || h < 12) return;
    final c = arcadeColor(player);
    final r = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(16));
    final brush = Paint();
    canvas.drawRRect(r, brush..color = Color.lerp(arcadeInk, c, .11)!);
    canvas.save();
    canvas.clipRRect(r);
    final cy = h * (arcadeDesktop ? .56 : .45);
    final roadH = math.min(h * .58, 144.0);
    final road = Rect.fromCenter(center: Offset(w / 2, cy), width: w, height: roadH);
    canvas.drawRect(
      road,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xff0d1626), Color(0xff212b3d), Color(0xff0e1828)],
        ).createShader(road),
    );
    final stripe = math.min(roadH * .045, 5.0);
    for (final y in [road.top, road.bottom]) {
      for (double x = 0; x < w; x += 24) {
        canvas.drawRect(
          Rect.fromLTWH(x, y - stripe / 2, 12, stripe),
          brush..color = c.withValues(alpha: .85),
        );
        canvas.drawRect(Rect.fromLTWH(x + 12, y - stripe / 2, 12, stripe), brush..color = Colors.white38);
      }
    }
    for (double x = 12; x < w; x += 34) {
      canvas.drawRect(Rect.fromLTWH(x, cy - 1, 19, 2), brush..color = Colors.white24);
    }
    final tile = math.min(roadH * .09, w * .027);
    final finish = w - 3 * tile;
    for (int i = 0; i < 2; i++) {
      for (int j = 0; j < 10; j++) {
        canvas.drawRect(
          Rect.fromLTWH(finish + i * tile, cy + (j - 5) * tile, tile, tile),
          brush..color = (i + j).isEven ? arcadeText : arcadeInk,
        );
      }
    }
    final scale = math.min(roadH * .013, w * .0037);
    final carX = scale * 56 + (finish - scale * 100) * position;
    canvas.drawRect(Rect.fromLTWH(0, h - 5, position * w, 5), brush..color = c);
    canvas.translate(carX, cy);
    canvas.scale(scale);
    if (accelerating) {
      for (final i in [-1, 0, 1]) {
        final y = i * 10.0;
        final streak = Rect.fromLTWH(-165, y - 2, 128, 4);
        canvas.drawRect(
          streak,
          Paint()..shader = LinearGradient(colors: [c.withValues(alpha: 0), c]).createShader(streak),
        );
      }
    }
    _car(canvas, c);
    canvas.restore();
  }

  void _car(Canvas canvas, Color c) {
    final shine = Color.lerp(c, Colors.white, .63)!;
    final shadow = Color.lerp(c, Colors.black, .52)!;
    final brush = Paint();
    void box(double x, double y, double w, double h, double round, Color col) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(round)),
        brush..color = col,
      );
    }

    box(-47, -15, 98, 44, 10, Colors.black38);
    box(-46, -20, 92, 40, 10, arcadeInk);
    for (final x in [-36.0, 22.0]) {
      for (final y in [-22.0, 10.0]) {
        box(x, y, 17, 12, 4, const Color(0xff03060c));
        box(x + 3, y + 1, 11, 2, 2, Colors.white24);
      }
    }
    final shell = Path()
      ..moveTo(-43, -9)
      ..quadraticBezierTo(-43, -18, -36, -18)
      ..lineTo(22, -15)
      ..quadraticBezierTo(47, -17, 48, -8)
      ..lineTo(48, 8)
      ..quadraticBezierTo(46, 18, 24, 16)
      ..lineTo(-36, 18)
      ..quadraticBezierTo(-43, 18, -43, 9)
      ..close();
    canvas.drawPath(
      shell,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [shine, c, c, shadow],
          stops: const [0, .27, .7, 1],
        ).createShader(shell.getBounds()),
    );
    for (final y in [-4.0, 1.0]) {
      box(-42, y, 88, 3, 1, shine);
    }
    box(-49, -20, 7, 40, 2, shadow);
    box(-49, -19, 2, 38, 1, c);
    box(-42, -12, 3, 24, 2, const Color(0xffff4739));
    box(-26, -14, 47, 28, 9, const Color(0xff0c1b2c));
    final glass = Path()
      ..moveTo(4, -12)
      ..lineTo(13, -12)
      ..quadraticBezierTo(24, 0, 13, 12)
      ..lineTo(4, 12)
      ..close();
    canvas.drawPath(glass, brush..color = const Color(0xff386080));
    box(-19, -12, 22, 24, 5, c);
    box(-16, -11, 15, 2, 1, shine);
    for (final y in [-11.0, 5.0]) {
      box(42, y, 4, 6, 1, Colors.white);
      box(25, y, 9, 4, 2, shadow);
    }
  }

  @override
  bool shouldRepaint(_TrackPainter old) =>
      position != old.position || player != old.player || accelerating != old.accelerating;
}

class _GridPainter extends CustomPainter {
  final int x, y;
  _GridPainter(this.x, this.y);
  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = const RadialGradient(
          radius: .86,
          colors: [Color(0xff162a45), Color(0xff080f20)],
        ).createShader(bounds),
    );
    final brush = Paint()..strokeWidth = 1;
    for (int i = 1; i < x; i++) {
      final dx = i * size.width / x;
      canvas.drawLine(
        Offset(dx, 0),
        Offset(dx, size.height),
        brush..color = Colors.white.withValues(alpha: i % 4 == 0 ? .1 : .034),
      );
    }
    for (int i = 1; i < y; i++) {
      final dy = i * size.height / y;
      canvas.drawLine(
        Offset(0, dy),
        Offset(size.width, dy),
        brush..color = Colors.white.withValues(alpha: i % 4 == 0 ? .1 : .034),
      );
    }
    canvas.drawRect(
      bounds,
      brush
        ..style = PaintingStyle.stroke
        ..color = const Color(0xff526d92),
    );
    brush
      ..strokeWidth = 3
      ..color = const Color(0xff92bbdb);
    for (final p in [bounds.topLeft, bounds.topRight, bounds.bottomLeft, bounds.bottomRight]) {
      canvas.drawLine(p, p + Offset(p.dx == 0 ? 16 : -16, 0), brush);
      canvas.drawLine(p, p + Offset(0, p.dy == 0 ? 16 : -16), brush);
    }
  }

  @override
  bool shouldRepaint(_GridPainter old) => old.x != x || old.y != y;
}

class _TrailsPainter extends CustomPainter {
  final LightCycles game;
  final List<List<Offset>> paths;
  final ValueNotifier<double> progress;
  _TrailsPainter(this.game, this.paths, this.progress) : super(repaint: progress);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / game.width, size.height / game.height);
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    for (int i = 0; i < game.players; i++) {
      final points = paths[i];
      final cycle = game.cycles[i];
      final head = points.length < 2 || !cycle.alive
          ? points.last
          : Offset.lerp(points[points.length - 2], points.last, progress.value)!;
      final path = Path()..moveTo(points.first.dx, points.first.dy);
      for (int j = 1; j < points.length - 1; j++) {
        path.lineTo(points[j].dx, points[j].dy);
      }
      path.lineTo(head.dx, head.dy);
      final c = arcadeColor(i);
      final opacity = cycle.alive ? 1.0 : .55;
      canvas.drawPath(
        path,
        pen
          ..strokeWidth = 1.8
          ..color = c.withValues(alpha: .14 * opacity),
      );
      canvas.drawPath(
        path,
        pen
          ..strokeWidth = .8
          ..color = c.withValues(alpha: opacity),
      );
      canvas.drawPath(
        path,
        pen
          ..strokeWidth = .16
          ..color = Colors.white.withValues(alpha: .74 * opacity),
      );
      canvas.save();
      canvas.translate(head.dx, head.dy);
      if (cycle.alive) {
        canvas.rotate((cycle.heading.index - 1) * math.pi / 2);
        final hull = Path()
          ..moveTo(1.56, 0)
          ..lineTo(.1, -.88)
          ..lineTo(-1, -.68)
          ..lineTo(-.61, 0)
          ..lineTo(-1, .68)
          ..lineTo(.1, .88)
          ..close();
        canvas.drawPath(
          hull,
          pen
            ..color = arcadeInk
            ..strokeWidth = .49,
        );
        canvas.drawPath(hull, Paint()..color = c);
        canvas.drawPath(
          hull,
          pen
            ..color = arcadeText
            ..strokeWidth = .17,
        );
        canvas.drawCircle(const Offset(.25, 0), .3, Paint()..color = Colors.white);
      } else {
        pen
          ..strokeWidth = .31
          ..color = c;
        canvas.drawLine(const Offset(-.73, -.73), const Offset(.73, .73), pen);
        canvas.drawLine(const Offset(-.73, .73), const Offset(.73, -.73), pen);
      }
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_TrailsPainter old) => true;
}
