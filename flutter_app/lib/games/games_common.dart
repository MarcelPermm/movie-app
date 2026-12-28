import 'package:flutter/material.dart';

import '../core/local_store.dart';
import '../theme.dart';

/// Цвета игроков — одни и те же во всех играх и темах: на общем экране
/// их нужно различать мгновенно, даже краем глаза.
const playerColors = <Color>[
  Color(0xFFE5484D), // красный
  Color(0xFF3E8BFF), // синий
  Color(0xFF30A46C), // зелёный
  Color(0xFFF5B83D), // жёлтый
];

const playerNames = ['Красный', 'Синий', 'Зелёный', 'Жёлтый'];

/// Те же цвета для команд: «Ходят Синие», «Победили Красные».
const teamNames = ['Красные', 'Синие', 'Зелёные', 'Жёлтые'];

class GameScaffold extends StatelessWidget {
  final String title;
  final Widget body;
  final VoidCallback? onRestart;
  final VoidCallback? beforeRestart;
  final bool canPause, confirmRestart;
  const GameScaffold({
    super.key,
    required this.title,
    required this.body,
    this.onRestart,
    this.canPause = false,
    this.confirmRestart = true,
    this.beforeRestart,
  });

  Future<void> _restart(BuildContext context) async {
    if (!confirmRestart) {
      onRestart?.call();
      return;
    }
    beforeRestart?.call();
    final reset = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Начать заново?'),
        content: Text('Текущая партия «$title» будет сброшена. Рекорды сохранятся.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Отмена')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Начать заново')),
        ],
      ),
    );
    if (reset == true && context.mounted) onRestart?.call();
  }

  Future<void> _pause(BuildContext context) async {
    final restart = await showDialog<bool>(
      context: context,
      barrierColor: AppColors.bg,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        icon: Icon(Icons.pause_circle_outline_rounded, color: AppColors.gold, size: 36),
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FilledButton.icon(
              onPressed: () => Navigator.pop(ctx, false),
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text('Продолжить'),
            ),
            if (onRestart != null)
              TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Заново')),
          ],
        ),
      ),
    );
    if (restart == true && context.mounted) await _restart(context);
  }

  @override
  Widget build(BuildContext context) {
    final small = MediaQuery.sizeOf(context).height < 510;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        toolbarHeight: small ? 44 : 54,
        titleSpacing: 6,
        title: Text(
          title,
          style: AppText.display(small ? 18 : 20, height: 1.2),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (canPause)
            IconButton(
              tooltip: 'Пауза',
              onPressed: () => _pause(context),
              icon: const Icon(Icons.pause_rounded),
            ),
          if (onRestart != null)
            IconButton.filledTonal(
              tooltip: 'Заново',
              icon: const Icon(Icons.refresh_rounded, size: 21),
              style: IconButton.styleFrom(
                backgroundColor: AppColors.surfaceHigh,
                foregroundColor: AppColors.text,
              ),
              onPressed: () => _restart(context),
            ),
          const SizedBox(width: 10),
        ],
      ),
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0, -.45),
            radius: .96,
            colors: [
              AppColors.blue.withValues(alpha: AppTheme.spec.isDark ? 0.065 : .045),
              AppColors.bg,
            ],
          ),
        ),
        child: SafeArea(child: body),
      ),
    );
  }
}

class TurnBanner extends StatelessWidget {
  final int player;
  final String text;
  const TurnBanner({super.key, required this.player, required this.text});
  @override
  Widget build(BuildContext context) {
    final color = player >= 0 ? playerColors[player] : AppColors.textDim;
    final small = MediaQuery.sizeOf(context).height < 510;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 780),
        child: AnimatedContainer(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 180),
          margin: EdgeInsets.symmetric(horizontal: 14, vertical: small ? 1 : 5),
          padding: EdgeInsets.symmetric(horizontal: 13, vertical: small ? 5 : 9),
          decoration: BoxDecoration(
            color: color.withValues(alpha: .105),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: color.withValues(alpha: .28)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (player >= 0) ...[
                DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: color,
                    boxShadow: [BoxShadow(color: color.withValues(alpha: .3), blurRadius: 7)],
                  ),
                  child: const SizedBox.square(dimension: 9),
                ),
                const SizedBox(width: 9),
              ],
              Flexible(
                child: Text(
                  text,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppColors.text,
                    height: 1.24,
                    fontSize: small ? 13 : 15,
                    fontWeight: FontWeight.w600,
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

Future<int?> pickPlayers(
  BuildContext context, {
  required String title,
  int min = 2,
  int max = 4,
  String unit = 'игрока',
  bool againstBot = false,
  String? description,
}) {
  final teams = unit == 'команды';
  return showModalBottomSheet<int>(
    context: context,
    backgroundColor: AppColors.sheet,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 510),
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 26),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(title, style: AppText.display(25, height: 1.2)),
            if (description != null) ...[
              const SizedBox(height: 7),
              Text(description, style: TextStyle(height: 1.35, color: AppColors.textDim)),
            ],
            const SizedBox(height: 20),
            Text(
              againstBot
                  ? 'С кем сыграть?'
                  : teams
                  ? 'Сколько команд?'
                  : 'Сколько играет?',
              style: TextStyle(color: AppColors.text, fontWeight: FontWeight.w600, fontSize: 15),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                for (int n = min; n <= max; n++) ...[
                  if (n != min) const SizedBox(width: 8),
                  Expanded(
                    child: Material(
                      borderRadius: BorderRadius.circular(16),
                      color: AppColors.goldWash(.11),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () => Navigator.pop(ctx, n),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 4),
                          child: Column(
                            children: [
                              if (againstBot)
                                Icon(
                                  n == 1 ? Icons.smart_toy_outlined : Icons.people_outline_rounded,
                                  color: AppColors.gold,
                                  size: 29,
                                )
                              else
                                Text('$n', style: AppText.number(28, color: AppColors.gold)),
                              const SizedBox(height: 6),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  againstBot
                                      ? (n == 1 ? 'С ботом' : 'Вдвоём')
                                      : n == 1
                                      ? 'игрок'
                                      : unit,
                                  style: TextStyle(
                                    color: AppColors.text,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

class ScoreRow extends StatelessWidget {
  final List<int> scores;
  final int active;
  final List<String>? names;
  const ScoreRow({super.key, required this.scores, this.active = -1, this.names});
  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).height < 510;
    final time = MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 190);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: LayoutBuilder(
          builder: (context, box) {
            final sideBySide = box.maxWidth > scores.length * 157 || compact;
            Widget entry(int i) {
              final col = playerColors[i];
              final name = Text(
                names?[i] ?? playerNames[i],
                maxLines: 1,
                style: TextStyle(
                  color: i == active ? AppColors.text : AppColors.textDim,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              );
              final points = AnimatedSwitcher(
                duration: time,
                transitionBuilder: (child, animation) => ScaleTransition(
                  scale: Tween(begin: .84, end: 1.0).animate(animation),
                  child: FadeTransition(opacity: animation, child: child),
                ),
                child: Text('${scores[i]}', key: ValueKey(scores[i]), style: AppText.number(21)),
              );
              return Expanded(
                child: AnimatedContainer(
                  duration: time,
                  padding: EdgeInsets.symmetric(vertical: compact ? 4 : 7, horizontal: 5),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(
                    color: col.withValues(alpha: i == active ? 0.18 : .065),
                    borderRadius: BorderRadius.circular(13),
                    border: Border.all(color: col.withValues(alpha: i == active ? 0.76 : .17)),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: sideBySide
                        ? Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.circle, size: 9, color: col),
                              const SizedBox(width: 8),
                              name,
                              const SizedBox(width: 14),
                              points,
                            ],
                          )
                        : Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.circle, size: 7, color: col),
                                  const SizedBox(width: 4),
                                  name,
                                ],
                              ),
                              const SizedBox(height: 2),
                              points,
                            ],
                          ),
                  ),
                ),
              );
            }

            return Padding(
              padding: EdgeInsets.symmetric(horizontal: 10, vertical: compact ? 1 : 4),
              child: Row(children: [for (int i = 0; i < scores.length; i++) entry(i)]),
            );
          },
        ),
      ),
    );
  }
}

Future<void> showResult(
  BuildContext context, {
  required String title,
  String? subtitle,
  Color? color,
  required VoidCallback onAgain,
}) {
  final accent = color ?? AppColors.gold;
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => Dialog(
      backgroundColor: AppColors.sheet,
      insetPadding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 410),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 390),
                curve: Curves.easeOutBack,
                builder: (_, t, child) => Transform.scale(scale: t, child: child),
                child: Container(
                  width: 76,
                  height: 76,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: accent.withValues(alpha: .14),
                    border: Border.all(color: accent.withValues(alpha: .4)),
                  ),
                  child: Icon(Icons.emoji_events_rounded, color: accent, size: 42),
                ),
              ),
              const SizedBox(height: 18),
              Text(title, style: AppText.display(25, height: 1.16), textAlign: TextAlign.center),
              if (subtitle != null) ...[
                const SizedBox(height: 9),
                Text(
                  subtitle,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textDim, height: 1.4, fontSize: 15),
                ),
              ],
              const SizedBox(height: 22),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    onAgain();
                  },
                  icon: const Icon(Icons.replay_rounded, size: 19),
                  label: const Text('Ещё раз'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.gold,
                    foregroundColor: AppColors.onGold,
                  ),
                ),
              ),
              TextButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  Navigator.maybePop(context);
                },
                child: const Text('К играм'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Лучший результат одиночной игры — хранится на телефоне.
///
/// Хранилище может быть недоступно (в тестах его не поднимают) — тогда
/// рекорд просто не запоминается, игра от этого не ломается.
class BestScore {
  static const _key = 'games::best';

  static int completed(String prefix, int levels) {
    try {
      final records = LocalStore.readMap(_key);
      if (records == null) return 0;
      return Iterable.generate(levels).where((i) => (records['$prefix$i'] as num? ?? 0) > 0).length;
    } on StateError {
      return 0;
    }
  }

  static int get(String game) {
    try {
      return (LocalStore.readMap(_key)?[game] as num?)?.toInt() ?? 0;
    } catch (_) {
      return 0;
    }
  }

  /// Записать, если это рекорд. Возвращает true, если побит.
  /// [lowerIsBetter] — для игр на время (сапёр, судоку).
  static bool submit(String game, int value, {bool lowerIsBetter = false}) {
    final best = get(game);
    final better = best == 0 || (lowerIsBetter ? value < best : value > best);
    if (!better) return false;
    try {
      final all = {...?LocalStore.readMap(_key), game: value};
      LocalStore.writeMap(_key, all);
    } catch (_) {
      // Без хранилища рекорд живёт до закрытия экрана.
    }
    return true;
  }
}

/// Keep the contact across ticker-driven widget rebuilds.
class SwipeArea extends StatefulWidget {
  final Widget child;
  final void Function(AxisDirection) onSwipe;
  const SwipeArea({super.key, required this.child, required this.onSwipe});
  @override
  State<SwipeArea> createState() => _SwipeAreaState();
}

class _SwipeAreaState extends State<SwipeArea> {
  int? pointer;
  Offset? start;
  void _end(PointerEvent e) {
    if (e.pointer == pointer) {
      pointer = null;
      start = null;
    }
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.opaque,
    onPointerDown: (e) {
      if (pointer != null) return;
      pointer = e.pointer;
      start = e.position;
    },
    onPointerUp: _end,
    onPointerCancel: _end,
    onPointerMove: (e) {
      final s = start;
      if (s == null || e.pointer != pointer) return;
      final d = e.position - s;
      if (d.distanceSquared < 400) return;
      start = null;
      widget.onSwipe(
        d.dx.abs() > d.dy.abs()
            ? (d.dx > 0 ? AxisDirection.right : AxisDirection.left)
            : (d.dy > 0 ? AxisDirection.down : AxisDirection.up),
      );
    },
    child: widget.child,
  );
}

String formatSeconds(int s) => '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
