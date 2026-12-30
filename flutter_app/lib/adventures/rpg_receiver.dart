import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme.dart';
import 'rpg_station.dart';
import 'stage.dart';

const _jade = Color(0xff9ff5c4), _amber = Color(0xffffcd87);

class RadioReceiver extends StatelessWidget {
  const RadioReceiver(this.station, {super.key});
  final RadioStation station;
  @override
  Widget build(BuildContext context) {
    final powered = station.connected != null;
    final info = 'Эфир ${station.count} из 3';
    return Semantics(
      label: '$info. Доверие ${station.trust}. Дальность ${station.range}.',
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xff344a48), Color(0xff151e2b), Color(0xff232d35)],
          ),
          border: Border.all(color: const Color(0xff53635e)),
          borderRadius: BorderRadius.circular(AppRadius.medium),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      info,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14),
                    ),
                  ),
                  for (int i = 0; i < 3; i++)
                    Container(
                      margin: const EdgeInsets.only(left: 9),
                      width: 17,
                      height: 17,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(width: 2, color: const Color(0xff10171d)),
                        boxShadow: i < station.count
                            ? const [BoxShadow(color: Color(0x889ff5c4), blurRadius: 9)]
                            : null,
                        color: i < station.count
                            ? _jade
                            : i == station.count && powered
                            ? _amber
                            : const Color(0xff465259),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 490),
                child: AspectRatio(
                  aspectRatio: 4.5,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(end: station.count + (powered ? .5 : 0.0)),
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 540),
                    curve: Curves.easeOutCubic,
                    builder: (_, v, child) => CustomPaint(painter: _Deck(v, station.trust, station.range)),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Доверие ${station.trust}',
                      style: const TextStyle(color: _amber, fontWeight: FontWeight.w700, fontSize: 14),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      'Дальность ${station.range}',
                      textAlign: TextAlign.end,
                      style: const TextStyle(color: _jade, fontWeight: FontWeight.w700, fontSize: 14),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Deck extends CustomPainter {
  const _Deck(this.value, this.trust, this.range);
  final double value;
  final int trust, range;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 450, size.height / 100);
    const dark = Color(0xff0c141b), middle = Color(0xff314842);
    final p = Paint()..strokeCap = StrokeCap.round;
    void line(Offset a, Offset b, Color color, double width) => canvas.drawLine(
      a,
      b,
      p
        ..color = color
        ..strokeWidth = width,
    );
    void reel(double x, int n, Color color) {
      final center = Offset(x, 50);
      void disc(double r, Color c) => canvas.drawCircle(center, r, p..color = c);
      disc(47, dark);
      disc(44, Color.lerp(color, dark, .47)!);
      disc(42, middle);
      disc(30 + n * 3, dark);
      disc(24, Color.lerp(color, dark, .26)!);
      for (int i = 0; i < 5; i++) {
        canvas.drawCircle(
          center + Offset.fromDirection(i * math.pi * 2 / 5 + value * 3, 15),
          5,
          p..color = dark,
        );
      }
      disc(7, dark);
      disc(3, color);
    }

    reel(48, trust, _amber);
    reel(402, range, _jade);
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(115, 6, 220, 88), const Radius.circular(11)),
      p..color = dark,
    );
    for (int x = 125; x < 330; x += 10) {
      line(Offset(x.toDouble(), 12), Offset(x.toDouble(), 88), middle, 1);
    }
    for (int y = 20; y < 87; y += 10) {
      line(Offset(122, y.toDouble()), Offset(328, y.toDouble()), middle, 1);
    }
    Offset last = const Offset(124, 50);
    for (int i = 1; i <= 202; i++) {
      final amplitude = math.sin(i / 202 * math.pi) * math.cos(i * .055);
      final voltage = math.sin(i * .31 + value * 5) + math.sin(i * .61) * .4;
      final next = Offset(124 + i.toDouble(), 50 + amplitude * voltage * (5 + value * 6));
      line(last, next, _jade, 2.7);
      last = next;
    }
    final needle = Offset(137 + value * 58, 14);
    line(needle, needle + const Offset(0, 72), _amber, 2);
    canvas.drawCircle(needle, 4, p..color = _amber);
  }

  @override
  bool shouldRepaint(_Deck old) => value != old.value || trust != old.trust || range != old.range;
}

class TapePuzzle extends StatefulWidget {
  const TapePuzzle({super.key, required this.onAligned});
  final void Function(int, int) onAligned;
  @override
  State<TapePuzzle> createState() => _TapePuzzleState();
}

class _TapePuzzleState extends State<TapePuzzle> {
  int _word = 2, _clock = 6;
  bool _missed = false;

  Widget _marker(String title, int position, ValueChanged<int> changed) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('$title · метка $position'),
      Slider(
        value: position.toDouble(),
        min: 1,
        max: 7,
        divisions: 6,
        label: '$position',
        semanticFormatterCallback: (v) => '$title, метка ${v.round()}',
        onChanged: (v) => setState(() {
          _missed = false;
          changed(v.round());
        }),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) => StoryPanel(
    tint: Adventure.rpg.tint,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Две записи', style: AppText.display(20)),
        const SizedBox(height: 8),
        const Text('Поставь слово «сейчас» и тиканье часов на одну метку.'),
        const SizedBox(height: 12),
        _marker('«Сейчас»', _word, (i) => _word = i),
        _marker('Бой часов', _clock, (i) => _clock = i),
        if (_missed)
          Semantics(liveRegion: true, child: const Text('Голос и часы звучат вразнобой. Попробуй ещё раз.')),
        FilledButton(
          onPressed: () {
            if (_word == _clock) {
              widget.onAligned(_word, _clock);
            } else {
              setState(() => _missed = true);
            }
          },
          child: const Text('Проверить'),
        ),
        TextButton(
          onPressed: () => widget.onAligned(_clock, _clock),
          child: const Text('Совместить по звуку'),
        ),
      ],
    ),
  );
}
