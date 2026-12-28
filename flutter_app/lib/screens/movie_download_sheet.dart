part of 'offline_screen.dart';

Future<void> _credits(BuildContext context, Uri page) async {
  try {
    if (await launchUrl(page, mode: LaunchMode.externalApplication)) return;
  } catch (_) {}
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: SelectableText(page.toString())));
  }
}

Future<SavedMovie?> showMovieDownload(
  BuildContext context, {
  required DownloadTarget target,
  required MovieFiles library,
  VoidCallback? watch,
  VoidCallback? findInPlayer,
  ValueChanged<String>? findOriginal,
  PlayerMedia? media,
  VideoChoice? incoming,
  bool playing = false,
  String? provider,
  DownloadCatalog Function()? catalog,
}) async {
  final saved = await showModalBottomSheet<SavedMovie>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: AppColors.sheet,
    constraints: const BoxConstraints(maxWidth: 580),
    builder: (_) => MovieDownloadSheet(
      target: target,
      library: library,
      watch: watch,
      findInPlayer: findInPlayer,
      findOriginal: findOriginal,
      media: media,
      catalog: catalog,
      incoming: incoming,
      playing: playing,
      provider: provider,
    ),
  );
  if (saved != null && context.mounted) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('${saved.title} · сохранено'),
          action: SnackBarAction(
            label: 'Смотреть',
            onPressed: () {
              if (context.mounted) playSavedMovie(context, saved);
            },
          ),
        ),
      );
  }
  return saved;
}

class MovieDownloadSheet extends StatefulWidget {
  final DownloadTarget target;
  final MovieFiles library;
  final DownloadCatalog Function()? catalog;
  final MovieTransfer Function()? transfer;
  final bool? preferEnglish;
  final bool playing;
  final VideoChoice? incoming;
  final String? provider;
  final VoidCallback? watch;
  final VoidCallback? findInPlayer;
  final ValueChanged<String>? findOriginal;
  final PlayerMedia? media;
  const MovieDownloadSheet({
    super.key,
    required this.target,
    required this.library,
    this.catalog,
    this.transfer,
    this.preferEnglish,
    this.playing = false,
    this.incoming,
    this.provider,
    this.watch,
    this.findInPlayer,
    this.findOriginal,
    this.media,
  });
  @override
  State<MovieDownloadSheet> createState() => _MovieDownloadSheetState();
}

class _MovieDownloadSheetState extends State<MovieDownloadSheet> {
  DownloadCatalog? catalog;
  DownloadResults results = const DownloadResults();
  DownloadOffer? offer;
  DownloadOffer? siteOffer;
  VideoSite? site;
  VideoChoice? video;
  final selected = <CaptionChoice>{};
  bool _pickedLanguage = false;
  bool get _english => widget.preferEnglish ?? true;
  bool get _vidSrc => const {'vidsrc_sh', 'vidsrc'}.contains(widget.provider);
  late final DownloadOffer? incoming = widget.incoming == null
      ? null
      : DownloadOffer('', [widget.incoming!], const [], source: VideoSource.player);
  bool loading = true, failed = false, more = false, manual = false;
  String? issue;
  MovieTransfer? job;
  MovieTransfer? export;
  int received = 0;
  int? length;

  List<DownloadOffer> get _offers =>
      incoming != null ? [incoming!] : [?siteOffer, ?widget.media?.value, ...results.offers];

  Future<void> _searchSite(VideoSite provider) async {
    final next = await _pickSite(context, provider, widget.target);
    if (next == null || !mounted) return;
    setState(() {
      site = provider;
      siteOffer = next;
      _choose(next);
    });
  }

  Widget _availability() {
    final tracks = offer == null ? results.subtitles : results.forOffer(offer!);
    final played =
        widget.playing &&
        (siteOffer == null || siteOffer != offer) &&
        (offer == null || offer?.source == VideoSource.player);
    final chosen = selected.map((c) => c.language.toUpperCase()).join(' · ');
    final codes = tracks.map((c) => c.language.toUpperCase()).take(3).join(' · ');
    final detected = offer != null && video != null;
    Widget row(String label, String state, {bool confirmed = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 4,
            child: Text(label, style: TextStyle(color: AppColors.textDim, fontSize: 13)),
          ),
          Expanded(
            flex: 6,
            child: Text(
              state,
              textAlign: TextAlign.right,
              style: TextStyle(
                color: confirmed ? AppColors.green : AppColors.text,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
    return Container(
      decoration: BoxDecoration(color: AppColors.surfaceHigh, borderRadius: BorderRadius.circular(14)),
      margin: const EdgeInsets.only(bottom: 15),
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          row('Просмотр', played ? 'Видео запущено' : 'Не подтверждено', confirmed: played),
          row(
            'Файл',
            detected
                ? 'Есть ссылка'
                : loading
                ? 'Ищем…'
                : 'Не найден',
          ),
          row('Язык звука', 'Не подтверждено'),
          row(
            'Текстовые дорожки',
            offer == null && codes.isNotEmpty
                ? 'Отдельно · $codes'
                : chosen.isNotEmpty
                ? 'Выбраны · $chosen'
                : loading
                ? 'Ищем…'
                : tracks.isEmpty
                ? 'Не найдены'
                : 'Не выбраны',
          ),
        ],
      ),
    );
  }

  Widget _sites() => Wrap(
    spacing: 10,
    runSpacing: 4,
    children: [
      if (widget.findOriginal != null)
        PopupMenuButton<String>(
          enabled: export == null,
          tooltip: 'Поиск плеера с английским звуком',
          onSelected: (key) {
            Navigator.pop(context);
            widget.findOriginal!(key);
          },
          itemBuilder: (_) => [
            const PopupMenuItem<String>(
              enabled: false,
              child: Text('Проверьте язык звука и субтитров в плеере. Скачать можно, если доступен файл.'),
            ),
            for (final entry in Config.originalSources.entries)
              PopupMenuItem(value: entry.key, child: Text(entry.value)),
          ],
          child: Container(
            constraints: const BoxConstraints(minHeight: 46),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.gold.withValues(alpha: .12),
              borderRadius: BorderRadius.circular(22),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.language_rounded, color: AppColors.gold, size: 18),
                const SizedBox(width: 6),
                const Flexible(child: Text('Искать на английском', style: TextStyle(fontSize: 14))),
                const Icon(Icons.expand_more_rounded, size: 18),
              ],
            ),
          ),
        ),
      for (final provider in VideoSite.values)
        OutlinedButton.icon(
          onPressed: export == null ? () => _searchSite(provider) : null,
          icon: const Icon(Icons.search_rounded, size: 18),
          label: Text(provider.title),
        ),
    ],
  );

  void _syncMedia() {
    if (!mounted || widget.media == null || job != null || export != null || manual || incoming != null) {
      return;
    }
    final next = widget.media?.value;
    if (offer != null && (offer == siteOffer || offer!.source != VideoSource.player)) {
      setState(() {});
      return;
    }
    setState(() {
      if (next == null) {
        offer = null;
        video = null;
        selected.clear();
        if (results.offers.isNotEmpty) _choose(results.offers.first);
      } else {
        final previous = video;
        _choose(next);
        if (previous != null && next.videos.contains(previous)) video = previous;
      }
    });
  }

  @override
  void initState() {
    super.initState();
    widget.media?.addListener(_syncMedia);
    if ((incoming ?? widget.media?.value) case final detected?) _choose(detected);
    _lookup();
  }

  @override
  void dispose() {
    widget.media?.removeListener(_syncMedia);
    catalog?.close();
    job?.cancel();
    export?.cancel();
    super.dispose();
  }

  Future<void> _lookup() async {
    final current = widget.catalog?.call() ?? DownloadCatalog();
    catalog = current;
    try {
      final result = incoming == null
          ? await current.search(widget.target)
          : await current.captionsFor(widget.target);
      if (!mounted) return;
      results = result;
      if (offer == null && _offers.isNotEmpty) {
        _choose(_offers.first);
      } else if (offer != null && _english && !_pickedLanguage && job == null) {
        _selectTracks(offer!);
      }
    } catch (_) {
      failed = true;
    } finally {
      current.close();
      catalog = null;
      if (mounted) setState(() => loading = false);
    }
  }

  void _selectTracks(DownloadOffer match) {
    final wanted = offer == null ? {'ru'} : selected.map((t) => t.language).toSet();
    final tracks = results.forOffer(match);
    selected.clear();
    if (_english && !_pickedLanguage) {
      final en = tracks.where((t) => t.language == 'en').firstOrNull;
      if (en != null) selected.add(en);
      return;
    }
    for (final language in wanted) {
      final track = tracks.where((t) => t.language == language).firstOrNull;
      if (track != null && (offer != null || !track.external)) selected.add(track);
    }
  }

  void _choose(DownloadOffer match) {
    _selectTracks(match);
    offer = match;
    more = false;
    issue = null;
    video =
        match.videos.where((v) => v.title == '720p' || v.title == '1080p').lastOrNull ??
        match.videos.where((v) => !v.title.startsWith('Оригинал')).firstOrNull ??
        match.videos.first;
  }

  String _size(int bytes) => bytes >= 1073741824
      ? '${(bytes / 1073741824).toStringAsFixed(1)} ГБ'
      : '${(bytes / 1048576).toStringAsFixed(bytes < 10485760 ? 1 : 0)} МБ';

  Future<void> _save() async {
    if (job != null || video == null) return;
    final transfer = widget.transfer?.call() ?? MovieTransfer();
    setState(() {
      job = transfer;
      issue = null;
      length = null;
      received = 0;
    });
    final timer = Stopwatch()..start();
    try {
      final item = await transfer.save(
        widget.library,
        title: widget.target.name,
        mediaKey: widget.target.key,
        sourceFile: offer!.source == VideoSource.player ? null : offer!.file,
        source: offer!.source,
        expectedMinutes: widget.target.minutes,
        video: video is SiteVideo || video is BrowserVideo ? video! : video!.url,
        tracks: selected.toList(),
        progress: (n, total) {
          if (!mounted || timer.elapsedMilliseconds < 150) return;
          timer.reset();
          setState(() {
            received = n;
            length = total;
          });
        },
      );
      if (mounted) Navigator.pop(context, item);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        job = null;
        issue = transfer.stopped
            ? 'Загрузка отменена'
            : e is FormatException
            ? e.message
            : e is FileSystemException
            ? 'Проверьте свободное место на устройстве.'
            : 'Не удалось скачать файл. Проверьте подключение и попробуйте ещё раз.';
      });
    }
  }

  Future<void> _saveSubtitle(CaptionChoice track) async {
    if (export != null) return;
    final transfer = widget.transfer?.call() ?? MovieTransfer();
    setState(() {
      export = transfer;
      issue = null;
    });
    try {
      final text = await transfer.subtitleVtt(track);
      if (!mounted || transfer.stopped) return;
      const group = XTypeGroup(label: 'Субтитры WebVTT', extensions: ['vtt']);
      final name = widget.target.name
          .replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1f]'), ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      final file = await getSaveLocation(
        suggestedName: '${name.characters.take(110)}.${track.language}.vtt',
        acceptedTypeGroups: const [group],
      );
      if (file == null || !mounted || transfer.stopped) return;
      await File(file.path).writeAsString(text, flush: true);
      if (mounted) issue = '${track.title} субтитры сохранены';
    } catch (e) {
      if (mounted) {
        issue = transfer.stopped
            ? null
            : e is FormatException
            ? e.message
            : 'Не удалось сохранить субтитры. Повторите попытку.';
      }
    } finally {
      if (mounted) setState(() => export = null);
    }
  }

  Widget _empty() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        _vidSrc
            ? 'Скачать через VidSrc'
            : failed
            ? 'Не удалось проверить доступность'
            : results.unavailable.any((s) => s != 'OpenSubtitles')
            ? 'Поиск завершён не во всех источниках'
            : 'Нет файла для скачивания',
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 8),
      Text(
        failed
            ? 'Проверьте подключение и повторите поиск.'
            : _vidSrc
            ? 'Запустите видео и нажмите ↓ рядом с шестерёнкой. Выберите качество и пройдите проверку, если её запросит VidSrc. Когда плеер передаст файл, мы подберём английские субтитры.'
            : widget.media != null
            ? 'Плеер пока не запросил подходящее видео. Запустите воспроизведение или смените источник. Когда появится поток, значок загрузки станет золотым.'
            : 'Выберите сервис и откройте запись. Проверим качество и предложим субтитры.',
        style: TextStyle(color: AppColors.textDim, height: 1.4),
      ),
      if (_vidSrc) ...[
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.play_arrow_rounded),
          label: const Text('Вернуться к плееру'),
        ),
      ],
      if (results.unavailable.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            'Нет ответа от ${results.unavailable.join(', ')}',
            style: TextStyle(color: AppColors.textDim),
          ),
        ),
      if (widget.media == null) ...[const SizedBox(height: 10), _sites()],
      if (results.subtitles.isNotEmpty) ...[
        const SizedBox(height: 18),
        const Text('Субтитры для вашего видео', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Text(
          'OpenSubtitles · ${results.subtitles.map((s) => s.title).join(' · ')}',
          style: TextStyle(color: AppColors.textDim),
        ),
        if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) ...[
          const SizedBox(height: 10),
          Text('Сохранить отдельно в формате VTT', style: TextStyle(color: AppColors.textDim, fontSize: 13)),
          if (export != null) ...[
            const SizedBox(height: 10),
            const LinearProgressIndicator(),
            TextButton(onPressed: export!.cancel, child: const Text('Отменить загрузку')),
          ] else
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final track in results.subtitles)
                  OutlinedButton.icon(
                    onPressed: () => _saveSubtitle(track),
                    icon: const Icon(Icons.download_rounded, size: 18),
                    label: Text(track.title),
                  ),
              ],
            ),
          if (issue != null) Text(issue!, style: TextStyle(color: AppColors.gold)),
        ],
      ],
      const SizedBox(height: 18),
      if (failed || results.unavailable.isNotEmpty)
        FilledButton.icon(
          onPressed: export != null
              ? null
              : () {
                  setState(() {
                    loading = true;
                    failed = false;
                    issue = null;
                  });
                  _lookup();
                },
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('Повторить поиск'),
        ),
      if (widget.findInPlayer != null) ...[
        FilledButton.icon(
          onPressed: () {
            Navigator.pop(context);
            widget.findInPlayer!();
          },
          icon: const Icon(Icons.manage_search_rounded),
          label: const Text('Найти поток в плеере'),
        ),
        const SizedBox(height: 6),
      ],
      if (widget.watch != null)
        FilledButton.tonalIcon(
          onPressed: () {
            Navigator.pop(context);
            widget.watch!();
          },
          icon: const Icon(Icons.play_arrow_rounded),
          label: const Text('Смотреть онлайн'),
        ),
      TextButton(
        onPressed: export != null ? null : () => setState(() => manual = true),
        child: const Text('Добавить свой файл или ссылку'),
      ),
    ],
  );

  Widget _settings(DownloadOffer match) {
    final tracks = results.forOffer(match);
    final shown = tracks.indexed.where((entry) => more || entry.$1 < 3 || selected.contains(entry.$2));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_offers.length > 1) ...[
          const Text('Источник', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final option in _offers)
                ChoiceChip(
                  label: Text(option == siteOffer ? site!.title : option.source.label),
                  selected: option == match,
                  onSelected: (_) => setState(() => _choose(option)),
                ),
            ],
          ),
          const SizedBox(height: 18),
        ],
        if (match.source == VideoSource.player) ...[
          Text(
            incoming != null
                ? '${Config.watchSources[widget.provider] ?? 'Плеер'} · ${widget.target.name}'
                : '${match == siteOffer ? site!.title : 'Поток плеера'} · ${Uri.parse(video!.url).host}',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            'Сохраняйте видео, если источник разрешает загрузку. Доступность проверим при скачивании.',
            style: TextStyle(color: AppColors.textDim, fontSize: 13),
          ),
        ] else
          const Text('Качество', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final item in match.videos)
              ChoiceChip(
                showCheckmark: false,
                label: Text(item.title),
                selected: video == item,
                onSelected: (_) => setState(() {
                  video = item;
                  issue = null;
                }),
              ),
          ],
        ),
        const SizedBox(height: 18),
        const Text('Субтитры', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        if (loading) ...[
          const SizedBox(height: 8),
          const LinearProgressIndicator(),
          const SizedBox(height: 6),
          const Text('Ищем субтитры…'),
        ] else if (tracks.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            'Можно выбрать до четырёх языков. Первые включатся при запуске.',
            style: TextStyle(fontSize: 13, color: AppColors.textDim),
          ),
        ] else if (!_english || _pickedLanguage)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('У этой версии нет текстовых дорожек.', style: TextStyle(color: AppColors.textDim)),
          ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            FilterChip(
              label: const Text('Без субтитров'),
              selected: selected.isEmpty,
              onSelected: (_) => setState(() {
                _pickedLanguage = true;
                selected.clear();
              }),
            ),
            for (final (_, t) in shown)
              FilterChip(
                avatar: t.external ? const Icon(Icons.cloud_outlined, size: 16) : null,
                label: Text(t.title),
                selected: selected.contains(t),
                onSelected: selected.length == 4 && !selected.contains(t)
                    ? null
                    : (yes) => setState(() {
                        _pickedLanguage = true;
                        if (yes) {
                          selected.add(t);
                        } else {
                          selected.remove(t);
                        }
                        issue = null;
                      }),
              ),
          ],
        ),
        if (!loading && _english && !_pickedLanguage && selected.isEmpty) ...[
          Text(
            failed
                ? 'Не удалось проверить английские субтитры.'
                : 'Английских субтитров нет. Можно выбрать другую дорожку или скачать только видео.',
            style: TextStyle(color: AppColors.gold),
          ),
          if (incoming != null)
            TextButton(
              onPressed: () {
                setState(() {
                  loading = true;
                  failed = false;
                  issue = null;
                });
                _lookup();
              },
              child: const Text('Искать ещё раз'),
            ),
        ],
        if (tracks.any((t) => t.external))
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Дорожки с облаком найдены в OpenSubtitles. Таймкоды могут отличаться от вашей версии.',
              style: TextStyle(color: AppColors.textDim, fontSize: 13),
            ),
          ),
        if (tracks.length > 3)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => setState(() => more = !more),
              child: Text(more ? 'Свернуть' : 'Все языки · ${tracks.length}'),
            ),
          ),
        if (match.source != VideoSource.player)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => _credits(context, match.credits),
              icon: const Icon(Icons.open_in_new_rounded, size: 15),
              label: Text(
                '${match.source.label} · источник и лицензия',
                style: const TextStyle(fontSize: 12),
              ),
            ),
          ),
        const SizedBox(height: 10),
        if (issue != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(issue!, style: TextStyle(color: AppColors.gold)),
          ),
        if (video is BrowserVideo && (video as BrowserVideo).expired)
          FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Вернуться к плееру'))
        else
          FilledButton.icon(
            onPressed: loading && _english && !_pickedLanguage && selected.isEmpty ? null : _save,
            icon: const Icon(Icons.download_rounded),
            style: FilledButton.styleFrom(minimumSize: const Size(0, 50)),
            label: Text(
              !loading && _english && !_pickedLanguage && selected.isEmpty
                  ? 'Скачать без субтитров'
                  : video?.bytes == null
                  ? 'Скачать'
                  : 'Скачать · ≈ ${_size(video!.bytes!)}',
            ),
          ),
        if (widget.media == null) ...[const SizedBox(height: 12), _sites()],
        if (incoming == null)
          TextButton(
            onPressed: () => setState(() => manual = true),
            child: const Text('Добавить свой файл или ссылку'),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (manual) {
      return _AddMovie(
        target: widget.target,
        library: widget.library,
        title: widget.target.name,
        mediaKey: widget.target.key,
        suggestions: results.subtitles,
        searching: loading,
        back: manual
            ? () {
                setState(() => manual = false);
                _syncMedia();
              }
            : null,
      );
    }
    final ratio = length != null && length! > 0 ? (received / length!).clamp(0.0, 1.0) : null;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.target.series
                  ? 'СЕЗОН ${widget.target.season}   ·   СЕРИЯ ${widget.target.episode}'
                  : 'СКАЧАТЬ ФИЛЬМ',
              style: kEyebrowStyle.copyWith(color: AppColors.gold),
            ),
            const SizedBox(height: 6),
            Text(widget.target.title, style: AppText.display(24, height: 1.18)),
            const SizedBox(height: 20),
            if (job == null) _availability(),
            if (loading && offer == null) ...[
              const LinearProgressIndicator(),
              const SizedBox(height: 14),
              Text('Ищем полную версию и субтитры…', style: TextStyle(color: AppColors.textDim)),
              if (widget.media == null) _sites(),
              TextButton(
                onPressed: () => setState(() => manual = true),
                child: const Text('Добавить свой файл или ссылку'),
              ),
            ] else if (offer == null)
              _empty()
            else if (job == null)
              _settings(offer!)
            else ...[
              LinearProgressIndicator(value: ratio),
              const SizedBox(height: 14),
              Text(
                received == 0
                    ? 'Подготавливаем файлы…'
                    : '${_size(received)}${length == null ? '' : ' из ${_size(length!)}'}',
              ),
              const SizedBox(height: 6),
              Text(
                'Оставьте окно открытым до завершения загрузки.',
                style: TextStyle(color: AppColors.textDim),
              ),
              TextButton(onPressed: job!.cancel, child: const Text('Отменить загрузку')),
            ],
          ],
        ),
      ),
    );
  }
}
