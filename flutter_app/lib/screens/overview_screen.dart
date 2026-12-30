import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/discover_repository.dart';
import '../data/movie_repository.dart';
import '../models/movie.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/media_rail.dart';
import '../widgets/net_image.dart';
import 'collection_screen.dart';
import 'movie_detail_screen.dart';
import 'search_screen.dart';

/// Главная: большая карусель сверху и блоки подборок под ней.
///
/// Все блоки, кроме «Для тебя», собираются из уже загруженных списков —
/// новых запросов к серверу главная не делает.
class OverviewScreen extends StatefulWidget {
  final Widget? intro;
  final VoidCallback? onActors;
  final VoidCallback? onAlgorithm;
  const OverviewScreen({super.key, this.intro, this.onActors, this.onAlgorithm});

  @override
  State<OverviewScreen> createState() => _OverviewScreenState();
}

class _OverviewScreenState extends State<OverviewScreen> {
  final _heroController = PageController();
  Timer? _heroTimer;
  int _heroIndex = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<DiscoverRepository>().load();
      if (widget.intro == null) context.read<MovieRepository>().load();
    });
    _heroTimer = Timer.periodic(const Duration(seconds: 9), (_) => _advanceHero());
  }

  @override
  void dispose() {
    _heroTimer?.cancel();
    _heroController.dispose();
    super.dispose();
  }

  void _advanceHero() {
    if (!TickerMode.valuesOf(context).enabled ||
        MediaQuery.disableAnimationsOf(context) ||
        ModalRoute.of(context)?.isCurrent == false) {
      return;
    }
    final slides = _slides(context.read<DiscoverRepository>(), context.read<MovieRepository>());
    if (slides.length < 2 || !_heroController.hasClients) return;
    _heroController.animateToPage(
      (_heroIndex + 1) % slides.length,
      duration: const Duration(milliseconds: 700),
      curve: Curves.easeInOutCubic,
    );
  }

  void _open(Movie movie, {bool watch = false}) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => MovieDetailScreen(movie: movie, playImmediately: watch),
      ),
    );
  }

  bool _isSaved(Movie movie) {
    final repo = context.read<MovieRepository>();
    return repo.mediaType == movie.mediaType ? repo.isInWatchlist(movie.id) : movie.isWatchlist;
  }

  void _quickAdd(Movie movie) {
    final repo = context.read<MovieRepository>();
    final saved = _isSaved(movie);
    if (saved) {
      repo.removeFromWatchlist(movie.id, mediaType: movie.mediaType);
    } else {
      repo.addToWatchlist(movie);
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            saved ? '«${movie.title}» убрано из списка' : '«${movie.title}» — в список к просмотру',
          ),
          duration: const Duration(seconds: 2),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final repo = context.watch<DiscoverRepository>();
    final movies = context.watch<MovieRepository>();

    return Column(
      children: [
        if (widget.intro == null)
          SectionHeader(
            title: 'Обзор',
            actions: [
              IconButton(
                tooltip: 'Поиск',
                icon: Icon(Icons.search, color: AppColors.textDim),
                onPressed: _openSearch,
              ),
            ],
          ),
        Expanded(
          child: RefreshIndicator(
            color: AppColors.gold,
            backgroundColor: AppColors.sheet,
            onRefresh: () => context.read<DiscoverRepository>().refresh(),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 40),
              children: _buildRails(repo, movies),
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _buildRails(DiscoverRepository repo, MovieRepository movies) {
    final slides = _slides(repo, movies);
    final rails = <Widget>[];
    final tv = widget.intro != null && movies.mediaType == 'tv';
    final popular = tv ? repo.popularTv : repo.popularMovies;
    final pool = _unique(
      [
        ...repo.popularMovies,
        ...repo.popularTv,
        ...repo.recommendations,
        ...repo.recommendationsTv,
      ].where((m) => widget.intro == null || m.mediaType == movies.mediaType).toList(),
    );
    final recent =
        pool
            .where(
              (m) =>
                  m.releaseYear != null &&
                  m.releaseYear! >= DateTime.now().year - 1 &&
                  m.releaseYear! <= DateTime.now().year,
            )
            .toList()
          ..sort((a, b) => b.releaseYear!.compareTo(a.releaseYear!));
    final acclaimed = pool.where((m) => m.voteAverage >= 7.5).toList()
      ..sort((a, b) => b.voteAverage.compareTo(a.voteAverage));
    final gems = acclaimed.where((m) => m.voteCount >= 25 && m.voteCount < 1500).toList();

    void add(String title, String eyebrow, List<Movie> items, {bool forYou = false, bool ranked = false}) {
      if (items.isEmpty || (widget.intro != null && items.first.mediaType != movies.mediaType)) return;
      rails.add(
        MediaRail(
          key: ValueKey('${movies.mediaType}-$title'),
          title: title,
          eyebrow: eyebrow,
          movies: items,
          ranked: ranked,
          isSaved: _isSaved,
          isSeen: (m) => m.mediaType == movies.mediaType ? movies.isWatched(m.id) : m.isWatched,
          onOpen: _open,
          onQuickAdd: _quickAdd,
          onShowAll: () => _openCollection(title, eyebrow, items, forYou: forYou),
        ),
      );
    }

    if (slides.isNotEmpty) rails.add(_buildHero(slides));
    if (widget.intro != null) {
      rails.add(Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: widget.intro));
    }
    final chips = <(String, IconData, VoidCallback)>[
      if (popular.isNotEmpty)
        (
          'Популярное',
          Icons.local_fire_department_outlined,
          () => _openCollection('Популярное', 'На этой неделе', popular),
        ),
      if (widget.onAlgorithm != null) ('Алгоритм', Icons.tune_rounded, widget.onAlgorithm!),
      if (recent.isNotEmpty)
        (
          'Новинки',
          Icons.new_releases_outlined,
          () => _openCollection('Новинки', 'За этот и прошлый год', recent),
        ),
      if (pool.isNotEmpty)
        ('Жанры', Icons.category_outlined, () => _openCollection('По жанрам', 'Выбери жанр', pool)),
      if (gems.isNotEmpty)
        (
          'Жемчужины',
          Icons.diamond_outlined,
          () => _openCollection('Скрытые жемчужины', 'От 25 до 1 499 оценок', gems),
        ),
      if (widget.onActors != null) ('Актёры', Icons.people_outline_rounded, widget.onActors!),
      if (acclaimed.isNotEmpty)
        (
          'Рейтинг 7,5+',
          Icons.star_outline_rounded,
          () => _openCollection('Высоко оценённое', 'Рейтинг 7,5 и выше', acclaimed),
        ),
      if (pool.isNotEmpty)
        (
          'Каталог',
          Icons.grid_view_rounded,
          () => _openCollection('Каталог', 'Популярное и рекомендации', pool),
        ),
    ];
    rails.add(
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 18),
        child: Row(
          children: [
            for (final chip in chips)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ActionChip(
                  avatar: Icon(chip.$2, size: 17, color: AppColors.gold),
                  label: Text(chip.$1),
                  onPressed: chip.$3,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.pill)),
                  backgroundColor: AppColors.surface,
                  side: BorderSide(color: AppColors.border),
                ),
              ),
          ],
        ),
      ),
    );
    if (repo.isEmpty ||
        (widget.intro != null &&
            slides.isEmpty &&
            (movies.mediaType == 'tv' ? repo.recommendationsTv : repo.recommendations).isEmpty)) {
      rails.add(
        Padding(
          padding: const EdgeInsets.all(24),
          child: Center(
            child: repo.syncing
                ? CircularProgressIndicator(color: AppColors.gold)
                : TextButton.icon(
                    onPressed: repo.refresh,
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Обновить подборки'),
                  ),
          ),
        ),
      );
    }
    add('Популярные фильмы', 'На этой неделе', repo.popularMovies, ranked: true);
    add('Популярные сериалы', 'На этой неделе', repo.popularTv, ranked: true);
    add('Фильмы для тебя', 'По просмотренным фильмам', repo.recommendations, forYou: true);
    add('Сериалы для тебя', 'По просмотренным сериалам', repo.recommendationsTv, forYou: true);
    add('Из твоего списка', 'К просмотру', movies.watchlist);
    add('Новинки', 'За этот и прошлый год', recent);
    add('Скрытые жемчужины', 'Рейтинг от 7,5 и меньше 1 500 оценок', gems);
    for (final genre in _topGenres(pool, 3)) {
      final byGenre = pool.where((m) => m.genres.contains(genre)).toList();
      if (byGenre.length >= 4) add(genre, 'По жанрам', byGenre);
    }
    add('Высоко оценённое', 'Рейтинг 7,5 и выше', acclaimed);

    return rails;
  }

  void _openCollection(String title, String subtitle, List<Movie> items, {bool forYou = false}) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CollectionScreen(
          title: title,
          subtitle: subtitle,
          movies: items,
          relevanceLabel: forYou ? 'По вкусу' : 'По подборке',
        ),
      ),
    );
  }

  /// Самые частые жанры в наборе.
  List<String> _topGenres(List<Movie> pool, int limit) {
    final counts = <String, int>{};
    for (final movie in pool) {
      for (final genre in movie.genres) {
        if (genre.isEmpty) continue;
        counts[genre] = (counts[genre] ?? 0) + 1;
      }
    }
    final sorted = counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return sorted.take(limit).map((e) => e.key).toList();
  }

  /// Один и тот же фильм попадает и в популярное, и в рекомендации —
  /// в общем блоке он не должен появляться дважды.
  List<Movie> _unique(List<Movie> items) {
    final seen = <String>{};
    final result = <Movie>[];
    for (final movie in items) {
      if (seen.add('${movie.mediaType}:${movie.id}')) result.add(movie);
    }
    return result;
  }

  void _openSearch() {
    final movies = context.read<MovieRepository>();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SearchScreen(
          hint: 'Название фильма или сериала',
          onSearch: (query) async {
            final found = await movies.search(query);
            return found
                .map(
                  (m) => SearchResult(
                    title: m.title,
                    subtitle: m.isTv
                        ? ['Сериал', if (m.shortMeta.isNotEmpty) m.shortMeta].join('  ·  ')
                        : m.shortMeta,
                    imageUrl: m.posterUrl,
                    payload: m,
                  ),
                )
                .toList();
          },
          onPick: (searchContext, result) => Navigator.of(
            searchContext,
          ).push(MaterialPageRoute(builder: (_) => MovieDetailScreen(movie: result.payload as Movie))),
        ),
      ),
    );
  }

  // ─── Карусель ───────────────────────────────────────────────────────

  List<Movie> _slides(DiscoverRepository repo, MovieRepository movies) =>
      widget.intro != null && movies.mediaType == 'tv' ? repo.popularTv.take(5).toList() : repo.heroSlides;
  void _goTo(int index) {
    if (!_heroController.hasClients) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _heroController.jumpToPage(index);
    } else {
      _heroController.animateToPage(
        index,
        duration: const Duration(milliseconds: 430),
        curve: Curves.easeOutCubic,
      );
    }
  }

  Widget _buildHero(List<Movie> slides) {
    final current = _heroIndex.clamp(0, slides.length - 1);
    final pulse = AppTheme.spec.id == AppThemeId.bento;
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 760;
        final strip = box.maxWidth >= 940;
        final edge = wide ? 26.0 : 14.0;
        final height =
            (wide ? 398.0 : 358.0) + (MediaQuery.textScalerOf(context).scale(120) - 120).clamp(0.0, 160.0);
        Widget arrow(int delta) => IconButton(
          onPressed: () => _goTo((current + delta) % slides.length),
          tooltip: delta > 0 ? 'Следующий кадр' : 'Предыдущий кадр',
          icon: Icon(delta > 0 ? Icons.chevron_right : Icons.chevron_left, color: Colors.white, size: 21),
          constraints: const BoxConstraints.tightFor(width: 40, height: 40),
          padding: EdgeInsets.zero,
        );
        return Padding(
          padding: EdgeInsets.fromLTRB(edge, wide ? 20 : 12, edge, 12),
          child: SizedBox(
            height: height,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.large),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  PageView.builder(
                    controller: _heroController,
                    itemCount: slides.length,
                    onPageChanged: (i) => setState(() => _heroIndex = i),
                    itemBuilder: (context, i) => MediaSpotlight(
                      movie: slides[i],
                      saved: _isSaved(slides[i]),
                      onOpen: () => _open(slides[i]),
                      onPlay: () => _open(slides[i], watch: true),
                      onBookmark: () => _quickAdd(slides[i]),
                    ),
                  ),
                  if (slides.length > 1)
                    Positioned(
                      top: wide ? 20 : 10,
                      right: wide ? 20 : 10,
                      child: Material(
                        color: const Color(0xab090d14),
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            arrow(-1),
                            Text(
                              pulse
                                  ? '${(current + 1).toString().padLeft(2, "0")} / ${slides.length.toString().padLeft(2, "0")}'
                                  : '${current + 1} / ${slides.length}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            arrow(1),
                          ],
                        ),
                      ),
                    ),
                  if (strip && slides.length > 1)
                    Positioned(
                      right: 22,
                      bottom: 24,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final (index, item) in slides.indexed)
                            Tooltip(
                              message: item.title,
                              child: InkWell(
                                onTap: () => _goTo(index),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 240),
                                  width: current == index ? 82 : 62,
                                  height: 46,
                                  margin: const EdgeInsets.only(left: 6),
                                  clipBehavior: Clip.antiAlias,
                                  decoration: BoxDecoration(
                                    color: const Color(0xff181c25),
                                    borderRadius: BorderRadius.circular(AppRadius.small),
                                    border: Border.all(
                                      color: current == index ? AppColors.gold : Colors.white38,
                                      width: 2,
                                    ),
                                  ),
                                  child: Opacity(opacity: current == index ? 1 : .74, child: _Backdrop(item)),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Backdrop extends StatelessWidget {
  final Movie movie;
  const _Backdrop(this.movie);
  @override
  Widget build(BuildContext context) {
    const fallback = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xff192239), Color(0xff355268), Color(0xff594539)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Align(
        alignment: Alignment(.7, -.2),
        child: Icon(Icons.movie_outlined, color: Colors.white24, size: 42),
      ),
    );
    if (movie.backdropUrl == null) return fallback;
    return NetImage(
      imageUrl: movie.backdropUrl!,
      aspect: 16 / 9,
      maxDecodeWidth: 1280,
      placeholder: (_, _) => fallback,
      errorWidget: (_, _, _) => fallback,
    );
  }
}

/// The paper edition sets the headline in ink next to the photograph.
/// Frame and Pulse use a bleeded still with a legible dark caption area.
class MediaSpotlight extends StatelessWidget {
  final Movie movie;
  final bool saved;
  final VoidCallback onOpen, onPlay, onBookmark;
  const MediaSpotlight({
    super.key,
    required this.movie,
    required this.saved,
    required this.onOpen,
    required this.onPlay,
    required this.onBookmark,
  });

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final wide = box.maxWidth >= 700;
      final paper = AppTheme.spec.id == AppThemeId.paper;
      final pulse = AppTheme.spec.id == AppThemeId.bento;
      final ink = paper ? AppColors.text : Colors.white;
      final muted = paper ? AppColors.textDim : Colors.white.withValues(alpha: .78);
      final base = paper ? AppColors.surface : const Color(0xff090e14);
      final padding = wide ? 32.0 : 16.0;
      final details = [
        if (movie.releaseYear != null) '${movie.releaseYear}',
        ...movie.genres.take(wide ? 3 : 2),
      ].join('  ·  ');
      final label = movie.isTv ? 'Сериал на вечер' : 'Выбор на вечер';
      return Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: base),
          Positioned.fill(
            left: paper && wide ? box.maxWidth * .45 : 0,
            bottom: paper && !wide ? box.maxHeight * .55 : 0,
            child: GestureDetector(onTap: onOpen, child: _Backdrop(movie)),
          ),
          if (!paper || !wide)
            IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: wide ? Alignment.centerLeft : Alignment.bottomCenter,
                    end: wide ? Alignment.centerRight : Alignment.topCenter,
                    colors: [
                      base,
                      base.withValues(alpha: paper ? 1 : .86),
                      base.withValues(alpha: 0),
                    ],
                    stops: wide
                        ? const [0, .34, .85]
                        : paper
                        ? const [0, .55, .76]
                        : const [0, .35, .9],
                  ),
                ),
              ),
            ),
          Positioned(
            left: padding,
            bottom: padding,
            right: wide ? box.maxWidth * .55 + padding : padding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Icon(Icons.auto_awesome_rounded, size: 16, color: AppColors.gold),
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(
                        pulse ? label.toUpperCase() : label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                          color: AppColors.gold,
                          letterSpacing: pulse ? 0.7 : 0,
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: wide ? 16 : 10),
                Text(
                  movie.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.display(
                    wide ? box.maxWidth.clamp(740.0, 1180.0) / 23 : 31,
                    color: ink,
                    height: 1.15,
                  ),
                ),
                if (movie.voteAverage > 0 || details.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      if (movie.voteAverage > 0) ...[
                        Icon(Icons.star_rounded, size: 17, color: AppColors.gold),
                        const SizedBox(width: 3),
                        Text(
                          movie.voteAverage.toStringAsFixed(1),
                          style: TextStyle(color: ink, fontWeight: FontWeight.w800, fontSize: 14),
                        ),
                        const SizedBox(width: 12),
                      ],
                      Flexible(
                        child: Text(
                          details,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: muted, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ],
                if (movie.overview.isNotEmpty &&
                    (wide || !paper) &&
                    MediaQuery.textScalerOf(context).scale(14) < 19) ...[
                  const SizedBox(height: 12),
                  Text(
                    movie.overview,
                    maxLines: wide ? 3 : 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: muted, fontSize: wide ? 15 : 13, height: 1.45),
                  ),
                ],
                SizedBox(height: wide ? 22 : 14),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      FilledButton.icon(
                        onPressed: onPlay,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.gold,
                          foregroundColor: AppColors.onGold,
                          minimumSize: const Size(0, 46),
                          padding: EdgeInsets.symmetric(horizontal: wide ? 19 : 12),
                        ),
                        icon: const Icon(Icons.play_arrow_rounded, size: 22),
                        label: const Text('Смотреть'),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton(
                        onPressed: onOpen,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 46),
                          padding: EdgeInsets.symmetric(horizontal: wide ? 17 : 12),
                          foregroundColor: ink,
                          backgroundColor: paper ? AppColors.surfaceHigh : Colors.white12,
                          side: BorderSide(color: paper ? AppColors.border : Colors.white30),
                        ),
                        child: const Text('Подробнее'),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filledTonal(
                        onPressed: onBookmark,
                        tooltip: saved ? 'Убрать из списка' : 'В список',
                        style: IconButton.styleFrom(
                          backgroundColor: paper ? AppColors.surfaceHigh : Colors.white12,
                          foregroundColor: saved ? AppColors.gold : ink,
                          minimumSize: const Size.square(46),
                        ),
                        icon: Icon(saved ? Icons.bookmark : Icons.bookmark_outline_rounded, size: 22),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    },
  );
}
