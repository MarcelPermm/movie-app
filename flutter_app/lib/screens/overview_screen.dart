import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/discover_repository.dart';
import '../data/movie_repository.dart';
import '../models/movie.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/media_rail.dart';
import 'collection_screen.dart';
import 'movie_detail_screen.dart';
import 'search_screen.dart';

/// Главная: большая карусель сверху и блоки подборок под ней.
///
/// Все блоки, кроме «Для тебя», собираются из уже загруженных списков —
/// новых запросов к серверу главная не делает.
class OverviewScreen extends StatefulWidget {
  final Widget? intro;
  const OverviewScreen({super.key, this.intro});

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

  void _open(Movie movie) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => MovieDetailScreen(movie: movie)));
  }

  void _quickAdd(Movie movie) {
    context.read<MovieRepository>().addToWatchlist(movie);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('«${movie.title}» — в список к просмотру'),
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
    final rails = <Widget>[?widget.intro];

    void add(String title, String eyebrow, List<Movie> items, {bool forYou = false}) {
      if (items.isEmpty || (widget.intro != null && items.first.mediaType != movies.mediaType)) return;
      rails.add(
        MediaRail(
          title: title,
          eyebrow: eyebrow,
          movies: items,
          onOpen: _open,
          onQuickAdd: _quickAdd,
          // «Все» открывает ту же подборку плиткой — с поиском, сортировкой
          // и фильтром по жанрам, как раздел на сайте.
          onShowAll: () => _openCollection(title, eyebrow, items, forYou: forYou),
        ),
      );
    }

    if (widget.intro != null) add('Из твоего списка', 'к просмотру', movies.watchlist);
    if (slides.isNotEmpty) {
      rails.add(_buildHero(slides));
      rails.add(const SizedBox(height: 26));
    }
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
    // Сначала фильмы, ниже сериалы: смешанная лента путала — «для тебя»
    // предлагала сериал, когда искали фильм на вечер, и наоборот.
    add('Фильмы для тебя', 'подобрано по просмотренным фильмам', repo.recommendations, forYou: true);
    add('Сериалы для тебя', 'подобрано по просмотренным сериалам', repo.recommendationsTv, forYou: true);
    // Не «Продолжить…»: так теперь называется блок недосмотренных сериалов.
    if (widget.intro == null) add('Из твоего списка', 'хочу посмотреть', movies.watchlist);
    add('Популярные фильмы', 'на этой неделе', repo.popularMovies);
    add('Популярные сериалы', 'на этой неделе', repo.popularTv);

    // Жанровые блоки собираем из уже загруженного: три самых частых жанра
    // в популярном. Так главная растёт вширь, не добавляя запросов.
    final pool = [
      ...repo.popularMovies,
      ...repo.popularTv,
      ...repo.recommendations,
      ...repo.recommendationsTv,
    ].where((m) => widget.intro == null || m.mediaType == movies.mediaType).toList();
    for (final genre in _topGenres(pool, 3)) {
      final byGenre = pool.where((m) => m.genres.contains(genre)).toList();
      if (byGenre.length < 4) continue;
      add(genre, 'подборка по жанру', _unique(byGenre));
    }

    // Высокие оценки — без баннера: блок замыкает страницу, и второй крупный
    // кадр подряд перегрузил бы её.
    final acclaimed = pool.where((m) => m.voteAverage >= 7.5).toList()
      ..sort((a, b) => b.voteAverage.compareTo(a.voteAverage));
    if (acclaimed.length >= 4) {
      rails.add(
        MediaRail(
          title: 'Высоко оценённое',
          eyebrow: 'рейтинг 7.5 и выше',
          movies: _unique(acclaimed),
          onOpen: _open,
          onQuickAdd: _quickAdd,
          onShowAll: () => _openCollection('Высоко оценённое', 'рейтинг 7.5 и выше', _unique(acclaimed)),
          showBanner: false,
        ),
      );
    }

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
  Widget _buildHero(List<Movie> slides) {
    return SizedBox(
      height: 440,
      child: Stack(
        children: [
          PageView.builder(
            controller: _heroController,
            itemCount: slides.length,
            onPageChanged: (i) => setState(() => _heroIndex = i),
            itemBuilder: (context, i) => _HeroSlide(
              movie: slides[i],
              onOpen: () => _open(slides[i]),
              onAdd: () => _quickAdd(slides[i]),
            ),
          ),
          Positioned(
            bottom: 26,
            right: 30,
            child: Row(
              children: List.generate(slides.length, (i) {
                final active = i == _heroIndex;
                return GestureDetector(
                  onTap: () => _heroController.animateToPage(
                    i,
                    duration: const Duration(milliseconds: 500),
                    curve: Curves.easeOutCubic,
                  ),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 280),
                    margin: const EdgeInsets.only(left: 7),
                    height: 4,
                    width: active ? 30 : 12,
                    decoration: BoxDecoration(
                      gradient: active ? AppColors.goldGradient : null,
                      color: active ? null : const Color(0x55FFFFFF),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                );
              }),
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroSlide extends StatelessWidget {
  final Movie movie;
  final VoidCallback onOpen;
  final VoidCallback onAdd;

  const _HeroSlide({required this.movie, required this.onOpen, required this.onAdd});

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        if (movie.backdropUrl != null)
          CachedNetworkImage(
            imageUrl: movie.backdropUrl!,
            fit: BoxFit.cover,
            placeholder: (_, _) => Container(color: AppColors.surface),
            errorWidget: (_, _, _) => Container(color: AppColors.surface),
          )
        else
          Container(color: AppColors.surface),

        // Три слоя затемнения: снизу — под текст, слева — под колонку,
        // сверху — чтобы шапка не спорила с кадром.
        DecoratedBox(decoration: BoxDecoration(gradient: AppColors.scrim)),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              stops: [0.0, 0.55, 1.0],
              colors: [Color(0xEE08080C), Color(0x8808080C), Colors.transparent],
            ),
          ),
        ),

        Positioned(
          left: 30,
          right: 30,
          bottom: 40,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        gradient: AppColors.goldGradient,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                      child: Text(
                        movie.isTv ? 'СЕРИАЛ' : 'ФИЛЬМ',
                        style: TextStyle(
                          color: AppColors.bg,
                          fontSize: 9.5,
                          letterSpacing: 1.2,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    if (movie.genres.isNotEmpty) ...[
                      const SizedBox(width: 12),
                      Flexible(
                        child: Text(
                          movie.genres.take(3).join('  ·  ').toUpperCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: kEyebrowStyle.copyWith(color: AppColors.text),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  movie.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.text,
                    fontSize: MediaQuery.sizeOf(context).width < 600 ? 32 : 46,
                    fontWeight: FontWeight.w800,
                    height: 1.03,
                    letterSpacing: -1.4,
                    shadows: [Shadow(color: Color(0xCC000000), blurRadius: 22, offset: Offset(0, 4))],
                  ),
                ),
                if (movie.shortMeta.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    movie.shortMeta,
                    style: TextStyle(color: AppColors.gold, fontSize: 13.5, fontWeight: FontWeight.w600),
                  ),
                ],
                if (movie.overview.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    movie.overview,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: AppColors.text, fontSize: 14, height: 1.55),
                  ),
                ],
                const SizedBox(height: 22),
                Row(
                  children: [
                    Flexible(
                      child: FilledButton.icon(
                        onPressed: onOpen,
                        style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 13)),
                        icon: const Icon(Icons.info_outline_rounded, size: 18),
                        label: const Text('Подробнее', maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Flexible(
                      child: OutlinedButton.icon(
                        onPressed: onAdd,
                        icon: const Icon(Icons.add, size: 20),
                        label: const Text('В список', maxLines: 1, overflow: TextOverflow.ellipsis),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          foregroundColor: AppColors.text,
                          backgroundColor: const Color(0x66121218),
                          side: const BorderSide(color: Color(0x44FFFFFF)),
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
    );
  }
}
