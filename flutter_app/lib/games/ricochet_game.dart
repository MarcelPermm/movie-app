import 'dart:math' as math;
import 'package:flutter/gestures.dart' show kPrimaryButton;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../theme.dart';
import 'games_common.dart';
import 'ricochet_physics.dart';

part 'ricochet_art.dart';

class RicochetScreen extends StatefulWidget {
  const RicochetScreen({super.key});
  @override
  State<RicochetScreen> createState() => _RicochetScreenState();
}

class _RicochetScreenState extends State<RicochetScreen> with SingleTickerProviderStateMixin {
  final best = List.generate(Circuit.all.length, (i) => BestScore.get('ricochet_$i'));
  int index = 0;
  late Ricochet game;
  late final Ticker ticker;
  Duration last = Duration.zero;
  int? pointer;
  Offset anchor = Offset.zero, aim = Offset.zero;
  final trail = <Offset>[];
  List<Offset> dots = [];
  bool record = false;

  @override
  void initState() {
    super.initState();
    index = math.max(0, best.indexOf(0));
    game = Ricochet(Circuit.all[index]);
    ticker = createTicker(frame);
  }

  @override
  void dispose() {
    ticker.dispose();
    super.dispose();
  }

  void frame(Duration d) {
    final dt = (d - last).inMicroseconds / 1e6;
    last = d;
    final jumps = game.jumps;
    game.step(math.min(.15, dt));
    if (jumps != game.jumps) trail.clear();
    trail.add(game.pos);
    if (trail.length > 11) trail.removeAt(0);
    if (!game.moving) {
      ticker.stop();
      trail.clear();
      if (game.won) {
        HapticFeedback.mediumImpact();
        record = best[index] == 0 || best[index] > game.hits;
        if (record) {
          BestScore.submit('ricochet_$index', game.hits, lowerIsBetter: true);
          best[index] = game.hits;
        }
      }
    }
    setState(() {});
  }

  void clearAim() {
    pointer = null;
    aim = Offset.zero;
    dots = [];
  }

  void open(int i) => setState(() {
    ticker.stop();
    trail.clear();
    clearAim();
    index = i;
    game = Ricochet(Circuit.all[i]);
  });

  Widget stars(int n, {double size = 18}) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (int i = 0; i < 3; i++)
        Icon(
          i < n ? Icons.star_rounded : Icons.star_outline_rounded,
          size: size,
          color: i < n ? AppColors.gold : AppColors.textDim.withValues(alpha: .55),
        ),
    ],
  );

  Future<void> levels() async {
    if (pointer != null) setState(clearAim);
    final playing = ticker.isActive;
    ticker.stop();
    final total = List.generate(best.length, (i) => Circuit.all[i].stars(best[i])).fold(0, (a, b) => a + b);
    final result = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: const BoxConstraints(maxWidth: 520),
      backgroundColor: AppColors.sheet,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(child: Text('Уровни', style: AppText.display(24))),
                  Icon(Icons.star_rounded, color: AppColors.gold),
                  Text('$total / ${3 * best.length}', style: AppText.number(19)),
                ],
              ),
              const SizedBox(height: 14),
              GridView.count(
                crossAxisCount: 3,
                childAspectRatio: 1.15,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 7,
                crossAxisSpacing: 7,
                children: [
                  for (int i = 0; i < best.length; i++)
                    Material(
                      color: i == index ? AppColors.goldWash(.15) : AppColors.surfaceHigh,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15),
                        side: BorderSide(color: index == i ? AppColors.gold : Colors.transparent),
                      ),
                      child: InkWell(
                        onTap: () => Navigator.pop(ctx, i),
                        borderRadius: BorderRadius.circular(15),
                        child: Padding(
                          padding: const EdgeInsets.all(6),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Column(
                              children: [
                                Text('${i + 1}', style: AppText.number(22)),
                                Text(
                                  Circuit.all[i].name,
                                  style: TextStyle(color: AppColors.text, fontSize: 13),
                                ),
                                stars(Circuit.all[i].stars(best[i])),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'Три звезды за прохождение в пределах цели. Один лишний удар оставит две звезды.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textDim),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted) return;
    if (result != null) {
      open(result);
    } else if (playing) {
      last = Duration.zero;
      ticker.start();
    }
  }

  Widget victory() {
    final end = index == best.length - 1;
    return Center(
      child: SingleChildScrollView(
        child: Card(
          color: AppColors.sheet,
          margin: const EdgeInsets.all(12),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: .45, end: 1),
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 350),
                  curve: Curves.easeOutBack,
                  builder: (_, s, child) => Transform.scale(scale: s, child: child),
                  child: stars(game.level.stars(game.hits), size: 46),
                ),
                Text(record ? 'Личный рекорд!' : 'В цель!', style: AppText.display(23)),
                Text(
                  'Ударов ${game.hits}   ·   Лучший результат ${best[index]}',
                  style: TextStyle(color: AppColors.textDim),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: end ? levels : () => open(index + 1),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.gold,
                    foregroundColor: AppColors.onGold,
                  ),
                  icon: Icon(end ? Icons.grid_view_rounded : Icons.arrow_forward_rounded),
                  label: Text(end ? 'Все уровни' : 'Следующий уровень'),
                ),
                TextButton(onPressed: () => open(index), child: const Text('Ещё раз')),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget arena(BuildContext context, BoxConstraints box) {
    final scale = math.max(.01, math.min((box.maxWidth - 24) / 400, (box.maxHeight - 16) / 540));
    final pull = math.min(145.0, scale * 116);
    void adjust(Offset p) {
      final delta = anchor - p;
      aim = delta * (Ricochet.maxSpeed / math.max(pull, delta.distance));
      dots = game.predict(aim);
    }

    return MouseRegion(
      cursor: game.moving ? SystemMouseCursors.basic : SystemMouseCursors.grab,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (e) {
          if (pointer != null || game.moving || game.won || e.buttons != kPrimaryButton) return;
          pointer = e.pointer;
          anchor = e.localPosition;
        },
        onPointerMove: (e) {
          if (e.pointer == pointer) setState(() => adjust(e.localPosition));
        },
        onPointerCancel: (e) {
          if (e.pointer == pointer) setState(clearAim);
        },
        onPointerUp: (e) {
          if (e.pointer != pointer) return;
          adjust(e.localPosition);
          if (game.shoot(aim)) {
            last = Duration.zero;
            HapticFeedback.lightImpact();
            ticker.start();
          }
          setState(clearAim);
        },
        child: Center(
          child: SizedBox(
            key: const ValueKey('ricochet-table'),
            width: 400 * scale,
            height: 540 * scale,
            child: CustomPaint(
              foregroundPainter: _Flight(game, aim, dots, trail),
              child: RepaintBoundary(child: CustomPaint(isComplex: true, painter: _Table(game.level))),
            ),
          ),
        ),
      ),
    );
  }

  String get hint {
    if (game.won) return 'Уровень пройден';
    if (aim.distance >= 50) {
      return 'Сила ${(100 * aim.distance / Ricochet.maxSpeed).round()}%   ·   Отпусти для удара';
    }
    if (game.moving) return 'Отскоков за уровень  ${game.rebounds}';
    if (index == 1) return 'Отрази шайбу от бокового борта';
    if (game.level.gates.isNotEmpty) return 'Фиолетовые порталы сохраняют направление';
    if (game.level.rails.any((r) => r.sweep != 0)) return 'Оранжевые борта движутся во время удара';
    return 'Тяни от звезды и отпусти. Начни в любой точке';
  }

  @override
  Widget build(BuildContext context) {
    final small = MediaQuery.sizeOf(context).height < 500;
    return GameScaffold(
      title: 'Рикошет',
      onRestart: () => open(index),
      body: Stack(
        children: [
          Column(
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 630),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: levels,
                            icon: const Icon(Icons.grid_view_rounded, size: 18),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.text,
                              padding: const EdgeInsets.symmetric(horizontal: 9),
                            ),
                            label: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text('${index + 1}. ${game.level.name}'),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  'Ударов  ${game.hits}   ·   Лучшее  ${best[index] == 0 ? "—" : best[index]}',
                                  style: TextStyle(color: AppColors.text, fontWeight: FontWeight.w600),
                                ),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    stars(3, size: 15),
                                    Text(
                                      '  за ${game.level.par} ${game.level.par == 1 ? "удар" : "удара"}',
                                      style: TextStyle(color: AppColors.textDim, fontSize: 13),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(child: LayoutBuilder(builder: arena)),
              SizedBox(
                height: small ? 26 : 46,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      hint,
                      style: TextStyle(
                        color: pointer == null ? AppColors.text : AppColors.gold,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (game.won)
            Positioned.fill(
              child: ColoredBox(color: Colors.black38, child: victory()),
            ),
        ],
      ),
    );
  }
}
