part of 'diary_screen.dart';

const _tints = [
  Color(0xffffc444),
  Color(0xffae93ff),
  Color(0xff48e0c3),
  Color(0xffff7057),
  Color(0xff68b3ff),
  Color(0xff2fd0ec),
  Color(0xffbaa9cf),
  Color(0xffffa8d6),
  Color(0xfff882aa),
  Color(0xffa6dc69),
];
const _colors = [Color(0xffada0e9), Color(0xff88baf2), Color(0xff80d1c4), Color(0xffffd386), Color(0xffffa076)];

class _Glass extends StatefulWidget {
  const _Glass(this.active, this.level, this.mood, this.pick, this.onChange);
  final int active, mood;
  final int? level;
  final VoidCallback pick;
  final ValueChanged<int> onChange;
  @override
  State<_Glass> createState() => _GlassState();
}

class _GlassState extends State<_Glass> with SingleTickerProviderStateMixin {
  final _focus = FocusNode();
  late final _motion = AnimationController(vsync: this, duration: const Duration(milliseconds: 410), value: 1);
  bool _focused = false;
  int get value => widget.level ?? 0;

  @override
  void didUpdateWidget(_Glass oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((widget.level != oldWidget.level || widget.active != oldWidget.active) &&
        !MediaQuery.disableAnimationsOf(context)) {
      _motion.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    _motion.dispose();
    super.dispose();
  }

  void change(int n) {
    final next = n.clamp(0, 10);
    if (widget.level != next) widget.onChange(next);
  }

  @override
  Widget build(BuildContext context) {
    const white = Colors.white;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final emotion = _feelings[widget.active];
    final palette = _tints[widget.active];
    final theme = AppTheme.spec.id;
    final ink = switch (theme) {
      AppThemeId.paper => const Color(0xff15342f),
      AppThemeId.bento => const Color(0xff101531),
      _ => const Color(0xff231e3e),
    };
    final level = widget.level;
    final hint = level == null
        ? 'Нажми или потяни'
        : level == 0
        ? 'Отметка снята'
        : '0 снимает отметку';
    Widget step(int d, IconData i) => IconButton(
      tooltip: d < 0 ? 'Слабее' : 'Сильнее',
      style: IconButton.styleFrom(
        backgroundColor: Colors.white12,
        foregroundColor: white,
        minimumSize: const Size(48, 48),
      ),
      onPressed: value + d < 0 || value + d > 10 ? null : () => change(value + d),
      icon: Icon(i, size: 19),
    );
    return AnimatedContainer(
      duration: Duration(milliseconds: reduced ? 0 : 210),
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: const Alignment(.49, .12),
          radius: .87,
          colors: [Color.lerp(palette, ink, .5)!, Color.lerp(palette, ink, .83)!, ink],
        ),
      ),
      child: CustomPaint(
        painter: _Coaster(widget.mood, theme),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            children: [
              Expanded(
                flex: 11,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Сила чувства',
                      style: TextStyle(color: white, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 6),
                    OutlinedButton(
                      onPressed: widget.pick,
                      style: OutlinedButton.styleFrom(
                        backgroundColor: Colors.white12,
                        foregroundColor: white,
                        side: BorderSide.none,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        minimumSize: const Size(0, 48),
                        shape: const StadiumBorder(),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Flexible(child: Text(emotion)),
                          const Icon(Icons.expand_more, size: 18),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      level == null ? '— / 10' : '$value / 10',
                      textAlign: TextAlign.center,
                      style: AppText.number(26, color: white),
                    ),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 4,
                      children: [step(-1, Icons.remove), step(1, Icons.add)],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.swap_vert, size: 16, color: white),
                        Flexible(
                          child: Text(
                            hint,
                            style: const TextStyle(color: white, fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Expanded(
                flex: 10,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 188),
                    child: AspectRatio(
                      aspectRatio: 200 / 210,
                      child: LayoutBuilder(
                        builder: (context, box) {
                          void pour(Offset p) {
                            _focus.requestFocus();
                            change(((181 - 210 * p.dy / box.maxHeight) / 15.8).round());
                          }

                          return Semantics(
                            label: '$emotion · сила чувства',
                            slider: true,
                            value: level == null ? 'Не выбрано' : '$level из 10',
                            increasedValue: '${math.min(value + 1, 10)} из 10',
                            decreasedValue: '${math.max(value - 1, 0)} из 10',
                            onIncrease: value == 10 ? null : () => change(value + 1),
                            onDecrease: value == 0 ? null : () => change(value - 1),
                            child: CallbackShortcuts(
                              bindings: {
                                const SingleActivator(LogicalKeyboardKey.arrowUp): () => change(value + 1),
                                const SingleActivator(LogicalKeyboardKey.arrowDown): () => change(value - 1),
                                const SingleActivator(LogicalKeyboardKey.arrowRight): () => change(value + 1),
                                const SingleActivator(LogicalKeyboardKey.arrowLeft): () => change(value - 1),
                                const SingleActivator(LogicalKeyboardKey.home): () => change(0),
                                const SingleActivator(LogicalKeyboardKey.end): () => change(10),
                                const SingleActivator(LogicalKeyboardKey.enter): () => change(value),
                              },
                              child: Focus(
                                focusNode: _focus,
                                onFocusChange: (v) => setState(() => _focused = v),
                                child: MouseRegion(
                                  cursor: SystemMouseCursors.resizeUpDown,
                                  child: GestureDetector(
                                    key: const ValueKey('diary-glass'),
                                    behavior: HitTestBehavior.opaque,
                                    excludeFromSemantics: true,
                                    onTapUp: (d) => pour(d.localPosition),
                                    onVerticalDragStart: (d) => pour(d.localPosition),
                                    onVerticalDragUpdate: (d) => pour(d.localPosition),
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(18),
                                        border: _focused ? Border.all(color: Colors.white54) : null,
                                      ),
                                      child: RepaintBoundary(
                                        child: TweenAnimationBuilder<double>(
                                          tween: Tween(end: value.toDouble()),
                                          duration: Duration(milliseconds: reduced ? 0 : 160),
                                          curve: Curves.easeOutCubic,
                                          builder: (_, height, _) => CustomPaint(
                                            painter: _Drink(
                                              height,
                                              _tints[widget.active],
                                              reduced ? kAlwaysCompleteAnimation : _motion,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Coaster extends CustomPainter {
  const _Coaster(this.mood, this.theme);
  final int mood;
  final AppThemeId theme;

  @override
  void paint(Canvas c, Size size) {
    final right = Offset(size.width * .76, size.height * .5);
    final h = math.min(197.4, size.width * 10 / 21 * 1.05 - 10);
    final floor = right.dy + h * .37;
    final warm = mood < 0 ? const Color(0xffee9c68) : _colors[mood];
    final tint = Color.lerp(warm, const Color(0xff20192d), .62)!;
    c.save();
    c.clipRect(Rect.fromLTRB(size.width * .46, 0, size.width, size.height));
    final back = Rect.fromLTRB(size.width * .46, floor, size.width, size.height);
    c.drawRect(back, Paint()..shader = LinearGradient(colors: [tint.withValues(alpha: 0), tint]).createShader(back));
    final base = Rect.fromCenter(center: Offset(right.dx, floor + h * .028), width: h * .91, height: h * .15);
    c.drawOval(base.translate(2, 5), Paint()..color = Colors.black45);
    c.drawOval(base, Paint()..color = tint);
    final line = Paint()
      ..color = warm
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;
    c.drawOval(base, line);
    c.drawOval(base.deflate(4), line..color = Colors.white24);
    final random = math.Random(8);
    for (var i = 0; i < 16; i++) {
      final p = Offset(size.width * (.51 + random.nextDouble() * .48), random.nextDouble() * floor);
      if ((right.dx - p.dx).abs() < h * .27) continue;
      final r = 2.0 + i % 3;
      if (theme == AppThemeId.bento) {
        c.drawCircle(p, r, line);
      } else {
        c.drawLine(p.translate(0, -r), p.translate(0, r), line);
        c.drawLine(p.translate(-r, 0), p.translate(r, 0), line);
      }
    }
    c.restore();
  }

  @override
  bool shouldRepaint(_Coaster old) => old.theme != theme || old.mood != mood;
}

class _Drink extends CustomPainter {
  final double level;
  final Color tint;
  final Animation<double> motion;
  _Drink(this.level, this.tint, this.motion) : super(repaint: motion);

  @override
  void paint(Canvas c, Size size) {
    c.scale(size.width / 200, size.height / 210);
    final w = motion.value, ripple = math.sin(w * math.pi * 3) * (1 - w) * 12, y = 181 - 15.8 * level;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.7
      ..color = Colors.white70;
    final edge = Path()
      ..moveTo(30, 23)
      ..cubicTo(30, 3, 170, 3, 170, 23)
      ..lineTo(153, 182)
      ..cubicTo(151, 204, 49, 204, 47, 182)
      ..close();
    const bounds = Rect.fromLTWH(30, 8, 140, 192);
    c.drawOval(
      const Rect.fromLTRB(2, 178, 198, 210),
      Paint()
        ..shader = RadialGradient(
          colors: [tint.withValues(alpha: .65), tint.withValues(alpha: 0)],
        ).createShader(const Rect.fromLTWH(6, 100, 188, 188)),
    );
    c.drawPath(
      edge,
      Paint()
        ..shader = const LinearGradient(
          colors: [
            Colors.white54,
            Colors.white12,
            Colors.white30,
            Colors.white10,
            Colors.black12,
            Colors.white38,
            Colors.white70,
          ],
          stops: [0, .08, .24, .47, .77, .96, 1],
        ).createShader(bounds),
    );
    c.drawPath(edge, stroke);
    c.drawOval(const Rect.fromLTRB(30, 8, 170, 38), Paint()..color = Colors.white10);
    c.drawOval(const Rect.fromLTRB(30, 8, 170, 38), stroke);
    if (level > .01) {
      c.save();
      c.clipPath(
        Path()
          ..moveTo(35, 23)
          ..cubicTo(35, 6, 165, 6, 165, 23)
          ..lineTo(148, 177)
          ..cubicTo(145, 195, 55, 195, 52, 177)
          ..close(),
      );
      final line = Path()
        ..moveTo(21, y)
        ..cubicTo(67, y - 5 - ripple, 110, y + 6 + ripple, 143, y + 1 + .3 * ripple)
        ..quadraticBezierTo(164, y - 2, 179, y);
      c.save();
      c.clipPath(
        Path.from(line)
          ..lineTo(179, 205)
          ..lineTo(21, 205)
          ..close(),
      );
      final light = Color.lerp(tint, Colors.white, .4)!;
      c.drawRect(
        bounds,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomCenter,
            colors: [light, tint, Color.lerp(tint, const Color(0xffa34841), .38)!],
          ).createShader(Rect.fromLTRB(30, y, 170, 200)),
      );
      c.drawOval(const Rect.fromLTRB(52, 167, 148, 188), Paint()..color = Colors.white24);
      final fizz = Paint()
        ..color = Colors.white60
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1;
      for (var i = 0; i < 11; i++) {
        c.drawCircle(Offset(58.0 + i * 37 % 84, 181 - (i * 23 + w * 36) % 152), .8 + i % 5 * .62, fizz);
      }
      c.restore();
      final top = Path.from(line)
        ..cubicTo(145, y + 18, 52, y + 17, 21, y)
        ..close();
      c.drawPath(top, Paint()..shader = LinearGradient(colors: [Colors.white, light, tint]).createShader(bounds));
      c.drawPath(top, stroke);
      c.restore();
    }
    c.drawPath(
      Path()
        ..moveTo(42, 32)
        ..lineTo(57, 176)
        ..lineTo(68, 178)
        ..lineTo(56, 35)
        ..close(),
      Paint()..color = Colors.white24,
    );
    c.drawPath(
      Path()
        ..moveTo(50, 16)
        ..quadraticBezierTo(65, 11, 96, 11)
        ..moveTo(43, 44)
        ..lineTo(47, 78)
        ..moveTo(162, 34)
        ..lineTo(148, 166)
        ..moveTo(58, 188)
        ..quadraticBezierTo(95, 199, 131, 191),
      stroke..strokeWidth = 2.4,
    );
    for (var i = 0; i <= 10; i++) {
      final start = Offset(154 + 1.6 * i, 181 - 15.8 * i), major = i % 5 == 0;
      c.drawLine(
        start,
        start.translate(major ? 14 : 6, 0),
        stroke
          ..color = major ? Colors.white : Colors.white54
          ..strokeWidth = 2,
      );
      if (major) {
        final label = TextPainter(
          text: TextSpan(
            text: '$i',
            style: TextStyle(
              fontFamily: AppTheme.spec.bodyFont,
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final position = start.translate(-8 - label.width, -7);
        c.drawRRect(
          RRect.fromRectAndRadius((position & label.size).inflate(2), const Radius.circular(3)),
          Paint()..color = const Color(0xe81a2330),
        );
        label.paint(c, position);
        label.dispose();
      }
    }
    c.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(77, y - 7, 46, 14), const Radius.circular(7)),
      Paint()..color = const Color(0xca342841),
    );
    c.drawLine(
      Offset(88, y),
      Offset(112, y),
      stroke
        ..color = Colors.white
        ..strokeWidth = 3,
    );
  }

  @override
  bool shouldRepaint(_Drink old) => old.level != level || old.tint != tint || old.motion != motion;
}
