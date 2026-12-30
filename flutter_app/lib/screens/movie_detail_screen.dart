import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/api_client.dart';
import '../core/config.dart';
import '../data/discover_repository.dart';
import '../data/movie_repository.dart';
import '../data/series_repository.dart';
import '../models/movie.dart';
import '../models/movie_details.dart';
import '../offline/catalog.dart';
import '../offline/library.dart';
import '../theme.dart';
import '../widgets/episode_card.dart';
import '../widgets/net_image.dart';
import '../widgets/poster_card.dart';
import 'actors_screen.dart';
import 'player_screen.dart';
import 'offline_screen.dart';

/// Карточка фильма или сериала — то же, что модалка на сайте.
class MovieDetailScreen extends StatefulWidget {
  final Movie movie;
  final MovieFiles? library;
  final DownloadCatalog Function()? downloadCatalog;
  final bool playImmediately;
  const MovieDetailScreen({
    super.key,
    required this.movie,
    this.playImmediately = false,
    this.library,
    this.downloadCatalog,
  });

  @override
  State<MovieDetailScreen> createState() => _MovieDetailScreenState();
}

class _MovieDetailScreenState extends State<MovieDetailScreen> {
  MovieDetails? _details;
  List<Movie> _similar = const [];
  List<Episode> _episodes = const [];

  int _season = 1;
  int? _playingEpisode;
  String _source = Config.defaultWatchSource;
  final _saved = <String, SavedMovie>{};
  MovieFiles? _library;
  int _libraryEpoch = 0;
  bool _openingDownload = false;

  final _scroll = ScrollController();
  final _ratingKey = GlobalKey<_RatingBlockState>();
  bool _showInfo = false;
  bool _loadingTrailer = false;
  bool _loadingSeason = false;
  bool _seasonFailed = false;
  int _episodeRequest = 0;
  String? _error;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  String get _mediaType => widget.movie.mediaType;

  @override
  void initState() {
    super.initState();
    if (!kIsWeb) _loadDownloads();
    if (_mediaType == 'tv') {
      // Сериал открывается там, где остановились: сезон, серия и источник.
      final series = context.read<SeriesRepository>();
      final last = series.progressOf(widget.movie.id);
      if (last != null) {
        _season = last.season;
        _playingEpisode = last.episode;
        if (last.source != null && Config.watchSources.containsKey(last.source)) {
          _source = last.source!;
        }
      }
      // loadSeen уведомляет подписчиков сразу. Дожидаемся первой отрисовки.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) series.loadSeen(widget.movie.id);
      });
    }
    _load();
    if (widget.playImmediately) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && ModalRoute.of(context)?.isCurrent == true) _openPlayer();
      });
    }
  }

  Future<void> _loadDownloads() async {
    final epoch = ++_libraryEpoch;
    final uid = context.read<MovieRepository>().session.userId;
    if (uid == null && widget.library == null) return;
    try {
      final files = widget.library ?? await MovieFiles.forUser(uid!);
      final movies = await files.list();
      if (!mounted || epoch != _libraryEpoch || context.read<MovieRepository>().session.userId != uid) return;
      setState(() {
        _library = files;
        _saved.clear();
        for (final movie in movies) {
          if (movie.mediaKey != null) _saved.putIfAbsent(movie.mediaKey!, () => movie);
        }
      });
    } catch (_) {
      // The online player remains available when storage is inaccessible.
    }
  }

  DownloadTarget _target([int? episode]) {
    final movie = _details?.movie ?? widget.movie;
    if (!movie.isTv) {
      return DownloadTarget(
        movie.id,
        movie.title,
        minutes: _details?.runtime,
        originalTitle: _details?.originalTitle,
        year: movie.releaseYear,
        imdbId: _details?.imdbId,
      );
    }
    final last = episode == null ? context.read<SeriesRepository>().progressOf(movie.id) : null;
    final season = last?.season ?? _season;
    final number = episode ?? last?.episode ?? _playingEpisode ?? 1;
    final current = season == _season ? _episodes.where((e) => e.episodeNumber == number).firstOrNull : null;
    return DownloadTarget(
      movie.id,
      movie.title,
      originalTitle: _details?.originalTitle,
      imdbId: _details?.imdbId,
      year: int.tryParse(current?.year ?? ''),
      season: season,
      episode: number,
      minutes: current?.runtime,
    );
  }

  Future<void> _download([int? episode]) async {
    if (_openingDownload) return;
    _openingDownload = true;
    final target = _target(episode);
    try {
      if (_library == null) await _loadDownloads();
      if (!mounted) return;
      final library = _library;
      if (library == null) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Не удалось открыть хранилище загрузок.')));
        return;
      }
      final saved = _saved[target.key];
      if (saved != null && await saved.video.exists()) {
        if (mounted) await playSavedMovie(context, saved);
        return;
      }
      if (!mounted) return;
      final supportsDetection =
          !kIsWeb &&
          (Theme.of(context).platform == TargetPlatform.windows ||
              Theme.of(context).platform == TargetPlatform.android);
      final result = await showMovieDownload(
        context,
        target: target,
        library: library,
        catalog: widget.downloadCatalog,
        watch: () => _openPlayer(episode: episode),
        findOriginal: supportsDetection
            ? (source) => _openPlayer(episode: episode, findDownload: true, provider: source)
            : null,
        findInPlayer: supportsDetection ? () => _openPlayer(episode: episode, findDownload: true) : null,
      );
      if (mounted && result != null) setState(() => _saved[target.key] = result);
    } finally {
      _openingDownload = false;
    }
  }

  /// Отметить серию просмотренной (или снять отметку).
  ///
  /// Если это та серия, на которой стоит «Продолжить», — сдвигаем его на
  /// следующую: досмотрел — значит дальше смотреть следующую.
  void _toggleEpisode(Episode ep) {
    final series = context.read<SeriesRepository>();
    final id = widget.movie.id;
    final watched = !series.isSeen(id, _season, ep.episodeNumber);
    series.setWatched(id, _season, [ep.episodeNumber], watched);
    if (!watched) return;

    final last = series.progressOf(id);
    if (last == null || last.season != _season || last.episode != ep.episodeNumber) return;
    final next = _nextAfter(ep.episodeNumber);
    if (next != null) series.advance(id, season: next.$1, episode: next.$2);
  }

  /// «Продолжить S2E5», если сериал уже начинали смотреть.
  String get _watchLabel {
    if (_mediaType != 'tv') return 'Смотреть';
    final last = context.watch<SeriesRepository>().progressOf(widget.movie.id);
    return last == null ? 'Смотреть' : 'Продолжить ${last.code}';
  }

  /// Следующая серия: в этом сезоне, а после последней — первая следующего.
  (int, int)? _nextAfter(int episode) {
    if (_episodes.any((e) => e.episodeNumber == episode + 1)) return (_season, episode + 1);
    final seasons = _details?.realSeasons ?? const <SeasonInfo>[];
    for (final s in seasons) {
      if (s.seasonNumber > _season && s.episodeCount > 0) return (s.seasonNumber, 1);
    }
    return null;
  }

  void _toggleSeason(bool watched) {
    context.read<SeriesRepository>().setWatched(
      widget.movie.id,
      _season,
      _episodes.map((e) => e.episodeNumber).toList(),
      watched,
    );
  }

  Future<void> _load() async {
    final repo = context.read<DiscoverRepository>();

    // Если карточку уже открывали, показываем её мгновенно из кэша,
    // а свежие данные подтягиваем следом.
    final cached = repo.cachedDetails(widget.movie.id, _mediaType);
    if (cached != null) {
      setState(() => _details = cached);
      _prepareSeason(cached);
    }

    try {
      final details = await repo.details(widget.movie.id, _mediaType);
      if (!mounted) return;
      setState(() => _details = details);
      _prepareSeason(details, previous: cached);
    } on ApiException catch (e) {
      if (!mounted) return;
      // Кэш уже на экране — ошибку показываем, только если показывать нечего.
      if (cached == null) setState(() => _error = e.message);
    }

    try {
      final similar = await repo.similar(widget.movie.id, _mediaType);
      if (mounted) setState(() => _similar = similar);
    } on ApiException {
      // Похожее — приятное дополнение, без него карточка полноценна.
    }
  }

  void _prepareSeason(MovieDetails details, {MovieDetails? previous}) {
    final seasons = details.realSeasons;
    if (!details.isTv || seasons.isEmpty) return;
    if (!seasons.any((s) => s.seasonNumber == _season)) {
      _season = seasons.first.seasonNumber;
      _playingEpisode = null;
    } else if (previous != null && previous.realSeasons.isNotEmpty) {
      // Список уже загрузили вместе с карточкой из кэша.
      return;
    }
    _loadSeason();
  }

  Future<void> _loadSeason() async {
    final request = ++_episodeRequest;
    setState(() {
      _loadingSeason = true;
      _seasonFailed = false;
      _episodes = const [];
    });
    try {
      final episodes = await context.read<DiscoverRepository>().episodes(widget.movie.id, _season);
      if (mounted && request == _episodeRequest) {
        setState(() {
          _episodes = episodes;
          _loadingSeason = false;
        });
      }
    } on ApiException {
      if (mounted && request == _episodeRequest) {
        setState(() {
          _loadingSeason = false;
          _seasonFailed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final details = _details;
    final movie = details?.movie ?? widget.movie;
    final size = MediaQuery.sizeOf(context);
    final safe = MediaQuery.paddingOf(context);
    final width = size.width - safe.horizontal;
    final margin = math.max(width >= 700 ? 36.0 : 18.0, (width - 1120) / 2);
    final inset = EdgeInsets.only(left: safe.left + margin, right: safe.right + margin);
    final hasEpisodes = details != null && details.isTv && details.realSeasons.isNotEmpty;
    final showSeries = hasEpisodes && !_showInfo;
    final top = safe.top + kToolbarHeight;
    final art = movie.backdropUrl == null
        ? 24.0
        : math.min(width * 0.45, size.height * 0.29).clamp(72.0, 270.0);

    return Scaffold(
      backgroundColor: AppColors.bg,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        leading: Center(
          child: IconButton(
            style: _toolbarButton,
            tooltip: 'Назад',
            icon: const Icon(Icons.arrow_back_rounded, size: 21),
            onPressed: () => Navigator.maybePop(context),
          ),
        ),
        actions: [
          if (movie.isTv) _buildFollowButton(),
          if (!PlayerScreen.isSupported && _error == null)
            PopupMenuButton<String>(
              initialValue: _source,
              tooltip: 'Источник плеера',
              icon: const Icon(Icons.tune_rounded),
              style: _toolbarButton,
              onSelected: (value) => setState(() => _source = value),
              itemBuilder: (_) => Config.watchSources.entries
                  .map(
                    (e) =>
                        CheckedPopupMenuItem(value: e.key, checked: e.key == _source, child: Text(e.value)),
                  )
                  .toList(),
            ),
          const SizedBox(width: 8),
        ],
        flexibleSpace: ListenableBuilder(
          listenable: _scroll,
          builder: (context, child) {
            final offset = _scroll.hasClients ? _scroll.offset : 0.0;
            final fadeStart = math.max(0, art - 36);
            return Opacity(opacity: ((offset - fadeStart) / 64).clamp(0, 1), child: child);
          },
          child: ColoredBox(
            color: AppColors.bg,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: EdgeInsets.only(
                  left: 62,
                  right: 12 + (movie.isTv ? 48 : 0) + (PlayerScreen.isSupported ? 0.0 : 48.0),
                ),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    movie.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      body: _error != null && details == null
          ? _buildError()
          : CustomScrollView(
              controller: _scroll,
              slivers: [
                SliverToBoxAdapter(child: _buildHero(movie, details, inset, top + art, width)),
                if (details == null)
                  const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  )
                else ...[
                  SliverPadding(
                    padding: inset,
                    sliver: SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildActions(movie),
                          const SizedBox(height: 16),
                          if (hasEpisodes) _buildTabs(),
                          Visibility(visible: !showSeries, maintainState: true, child: _buildInfo(details)),
                          if (showSeries) _buildSeasonHeader(details),
                        ],
                      ),
                    ),
                  ),
                  if (showSeries && _episodes.isNotEmpty)
                    SliverPadding(padding: inset, sliver: _buildEpisodes(width - margin * 2)),
                  if (_similar.isNotEmpty)
                    SliverPadding(
                      padding: inset.copyWith(top: 28),
                      sliver: SliverToBoxAdapter(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const _SectionTitle('Похожее'),
                            const SizedBox(height: 14),
                            _buildSimilar(),
                          ],
                        ),
                      ),
                    ),
                ],
                SliverToBoxAdapter(child: SizedBox(height: safe.bottom + 36)),
              ],
            ),
    );
  }

  ButtonStyle get _toolbarButton => IconButton.styleFrom(
    foregroundColor: AppColors.text,
    backgroundColor: AppColors.sheet.withValues(alpha: 0.84),
    side: BorderSide(color: AppColors.border),
  );

  Widget _buildError() => SafeArea(
    child: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.red),
            ),
            const SizedBox(height: 16),
            if (!kIsWeb && _saved.containsKey(_target().key))
              FilledButton.icon(
                onPressed: () => _download(),
                icon: const Icon(Icons.offline_pin_rounded),
                label: const Text('Смотреть офлайн'),
              ),
            FilledButton.icon(
              onPressed: () {
                setState(() => _error = null);
                _load();
              },
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Попробовать снова'),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _buildHero(Movie movie, MovieDetails? details, EdgeInsets inset, double top, double width) {
    final wide = width >= 720;
    final poster = movie.posterUrl;
    final original = details?.originalTitle;
    final hasRating = movie.voteAverage > 0 || details?.imdbRating != null;
    final bg = AppColors.bg;
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          [
            movie.isTv ? 'СЕРИАЛ' : 'ФИЛЬМ',
            if (movie.releaseYear != null) '${movie.releaseYear}',
            if (details?.lengthLabel != null) details!.lengthLabel!.toUpperCase(),
          ].join('   ·   '),
          style: kEyebrowStyle.copyWith(color: AppColors.gold),
        ),
        const SizedBox(height: 9),
        Text(movie.title, style: AppText.display(wide ? 50 : 34, height: 1.09)),
        if (original != null && original.isNotEmpty && original != movie.title)
          Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Text(original, style: TextStyle(color: AppColors.textDim, fontSize: 15)),
          ),
        if (hasRating || movie.genres.isNotEmpty) ...[
          const SizedBox(height: 14),
          Wrap(
            spacing: 16,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (movie.voteAverage > 0) _Score('TMDB', movie.voteAverage, movie.voteCount),
              if (details?.imdbRating != null)
                _Score('IMDb', details!.imdbRating!, details.imdbVoteCount ?? 0),
              if (movie.genres.isNotEmpty)
                Text(movie.genres.join('  ·  '), style: TextStyle(color: AppColors.textDim, fontSize: 13)),
            ],
          ),
        ],
        const SizedBox(height: 20),
        _buildPlayButtons(),
      ],
    );
    return Stack(
      children: [
        if (movie.backdropUrl != null)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            // Совмещаем нижний край фото и градиента на дробном масштабе.
            height: (top + (wide && poster != null ? 192 : 120)).ceilToDouble(),
            child: Stack(
              fit: StackFit.expand,
              children: [
                NetImage(
                  imageUrl: movie.backdropUrl!,
                  aspect: 16 / 9,
                  maxDecodeWidth: 1280,
                  errorWidget: (_, _, _) => ColoredBox(color: AppColors.surface),
                ),
                if (wide)
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [bg, bg.withValues(alpha: 0.82), bg.withValues(alpha: 0)],
                        stops: const [0, 0.36, 0.88],
                      ),
                    ),
                  ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        bg.withValues(alpha: 0.36),
                        bg.withValues(alpha: 0),
                        bg.withValues(alpha: wide ? 0.5 : 0.82),
                        bg,
                      ],
                      stops: [0, 0.24, top / (top + (wide && poster != null ? 192 : 120)), 1],
                    ),
                  ),
                ),
              ],
            ),
          ),
        Padding(
          padding: inset.copyWith(top: top),
          child: wide && poster != null
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Container(
                      width: 154,
                      height: 231,
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(AppRadius.small),
                        boxShadow: AppShadow.raised,
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: NetImage(
                        imageUrl: poster,
                        errorWidget: (_, _, _) => const Icon(Icons.movie_outlined),
                      ),
                    ),
                    const SizedBox(width: 28),
                    Expanded(child: text),
                  ],
                )
              : text,
        ),
      ],
    );
  }

  /// «В избранное»: о новых сериях избранного сериала напоминает «Сегодня».
  Widget _buildFollowButton() {
    final series = context.watch<SeriesRepository>();
    final followed = series.isFollowed(widget.movie.id);
    return IconButton(
      onPressed: () {
        final movie = _details?.movie ?? widget.movie;
        series.toggleFollow(showId: widget.movie.id, title: movie.title, posterPath: movie.posterPath);
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                followed ? 'Убрано из избранного' : 'В избранном — новые серии будут на «Сегодня»',
              ),
            ),
          );
      },
      icon: Icon(
        followed ? Icons.star_rounded : Icons.star_outline_rounded,
        color: followed ? AppColors.gold : AppColors.text,
      ),
      style: _toolbarButton,
      tooltip: followed ? 'В избранном · Убрать' : 'В избранное · Узнавать о новых сериях',
    );
  }

  Widget _buildPlayButtons() {
    final label = _watchLabel;
    final target = _target();
    final saved = _saved.containsKey(target.key);
    final download = FilledButton.icon(
      onPressed: () => _download(),
      icon: Icon(saved ? Icons.offline_pin_rounded : Icons.download_rounded, size: 21),
      label: Text(
        saved
            ? 'Смотреть офлайн'
            : target.series
            ? 'Скачать S${target.season}E${target.episode}'
            : 'Скачать',
        textAlign: TextAlign.center,
      ),
      style: FilledButton.styleFrom(
        foregroundColor: saved ? AppColors.green : AppColors.text,
        backgroundColor: AppColors.surfaceHigh,
        minimumSize: const Size(0, 52),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      ),
    );
    final watch = FilledButton.icon(
      onPressed: _openPlayer,
      icon: const Icon(Icons.play_arrow_rounded, size: 26),
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 52),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      ),
      label: Text(label, textAlign: TextAlign.center),
    );
    final trailer = FilledButton.icon(
      onPressed: _loadingTrailer ? null : _openTrailer,
      icon: _loadingTrailer
          ? const SizedBox.square(dimension: 19, child: CircularProgressIndicator(strokeWidth: 2))
          : const Icon(Icons.movie_creation_outlined, size: 19),
      style: FilledButton.styleFrom(
        foregroundColor: AppColors.text,
        backgroundColor: AppColors.surfaceHigh,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        minimumSize: const Size(0, 52),
      ),
      label: const Text('Трейлер'),
    );
    return LayoutBuilder(
      builder: (context, box) {
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        if (!kIsWeb &&
            !saved &&
            label == 'Смотреть' &&
            box.maxWidth >= 340 * scale &&
            box.maxWidth < 460 * scale) {
          Widget small(String title, IconData icon, VoidCallback? action, {bool primary = false}) {
            return Expanded(
              flex: primary ? 12 : 10,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  foregroundColor: primary ? AppColors.onGold : AppColors.text,
                  backgroundColor: primary ? AppColors.gold : AppColors.surfaceHigh,
                  minimumSize: const Size(0, 52),
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                ),
                onPressed: action,
                label: Text(
                  title,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  style: const TextStyle(fontSize: 14),
                ),
                icon: Icon(icon, size: 18),
              ),
            );
          }

          return Row(
            children: [
              small(label, Icons.play_arrow_rounded, _openPlayer, primary: true),
              const SizedBox(width: 6),
              small(
                target.series ? 'Скачать\nS${target.season}E${target.episode}' : 'Скачать',
                Icons.download_rounded,
                () => _download(),
              ),
              const SizedBox(width: 6),
              small('Трейлер', Icons.movie_creation_outlined, _loadingTrailer ? null : _openTrailer),
            ],
          );
        }
        final required =
            (label == 'Смотреть' ? 310 : 410) +
            (kIsWeb
                ? 0
                : saved
                ? 216
                : 150);
        if (box.maxWidth < required * scale) {
          final row = box.maxWidth >= (saved ? 360 : 292) * scale;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              watch,
              const SizedBox(height: 8),
              if (!kIsWeb && row)
                Row(
                  children: [
                    Expanded(child: download),
                    const SizedBox(width: 8),
                    Expanded(child: trailer),
                  ],
                )
              else ...[
                if (!kIsWeb) ...[download, const SizedBox(height: 8)],
                trailer,
              ],
            ],
          );
        }
        return Row(
          children: [
            if (box.maxWidth < 520) Expanded(child: watch) else watch,
            if (!kIsWeb) ...[const SizedBox(width: 10), download],
            const SizedBox(width: 10),
            trailer,
          ],
        );
      },
    );
  }

  Widget _buildActions(Movie movie) {
    final repo = context.watch<MovieRepository>();
    final sameType = repo.mediaType == movie.mediaType;
    final watched = (sameType && repo.isWatched(movie.id)) || movie.isWatched;
    final inList = (sameType && repo.isInWatchlist(movie.id)) || movie.isWatchlist;
    final hidden = sameType && repo.isDismissed(movie.id);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Wrap(
        spacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          TextButton.icon(
            onPressed: () => inList
                ? repo.removeFromWatchlist(movie.id, mediaType: _mediaType)
                : repo.addToWatchlist(movie),
            style: TextButton.styleFrom(foregroundColor: inList ? AppColors.gold : AppColors.textDim),
            icon: Icon(inList ? Icons.bookmark_rounded : Icons.bookmark_border_rounded, size: 20),
            label: Text(inList ? 'В списке' : 'К просмотру'),
          ),
          TextButton.icon(
            onPressed: () =>
                watched ? repo.removeFromWatched(movie.id, mediaType: _mediaType) : repo.markWatched(movie),
            style: TextButton.styleFrom(foregroundColor: watched ? AppColors.green : AppColors.textDim),
            icon: Icon(watched ? Icons.check_circle_rounded : Icons.check_circle_outline_rounded, size: 20),
            label: Text(watched ? 'Просмотрено' : 'Уже смотрел'),
          ),
          IconButton(
            tooltip: hidden ? 'Вернуть в рекомендации' : 'Больше не предлагать',
            onPressed: () => hidden ? repo.undismiss(movie.id, mediaType: _mediaType) : repo.dismiss(movie),
            icon: Icon(
              hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined,
              size: 20,
              color: hidden ? AppColors.gold : AppColors.textDim,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabs() => Column(
    children: [
      Wrap(
        spacing: 16,
        children: [
          for (final info in [false, true])
            Semantics(
              selected: info == _showInfo,
              child: InkWell(
                onTap: () => setState(() => _showInfo = info),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        width: 3,
                        color: info == _showInfo ? AppColors.gold : Colors.transparent,
                      ),
                    ),
                  ),
                  child: Text(
                    info ? 'О сериале и оценка' : 'Серии',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: info == _showInfo ? AppColors.text : AppColors.textDim,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      const SizedBox(height: 18),
    ],
  );

  Widget _buildInfo(MovieDetails details) {
    final movie = details.movie;
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (movie.overview.isNotEmpty) ...[
          const _SectionTitle('Сюжет'),
          const SizedBox(height: 12),
          Text(movie.overview, style: TextStyle(color: AppColors.text, fontSize: 15, height: 1.55)),
        ],
        if (movie.director != null) ...[
          const SizedBox(height: 12),
          Text('Режиссёр  ·  ${movie.director}', style: TextStyle(color: AppColors.textDim)),
        ],
        if (details.studios.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            details.studios.map((s) => s.name).join('  ·  '),
            style: TextStyle(color: AppColors.textDim, fontSize: 13),
          ),
        ],
      ],
    );
    final rating = _RatingBlock(
      key: _ratingKey,
      movie: movie,
      initialRating: details.userRating,
      initialReview: details.userReview,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (MediaQuery.sizeOf(context).width >= 950 && movie.overview.isNotEmpty)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: info),
              const SizedBox(width: 32),
              SizedBox(width: 480, child: rating),
            ],
          )
        else ...[
          info,
          const SizedBox(height: 18),
          rating,
        ],
        if (details.cast.isNotEmpty) ...[
          const SizedBox(height: 28),
          const _SectionTitle('В ролях'),
          const SizedBox(height: 14),
          _buildCast(details),
        ],
      ],
    );
  }

  Widget _buildCast(MovieDetails details) {
    return SizedBox(
      height: 100 + MediaQuery.textScalerOf(context).scale(48),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: details.cast.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (context, i) {
          final person = details.cast[i];
          return SizedBox(
            width: 84,
            child: InkWell(
              borderRadius: BorderRadius.circular(AppRadius.small),
              // Тап по лицу открывает человека: что из просмотренного с ним
              // связано и что ещё можно посмотреть.
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) =>
                      PersonScreen(personId: person.id, name: person.name, profilePath: person.profilePath),
                ),
              ),
              child: Column(
                children: [
                  ClipOval(
                    child: SizedBox(
                      height: 84,
                      width: 84,
                      child: person.photoUrl == null
                          ? Container(
                              color: AppColors.surface,
                              alignment: Alignment.center,
                              child: Icon(Icons.person_outline, size: 30, color: AppColors.textDim),
                            )
                          : NetImage(
                              imageUrl: person.photoUrl!,
                              fit: BoxFit.cover,
                              placeholder: (_, _) => Container(color: AppColors.surface),
                              errorWidget: (_, _, _) => Container(color: AppColors.surface),
                            ),
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    person.name,
                    maxLines: 2,
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppColors.text,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      height: 1.2,
                    ),
                  ),
                  if (person.character.isNotEmpty)
                    Text(
                      person.character,
                      maxLines: 1,
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: AppColors.textDim, fontSize: 10),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildSeasonHeader(MovieDetails details) {
    final series = context.watch<SeriesRepository>();
    final total = _episodes.length;
    final seen = _episodes.where((e) => series.isSeen(widget.movie.id, _season, e.episodeNumber)).length;
    final allSeen = total > 0 && seen == total;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            PopupMenuButton<int>(
              tooltip: 'Выбрать сезон',
              initialValue: _season,
              onSelected: (value) {
                if (value == _season) return;
                _season = value;
                _playingEpisode = null;
                _loadSeason();
              },
              itemBuilder: (_) => [
                for (final season in details.realSeasons)
                  CheckedPopupMenuItem<int>(
                    value: season.seasonNumber,
                    checked: season.seasonNumber == _season,
                    child: Text('Сезон ${season.seasonNumber}  ·  ${season.episodeCount} эп.'),
                  ),
              ],
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  border: Border.all(color: AppColors.border),
                  borderRadius: BorderRadius.circular(AppRadius.small),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(child: Text('Сезон $_season', style: Theme.of(context).textTheme.titleSmall)),
                    const SizedBox(width: 8),
                    const Icon(Icons.expand_more_rounded, size: 20),
                  ],
                ),
              ),
            ),
            if (total > 0) ...[
              Text('$seen из $total', style: TextStyle(color: allSeen ? AppColors.green : AppColors.textDim)),
              TextButton.icon(
                onPressed: () => _toggleSeason(!allSeen),
                icon: Icon(allSeen ? Icons.remove_done_rounded : Icons.done_all_rounded, size: 19),
                label: Text(allSeen ? 'Снять отметки' : 'Весь сезон'),
              ),
            ],
          ],
        ),
        const SizedBox(height: 16),
        if (_loadingSeason)
          const LinearProgressIndicator()
        else if (total == 0)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_seasonFailed ? 'Не удалось загрузить серии' : 'В этом сезоне пока нет серий'),
              TextButton.icon(
                onPressed: _loadSeason,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Обновить'),
              ),
            ],
          )
        else
          LinearProgressIndicator(
            value: seen / total,
            color: allSeen ? AppColors.green : AppColors.gold,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            semanticsLabel: 'Просмотрено серий',
          ),
        const SizedBox(height: 16),
      ],
    );
  }

  // Высота строки зависит от описаний. При раскрытии серии соседние
  // строки сдвигаются, и длинный текст не упирается в границы сетки.
  Widget _buildEpisodes(double width) {
    final series = context.watch<SeriesRepository>();
    final id = widget.movie.id;
    final last = series.progressOf(id);
    final current = last?.season == _season ? last?.episode : null;
    final columns = (width / 295).floor().clamp(1, 3);
    final cardWidth = (width - 16 * (columns - 1)) / columns;
    return SliverList.builder(
      itemCount: (_episodes.length / columns).ceil(),
      itemBuilder: (context, row) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Wrap(
          spacing: 16,
          runSpacing: 16,
          children: [
            for (final episode in _episodes.skip(row * columns).take(columns))
              SizedBox(
                key: ValueKey((_season, episode.episodeNumber)),
                width: cardWidth,
                child: EpisodeCard(
                  episode: episode,
                  isPlaying: current == episode.episodeNumber,
                  watched: series.isSeen(id, _season, episode.episodeNumber),
                  onToggleWatched: () => _toggleEpisode(episode),
                  onPlay: () => _openPlayer(episode: episode.episodeNumber),
                  onDownload: kIsWeb ? null : () => _download(episode.episodeNumber),
                  downloaded: _saved.containsKey(_target(episode.episodeNumber).key),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildSimilar() {
    return SizedBox(
      height: 250,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _similar.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (context, i) => SizedBox(
          width: 130,
          child: PosterCard(
            title: _similar[i].title,
            subtitle: _similar[i].shortMeta,
            imageUrl: _similar[i].posterUrl,
            onTap: () => Navigator.of(
              context,
            ).pushReplacement(MaterialPageRoute(builder: (_) => MovieDetailScreen(movie: _similar[i]))),
          ),
        ),
      ),
    );
  }

  // ─── Плеер и трейлер ────────────────────────────────────────────────

  /// Плеер открывается внутри приложения, с блокировкой рекламы.
  ///
  /// Там, где встроенного WebView нет (Linux), остаётся прежнее поведение —
  /// внешний браузер: лучше открыть у соседа, чем не открыть вовсе.
  Future<void> _openPlayer({int? episode, bool findDownload = false, String? provider}) async {
    // Главная кнопка у начатого сериала — «Продолжить»: она ведёт на
    // запомненную серию, даже если в списке сейчас выбран другой сезон.
    final last = episode == null && _mediaType == 'tv'
        ? context.read<SeriesRepository>().progressOf(widget.movie.id)
        : null;
    final selectedSeason = last?.season ?? _season;
    final selectedEpisode = episode ?? last?.episode ?? _playingEpisode ?? 1;

    final series = context.read<SeriesRepository>();
    final movie = _details?.movie ?? widget.movie;
    void remember(int season, int episode, String source) {
      if (!mounted) return;
      final changedSeason = _season != season;
      setState(() {
        _season = season;
        _playingEpisode = episode;
        _source = source;
      });
      if (_mediaType != 'tv') return;
      if (changedSeason) _loadSeason();
      series.recordOpen(
        showId: widget.movie.id,
        title: movie.title,
        posterPath: movie.posterPath,
        backdropPath: movie.backdropPath,
        season: season,
        episode: episode,
        source: source,
      );
    }

    final initialSource = provider ?? _source;
    if (!findDownload) remember(selectedSeason, selectedEpisode, initialSource);

    if (PlayerScreen.isSupported) {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => PlayerScreen(
            tmdbId: widget.movie.id,
            findDownload: findDownload,
            mediaType: _mediaType,
            originalTitle: _details?.originalTitle,
            imdbId: _details?.imdbId,
            minutes: _details?.runtime,
            source: initialSource,
            title: widget.movie.title,
            season: selectedSeason,
            episode: selectedEpisode,
            movie:
                _ratingKey.currentState?.savedMovie ??
                movie.copyWith(rating: _details?.userRating, review: _details?.userReview),
            onPlaybackChanged: findDownload ? null : remember,
            onRated: (rating) => _ratingKey.currentState?.updateRating(rating),
          ),
        ),
      );
      if (mounted && !kIsWeb) _loadDownloads();
      return;
    }

    final url = Config.embedUrl(
      initialSource,
      _mediaType,
      widget.movie.id,
      season: selectedSeason,
      episode: selectedEpisode,
    );
    final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Не удалось открыть плеер')));
    }
  }

  /// Трейлер играет в том же встроенном плеере, что и фильм.
  ///
  /// Ссылка ведёт на youtube.com/embed, а не на обычную страницу ролика:
  /// у страницы поверх видео висят «похожие», реклама и предложение открыть
  /// приложение — из-за них раньше и выкидывало наружу.
  Future<void> _openTrailer() async {
    if (_loadingTrailer) return;
    setState(() => _loadingTrailer = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final key = await context.read<DiscoverRepository>().trailerKey(widget.movie.id, _mediaType);
      if (!mounted) return;
      if (key == null) {
        messenger.showSnackBar(const SnackBar(content: Text('Трейлер не найден')));
        return;
      }

      if (PlayerScreen.isSupported) {
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => PlayerScreen(
              title: 'Трейлер · ${widget.movie.title}',
              youtubeId: key,
              movie: _details?.movie ?? widget.movie,
            ),
          ),
        );
        return;
      }

      await launchUrl(Uri.parse(Config.youtubeUrl(key)), mode: LaunchMode.externalApplication);
    } on ApiException {
      if (mounted) messenger.showSnackBar(const SnackBar(content: Text('Трейлер не найден')));
    } finally {
      if (mounted) setState(() => _loadingTrailer = false);
    }
  }
}

// ─── Мелкие части ─────────────────────────────────────────────────────

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) => Text(text, style: AppText.display(22, height: 1.2));
}

class _Score extends StatelessWidget {
  final String label;
  final double value;
  final int votes;

  const _Score(this.label, this.value, this.votes);

  @override
  Widget build(BuildContext context) => Tooltip(
    message: votes > 0 ? '$label · $votes голосов' : label,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.star_rounded, size: 18, color: AppColors.gold),
        const SizedBox(width: 3),
        Text(
          value.toStringAsFixed(1),
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.text),
        ),
        const SizedBox(width: 5),
        Text(label, style: TextStyle(fontSize: 12, color: AppColors.textDim)),
      ],
    ),
  );
}

/// Оценка с отзывом — как на сайте: цифры 1–10, окрашенные по значению.
class _RatingBlock extends StatefulWidget {
  final Movie movie;
  final int? initialRating;
  final String? initialReview;

  const _RatingBlock({super.key, required this.movie, this.initialRating, this.initialReview});

  @override
  State<_RatingBlock> createState() => _RatingBlockState();
}

class _RatingBlockState extends State<_RatingBlock> {
  late int? _rating = widget.initialRating;
  late final _review = TextEditingController(text: widget.initialReview ?? '');
  late int? _savedRating = widget.initialRating;
  late String? _savedReview = widget.initialReview;
  bool _saved = false;

  // В плеер берём только сохранённые значения. Черновик остаётся в поле отзыва.
  Movie get savedMovie => widget.movie.copyWith(rating: _savedRating, review: _savedReview);

  void updateRating(int rating) {
    setState(() {
      _rating = _savedRating = rating;
      _saved = _review.text.trim() == (_savedReview ?? '');
    });
  }

  @override
  void dispose() {
    _review.dispose();
    super.dispose();
  }

  static Color _colorFor(int n) {
    if (n >= 8) return AppColors.green;
    if (n >= 6) return AppColors.gold;
    if (n >= 4) return const Color(0xFFC98A4C);
    return AppColors.red;
  }

  Future<void> _save() async {
    final rating = _rating;
    if (rating == null) return;
    final review = _review.text.trim();
    await context.read<MovieRepository>().rate(widget.movie, rating, review: review.isEmpty ? null : review);
    if (!mounted) return;
    setState(() {
      _savedRating = rating;
      _savedReview = review;
      _saved = _rating == rating && _review.text.trim() == review;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SectionTitle('Моя оценка'),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, box) {
              final count = box.maxWidth >= 434 ? 10 : 5;
              final cell = ((box.maxWidth + 6) / count - 6).clamp(30.0, 56.0);
              return Wrap(
                spacing: 6,
                runSpacing: 6,
                children: List.generate(10, (i) {
                  final n = i + 1;
                  final active = _rating == n;
                  final color = _colorFor(n);
                  return GestureDetector(
                    onTap: () => setState(() {
                      _rating = n;
                      _saved = false;
                    }),
                    child: Container(
                      height: math.max(42, MediaQuery.textScalerOf(context).scale(24)),
                      width: cell,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: active ? color : AppColors.bg,
                        border: Border.all(color: active ? color : AppColors.border),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Text(
                        '$n',
                        style: TextStyle(
                          color: active ? AppColors.bg : AppColors.textDim,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  );
                }),
              );
            },
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _review,
            minLines: 2,
            maxLines: 5,
            style: TextStyle(color: AppColors.text, fontSize: 14),
            decoration: const InputDecoration(hintText: 'Написать отзыв (необязательно)…'),
            onChanged: (_) => setState(() => _saved = false),
          ),
          const SizedBox(height: 12),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton(
                onPressed: _rating == null ? null : _save,
                child: Text(_saved ? 'Сохранено' : 'Сохранить оценку'),
              ),
              if (_saved) ...[
                const SizedBox(width: 10),
                Icon(Icons.check_circle, color: AppColors.green, size: 18),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
