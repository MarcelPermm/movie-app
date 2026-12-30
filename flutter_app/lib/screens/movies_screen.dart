import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/movie_repository.dart';
import '../data/profile_repository.dart';
import '../models/catalog.dart';
import '../models/movie.dart';
import '../theme.dart';
import '../widgets/ai_panel.dart';
import '../widgets/common.dart';
import '../widgets/poster_card.dart';
import '../widgets/media_header.dart';
import '../widgets/rating_sheet.dart';
import '../widgets/sub_tabs.dart';
import 'actors_screen.dart';
import 'overview_screen.dart';
import 'tonight_screen.dart';
import 'continue_watching.dart';
import 'ai_suggest_screen.dart';
import 'movie_detail_screen.dart';
import 'offline_screen.dart';
import 'profile_screen.dart';
import 'recommendations_screen.dart';
import 'search_screen.dart';

/// Раздел «Кино» с локальной библиотекой на телефоне и ПК.
class MoviesScreen extends StatefulWidget {
  const MoviesScreen({super.key});

  @override
  State<MoviesScreen> createState() => _MoviesScreenState();
}

class _MoviesScreenState extends State<MoviesScreen> {
  @override
  void initState() {
    super.initState();
    _tab = context.read<MovieRepository>().mediaType == 'tv' ? 1 : 0;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<MovieRepository>().load();
    });
  }

  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final repo = context.watch<MovieRepository>();
    const sections = ['Фильмы', 'Сериалы', 'Мои списки', 'Дневник', 'Мой вкус'];
    return DefaultTabController(
      initialIndex: _tab,
      length: sections.length,
      child: Column(
        children: [
          MediaHeader(
            title: 'Кино',
            searchLabel: 'Поиск по кино',
            onSearch: _openSearch,
            onSuggest: _openSuggestions,
            onDownload: kIsWeb
                ? null
                : () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => OfflineScreen(key: ValueKey(repo.session.userId)),
                    ),
                  ),
          ),
          Row(
            children: [
              Expanded(
                child: TabBar(
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  labelPadding: EdgeInsets.symmetric(
                    horizontal: MediaQuery.sizeOf(context).width < 480 ? 8 : 13,
                  ),
                  labelStyle: TextStyle(
                    fontSize: MediaQuery.sizeOf(context).width < 480 ? 13 : 15,
                    fontWeight: FontWeight.w600,
                  ),
                  indicatorColor: AppColors.gold,
                  labelColor: AppColors.gold,
                  unselectedLabelColor: AppColors.textDim,
                  onTap: (i) {
                    if (i < 2) repo.setMediaType(i == 0 ? 'movie' : 'tv');
                    setState(() => _tab = i);
                  },
                  tabs: [for (final label in sections) Tab(text: label)],
                ),
              ),
              PopupMenuButton<int>(
                tooltip: 'Ещё в кино',
                icon: const Icon(Icons.grid_view_rounded),
                itemBuilder: (_) => [
                  for (final entry in [
                    (0, Icons.weekend_outlined, 'На вечер'),
                    (1, Icons.tune_rounded, 'Алгоритм подбора'),
                    (2, Icons.auto_awesome_rounded, 'Спросить ИИ'),
                    (3, Icons.people_outline_rounded, 'Актёры'),
                  ])
                    PopupMenuItem(
                      value: entry.$1,
                      child: Row(
                        children: [Icon(entry.$2, size: 19), const SizedBox(width: 12), Text(entry.$3)],
                      ),
                    ),
                ],
                onSelected: (value) => value == 3 ? _openActors() : _openSuggestions(value),
              ),
            ],
          ),
          if (_tab >= 2)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
              child: SegmentedToggle<String>(
                value: repo.mediaType,
                options: const {'movie': 'Фильмы', 'tv': 'Сериалы'},
                onChanged: repo.setMediaType,
              ),
            ),
          Expanded(
            child: switch (_tab) {
              2 => _library(repo),
              3 => const MovieListTab(kind: MovieListKind.watched),
              4 => const MovieProfileTab(),
              _ => OverviewScreen(
                key: ValueKey(repo.mediaType),
                intro: const ContinueWatchingCard(),
                onActors: _openActors,
                onAlgorithm: () => _openSuggestions(1),
              ),
            },
          ),
        ],
      ),
    );
  }

  void _openActors() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('Актёры')),
          body: const ActorsTab(),
        ),
      ),
    );
  }

  Widget _library(MovieRepository repo) => SubTabView(
    tabs: [
      SubTab(
        label: 'К просмотру',
        count: repo.watchlist.length,
        builder: (_) => const MovieListTab(kind: MovieListKind.watchlist),
      ),
      SubTab(
        label: 'Отклонённые',
        count: repo.dismissed.length,
        builder: (_) => const MovieListTab(kind: MovieListKind.dismissed),
      ),
    ],
  );

  void _openSuggestions([int index = 0]) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('Что посмотреть')),
          body: SubTabView(
            initialIndex: index,
            tabs: [
              SubTab(label: 'На вечер', builder: (_) => const TonightScreen(embedded: true)),
              SubTab(label: 'Алгоритм', builder: (_) => const RecommendationsTab()),
              SubTab(
                label: 'Спросить ИИ',
                builder: (_) => AiSuggestTab<Movie>(
                  examples: const [
                    'что-нибудь медленное и осеннее',
                    'умный триллер на вечер',
                    'как «Прибытие», но другое',
                    'комедия, но не тупая',
                  ],
                  fetch: (query) => context.read<ProfileRepository>().suggestMovies(query: query),
                  cardBuilder: (context, movie) => _SuggestedMovieCard(movie: movie),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openSearch() {
    final repo = context.read<MovieRepository>();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SearchScreen(
          hint: 'Название фильма или сериала',
          onSearch: (query) async {
            final found = await repo.search(query);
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
          // Из поиска открываем карточку — оттуда и добавляют, и оценивают.
          onPick: (searchContext, result) => Navigator.of(
            searchContext,
          ).push(MaterialPageRoute(builder: (_) => MovieDetailScreen(movie: result.payload as Movie))),
        ),
      ),
    );
  }
}

/// Какой из трёх списков показывает вкладка. От этого зависит и набор
/// действий в шторке, и текст пустого состояния.
enum MovieListKind { watched, watchlist, dismissed }

class MovieListTab extends StatelessWidget {
  final MovieListKind kind;

  const MovieListTab({super.key, required this.kind});

  @override
  Widget build(BuildContext context) {
    final repo = context.watch<MovieRepository>();
    final movies = switch (kind) {
      MovieListKind.watched => repo.watched,
      MovieListKind.watchlist => repo.watchlist,
      MovieListKind.dismissed => repo.dismissed,
    };

    return RefreshIndicator(
      color: AppColors.gold,
      backgroundColor: AppColors.sheet,
      onRefresh: () => context.read<MovieRepository>().refresh(),
      child: movies.isEmpty
          ? EmptyHint(
              emoji: switch (kind) {
                MovieListKind.watched => '🍿',
                MovieListKind.watchlist => '🎯',
                MovieListKind.dismissed => '🙈',
              },
              text: switch (kind) {
                MovieListKind.watched => 'Пока ничего не отмечено просмотренным',
                MovieListKind.watchlist => 'Список «к просмотру» пуст',
                MovieListKind.dismissed => 'Здесь копится то, что ты скрыл из рекомендаций',
              },
            )
          : PosterGrid(
              itemCount: movies.length,
              itemBuilder: (context, i) {
                final movie = movies[i];
                return PosterCard(
                  title: movie.title,
                  subtitle: _subtitle(movie),
                  imageUrl: movie.posterUrl,
                  badge: movie.rating,
                  onTap: () => _openDetails(context, movie),
                  onLongPress: () => _showActions(context, movie),
                );
              },
            ),
    );
  }

  /// В списке «к просмотру» вместо года полезнее видеть категорию —
  /// по ней и решают, что включить сегодня.
  String? _subtitle(Movie movie) {
    if (kind != MovieListKind.watchlist) return movie.shortMeta;
    final category = WatchlistCategory.byValue(movie.category);
    if (category == null) return movie.shortMeta;
    return '${category.emoji} ${category.label}';
  }

  void _openDetails(BuildContext context, Movie movie) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => MovieDetailScreen(movie: movie)));
  }

  void _showActions(BuildContext context, Movie movie) {
    final repo = context.read<MovieRepository>();

    showActionSheet(
      context,
      title: movie.title,
      actions: (sheetContext) => [
        if (kind == MovieListKind.dismissed)
          ListTile(
            leading: Icon(Icons.undo, color: AppColors.green),
            title: const Text('Вернуть в рекомендации'),
            onTap: () {
              Navigator.pop(sheetContext);
              repo.undismiss(movie.id, mediaType: movie.mediaType);
            },
          ),
        if (kind == MovieListKind.watchlist) ...[
          ListTile(
            leading: Icon(Icons.check_circle_outline, color: AppColors.green),
            title: const Text('Отметить просмотренным'),
            onTap: () {
              Navigator.pop(sheetContext);
              repo.markWatched(movie);
            },
          ),
          ...WatchlistCategory.all.map(
            (category) => ListTile(
              leading: Text(category.emoji, style: const TextStyle(fontSize: 18)),
              title: Text(category.label),
              trailing: movie.category == category.value
                  ? Icon(Icons.check, size: 18, color: AppColors.gold)
                  : null,
              onTap: () {
                Navigator.pop(sheetContext);
                repo.setWatchlistCategory(movie, category.value);
              },
            ),
          ),
        ],
        if (kind != MovieListKind.dismissed)
          ListTile(
            leading: Icon(Icons.star_outline, color: AppColors.gold),
            title: Text(movie.rating == null ? 'Поставить оценку' : 'Изменить оценку'),
            onTap: () async {
              Navigator.pop(sheetContext);
              final rating = await pickRating(context, title: movie.title, current: movie.rating);
              if (rating != null && context.mounted) {
                await repo.rate(movie, rating);
              }
            },
          ),
        if (kind == MovieListKind.watchlist)
          ListTile(
            leading: Icon(Icons.visibility_off_outlined, color: AppColors.textDim),
            title: const Text('Скрыть из рекомендаций'),
            onTap: () {
              Navigator.pop(sheetContext);
              repo.dismiss(movie);
            },
          ),
        ListTile(
          leading: Icon(Icons.delete_outline, color: AppColors.red),
          title: const Text('Удалить'),
          onTap: () {
            Navigator.pop(sheetContext);
            switch (kind) {
              case MovieListKind.watched:
                repo.removeFromWatched(movie.id, mediaType: movie.mediaType);
              case MovieListKind.watchlist:
                repo.removeFromWatchlist(movie.id, mediaType: movie.mediaType);
              case MovieListKind.dismissed:
                repo.undismiss(movie.id, mediaType: movie.mediaType);
            }
          },
        ),
      ],
    );
  }
}

/// Карточка из подборки AI: обложка плюс объяснение, почему это предложено.
class _SuggestedMovieCard extends StatelessWidget {
  final Movie movie;

  const _SuggestedMovieCard({required this.movie});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: PosterCard(
            title: movie.title,
            subtitle: movie.shortMeta,
            imageUrl: movie.posterUrl,
            onTap: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => MovieDetailScreen(movie: movie))),
          ),
        ),
        if (movie.aiReason != null) AiReasonNote(movie.aiReason!),
      ],
    );
  }
}
