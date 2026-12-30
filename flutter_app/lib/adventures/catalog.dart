import 'dart:async';
import 'package:flutter/material.dart';
import 'twin_game.dart';
import '../theme.dart';
import 'adventure.dart';
import 'art.dart';
import 'story_store.dart';

class AdventureCatalog extends StatelessWidget {
  const AdventureCatalog({super.key, required this.open});
  final ValueChanged<Adventure> open;
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: StoryStore.watch,
    builder: (context, _) => LayoutBuilder(
      builder: (context, area) {
        final pad = area.maxWidth < 510 ? 14.0 : 26.0;
        final width = (area.maxWidth - 2 * pad).clamp(0.0, 1180.0);
        final cols = width < 586
            ? 1
            : width < 932
            ? 2
            : 3;
        final gap = cols == 1 ? 15.0 : 19.0;
        final stories = Adventure.values;
        return Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: width + pad * 2),
            child: ListView(
              key: const PageStorageKey('adventureCatalog'),
              padding: EdgeInsets.fromLTRB(pad, cols == 1 ? 12 : 26, pad, 38),
              children: [
                Text('Приключения', style: AppText.display(cols == 1 ? 28 : 36, height: 1.2)),
                const SizedBox(height: 6),
                Text(
                  'Выбирай историю. От твоих решений зависит финал.',
                  style: TextStyle(color: AppColors.textDim, height: 1.4),
                ),
                SizedBox(height: cols == 1 ? 18 : 24),
                for (int row = 0; row < stories.length; row += cols) ...[
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (int col = 0; col < cols; col++) ...[
                          if (col != 0) SizedBox(width: gap),
                          Expanded(
                            child: _Card(story: stories[row + col], open: open, wide: cols == 1 && width > 405),
                          ),
                        ],
                      ],
                    ),
                  ),
                  SizedBox(height: gap),
                ],
              ],
            ),
          ),
        );
      },
    ),
  );
}

class _Card extends StatefulWidget {
  const _Card({required this.story, required this.open, required this.wide});
  final Adventure story;
  final ValueChanged<Adventure> open;
  final bool wide;
  @override
  State<_Card> createState() => _CardState();
}

class _CardState extends State<_Card> {
  bool hover = false;
  Timer? _deadline;
  @override
  void dispose() {
    _deadline?.cancel();
    super.dispose();
  }

  String? _status(Adventure kind) {
    final data = StoryStore.read(kind);
    if (kind == Adventure.twin) {
      _deadline?.cancel();
      final now = DateTime.now();
      final round = TwinGame.restore(data, now).active;
      if (data['active'] != null && round == null) return 'Время вышло';
      if (round != null) {
        _deadline = Timer(round.deadline.difference(now), () {
          if (mounted) setState(() {});
        });
      }
    }
    final value = data['status'];
    return value is String && value.isNotEmpty ? value : null;
  }

  @override
  Widget build(BuildContext context) {
    final kind = widget.story;
    final status = _status(kind);
    final duration = MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 230);
    final accent = AppColors.bg.computeLuminance() < .32 ? kind.tint : kind.accent;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.large),
      side: BorderSide(color: hover ? accent : AppColors.border, width: 1),
    );
    return Semantics(
      button: true,
      child: Material(
        shape: shape,
        clipBehavior: Clip.antiAlias,
        color: AppColors.surface,
        child: InkWell(
          key: ValueKey('adventure-${kind.name}'),
          onTap: () => widget.open(kind),
          onHover: (v) => setState(() => hover = v),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Stack(
                children: [
                  ClipRect(
                    child: AspectRatio(
                      aspectRatio: widget.wide ? 3 : 2.43,
                      child: AnimatedScale(
                        scale: hover ? 1.045 : 1.0,
                        duration: duration,
                        curve: Curves.easeOut,
                        child: AdventureArt(kind: kind),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 12,
                    left: 12,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        color: const Color(0xd4111524),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(kind.icon, color: kind.tint, size: 15),
                            const SizedBox(width: 6),
                            Text(
                              kind.genre,
                              style: const TextStyle(fontSize: 12, color: Colors.white, fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(kind.title, style: AppText.display(21, height: 1.21)),
                      const SizedBox(height: 6),
                      Text(kind.hook, style: TextStyle(color: AppColors.textDim, height: 1.44, fontSize: 14)),
                      const SizedBox(height: 12),
                      const Spacer(),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              status ?? kind.mode,
                              style: TextStyle(
                                color: status == null ? AppColors.textDim : accent,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                height: 1.34,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          DecoratedBox(
                            decoration: BoxDecoration(shape: BoxShape.circle, color: kind.tint.withValues(alpha: .16)),
                            child: Padding(
                              padding: const EdgeInsets.all(7),
                              child: Icon(
                                status == null ? Icons.arrow_forward_rounded : Icons.play_arrow_rounded,
                                size: 18,
                                color: accent,
                              ),
                            ),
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
    );
  }
}
