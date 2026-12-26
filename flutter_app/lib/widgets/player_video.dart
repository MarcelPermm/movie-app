import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../core/ad_block.dart';
import '../core/player_host.dart';
import '../learning/lesson.dart';
import '../learning/video_captions.dart';
import 'net_image.dart';

/// Один экземпляр на открытый ролик. При повороте экрана, смене режима
/// или обновлении отметок сохраняем и WebView, и его текущую позицию.
class PlayerVideo extends StatefulWidget {
  final String embedUrl;
  final String? backdrop;
  final VoidCallback onBlocked;
  final VoidCallback? onSources;
  final StudyLanguage? language;
  final bool hold;
  final ValueChanged<VideoCaption?>? onCaption;

  const PlayerVideo({
    super.key,
    required this.embedUrl,
    this.backdrop,
    required this.onBlocked,
    this.onSources,
    this.language,
    this.hold = false,
    this.onCaption,
  });

  @override
  State<PlayerVideo> createState() => _PlayerVideoState();
}

class _PlayerVideoState extends State<PlayerVideo> {
  String? _pageUrl;
  Widget? _view;
  bool _loading = true;
  bool _failed = false;
  Timer? _timer;
  int _attempt = 0;
  int _recoveries = 0;
  InAppWebViewController? _controller;
  Timer? _captions;
  bool _polling = false;

  @override
  void didUpdateWidget(PlayerVideo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.language != widget.language || oldWidget.hold != widget.hold) _listen();
  }

  void _listen() {
    _captions?.cancel();
    if (kIsWeb || _controller == null || widget.onCaption == null) return;
    if (widget.language != null) {
      _captions = Timer.periodic(const Duration(milliseconds: 220), (_) => _readCaption());
    }
    _readCaption();
  }

  Future<void> _readCaption() async {
    final controller = _controller;
    if (_polling || controller == null || !mounted) return;
    final lang = widget.language;
    final hold = widget.hold;
    _polling = true;
    try {
      final value = await controller
          .evaluateJavascript(source: "window.__monkeyCues?.('${lang?.name ?? ''}', $hold) ?? null")
          .timeout(const Duration(seconds: 2));
      if (mounted && _controller == controller && lang != null && lang == widget.language) {
        widget.onCaption?.call(VideoCaption.read(value));
      }
    } catch (_) {
      // Некоторые источники не предоставляют дорожку или время.
      if (mounted && _controller == controller && lang != null) widget.onCaption?.call(null);
    } finally {
      _polling = false;
      if (mounted && (widget.language != lang || widget.hold != hold)) _listen();
    }
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _captions?.cancel();
    _controller = null;
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    _captions?.cancel();
    _controller = null;
    final attempt = ++_attempt;
    _timer?.cancel();
    _timer = Timer(const Duration(seconds: 15), () {
      // Внешний iframe может быть уже интерактивен до события load.
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = _pageUrl == null;
      });
      if (!_failed) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Видео не появилось?'),
            action: SnackBarAction(
              label: 'Повторить',
              onPressed: () {
                if (mounted && attempt == _attempt) _load();
              },
            ),
          ),
        );
      }
    });
    setState(() {
      _loading = true;
      _failed = false;
      _pageUrl = null;
      _view = null;
    });
    final url = await PlayerHost.pageUrl(widget.embedUrl) ?? widget.embedUrl;
    if (!mounted || attempt != _attempt) return;
    setState(() {
      _pageUrl = url;
      _view = _buildWebView(url, attempt);
    });
  }

  void _onFailure(int attempt, WebResourceRequest request) {
    if (!mounted || attempt != _attempt) return;
    final top = request.isForMainFrame == true && _isOurTop(request.url);
    // A successful wrapper load says nothing about the embedded document.
    // Ignore failures of ad pixels, scripts, posters and other subresources.
    final frame = _wrapped && request.url.toString() == widget.embedUrl;
    if (!top && !frame) return;
    _timer?.cancel();
    setState(() => _failed = true);
  }

  /// Верхний кадр должен оставаться на странице, которую мы открыли.
  /// Плеер внутри iframe ходит по своим доменам как хочет.
  bool _isOurTop(WebUri? uri) {
    final host = uri?.host.toLowerCase() ?? '';
    if (host.isEmpty) return true; // about:blank и т. п.
    final ours = Uri.parse(_pageUrl ?? widget.embedUrl).host.toLowerCase();
    if (ours == '127.0.0.1' || ours == 'localhost') return host == ours;
    return _rootDomain(host) == _rootDomain(ours);
  }

  /// Открыта ли наша обёртка (а не источник напрямую).
  bool get _wrapped => _pageUrl != null && _pageUrl != widget.embedUrl;

  /// Отсекаем по списку рекламных доменов, а не по списку разрешённых:
  /// источники ходят на свои CDN, адреса которых меняются.
  bool _isAdHost(WebUri? uri) {
    final host = uri?.host.toLowerCase();
    if (host == null || host.isEmpty) return false;
    return AdBlock.blockedDomains.any((d) => host == d || host.endsWith('.$d'));
  }

  /// «player.videasy.to» → «videasy.to»
  static String _rootDomain(String host) {
    final parts = host.split('.');
    if (parts.length <= 2) return host;
    return parts.sublist(parts.length - 2).join('.');
  }

  Future<void> _backToPlayer() async {
    if (_recoveries >= 3) {
      _timer?.cancel();
      setState(() => _failed = true);
      return;
    }
    _recoveries++;
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final image = widget.backdrop;
    return ColoredBox(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (!_failed && _view != null) _view!,
          // Пока открыто меню или окно оценки, клики должны попадать
          // в Flutter, даже если под ним находится чужой iframe.
          if (kIsWeb && ModalRoute.isCurrentOf(context) == false)
            HtmlElementView.fromTagName(tagName: 'div', isVisible: false),
          if (_failed || _loading) ...[
            if (image != null)
              NetImage(imageUrl: image, aspect: 16 / 9, errorWidget: (_, _, _) => const SizedBox()),
            ColoredBox(
              color: const Color(0xBF050508),
              child: Center(
                child: _failed
                    ? SingleChildScrollView(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.videocam_off_outlined, color: Colors.white70, size: 32),
                            const SizedBox(height: 10),
                            const Text('Не удалось открыть плеер'),
                            TextButton.icon(
                              onPressed: () {
                                _recoveries = 0;
                                _load();
                              },
                              icon: const Icon(Icons.refresh_rounded),
                              label: const Text('Повторить'),
                            ),
                            if (widget.onSources != null)
                              TextButton(onPressed: widget.onSources, child: const Text('Проверить источники')),
                          ],
                        ),
                      )
                    : const CircularProgressIndicator(strokeWidth: 2.5),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildWebView(String initialUrl, int attempt) {
    // Windows-реализация плагина заметно моложе остальных: часть настроек
    // и обратных вызовов там не поддержана, и попытка их применить роняет
    // экран ошибкой разбора («type 'Null' is not a subtype of type String»).
    // Поэтому на Windows включаем только то, что там точно работает —
    // блокировка окон и переходов плюс скрипт на странице.
    final limited = !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

    return InAppWebView(
      key: ValueKey(attempt),
      // Только обычная загрузка по адресу: initialData на Windows не поддержан.
      initialUrlRequest: URLRequest(url: WebUri(initialUrl)),
      initialUserScripts: kIsWeb || widget.onCaption == null
          ? null
          : UnmodifiableListView([
              UserScript(
                groupName: 'monkey-captions',
                source: captionScript,
                injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
                forMainFrameOnly: false,
              ),
            ]),
      initialSettings: InAppWebViewSettings(
        // Реклама сначала не загружается…
        contentBlockers: limited ? const [] : AdBlock.rules,

        // …потом ей запрещают открывать окна…
        javaScriptCanOpenWindowsAutomatically: false,
        supportMultipleWindows: false,

        // Видео должно стартовать по кнопке в самом плеере, а не требовать
        // отдельного касания по WebView.
        mediaPlaybackRequiresUserGesture: false,
        allowsInlineMediaPlayback: true,
        iframeAllow: 'autoplay; fullscreen; encrypted-media; picture-in-picture',
        iframeAllowFullscreen: true,

        // Прозрачный фон на Windows давал белое полотно вместо чёрного,
        // пока страница грузится. Плееру прозрачность и не нужна.
        transparentBackground: false,
        useShouldOverrideUrlLoading: true,
        useOnDownloadStart: !limited,
      ),

      onLoadStop: (controller, url) async {
        if (!mounted || attempt != _attempt || _failed || !_isOurTop(url)) return;
        _timer?.cancel();
        setState(() => _loading = false);
        if (!kIsWeb) {
          _controller = controller;
          if (widget.language != null) _listen();
          try {
            await controller.evaluateJavascript(source: AdBlock.tamerScript);
          } catch (_) {
            // Страница может не разрешить выполнение скрипта.
          }
        }
      },
      onReceivedError: (_, request, _) => _onFailure(attempt, request),
      onReceivedHttpError: (_, request, _) => _onFailure(attempt, request),

      // Попытка открыть новое окно — почти всегда реклама. На Windows после
      // отказа плагин грузит её адрес в этот же WebView — такой переход
      // отменяет shouldOverrideUrlLoading.
      onCreateWindow: (_, _) async {
        if (mounted && attempt == _attempt) widget.onBlocked();
        return false;
      },

      shouldOverrideUrlLoading: (controller, action) async {
        final uri = action.request.url;

        // Известная рекламная сеть — отсекаем сразу.
        if (_isAdHost(uri)) {
          if (mounted && attempt == _attempt) widget.onBlocked();
          return NavigationActionPolicy.CANCEL;
        }

        // В обёртке плеер живёт внутри iframe, и верхний кадр ему не нужен:
        // любой уход окна со страницы-обёртки — реклама. Отменяем его сразу,
        // а не перезагружаем плеер потом — иначе видео начинается заново.
        // Признака клика тут не ждём: на Windows плагин его не передаёт, а
        // рекламное окно, от которого мы отказались в onCreateWindow, он
        // открывает прямо в этом же WebView — тоже переходом верхнего кадра.
        //
        // Без обёртки источник сам и есть верхний кадр: там отсекаем только
        // уход по клику, а свои редиректы плеера не трогаем.
        final leavesTop = action.isForMainFrame && !_isOurTop(uri);
        final byClick = action.hasGesture ?? false;
        if (leavesTop && (_wrapped || byClick)) {
          if (mounted && attempt == _attempt) widget.onBlocked();
          return NavigationActionPolicy.CANCEL;
        }

        return NavigationActionPolicy.ALLOW;
      },

      // Реклама всё-таки увела всё окно — возвращаем страницу с плеером.
      // Только для обёртки: сам плеер живёт в iframe и верхний кадр не
      // трогает, так что любой уход — чужой.
      onUpdateVisitedHistory: (controller, url, _) async {
        if (!_wrapped || url == null || _isOurTop(url)) return;
        if (!mounted || attempt != _attempt) return;
        widget.onBlocked();
        await _backToPlayer();
      },

      // Источники иногда подсовывают «скачать плеер» — не наш случай.
      onDownloadStartRequest: limited
          ? null
          : (_, _) async {
              if (mounted && attempt == _attempt) widget.onBlocked();
            },
    );
  }
}
