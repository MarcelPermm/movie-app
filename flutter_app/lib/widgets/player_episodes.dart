import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_client.dart';
import '../data/discover_repository.dart';
import '../data/series_repository.dart';
import '../models/movie_details.dart';
import '../theme.dart';
import 'net_image.dart';

/// Выбор сезона меняет только список. Видео переключается по нажатию на серию.
class PlayerEpisodes extends StatefulWidget {
  final int showId;
  final int season;
  final int episode;
  final void Function(int season, int episode) onPlay;
  final VoidCallback onClose;
  final VoidCallback? onWatched;

  const PlayerEpisodes({
    super.key,
    required this.showId,
    required this.season,
    required this.episode,
    required this.onPlay,
    required this.onClose,
    this.onWatched,
  });

  @override
  State<PlayerEpisodes> createState() => _PlayerEpisodesState();
}

class _PlayerEpisodesState extends State<PlayerEpisodes> {
  late int _season = widget.season;
  final _scroll = ScrollController();
  final _loaded = <int, List<Episode>>{};
  final _pending = <int, Future<List<Episode>>>{};
  List<SeasonInfo> _seasons = [];
  late Future<List<Episode>> _episodes;

  @override
  void initState() {
    super.initState();
    final repo = context.read<DiscoverRepository>();
    _seasons = repo.cachedDetails(widget.showId, 'tv')?.realSeasons ?? [];
    _loadDetails(repo);
    _episodes = _episodesOf(_season);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _loadDetails(DiscoverRepository repo) async {
    try {
      final details = await repo.details(widget.showId, 'tv');
      if (mounted) setState(() => _seasons = details.realSeasons);
    } on ApiException {
      // Список серий текущего сезона можно получить и без карточки.
    }
  }

  Future<List<Episode>> _episodesOf(int season) {
    final cached = _loaded[season];
    if (cached != null) return Future.value(cached);
    return _pending[season] ??= _fetch(season).whenComplete(() {
      _pending.remove(season);
    });
  }

  Future<List<Episode>> _fetch(int season) async {
    final rows = await context.read<DiscoverRepository>().episodes(widget.showId, season);
    final episodes = rows.where((e) => e.episodeNumber > 0).toList()
      ..sort((a, b) => a.episodeNumber.compareTo(b.episodeNumber));
    if (episodes.isNotEmpty) _loaded[season] = episodes;
    if (mounted && season == _season) _reveal();
    return episodes;
  }

  void _selectSeason(int season) {
    setState(() {
      _season = season;
      _episodes = _episodesOf(season);
    });
    _reveal();
  }

  @override
  void didUpdateWidget(PlayerEpisodes oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.season != oldWidget.season || widget.episode != oldWidget.episode) {
      if (widget.season != _season) {
        _selectSeason(widget.season);
      } else {
        _reveal();
      }
    }
  }

  double get _rowHeight => math.max(82, MediaQuery.textScalerOf(context).scale(56));

  void _reveal() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final index = _season == widget.season
          ? _loaded[_season]?.indexWhere((e) => e.episodeNumber == widget.episode) ?? 0
          : 0;
      final top = math.max(0, index - 1) * _rowHeight;
      _scroll.jumpTo(math.min(top, _scroll.position.maxScrollExtent));
    });
  }

  (int, int)? _next(int season, int episode) {
    final rows = _loaded[season];
    if (rows == null) return null;
    for (final row in rows) {
      if (row.episodeNumber > episode) return (season, row.episodeNumber);
    }
    final later = _seasons.map((s) => s.seasonNumber).where((n) => n > season);
    return later.isEmpty ? null : (later.reduce(math.min), 1);
  }

  void _toggle(SeriesRepository repo, int number, bool seen) {
    final id = widget.showId;
    repo.setWatched(id, _season, [number], !seen);
    if (!seen && widget.season == _season && widget.episode == number) widget.onWatched?.call();
    final last = repo.progressOf(id);
    if (seen || last?.season != _season || last?.episode != number) return;
    final next = _next(_season, number);
    if (next != null) repo.advance(id, season: next.$1, episode: next.$2);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Episode>>(future: _episodes, builder: _panel);

  Widget _panel(BuildContext context, AsyncSnapshot<List<Episode>> result) {
    final repo = context.watch<SeriesRepository>();
    final accent = Theme.of(context).colorScheme.primary;
    final seasons = {widget.season, _season, ..._seasons.map((s) => s.seasonNumber)}.toList()..sort();
    final rows = result.connectionState == ConnectionState.done
        ? result.data ?? const <Episode>[]
        : const <Episode>[];
    final count = rows.where((e) => repo.isSeen(widget.showId, _season, e.episodeNumber)).length;
    final next = _next(widget.season, widget.episode);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: PopupMenuButton<int>(
                  tooltip: 'Выбрать сезон',
                  initialValue: _season,
                  onSelected: _selectSeason,
                  itemBuilder: (_) => [
                    for (final n in seasons) PopupMenuItem(value: n, child: Text('Сезон $n')),
                  ],
                  child: SizedBox(
                    height: 48,
                    child: Row(
                      children: [
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'Сезон $_season',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.display(21, height: 1.2),
                          ),
                        ),
                        if (seasons.length > 1) const Icon(Icons.keyboard_arrow_down_rounded, size: 20),
                      ],
                    ),
                  ),
                ),
              ),
              if (_season != widget.season)
                TextButton.icon(
                  onPressed: () => _selectSeason(widget.season),
                  icon: const Icon(Icons.equalizer_rounded, size: 18),
                  label: Text('S${widget.season} · E${widget.episode}'),
                )
              else if (next != null && MediaQuery.textScalerOf(context).scale(13) > 15)
                IconButton(
                  tooltip: 'Следующая серия',
                  onPressed: () => widget.onPlay(next.$1, next.$2),
                  icon: const Icon(Icons.skip_next_rounded),
                )
              else if (next != null)
                TextButton.icon(
                  onPressed: () => widget.onPlay(next.$1, next.$2),
                  iconAlignment: IconAlignment.end,
                  label: Text(
                    next.$1 == widget.season ? 'Следующая' : 'Сезон ${next.$1}',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  icon: const Icon(Icons.skip_next_rounded, size: 21),
                ),
              IconButton(
                tooltip: 'Закрыть список серий',
                onPressed: widget.onClose,
                icon: const Icon(Icons.close_rounded, size: 20),
              ),
            ],
          ),
          if (rows.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 0, 6, 10),
              child: Row(
                children: [
                  Expanded(
                    child: LinearProgressIndicator(
                      value: count / rows.length,
                      color: accent,
                      backgroundColor: AppColors.border,
                      minHeight: 3,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Flexible(
                    flex: 2,
                    child: Text(
                      '$count из ${rows.length} просмотрено',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: AppColors.textDim),
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: Builder(
              builder: (context) {
                if (result.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator(strokeWidth: 2));
                }
                if (rows.isEmpty) {
                  return Center(
                    child: SingleChildScrollView(
                      child: Column(
                        children: [
                          Text(result.hasError ? 'Не удалось загрузить серии' : 'Серии пока недоступны'),
                          TextButton.icon(
                            onPressed: () {
                              _loadDetails(context.read<DiscoverRepository>());
                              _selectSeason(_season);
                            },
                            icon: const Icon(Icons.refresh_rounded),
                            label: const Text('Повторить'),
                          ),
                        ],
                      ),
                    ),
                  );
                }
                return ListView.builder(
                  controller: _scroll,
                  itemExtent: _rowHeight,
                  itemCount: rows.length,
                  itemBuilder: (_, i) {
                    final episode = rows[i];
                    final n = episode.episodeNumber;
                    final seen = repo.isSeen(widget.showId, _season, n);
                    final current = widget.season == _season && widget.episode == n;
                    return _EpisodeRow(
                      episode: episode,
                      current: current,
                      watched: seen,
                      onToggle: () => _toggle(repo, n, seen),
                      onPlay: () => widget.onPlay(_season, n),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _EpisodeRow extends StatelessWidget {
  final Episode episode;
  final bool current;
  final bool watched;
  final VoidCallback onToggle;
  final VoidCallback onPlay;

  const _EpisodeRow({
    required this.episode,
    required this.current,
    required this.watched,
    required this.onToggle,
    required this.onPlay,
  });

  static final _placeholder = RegExp(r'^(Эпизод|Серия|Episode)\s*\d+$', caseSensitive: false);

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final still = episode.stillUrl;
    final name = episode.name.trim();
    final title = name.isEmpty || _placeholder.hasMatch(name) ? 'Серия ${episode.episodeNumber}' : name;
    final label = [
      if (current) 'Сейчас',
      if (!title.startsWith('Серия ')) 'Серия ${episode.episodeNumber}',
      if ((episode.runtime ?? 0) > 0) '${episode.runtime} мин',
    ].join(' · ');
    final fallback = Center(
      child: Text(
        episode.episodeNumber.toString().padLeft(2, '0'),
        style: AppText.number(23, color: AppColors.textDim),
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Material(
        color: current ? accent.withValues(alpha: .12) : Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.small),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPlay,
          child: Row(
            children: [
              const SizedBox(width: 9),
              ClipRRect(
                borderRadius: BorderRadius.circular(math.min(AppRadius.small, 9)),
                child: SizedBox(
                  width: 90,
                  height: 54,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ColoredBox(color: AppColors.surfaceHigh),
                      if (still != null)
                        NetImage(imageUrl: still, aspect: 16 / 9, errorWidget: (_, _, _) => fallback)
                      else if (!current)
                        fallback,
                      if (current)
                        ColoredBox(
                          color: Colors.black45,
                          child: Icon(
                            Icons.equalizer_rounded,
                            color: AppTheme.spec.isDark ? accent : Colors.white,
                            size: 27,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: current ? accent : AppColors.text,
                        fontSize: 14,
                        height: 1.22,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (label.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: AppColors.textDim, fontSize: 12),
                      ),
                    ],
                  ],
                ),
              ),
              IconButton(
                tooltip: watched ? 'Снять отметку' : 'Отметить просмотренной',
                onPressed: onToggle,
                icon: Icon(
                  watched ? Icons.check_circle_rounded : Icons.check_circle_outline_rounded,
                  size: 21,
                  color: watched ? accent : AppColors.textDim,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
