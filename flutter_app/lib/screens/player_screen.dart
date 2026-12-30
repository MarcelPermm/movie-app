import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/config.dart';
import '../core/playback_status.dart';
import '../core/player_host.dart';
import '../core/session.dart';
import '../learning/lesson.dart';
import '../learning/study_bar.dart';
import '../data/movie_repository.dart';
import '../models/movie.dart';
import '../offline/catalog.dart';
import '../offline/library.dart';
import '../offline/player_media.dart';
import '../theme.dart';
import '../widgets/net_image.dart';
import '../widgets/player_episodes.dart';
import '../widgets/player_video.dart';
import '../widgets/source_check.dart';
import '../widgets/rating_sheet.dart';
import 'offline_screen.dart';

/// Единый экран просмотра для фильмов, сериалов и трейлеров.
class PlayerScreen extends StatefulWidget {
  final int tmdbId;
  final String mediaType;
  final String title;
  final String? originalTitle, imdbId;
  final int? minutes;
  final bool findDownload;
  final Duration? startAt;

  /// Для сериала: какую серию открыть.
  final int season;
  final int episode;

  /// С какого источника начать (см. [Config.watchSources]).
  final String? source;
  final Future<String?> Function(String)? checkAddress;

  final Movie? movie;
  final ValueChanged<int>? onRated;
  final void Function(int season, int episode, String source)? onPlaybackChanged;

  /// Готовый адрес — на случай, если понадобится открыть чужую страницу.
  final String? directUrl;

  /// Идентификатор ролика на YouTube. Трейлеры открываются так, а не через
  /// [directUrl]: YouTube отказывается проигрывать ролик, если открыть
  /// адрес /embed напрямую — отвечает ошибкой 153, «ошибка настройки
  /// видеопроигрывателя». Ему нужна страница-источник, и мы её собираем.
  final String? youtubeId;

  const PlayerScreen({
    super.key,
    required this.title,
    this.originalTitle,
    this.imdbId,
    this.minutes,
    this.findDownload = false,
    this.startAt,
    this.tmdbId = 0,
    this.mediaType = 'movie',
    this.season = 1,
    this.episode = 1,
    this.source,
    this.checkAddress = PlayerHost.unresolvedHost,
    this.movie,
    this.onRated,
    this.onPlaybackChanged,
    this.directUrl,
    this.youtubeId,
  });

  /// Одна страница — значит переключать источники нечего.
  bool get isSingleSource => directUrl != null || youtubeId != null;

  /// Где встроенный WebView вообще доступен.
  ///
  /// Linux-сборки плагина нет, поэтому там остаётся внешний браузер.
  static bool get isSupported =>
      kIsWeb ||
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.macOS ||
      defaultTargetPlatform == TargetPlatform.windows;

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  late int _season = widget.season;
  late int _episode = widget.episode;
  late String _source = Config.watchSources.containsKey(widget.source)
      ? widget.source!
      : Config.defaultWatchSource;
  int _blocked = 0;
  int _retry = 0;
  late Duration? _position = widget.startAt;
  bool? _cinema;
  StudyLanguage? _language;
  final _study = GlobalKey<StudyBarState>();
  bool _holding = false;
  bool _switching = false;
  void _selectLanguage(StudyLanguage? lang) {
    setState(() {
      _language = lang;
      _holding = false;
    });
  }

  bool get _series => widget.mediaType == 'tv' && !widget.isSingleSource;
  bool get _hasPanel => _series || (!widget.isSingleSource && widget.movie != null);

  /// Адрес плеера источника (или встраиваемого ролика YouTube).
  String get _embedUrl {
    if (widget.youtubeId != null) return Config.youtubeEmbedUrl(widget.youtubeId!);
    return widget.directUrl ??
        Config.embedUrl(_source, widget.mediaType, widget.tmdbId, season: _season, episode: _episode);
  }

  bool _compatibilityMode = false;
  bool _inDownloads = false;
  final _media = PlayerMedia();
  late bool _finding = widget.findDownload;
  final _playback = <String, PlaybackStatus>{};
  final _downloadStatus = <String, DownloadStatus>{};
  Future<bool> Function()? _openQuality;
  bool get _vidSrc => _source == 'vidsrc_sh' || _source == 'vidsrc';
  void _foundMenu(Future<bool> Function() open) {
    _recordDownload(_source, DownloadStatus.menu);
    if (!_vidSrc) return;
    setState(() => _openQuality = open);
    if (_finding && !_inDownloads && ModalRoute.of(context)?.isCurrent == true) {
      _finding = false;
      _downloadButton();
    }
  }

  Future<void> _downloadButton() async {
    final open = _openQuality;
    final session = (_embedUrl, _retry);
    if (open != null && await open()) return;
    if (mounted && session == (_embedUrl, _retry)) await _downloads();
  }

  void _recordDownload(String key, DownloadStatus status) {
    if ((_downloadStatus[key]?.index ?? -1) < status.index) _downloadStatus[key] = status;
  }

  String get _nextKey => Config.nextWatchSource(_source);
  String get _nextLabel => Config.watchSources[_nextKey]!;
  void _switchSource() => _play(_season, _episode, _nextKey);

  void _recordStatus(PlaybackStatus status) {
    // Only remember observed results for the currently open film or episode.
    if (status != PlaybackStatus.paused) _playback[_source] = status;
  }

  void _onBlocked() {
    setState(() => _blocked++);
    if (_blocked != 1 ||
        _source != 'vidsrc_sh' ||
        _playback[_source] == PlaybackStatus.playing ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Всплывающее окно заблокировано. Если видео не началось, нажми ▶ ещё раз.'),
        duration: Duration(seconds: 3),
      ),
    );
  }

  @override
  void dispose() {
    _media.dispose();
    super.dispose();
  }

  void _observe(Uri uri) {
    if (!mounted || widget.isSingleSource) return;
    final hadVideo = _media.value != null;
    _media.observe(uri);
    if (_media.value != null) _recordDownload(_source, DownloadStatus.candidate);
    if (hadVideo || _media.value == null || !_finding || _inDownloads) return;
    final session = (_embedUrl, _retry);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          session == (_embedUrl, _retry) &&
          _media.value != null &&
          _finding &&
          ModalRoute.isCurrentOf(context) == true) {
        _downloads();
      }
    });
  }

  void _reload() {
    _media.clear();
    _openQuality = null;
    _retry++;
  }

  Future<void> _downloads([VideoChoice? incoming]) async {
    if (!mounted || _inDownloads || ModalRoute.of(context)?.isCurrent != true) return;
    final target = DownloadTarget(
      widget.tmdbId,
      widget.title,
      originalTitle: widget.originalTitle,
      imdbId: widget.imdbId,
      year: _series ? null : widget.movie?.releaseYear,
      minutes: _series ? null : widget.minutes,
      season: _series ? _season : null,
      episode: _series ? _episode : null,
    );
    final uid = context.read<MovieRepository>().session.userId;
    if (uid == null) return;
    final session = (_embedUrl, _retry);
    _inDownloads = true;
    if (incoming != null) _recordDownload(_source, DownloadStatus.offered);
    try {
      final library = await MovieFiles.forUser(uid);
      if (!mounted || session != (_embedUrl, _retry) || ModalRoute.isCurrentOf(context) != true) return;
      if (_finding) setState(() => _finding = false);
      final saved = await showMovieDownload(
        context,
        target: target,
        library: library,
        incoming: incoming,
        playing: _playback[_source] == PlaybackStatus.playing,
        provider: _source,
        media: _media,
      );
      if (mounted && saved != null && session == (_embedUrl, _retry)) {
        _recordDownload(_source, DownloadStatus.saved);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Не удалось открыть загрузки.')));
      }
    } finally {
      _inDownloads = false;
    }
  }

  Future<void> _checkSources() async {
    final key = await showDialog<String>(
      context: context,
      builder: (_) => SourceCheck(
        playback: Map.unmodifiable(_playback),
        downloads: Map.unmodifiable(_downloadStatus),
        embed: (key) =>
            Config.embedUrl(key, widget.mediaType, widget.tmdbId, season: _season, episode: _episode),
        onResult: (key, status) => _playback[key] = status,
        onDownload: _recordDownload,
      ),
    );
    if (!mounted || key == null) return;
    if (key == _source) {
      setState(_reload);
    } else {
      await _play(_season, _episode, key);
    }
  }

  Future<void> _play(int season, int episode, String source) async {
    if (season == _season && episode == _episode && source == _source) return;
    if (_switching) return;
    final bar = _study.currentState;
    if (bar != null && (season != _season || episode != _episode)) {
      _switching = true;
      try {
        await bar.finish();
      } finally {
        _switching = false;
      }
      if (!mounted) return;
    }
    _media.clear();
    setState(() {
      if (season != _season || episode != _episode) {
        _finding = false;
        _position = null;
        _playback.clear();
        _downloadStatus.clear();
      }
      _holding = false;
      _openQuality = null;
      _source = source;
      _season = season;
      _episode = episode;
      _blocked = 0;
    });
    widget.onPlaybackChanged?.call(season, episode, source);
  }

  Future<void> _openExternally() async {
    final messenger = ScaffoldMessenger.of(context);
    final url = widget.youtubeId == null
        ? (await PlayerHost.pageUrl(_embedUrl) ?? _embedUrl)
        : Config.youtubeUrl(widget.youtubeId!);
    if (!mounted) return;
    try {
      if (await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication)) return;
    } on Exception {
      // Обработчик внешних ссылок может быть недоступен.
    }
    if (mounted) messenger.showSnackBar(const SnackBar(content: Text('Не удалось открыть браузер')));
  }

  @override
  Widget build(BuildContext context) {
    final accent = AppTheme.spec.isDark ? AppColors.gold : const Color(0xffffb49c);
    final chrome = Theme.of(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppTheme.spec.isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Theme(
        data: ThemeData(
          useMaterial3: true,
          fontFamily: AppTheme.spec.bodyFont,
          colorScheme: ColorScheme.dark(
            primary: accent,
            onPrimary: Colors.black,
            surface: const Color(0xFF1B1B24),
          ),
          popupMenuTheme: PopupMenuThemeData(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.small)),
          ),
        ),
        child: Scaffold(
          backgroundColor: AppColors.bg,
          body: SafeArea(
            child: LayoutBuilder(
              builder: (context, box) {
                final w = box.maxWidth;
                final h = box.maxHeight;
                final side = _series && (w >= 940 || (w >= 620 && w > h * 1.35));
                final compact = h < 460;
                final cinema = !_hasPanel || (_cinema ?? (compact || (_series && side)));
                final doubleRow = w < 510 && !compact && !widget.isSingleSource;
                final header =
                    (doubleRow ? 48.0 : 0.0) +
                    math.max(
                      compact ? 48.0 : (w >= 700 ? 72.0 : 58.0),
                      MediaQuery.textScalerOf(context).scale(_series ? 42 : 26),
                    );
                final room = math.max(0.0, h - header);
                final studyHeight = _language == null ? 0.0 : math.min(w >= 850 ? 158.0 : 176.0, room * .46);
                final space = math.max(0.0, room - studyHeight);
                final panelWidth = side ? (w * .28).clamp(292.0, 410.0) : w;
                final videoHeight = side
                    ? space
                    : math.min(w * 9 / 16, math.max(space * .52, space - (_series ? 260 : 124)));
                final panelHeight = side ? room : space - videoHeight;
                final showPanel = !cinema && panelHeight > 104;
                return Stack(
                  children: [
                    // Путь к WebView не меняется при повороте и в режиме кино.
                    Positioned(
                      left: 0,
                      top: header,
                      bottom: studyHeight + (showPanel && !side ? panelHeight : 0),
                      right: showPanel && side ? panelWidth : 0,
                      child: PlayerVideo(
                        key: ValueKey((_embedUrl, _retry)),
                        embedUrl: _embedUrl,
                        sourceName: widget.isSingleSource ? null : Config.watchSources[_source],
                        startAt: _position,
                        onPosition: widget.isSingleSource || kIsWeb ? null : (value) => _position = value,
                        compatibilityMode: _compatibilityMode,
                        onSources: widget.isSingleSource || kIsWeb ? null : _checkSources,
                        checkAddress:
                            widget.isSingleSource || kIsWeb || defaultTargetPlatform != TargetPlatform.windows
                            ? null
                            : widget.checkAddress,
                        onAlternative: widget.isSingleSource ? null : _switchSource,
                        alternativeTitle: _nextLabel,
                        onStatus: widget.isSingleSource || kIsWeb ? null : _recordStatus,
                        onDownloadMenu: _foundMenu,
                        onVideoDownload: kIsWeb || widget.isSingleSource ? null : _downloads,
                        onMediaRequest: kIsWeb || widget.isSingleSource ? null : _observe,
                        onPlayerReset: () {
                          _media.clear();
                          setState(() => _openQuality = null);
                        },
                        language: _language,
                        hold: _holding,
                        onCaption: widget.isSingleSource
                            ? null
                            : (value) => _study.currentState?.receive(value),
                        backdrop: widget.movie?.backdropUrl,
                        onBlocked: _onBlocked,
                      ),
                    ),
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      height: header,
                      child: Theme(
                        data: chrome,
                        child: Material(
                          color: AppColors.surface,
                          shape: Border(bottom: BorderSide(color: AppColors.border)),
                          child: _header(w, cinema, panelHeight > 104, doubleRow),
                        ),
                      ),
                    ),
                    if (_language != null)
                      Positioned(
                        left: 0,
                        right: showPanel && side ? panelWidth : 0,
                        bottom: showPanel && !side ? panelHeight : 0,
                        height: studyHeight,
                        child: StudyBar(
                          key: _study,
                          user: context.read<Session?>()?.userId ?? 0,
                          language: _language!,
                          episode: '$_season:$_episode',
                          title: widget.title,
                          movieId: widget.tmdbId,
                          season: _series ? _season : null,
                          episodeNumber: _series ? _episode : null,
                          source: '$_source:$_retry',
                          onHold: (hold) {
                            if (mounted && hold != _holding) setState(() => _holding = hold);
                          },
                          onClose: () => _selectLanguage(null),
                        ),
                      ),
                    if (_hasPanel && panelHeight > 104)
                      Positioned(
                        bottom: 0,
                        right: 0,
                        width: panelWidth,
                        height: panelHeight,
                        child: Offstage(
                          offstage: !showPanel,
                          child: Theme(
                            data: chrome,
                            child: Material(
                              color: AppColors.surface,
                              shape: side
                                  ? Border(left: BorderSide(color: AppColors.border))
                                  : Border(top: BorderSide(color: AppColors.border)),
                              child: _series
                                  ? PlayerEpisodes(
                                      showId: widget.tmdbId,
                                      season: _season,
                                      episode: _episode,
                                      onPlay: (s, e) => _play(s, e, _source),
                                      onWatched: () => _study.currentState?.finish(),
                                      onClose: () => setState(() => _cinema = true),
                                    )
                                  : _MoviePanel(movie: widget.movie!, onRated: widget.onRated),
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(double width, bool cinema, bool canToggle, bool doubleRow) {
    final wide = width >= 670;
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final labels = width >= math.max(1220, 1220 * scale);
    final source = Config.watchSources[_source]!;
    final toggleLabel = _series
        ? (cinema ? 'Показать серии' : 'Скрыть серии')
        : (cinema ? 'О фильме' : 'Режим кино');
    Widget action(String label, IconData icon, VoidCallback onPressed) {
      if (!labels && (label != toggleLabel || width < math.max(970, 970 * scale))) {
        if (_series && label == toggleLabel) {
          return Tooltip(
            message: label,
            child: TextButton(
              onPressed: onPressed,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                foregroundColor: AppColors.text,
              ),
              child: Text(
                cinema ? 'Серии' : 'Скрыть',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ),
          );
        }
        return IconButton(tooltip: label, icon: Icon(icon), onPressed: onPressed);
      }
      return Padding(
        padding: const EdgeInsets.only(left: 6),
        child: TextButton.icon(
          style: TextButton.styleFrom(
            foregroundColor: label == toggleLabel ? AppColors.gold : AppColors.text,
            backgroundColor: label == toggleLabel ? AppColors.goldWash(.1) : AppColors.surfaceHigh,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.pill)),
            padding: const EdgeInsets.symmetric(horizontal: 14),
          ),
          icon: Icon(icon, size: 19),
          label: Text(label),
          onPressed: onPressed,
        ),
      );
    }

    final title = <Widget>[
      const BackButton(),
      if (wide) const SizedBox(width: 6),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              widget.title,
              overflow: TextOverflow.ellipsis,
              maxLines: 1,
              style: AppText.display(wide ? 21 : 17, height: 1.15),
            ),
            if (_finding)
              Text(
                'Нажмите Play для поиска потока',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: AppColors.gold, fontSize: 12),
              )
            else if (_series)
              Text(
                width < 380 ? 'S$_season · E$_episode' : 'Сезон $_season · Серия $_episode',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: AppColors.textDim, fontSize: 12, height: 1.4),
              ),
          ],
        ),
      ),
    ];
    final controls = <Widget>[
      if (!kIsWeb && !widget.isSingleSource)
        ValueListenableBuilder<DownloadOffer?>(
          valueListenable: _media,
          builder: (context, match, _) => IconButton(
            tooltip: _openQuality != null
                ? 'Скачать через VidSrc · английские субтитры'
                : match != null
                ? 'Скачать из плеера'
                : _finding
                ? 'Запустите видео для поиска потока'
                : 'Скачать фильм или серию',
            constraints: const BoxConstraints(minWidth: 38, minHeight: 40),
            visualDensity: VisualDensity.compact,
            onPressed: _downloadButton,
            color: match != null || _openQuality != null ? AppColors.gold : AppColors.text,
            icon: Icon(
              match != null || _openQuality != null
                  ? Icons.download_for_offline_rounded
                  : Icons.download_rounded,
            ),
          ),
        ),
      if (wide && _blocked > 0)
        Tooltip(
          message: 'Заблокировано попыток открыть рекламу',
          child: Row(
            children: [
              Icon(Icons.shield_outlined, color: AppColors.green, size: 16),
              Text(' $_blocked  ', style: TextStyle(fontSize: 12, color: AppColors.green)),
            ],
          ),
        ),
      if (!widget.isSingleSource)
        PopupMenuButton<String>(
          tooltip: 'Учить язык',
          onSelected: (value) => _selectLanguage(value == 'off' ? null : StudyLanguage.values.byName(value)),
          itemBuilder: (_) => [
            for (final lang in StudyLanguage.values)
              CheckedPopupMenuItem(value: lang.name, checked: _language == lang, child: Text(lang.title)),
            if (_language != null) const PopupMenuItem(value: 'off', child: Text('Выключить обучение')),
          ],
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: labels ? 14 : 8, vertical: 9),
            margin: const EdgeInsets.symmetric(horizontal: 2),
            decoration: BoxDecoration(
              color: _language == null ? AppColors.surfaceHigh : AppColors.goldWash(.12),
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.translate_rounded,
                  size: 19,
                  color: _language == null ? AppColors.text : AppColors.gold,
                ),
                if (labels) ...[
                  const SizedBox(width: 7),
                  Text(
                    _language?.title ?? 'Учить язык',
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                ],
              ],
            ),
          ),
        ),
      if (!widget.isSingleSource)
        PopupMenuButton<String>(
          tooltip: 'Источник видео',
          onSelected: (s) {
            if (s == 'next') {
              _switchSource();
            } else if (s == 'download') {
              _downloads();
            } else if (s == 'mode') {
              setState(() {
                _compatibilityMode = !_compatibilityMode;
                _reload();
                _holding = false;
              });
            } else if (s == 'check') {
              _checkSources();
            } else if (s == _source) {
              setState(_reload);
            } else {
              _play(_season, _episode, s);
            }
          },
          itemBuilder: (_) => [
            if (!wide) PopupMenuItem(value: 'next', child: Text('Переключить на $_nextLabel')),
            for (final item in Config.watchSources.entries)
              CheckedPopupMenuItem(value: item.key, checked: item.key == _source, child: Text(item.value)),
            if (!kIsWeb) const PopupMenuItem(value: 'check', child: Text('Проверить источники')),
            if (!kIsWeb) const PopupMenuItem(value: 'download', child: Text('Скачать')),
            if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
              PopupMenuItem(
                value: 'mode',
                child: Text(_compatibilityMode ? 'Основной режим Android' : 'Режим совместимости'),
              ),
            if (!wide && _blocked > 0) PopupMenuItem(enabled: false, child: Text('Заблокировано: $_blocked')),
          ],
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 4),
            padding: EdgeInsets.symmetric(horizontal: wide ? 14 : 8, vertical: 9),
            decoration: BoxDecoration(
              color: AppColors.surfaceHigh,
              border: Border.all(color: AppColors.border),
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (wide)
                  const Padding(
                    padding: EdgeInsets.only(right: 8),
                    child: Icon(Icons.dns_outlined, size: 16),
                  ),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: wide
                        ? 170
                        : width < 375
                        ? 68
                        : 88,
                  ),
                  child: Text(
                    source,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ),
                Icon(Icons.expand_more_rounded, size: 18, color: AppColors.textDim),
              ],
            ),
          ),
        ),
      if (wide && !widget.isSingleSource)
        IconButton(
          tooltip: 'Сменить источник · $_nextLabel',
          icon: const Icon(Icons.swap_horiz_rounded),
          onPressed: _switchSource,
        ),
      action(
        'Вернуться к плееру',
        Icons.refresh_rounded,
        () => setState(() {
          _holding = false;
          _reload();
        }),
      ),
      action('Открыть в браузере', Icons.open_in_new_rounded, _openExternally),
      if (_hasPanel && canToggle)
        action(
          toggleLabel,
          cinema
              ? (_series ? Icons.playlist_play_rounded : Icons.info_outline_rounded)
              : Icons.crop_16_9_rounded,
          () => setState(() => _cinema = !cinema),
        ),
    ];
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: wide ? 16 : 2),
      child: doubleRow
          ? Column(
              children: [
                Expanded(child: Row(children: title)),
                SizedBox(
                  height: 48,
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(mainAxisSize: MainAxisSize.min, children: controls),
                    ),
                  ),
                ),
              ],
            )
          : Row(
              children: [
                ...title,
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: width * .79),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(mainAxisSize: MainAxisSize.min, children: controls),
                  ),
                ),
              ],
            ),
    );
  }
}

class _MoviePanel extends StatefulWidget {
  final Movie movie;
  final ValueChanged<int>? onRated;
  const _MoviePanel({required this.movie, this.onRated});

  @override
  State<_MoviePanel> createState() => _MoviePanelState();
}

class _MoviePanelState extends State<_MoviePanel> {
  int? _rating;

  @override
  Widget build(BuildContext context) {
    final movie = widget.movie;
    final repo = context.watch<MovieRepository>();
    final watched = repo.watched.where((m) => m.id == movie.id && m.mediaType == movie.mediaType).firstOrNull;
    final rating = _rating ?? watched?.rating ?? movie.rating;
    final meta = [
      if (movie.releaseYear != null) '${movie.releaseYear}',
      ...movie.genres.take(3),
    ].join('  ·  ');
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1040),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (movie.posterUrl != null) ...[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadius.small),
                      child: SizedBox(
                        width: 52,
                        height: 78,
                        child: NetImage(
                          imageUrl: movie.posterUrl!,
                          errorWidget: (_, _, _) => const SizedBox(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(movie.title, style: AppText.display(23, height: 1.2)),
                        if (meta.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(meta, style: TextStyle(color: AppColors.textDim, fontSize: 13)),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.tonalIcon(
                    onPressed: () async {
                      final value = await pickRating(context, title: movie.title, current: rating);
                      if (value == null || !mounted) return;
                      setState(() => _rating = value);
                      repo.rate(movie, value, review: watched == null ? movie.review : watched.review);
                      widget.onRated?.call(value);
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.goldWash(.12),
                      foregroundColor: Theme.of(context).colorScheme.primary,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                    ),
                    icon: Icon(rating == null ? Icons.star_outline_rounded : Icons.star_rounded, size: 20),
                    label: Text(rating == null ? 'Оценить' : '$rating / 10'),
                  ),
                ],
              ),
              if (movie.overview.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Text(
                    movie.overview,
                    style: TextStyle(color: AppColors.textDim, fontSize: 15, height: 1.55),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
