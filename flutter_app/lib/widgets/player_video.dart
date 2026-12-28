import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../core/ad_block.dart';
import '../core/playback_status.dart';
import 'playback_position.dart';
import '../core/player_host.dart';
import '../core/player_page.dart';
import '../core/player_preferences.dart';
import '../learning/lesson.dart';
import '../learning/video_captions.dart';
import '../offline/browser_download.dart';
import '../offline/catalog.dart';
import 'net_image.dart';

/// Один экземпляр на открытый ролик. При повороте экрана, смене режима
/// или обновлении отметок сохраняем и WebView, и его текущую позицию.
class PlayerVideo extends StatefulWidget {
  final String embedUrl;
  final bool compatibilityMode;
  final String? backdrop;
  final VoidCallback onBlocked;
  final VoidCallback? onSources;
  final VoidCallback? onAlternative;
  final String? alternativeTitle;
  final ValueChanged<PlaybackStatus>? onStatus;
  final String? sourceName;
  final Duration? startAt;
  final ValueChanged<Duration>? onPosition;
  final ValueChanged<Future<bool> Function()>? onDownloadMenu;
  final bool diagnostic;
  final Future<String?> Function(String)? checkAddress;
  final Future<void> Function(VideoChoice)? onVideoDownload;
  final ValueChanged<Uri>? onMediaRequest;
  final VoidCallback? onPlayerReset;
  final StudyLanguage? language;
  final bool hold;
  final ValueChanged<VideoCaption?>? onCaption;

  const PlayerVideo({
    super.key,
    required this.embedUrl,
    this.compatibilityMode = false,
    this.backdrop,
    required this.onBlocked,
    this.onSources,
    this.onAlternative,
    this.alternativeTitle,
    this.onStatus,
    this.sourceName,
    this.startAt,
    this.onPosition,
    this.onDownloadMenu,
    this.diagnostic = false,
    this.checkAddress,
    this.onVideoDownload,
    this.onMediaRequest,
    this.onPlayerReset,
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
  String? _reason;
  String? _hint;
  Timer? _statusTimer;
  PlaybackStatus? _lastStatus;
  bool _readingStatus = false;
  bool _menuDetected = false;
  bool get _android => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  bool get _inline => _android && !widget.compatibilityMode && embedAllowed(widget.embedUrl);
  Timer? _timer;
  int _attempt = 0;
  int _recoveries = 0;
  InAppWebViewController? _controller;
  Timer? _captions;
  BrowserDownloads? _downloads;
  bool _polling = false;

  void _monitor(InAppWebViewController controller, int attempt) {
    _statusTimer?.cancel();
    if (widget.onStatus == null) return;
    _statusTimer = Timer.periodic(const Duration(seconds: 2), (_) async {
      if (_readingStatus || !mounted || _failed || _attempt != attempt) return;
      _readingStatus = true;
      try {
        final value = await controller
            .evaluateJavascript(source: 'window.__monkeyPlayback?.() ?? null')
            .timeout(const Duration(seconds: 3));
        if (!mounted || _attempt != attempt || _failed) return;
        if (!_menuDetected && widget.onDownloadMenu != null && value == 'playing') {
          final hasMenu = await controller
              .evaluateJavascript(source: 'window.__monkeyDownload?.() ?? false')
              .timeout(const Duration(seconds: 2));
          if (!mounted || _attempt != attempt || _failed) return;
          if (hasMenu == true) {
            _menuDetected = true;
            widget.onDownloadMenu?.call(() async {
              if (!mounted || _attempt != attempt || _failed) return false;
              try {
                return await controller
                        .evaluateJavascript(source: 'window.__monkeyQuality?.() ?? false')
                        .timeout(const Duration(seconds: 2)) ==
                    true;
              } catch (_) {
                return false;
              }
            });
          }
        }
        final status = PlaybackStatus.read(value);
        if (widget.onPosition != null &&
            (status == PlaybackStatus.playing || status == PlaybackStatus.paused)) {
          try {
            final ms = await controller
                .evaluateJavascript(source: 'window.__monkeyPosition?.() ?? null')
                .timeout(const Duration(seconds: 2));
            if (!mounted || _attempt != attempt || _failed) return;
            if (ms is num && ms.isFinite && ms > 0 && ms <= 86400000) {
              widget.onPosition!(Duration(milliseconds: ms.round()));
            }
          } catch (_) {
            if (!mounted || _attempt != attempt || _failed) return;
          }
        }
        if (status == null || status == _lastStatus) return;
        _lastStatus = status;
        widget.onStatus?.call(status);
        if (status.problem != null || _hint != null && status == PlaybackStatus.playing) {
          setState(() {
            _loading = false;
            _hint = status.problem;
          });
        }
      } catch (_) {
        // Not all players or WebViews support status reporting.
      } finally {
        _readingStatus = false;
      }
    });
  }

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
    _downloads?.dispose();
    _statusTimer?.cancel();
    _captions?.cancel();
    _controller = null;
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    _downloads?.dispose();
    _downloads = null;
    _statusTimer?.cancel();
    _lastStatus = null;
    _menuDetected = false;
    if (_attempt > 0) widget.onPlayerReset?.call();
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
      if (!widget.diagnostic &&
          !_failed &&
          _hint == null &&
          _android &&
          _lastStatus != PlaybackStatus.playing) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Чёрный экран? Смените режим в меню источников.'),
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
      _reason = null;
      _hint = null;
      _pageUrl = null;
      _view = null;
    });
    final url = _inline ? androidPlayerBase : await PlayerHost.pageUrl(widget.embedUrl) ?? widget.embedUrl;
    if (!mounted || attempt != _attempt) return;
    setState(() {
      _pageUrl = url;
      _view = _buildWebView(url, attempt);
    });
    final check = widget.checkAddress;
    if (check != null) {
      final failedHost = await check(widget.embedUrl);
      if (!mounted ||
          attempt != _attempt ||
          failedHost == null ||
          _failed ||
          _lastStatus == PlaybackStatus.playing) {
        return;
      }
      setState(() {
        _loading = false;
        _hint = 'DNS не нашёл адрес $failedHost';
      });
    }
  }

  void _onFailure(int attempt, WebResourceRequest request, String reason) {
    if (!mounted || attempt != _attempt) return;
    final top = request.isForMainFrame == true && _isOurTop(request.url);
    // A successful wrapper load says nothing about the embedded document.
    // Ignore failures of ad pixels, scripts, posters and other subresources.
    final frame = _wrapped && request.url.toString() == widget.embedUrl;
    if (!top && !frame) return;
    widget.onStatus?.call(PlaybackStatus.error);
    _timer?.cancel();
    setState(() {
      _failed = true;
      _reason = reason;
    });
  }

  /// Верхний кадр должен оставаться на странице, которую мы открыли.
  /// Плеер внутри iframe ходит по своим доменам как хочет.
  bool _isOurTop(WebUri? uri) {
    final host = uri?.host.toLowerCase() ?? '';
    if (host.isEmpty) return true; // about:blank и т. п.
    final ours = Uri.parse(_pageUrl ?? widget.embedUrl).host.toLowerCase();
    if (_wrapped) {
      return host == ours &&
          uri!.port == Uri.parse(_pageUrl!).port &&
          uri.scheme == Uri.parse(_pageUrl!).scheme;
    }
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
          if (!_failed && _hint != null)
            Align(
              alignment: Alignment.topCenter,
              child: Material(
                color: const Color(0xff23242c),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 7, 12, 0),
                      child: Text(
                        _hint!,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontSize: 13),
                      ),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (widget.sourceName != null)
                            Padding(
                              padding: const EdgeInsets.only(left: 10),
                              child: Text(
                                widget.sourceName!,
                                style: const TextStyle(fontWeight: FontWeight.w700, color: Colors.white),
                              ),
                            ),
                          TextButton(
                            onPressed: () {
                              _recoveries = 0;
                              _load();
                            },
                            child: const Text('Повторить'),
                          ),
                          if (widget.onAlternative != null)
                            Tooltip(
                              message: 'Другой источник',
                              child: TextButton(
                                onPressed: widget.onAlternative,
                                child: Text('Открыть ${widget.alternativeTitle}'),
                              ),
                            )
                          else if (widget.onSources != null)
                            TextButton(onPressed: widget.onSources, child: const Text('Источники')),
                          IconButton(
                            tooltip: 'Скрыть подсказку',
                            onPressed: () => setState(() => _hint = null),
                            icon: const Icon(Icons.close, color: Colors.white),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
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
                            if (widget.sourceName != null)
                              Text(widget.sourceName!, style: const TextStyle(color: Colors.white70)),
                            if (_reason != null)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
                                child: Text(
                                  _reason!,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(fontSize: 13, color: Colors.white70),
                                ),
                              ),
                            TextButton.icon(
                              onPressed: () {
                                _recoveries = 0;
                                _load();
                              },
                              icon: const Icon(Icons.refresh_rounded),
                              label: const Text('Повторить'),
                            ),
                            if (widget.onAlternative != null)
                              TextButton(
                                onPressed: widget.onAlternative,
                                child: Text('Открыть ${widget.alternativeTitle}'),
                              ),
                            if (widget.onSources != null)
                              TextButton(
                                onPressed: widget.onSources,
                                child: const Text('Проверить источники'),
                              ),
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
    final observe = (_android || limited) && (widget.onMediaRequest != null || widget.diagnostic);

    return InAppWebView(
      key: ValueKey(attempt),
      // Только обычная загрузка по адресу: initialData на Windows не поддержан.
      initialUrlRequest: _inline ? null : URLRequest(url: WebUri(initialUrl)),
      initialData: _inline
          ? InAppWebViewInitialData(
              data: playerPageHtml(widget.embedUrl),
              baseUrl: WebUri(initialUrl),
              historyUrl: WebUri(initialUrl),
            )
          : null,
      initialUserScripts: kIsWeb || (widget.onCaption == null && widget.onStatus == null)
          ? null
          : UnmodifiableListView([
              if (widget.onStatus != null)
                UserScript(
                  groupName: 'monkey-playback',
                  source:
                      playbackStatusScript +
                      (widget.onPosition == null ? '' : positionScript(widget.startAt)) +
                      (widget.diagnostic ? playbackProbeScript : englishCaptionsScript),
                  injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
                  forMainFrameOnly: false,
                ),
              if (widget.onCaption != null)
                UserScript(
                  groupName: 'monkey-captions',
                  source: captionScript,
                  injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
                  forMainFrameOnly: false,
                ),
            ]),
      initialSettings: InAppWebViewSettings(
        // Реклама сначала не загружается…
        // Android's native ContentBlocker checks MIME via a blocking HEAD
        // for every resource. Filter URLs locally before loading instead.
        contentBlockers: limited || _android ? const [] : AdBlock.rules,
        useShouldInterceptRequest: _android || observe,
        domStorageEnabled: true,
        javaScriptEnabled: true,
        thirdPartyCookiesEnabled: true,

        // …потом ей запрещают открывать окна…
        javaScriptCanOpenWindowsAutomatically: false,
        supportMultipleWindows: _android,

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
        useOnDownloadStart: !limited || widget.onVideoDownload != null || widget.diagnostic,
      ),

      onWebViewCreated: (controller) {
        if (!mounted || kIsWeb || attempt != _attempt) return;
        _monitor(controller, attempt);
        if (limited && widget.onVideoDownload != null) {
          final id = controller.getViewId();
          if (id != null) _downloads = BrowserDownloads(id, widget.onVideoDownload!);
        }
      },
      onLoadStop: (controller, url) async {
        if (!mounted || attempt != _attempt || _failed || !_isOurTop(url)) return;
        _timer?.cancel();
        setState(() => _loading = false);
        if (!kIsWeb) {
          _controller = controller;
          if (widget.language != null) _listen();
          // Our local page contains only the chosen full-screen iframe. The
          // overlay cleaner can otherwise remove that frame (e.g. VidLink).
          // Popup and navigation blocking stay active in the native WebView.
          if (_wrapped) return;
          try {
            await controller.evaluateJavascript(source: AdBlock.tamerScript);
          } catch (_) {
            // Страница может не разрешить выполнение скрипта.
          }
        }
      },
      shouldInterceptRequest: !_android && !observe
          ? null
          : (_, request) async {
              if (!mounted || attempt != _attempt) return null;
              if (_android && AdBlock.blocksResource(request.url)) {
                return WebResourceResponse(
                  contentType: 'text/plain',
                  contentEncoding: 'utf-8',
                  data: Uint8List(0),
                );
              }
              if (observe && request.method == 'GET') {
                widget.onMediaRequest?.call(request.url);
              }
              return null;
            },
      onReceivedError: (_, request, error) {
        // WebView2 reports a cancelled popup/navigation with the CURRENT
        // document URL. Destroying the view here also stops the working iframe.
        if (limited && error.type == WebResourceErrorType.CANCELLED) return;
        _onFailure(attempt, request, playerNetworkMessage(error.description));
      },
      onReceivedHttpError: (_, request, response) => _onFailure(
        attempt,
        request,
        'Источник ответил HTTP ${response.statusCode ?? '—'}. Попробуйте другой источник.',
      ),

      // Do not allow a popup to replace the currently playing video.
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
        // В Windows признак клика может отсутствовать и при попытке
        // перехода в том же окне.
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

      // Only offer video downloads. The user still has to confirm the file.
      onDownloadStartRequest: limited
          ? null
          : (_, request) async {
              if (!mounted || attempt != _attempt) return;
              final url = request.url;
              final mime = request.mimeType?.split(';').first.toLowerCase();
              if (widget.onVideoDownload != null &&
                  url.scheme == 'https' &&
                  url.userInfo.isEmpty &&
                  !url.hasFragment &&
                  url.port == 443 &&
                  !AdBlock.blocksResource(url) &&
                  (mime == 'video/mp4' ||
                      mime == 'video/webm' ||
                      RegExp(r'\.(mp4|m4v|webm|m3u8)$', caseSensitive: false).hasMatch(url.path))) {
                await widget.onVideoDownload!(VideoChoice('Файл плеера', url.toString()));
              } else {
                widget.onBlocked();
              }
            },
    );
  }
}
