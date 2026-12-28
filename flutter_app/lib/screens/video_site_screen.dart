part of 'offline_screen.dart';

Future<DownloadOffer?> _pickSite(BuildContext context, VideoSite site, DownloadTarget target, {Uri? page}) =>
    Navigator.push<DownloadOffer>(
      context,
      MaterialPageRoute(
        builder: (_) => _VideoSiteScreen(site: site, target: target, initial: page),
      ),
    );

class _VideoSiteScreen extends StatefulWidget {
  final VideoSite site;
  final DownloadTarget target;
  final Uri? initial;
  const _VideoSiteScreen({required this.site, required this.target, this.initial});

  @override
  State<_VideoSiteScreen> createState() => _VideoSiteScreenState();
}

class _VideoSiteScreenState extends State<_VideoSiteScreen> {
  VideoSite get site => widget.site;
  late final search = site.search(widget.target);
  late final initial = widget.initial ?? search;
  late Uri? page = widget.initial;
  InAppWebViewController? controller;
  Map<Uri, String> matches = {};
  DownloadOffer? offer;
  SiteDownload? job;
  Uri? inspected;
  String? issue;
  bool restricted = false;
  Timer? retry, publicRetry;
  bool retried = false, loaded = false, checking = true, unavailable = false;
  int generation = 0;

  @override
  void dispose() {
    job?.cancel();
    retry?.cancel();
    publicRetry?.cancel();
    super.dispose();
  }

  Future<void> _open(Uri url) async {
    if (!mounted) return;
    publicRetry?.cancel();
    _reset(site.video(url));
    try {
      await controller?.loadUrl(urlRequest: URLRequest(url: WebUri(url.toString())));
    } catch (_) {
      if (mounted) setState(() => checking = false);
    }
  }

  void _reset(Uri? current) {
    job?.cancel();
    job = null;
    inspected = null;
    issue = null;
    restricted = false;
    generation++;
    retry?.cancel();
    setState(() {
      page = current;
      matches = {};
      offer = null;
      unavailable = false;
      checking = true;
      loaded = false;
    });
    retry = Timer(const Duration(seconds: 15), () {
      if (mounted) setState(() => checking = false);
    });
  }

  void _inspect() {
    if (!mounted) return;
    retry?.cancel();
    setState(() => checking = true);
    _read(++generation, 0);
  }

  Future<void> _formats(Uri current) async {
    if (job != null || current != page || unavailable || restricted) return;
    final task = SiteDownload();
    if (!task.available) return;
    setState(() {
      job = task;
      inspected = current;
      issue = null;
    });
    DownloadOffer? result;
    String? error;
    try {
      result = await task.lookup(site, current, widget.target);
      if (result == null) error = 'Нет подходящего открытого файла со звуком. Попробуйте другую запись.';
    } on FormatException catch (e) {
      error = e.message;
    } catch (_) {
      error = 'Не удалось проверить форматы. Попробуйте ещё раз.';
    }
    if (!mounted || job != task || current != page || unavailable || restricted) return;
    retry?.cancel();
    generation++;
    setState(() {
      job = null;
      checking = false;
      if (result != null) offer = result;
      issue = error;
    });
  }

  Future<void> _read(int id, int attempt) async {
    if (!mounted || id != generation) return;
    try {
      final raw = await controller
          ?.evaluateJavascript(source: videoSiteSnapshot)
          .timeout(const Duration(seconds: 4));
      if (!mounted || id != generation) return;
      final snapshot = raw is String ? jsonDecode(raw) : raw;
      if (snapshot is Map && snapshot['page'] is String && snapshot['rows'] is List) {
        final address = Uri.tryParse(snapshot['page']);
        if (address != null && site.owns(address)) {
          final current = site.video(address);
          final rows = snapshot['rows'] as List;
          final hidden = current != null && snapshot['unavailable'] == true;
          final limited = current != null && snapshot['restricted'] == true;
          final files = current == null || hidden || limited
              ? null
              : site.files(current, widget.target, rows);
          final hits = current == null ? site.matches(widget.target, rows) : <Uri, String>{};
          final finished =
              hidden || limited || files != null || hits.isNotEmpty || (current == null && rows.isNotEmpty);
          if (current != page || hidden || limited) {
            job?.cancel();
            job = null;
            inspected = null;
            issue = null;
          }
          setState(() {
            loaded = true;
            unavailable = hidden;
            restricted = limited;
            page = current;
            matches = hits;
            offer = files;
            checking = !finished;
          });
          if (current != null &&
              inspected != current &&
              !hidden &&
              !limited &&
              files == null &&
              attempt >= 1) {
            unawaited(_formats(current));
          }
          if (finished) return;
        }
      }
    } catch (_) {
      // WebView2 can invalidate the JS context while the site navigates.
    }
    if (!mounted || id != generation) return;
    if (attempt >= 6) {
      setState(() => checking = false);
    } else {
      retry = Timer(const Duration(milliseconds: 1200), () => _read(id, attempt + 1));
    }
  }

  String get _hint {
    if (!loaded && !checking) {
      return 'Страница не открылась. Повторите поиск или откройте сайт во внешнем браузере.';
    }
    if (page == null) {
      return matches.isEmpty
          ? 'Выберите видео. Проверим, доступен ли файл для скачивания.'
          : 'Похожи по названию и длительности';
    }
    if (unavailable) return 'Сервис закрыл доступ к этой записи. Выберите другую.';
    if (restricted) return 'Сервис ограничил скачивание этой записи. Выберите другую.';
    if (job != null) return 'Проверяем доступное качество и звуковую дорожку…';
    if (offer != null) return 'Доступно · ${offer!.videos.map((v) => v.title).join(' · ')}';
    if (issue != null) return issue!;
    if (checking) return 'Проверяем, есть ли ссылка на файл…';
    if (site == VideoSite.rutube && Platform.isWindows) {
      return 'Файл не найден. В браузере проверьте настройки плеера → Предзагрузка → Полная.';
    }
    if (Platform.isAndroid) {
      return 'Файл не найден. Откройте в ${site.title} и проверьте, есть ли кнопка «Скачать». Видео останется в сервисе.';
    }
    return 'Файл не найден. После запуска нажмите ↻ или выберите другую запись.';
  }

  @override
  Widget build(BuildContext context) {
    final external = page ?? search;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Text(site.title, overflow: TextOverflow.ellipsis),
        actions: [
          if (page != null)
            IconButton(tooltip: 'К поиску', onPressed: () => _open(search), icon: const Icon(Icons.search)),
          IconButton(
            tooltip: 'Проверить ещё раз',
            onPressed: job != null
                ? null
                : () {
                    inspected = null;
                    issue = null;
                    loaded ? _inspect() : _open(external);
                  },
            icon: const Icon(Icons.refresh_rounded),
          ),
          IconButton(
            tooltip: 'Открыть в сервисе',
            onPressed: () => _credits(context, external),
            icon: const Icon(Icons.open_in_new_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Container(
              color: AppColors.sheet,
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.target.name,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 3),
                  Text(
                    _hint,
                    style: TextStyle(fontSize: 13, color: AppColors.textDim),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (matches.isNotEmpty)
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final (i, match) in matches.entries.indexed)
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ActionChip(
                                avatar: Icon(Icons.play_arrow_rounded, color: AppColors.gold),
                                label: Text('${i + 1} · ${match.value}'),
                                onPressed: () => _open(match.key),
                              ),
                            ),
                        ],
                      ),
                    ),
                  if (offer != null && job == null)
                    FilledButton.icon(
                      onPressed: () => Navigator.pop(context, offer),
                      icon: const Icon(Icons.download_rounded),
                      label: const Text('К выбору субтитров'),
                    )
                  else if (!checking && job == null && (page != null || !loaded))
                    TextButton.icon(
                      onPressed: unavailable || restricted
                          ? () => _open(search)
                          : () => _credits(context, external),
                      icon: Icon(
                        unavailable || restricted ? Icons.search_rounded : Icons.open_in_new_rounded,
                        size: 18,
                      ),
                      label: Text(
                        unavailable || restricted
                            ? 'К результатам поиска'
                            : Platform.isAndroid
                            ? 'Открыть в ${site.title}'
                            : 'Открыть в браузере',
                      ),
                    ),
                ],
              ),
            ),
            if (checking || job != null) const LinearProgressIndicator(minHeight: 2),
            Expanded(
              child: InAppWebView(
                initialUrlRequest: URLRequest(url: WebUri(initial.toString())),
                initialSettings: InAppWebViewSettings(
                  useShouldOverrideUrlLoading: true,
                  supportMultipleWindows: Platform.isAndroid,
                  javaScriptCanOpenWindowsAutomatically: false,
                  mediaPlaybackRequiresUserGesture: true,
                  allowFileAccess: false,
                  allowContentAccess: false,
                  useOnDownloadStart: Platform.isAndroid,
                ),
                onWebViewCreated: (c) {
                  controller = c;
                  _reset(widget.initial);
                },
                onLoadStart: (_, uri) {
                  if (mounted && uri != null && site.owns(uri)) _reset(site.video(uri));
                },
                onLoadStop: (_, uri) {
                  if (uri != null && site.owns(uri)) _inspect();
                },
                onUpdateVisitedHistory: (_, uri, _) {
                  if (!mounted || uri == null || !site.owns(uri)) return;
                  _reset(site.video(uri));
                  _inspect();
                },
                shouldOverrideUrlLoading: (_, action) async {
                  final uri = action.request.url;
                  if (!action.isForMainFrame || (uri != null && site.owns(uri))) {
                    return NavigationActionPolicy.ALLOW;
                  }
                  // VK may first redirect a fresh WebView to its separate login
                  // site. Stay on the public video site and retry only once.
                  if (mounted && !retried && !loaded && site == VideoSite.vk && uri?.host == 'login.vk.ru') {
                    retried = true;
                    publicRetry = Timer(const Duration(milliseconds: 700), () => _open(initial));
                  }
                  return NavigationActionPolicy.CANCEL;
                },
                onCreateWindow: (_, action) async {
                  final uri = action.request.url;
                  final next = uri == null ? null : site.video(uri);
                  if (next != null) unawaited(_open(next));
                  return false;
                },
                onDownloadStartRequest: !Platform.isAndroid
                    ? null
                    : (_, request) async {
                        if (!mounted || unavailable || restricted || page == null) return;
                        final files = site.files(page!, widget.target, [
                          ['download', request.url.toString(), 0],
                        ]);
                        if (files != null) {
                          retry?.cancel();
                          generation++;
                          setState(() {
                            offer = files;
                            checking = false;
                          });
                        }
                      },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
