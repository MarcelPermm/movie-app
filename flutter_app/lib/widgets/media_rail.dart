import 'package:flutter/material.dart';

import '../models/movie.dart';
import '../theme.dart';
import 'app_scroll.dart';
import 'poster_card.dart';

/// Filmstrip shared by all three editions of the cinema hub.
class MediaRail extends StatefulWidget {
  final String title;
  final String? eyebrow;
  final List<Movie> movies;
  final ValueChanged<Movie> onOpen;
  final ValueChanged<Movie>? onQuickAdd;
  final VoidCallback? onShowAll;
  final bool Function(Movie) isSaved;
  final bool Function(Movie) isSeen;
  final bool ranked;

  const MediaRail({
    super.key,
    required this.title,
    required this.movies,
    required this.onOpen,
    required this.isSaved,
    required this.isSeen,
    this.eyebrow,
    this.onQuickAdd,
    this.onShowAll,
    this.ranked = false,
  });

  @override
  State<MediaRail> createState() => _MediaRailState();
}

class _MediaRailState extends State<MediaRail> {
  final _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _page(int direction, double step) {
    if (!_controller.hasClients) return;
    final p = _controller.position;
    final shift = (p.viewportDimension / step).floor().clamp(1, widget.movies.length) * step;
    final destination = (p.pixels + direction * shift).clamp(p.minScrollExtent, p.maxScrollExtent);
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.jumpTo(destination);
    } else {
      _controller.animateTo(
        destination,
        duration: const Duration(milliseconds: 360),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.movies.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 720;
        final edge = wide ? 26.0 : 14.0;
        final gap = wide ? 14.0 : 9.0;
        final width = wide
            ? ((box.maxWidth - edge * 2 + gap) / ((box.maxWidth - edge * 2 + gap) / 190).round()) - gap
            : (box.maxWidth / 2.75).clamp(118.0, 162.0);
        final scale = MediaQuery.textScalerOf(context).scale(13.5) / 13.5;
        return Padding(
          padding: const EdgeInsets.only(bottom: 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(edge, 0, edge, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        onTap: widget.onShowAll,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(widget.title, style: AppText.display(wide ? 26 : 21, height: 1.25)),
                            if (widget.eyebrow != null) ...[
                              const SizedBox(height: 3),
                              Text(
                                widget.eyebrow!,
                                style: TextStyle(color: AppColors.textDim, fontSize: 12.5),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    if (widget.onShowAll != null)
                      TextButton(onPressed: widget.onShowAll, child: const Text('Все')),
                    if (wide && (width + gap) * widget.movies.length > box.maxWidth - edge * 2 + gap + 1) ...[
                      IconButton.outlined(
                        onPressed: () => _page(-1, width + gap),
                        tooltip: 'Назад по подборке',
                        icon: const Icon(Icons.chevron_left),
                      ),
                      const SizedBox(width: 6),
                      IconButton.outlined(
                        onPressed: () => _page(1, width + gap),
                        tooltip: 'Дальше по подборке',
                        icon: const Icon(Icons.chevron_right),
                      ),
                    ],
                  ],
                ),
              ),
              SizedBox(
                height: width * 1.5 + 20 + 36 * scale,
                child: HorizontalWheelScroll(
                  controller: _controller,
                  child: ListView.separated(
                    controller: _controller,
                    scrollDirection: Axis.horizontal,
                    padding: EdgeInsets.symmetric(horizontal: edge),
                    itemCount: widget.movies.length,
                    separatorBuilder: (_, _) => SizedBox(width: gap),
                    itemBuilder: (_, i) {
                      final movie = widget.movies[i];
                      return SizedBox(
                        width: width,
                        child: PosterCard(
                          title: movie.title,
                          imageUrl: movie.posterUrl,
                          score: movie.voteAverage,
                          subtitle: [
                            if (movie.releaseYear != null) '${movie.releaseYear}',
                            if (movie.genres.isNotEmpty)
                              movie.genres.first
                            else if (movie.isTv)
                              'Сериал'
                            else
                              'Фильм',
                          ].join('  ·  '),
                          fallbackEmoji: movie.isTv ? '📺' : '🎬',
                          rank: widget.ranked ? i + 1 : null,
                          seen: widget.isSeen(movie),
                          bookmarked: widget.isSaved(movie),
                          onBookmark: widget.onQuickAdd == null ? null : () => widget.onQuickAdd!(movie),
                          onTap: () => widget.onOpen(movie),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
