import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:movie_app/learning/lesson.dart';
import 'package:movie_app/learning/video_captions.dart';
import 'package:movie_app/learning/study_bar.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/core/api_client.dart';
import 'package:movie_app/core/local_store.dart';
import 'package:movie_app/core/playback_status.dart';
import 'package:movie_app/core/player_host.dart';
import 'package:movie_app/core/session.dart';
import 'package:movie_app/data/discover_repository.dart';
import 'package:movie_app/data/movie_repository.dart';
import 'package:movie_app/data/series_repository.dart';
import 'package:movie_app/models/movie.dart';
import 'package:movie_app/screens/player_screen.dart';
import 'package:movie_app/widgets/player_video.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Оставляем настоящую обёртку и обработчики, подменяем только нативное окно.
class _Platform extends InAppWebViewPlatform {
  @override
  PlatformInAppWebViewWidget createPlatformInAppWebViewWidget(
    PlatformInAppWebViewWidgetCreationParams params,
  ) => _WebView(params);
}

class _WebView extends PlatformInAppWebViewWidget {
  _WebView(super.params) : super.implementation();
  @override
  Widget build(BuildContext context) => const ColoredBox(color: Colors.black);
  @override
  void dispose() {}
  @override
  T controllerFromPlatform<T>(PlatformInAppWebViewController controller) => throw UnimplementedError();
}

class _Controller extends Fake implements InAppWebViewController {
  @override
  dynamic getViewId() => 41;
  final scripts = <String>[];
  String? playback;
  @override
  Future<dynamic> evaluateJavascript({required String source, ContentWorld? contentWorld}) async {
    scripts.add(source);
    if (source.contains('__monkeyPlayback')) return playback;
    return null;
  }
}

class _Api extends ApiClient {
  _Api(super.session);
  Map<String, dynamic>? rating;
  final saved = <int>[];
  Completer<void>? slow;
  bool offline = false;

  @override
  Future<dynamic> send(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
    bool queueOnFailure = false,
  }) async {
    if (path == '/watched/rate') rating = body;
    if (path.startsWith('/tv/progress/') && method == 'PUT') {
      saved.add(body!['episode'] as int);
      await slow?.future;
    }
    if (path.endsWith('/details')) {
      return {
        'id': 4,
        'title': 'Орбита',
        'seasons': [
          {'season_number': 1, 'episode_count': 2},
          {'season_number': 2, 'episode_count': 1},
        ],
      };
    }
    if (offline) throw ApiException('Нет связи');
    if (path.endsWith('/season/1')) {
      return [
        {'episode_number': 1, 'name': 'Точка отсчёта', 'runtime': 46},
        {'episode_number': 2, 'name': 'Невесомость', 'runtime': 42},
      ];
    }
    if (path.endsWith('/season/2')) {
      return [
        {'episode_number': 1, 'name': 'Возвращение'},
      ];
    }
    return [];
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Api api;
  late SeriesRepository series;
  late MovieRepository movies;
  final changes = <(int, int, String)>[];
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStore.init();
    InAppWebViewPlatform.instance = _Platform();
    await PlayerHost.pageUrl('https://vidsrc.to/embed/tv/4/1/1');
  });

  setUp(() async {
    await (await SharedPreferences.getInstance()).clear();
    final session = Session();
    api = _Api(session);
    series = SeriesRepository(api: api, session: session);
    movies = MovieRepository(api: api, session: session);
    changes.clear();
  });

  Future<void> render(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    String type = 'tv',
    String? source,
    Future<String?> Function(String)? checkAddress,
    double scale = 1,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    const title = 'Орбита и очень длинное название';
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(
            create: (_) => DiscoverRepository(api: api, session: api.session),
          ),
          ChangeNotifierProvider.value(value: series),
          ChangeNotifierProvider.value(value: movies),
        ],
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: PlayerScreen(
            tmdbId: 4,
            source: source,
            checkAddress: checkAddress,
            title: title,
            mediaType: type,
            youtubeId: type == 'trailer' ? 'test' : null,
            movie: Movie(id: 4, title: title, mediaType: type, review: 'Мой отзыв'),
            onPlaybackChanged: (s, e, source) => changes.add((s, e, source)),
          ),
        ),
      ),
    );
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump(const Duration(milliseconds: 450));
    await tester.pump();
  }

  final view = find.byType(InAppWebView);

  testWidgets('Кнопка загрузки открывает меню качества VidSrc и забывает его при смене источника', (
    tester,
  ) async {
    await render(tester, size: const Size(1280, 780));
    final current = tester.widget<PlayerVideo>(find.byType(PlayerVideo));
    expect(current.embedUrl, contains('vidsrc.sh/embed/tv/4/1/1'));
    int clicks = 0;
    current.onDownloadMenu!(() async {
      clicks++;
      return true;
    });
    await tester.pump();
    await tap(tester, find.byTooltip('Скачать через VidSrc · английские субтитры'));
    expect(clicks, 1);
    await tap(tester, find.byTooltip('Сменить источник · 2Embed'));
    expect(find.byTooltip('Скачать через VidSrc · английские субтитры'), findsNothing);
    expect(find.byTooltip('Скачать фильм или серию'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('Диагностика проверяет нужную серию и различает запуск и меню скачивания', (tester) async {
    await render(tester, size: const Size(1280, 780));
    final current = tester.widget<PlayerVideo>(find.byType(PlayerVideo));
    current.onSources!();
    await tester.pumpAndSettle();
    expect(find.byType(PlayerVideo), findsOneWidget);
    await tap(tester, find.text('Проверить запуск на всех'));
    final preview = find.byWidgetPredicate((widget) => widget is PlayerVideo && widget.diagnostic);
    final first = tester.widget<PlayerVideo>(preview);
    expect(first.embedUrl, contains('vidsrc.sh/embed/tv/4/1/1'));
    first.onDownloadMenu!(() async => true);
    await tester.pump();
    expect(find.textContaining('Есть кнопка в плеере'), findsOneWidget);
    expect(find.text('Видео воспроизводилось'), findsNothing);
    first.onStatus!(PlaybackStatus.playing);
    await tester.pumpAndSettle();
    expect(find.text('Видео воспроизводилось'), findsOneWidget);
    expect(tester.widget<PlayerVideo>(preview).embedUrl, contains('2embed.cc/embedtv/4&s=1&e=1'));
    await tap(tester, find.text('Остановить проверку'));
    expect(preview, findsNothing);
    expect(changes, isEmpty);
    await tester.pumpWidget(const SizedBox());
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('Встроенный плеер замечает видео и забывает ссылку при смене источника', (tester) async {
    await render(tester, size: const Size(1180, 760));
    final params = tester.widget<InAppWebView>(view).platform.params;
    expect(params.initialSettings!.useShouldInterceptRequest, isTrue);
    Future<void> request(String path, {String method = 'GET'}) async {
      await params.shouldInterceptRequest!(
        _Controller(),
        WebResourceRequest(
          url: WebUri('https://cdn.example.org/$path'),
          method: method,
          isForMainFrame: false,
        ),
      );
      await tester.pump();
    }

    await request('ads/banner.mp4');
    await request('movie.mp4', method: 'POST');
    await request('subtitles.en.vtt');
    expect(find.byTooltip('Скачать из плеера'), findsNothing);
    await request('master.m3u8');
    expect(find.byTooltip('Скачать из плеера'), findsOneWidget);
    await tap(tester, find.byTooltip('Источник видео'));
    await tap(tester, find.widgetWithText(CheckedPopupMenuItem<String>, '2Embed'));
    expect(find.byTooltip('Скачать из плеера'), findsNothing);
    await request('old.mp4');
    expect(find.byTooltip('Скачать из плеера'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  }, variant: const TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.android}));

  testWidgets('Наведение, избранное, тест по концу серии и возврат без потери плеера', (tester) async {
    await tester.runAsync(() => Lexicon.load(StudyLanguage.en));
    await render(tester, size: const Size(1440, 850));
    final before = tester.state(view);
    await tap(tester, find.byTooltip('Учить язык'));
    await tap(tester, find.widgetWithText(CheckedPopupMenuItem<String>, 'Английский'));
    final video = tester.widget<PlayerVideo>(find.byType(PlayerVideo));
    expect(video.language, StudyLanguage.en);
    video.onCaption!(const VideoCaption(1000, false, 'I remember you.'));
    await tester.pump();
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(find.text('remember')));
    await tester.pump();
    expect(find.textContaining('помнить'), findsOneWidget);
    expect(tester.widget<PlayerVideo>(find.byType(PlayerVideo)).hold, isTrue);
    await tap(tester, find.text('remember'));
    await tap(tester, find.text('Сохранить слово'));
    final lesson = tester.state<StudyBarState>(find.byType(StudyBar)).lesson;
    expect(lesson.saved.single.word, 'remember');
    await mouse.moveTo(Offset.zero);
    await tester.pump();
    expect(tester.widget<PlayerVideo>(find.byType(PlayerVideo)).hold, isFalse);
    await mouse.removePointer();
    video.onCaption!(const VideoCaption(9500, true, ''));
    await tester.pumpAndSettle();
    expect(find.text('Как переводится слово?'), findsOneWidget);
    await tap(tester, find.text('помнить, вспоминать'));
    await tap(tester, find.text('Показать результат'));
    expect(find.text('Верно 1 из 1'), findsOneWidget);
    await tap(tester, find.text('Завершить'));
    video.onCaption!(const VideoCaption(9500, true, ''));
    await tester.pumpAndSettle();
    expect(find.text('Как переводится слово?'), findsNothing);
    await tap(tester, find.byTooltip('Скрыть обучение'));
    expect(tester.state(view), same(before));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Испанские субтитры на узком экране и тест перед переходом на следующую серию', (tester) async {
    await tester.runAsync(() => Lexicon.load(StudyLanguage.es));
    await render(tester, size: const Size(320, 720));
    await tap(tester, find.byTooltip('Учить язык'));
    await tap(tester, find.widgetWithText(CheckedPopupMenuItem<String>, 'Испанский'));
    final video = tester.widget<PlayerVideo>(find.byType(PlayerVideo));
    video.onCaption!(const VideoCaption(1200, false, '¿Cómo estás?'));
    await tester.pump();
    await tap(tester, find.text('Cómo'));
    expect(find.textContaining('Cómo  ·  как'), findsOneWidget);
    await tap(tester, find.text('Сохранить слово'));
    await tap(tester, find.text('Следующая'));
    expect(find.text('Как переводится слово?'), findsOneWidget);
    await tap(tester, find.byTooltip('Закрыть тест'));
    expect(changes.last, (1, 2, 'vidsrc_sh'));
    expect(find.text('Cómo'), findsNothing);
    expect(tester.state<StudyBarState>(find.byType(StudyBar)).lesson.count, 0);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('Своя фраза и повтор ошибок доступны без данных плеера', (tester) async {
    await tester.runAsync(() => Lexicon.load(StudyLanguage.es));
    await render(tester, size: const Size(1280, 720));
    await tap(tester, find.byTooltip('Учить язык'));
    await tap(tester, find.widgetWithText(CheckedPopupMenuItem<String>, 'Испанский'));
    await tap(tester, find.byTooltip('Подключить субтитры'));
    await tap(tester, find.text('Ввести фразу…'));
    await tester.enterText(find.byType(TextField), '¡Gracias!');
    await tap(tester, find.text('Разобрать'));
    await tester.pumpAndSettle();
    expect(find.text('Gracias'), findsOneWidget);
    await tap(tester, find.text('Тест · 1'));
    await tester.pumpAndSettle();
    final variants = find.descendant(of: find.byType(Dialog), matching: find.byType(InkWell));
    final wrong = variants
        .evaluate()
        .where(
          (element) => find
              .descendant(of: find.byWidget(element.widget), matching: find.text('спасибо'))
              .evaluate()
              .isEmpty,
        )
        .last;
    await tap(tester, find.byWidget(wrong.widget));
    expect(find.text('Правильный ответ — спасибо'), findsOneWidget);
    await tap(tester, find.text('Показать результат'));
    await tap(tester, find.text('Повторить ошибки'));
    await tap(tester, find.text('спасибо'));
    await tap(tester, find.text('Показать результат'));
    expect(find.text('Верно 1 из 1'), findsOneWidget);
    await tap(tester, find.text('Завершить'));
    await tap(tester, find.byTooltip('Мои слова'));
    expect(find.text('gracias'), findsOneWidget);
    expect(find.text('спасибо'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('WebView2 сохраняет плеер после отмены рекламного перехода', (tester) async {
    await render(tester);
    final params = tester.widget<InAppWebView>(view).platform.params;
    final url = params.initialUrlRequest!.url!;
    final controller = _Controller();
    final before = tester.state(view);
    params.onLoadStop!(controller, url);
    await tester.pump();
    expect(controller.scripts.any((source) => source.contains('stripOverlays')), isFalse);
    final blocked = await params.shouldOverrideUrlLoading!(
      controller,
      NavigationAction(request: URLRequest(url: WebUri('https://ads.example.org/out')), isForMainFrame: true),
    );
    expect(blocked, NavigationActionPolicy.CANCEL);
    final request = WebResourceRequest(url: url, isForMainFrame: true);
    params.onReceivedError!(
      controller,
      request,
      WebResourceError(type: WebResourceErrorType.CANCELLED, description: 'The operation was canceled.'),
    );
    await tester.pump();
    expect(tester.state(view), same(before));
    expect(find.text('Не удалось открыть плеер'), findsNothing);
    params.onReceivedError!(
      controller,
      request,
      WebResourceError(type: WebResourceErrorType.TIMEOUT, description: 'ERR_TIMED_OUT'),
    );
    await tester.pump();
    expect(find.text('Не удалось открыть плеер'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('Подсказка при сбое пропадает при старте видео и не переключает его без нажатия', (
    tester,
  ) async {
    await render(tester, size: const Size(1280, 780));
    final params = tester.widget<InAppWebView>(view).platform.params;
    final controller = _Controller()..playback = 'unavailable';
    params.onWebViewCreated!(controller);
    params.onLoadStop!(controller, params.initialUrlRequest!.url!);
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(find.text('Открыть 2Embed'), findsOneWidget);
    expect(changes, isEmpty);
    controller.playback = 'playing';
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(find.text('Открыть 2Embed'), findsNothing);
    controller.playback = 'stalled';
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    await tap(tester, find.text('Открыть 2Embed'));
    expect(changes, [(1, 1, '2embed')]);
    await tap(tester, find.byTooltip('Сменить источник · VidLink'));
    expect(changes.last, (1, 1, 'vidlink'));
    await tap(tester, find.byTooltip('Сменить источник · VidSrc · .sh'));
    expect(changes.last, (1, 1, 'vidsrc_sh'));
    final current = tester.state(view);
    final player = tester.widget<PlayerVideo>(find.byType(PlayerVideo));
    player.onBlocked();
    player.onBlocked();
    await tester.pump();
    expect(find.textContaining('нажми ▶ ещё раз'), findsOneWidget);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(find.textContaining('нажми ▶ ещё раз'), findsNothing);
    expect(tester.state(view), same(current));
    await tap(tester, find.byTooltip('Сменить источник · 2Embed'));
    expect(changes.last, (1, 1, '2embed'));
    await tester.pumpWidget(const SizedBox());
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('Только ошибка основного документа прерывает просмотр', (tester) async {
    await render(tester);
    final params = tester.widget<InAppWebView>(view).platform.params;
    final url = params.initialData?.baseUrl ?? params.initialUrlRequest!.url!;
    final controller = _Controller();
    void error(bool main) => params.onReceivedHttpError!(
      controller,
      WebResourceRequest(url: url, isForMainFrame: main),
      WebResourceResponse(statusCode: 503),
    );
    error(false);
    params.onLoadStop!(controller, url);
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(view, findsOneWidget);
    error(true);
    params.onLoadStop!(controller, url);
    await tester.pump();
    expect(find.text('Не удалось открыть плеер'), findsOneWidget);
    await tap(tester, find.text('Повторить'));
    expect(view, findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Подсказка DNS не закрывает видео и позволяет вручную перейти в VidSrc', (tester) async {
    await render(
      tester,
      source: 'vidking',
      checkAddress: (url) async {
        final host = Uri.parse(url).host;
        return host == 'www.vidking.net' ? host : null;
      },
    );
    expect(view, findsOneWidget);
    expect(find.textContaining('DNS не нашёл адрес www.vidking.net'), findsOneWidget);
    expect(changes, isEmpty);
    await tap(tester, find.text('Открыть VidSrc · .sh'));
    expect(changes, [(1, 1, 'vidsrc_sh')]);
    expect(find.text('Открыть VidSrc · .sh'), findsNothing);
    expect(view, findsOneWidget);
    expect(
      tester.widget<PlayerVideo>(find.byType(PlayerVideo)).embedUrl,
      contains('vidsrc.sh/embed/tv/4/1/1'),
    );
    await tester.pumpWidget(const SizedBox());
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  test('При быстрой смене серий последний запрос не обгоняет предыдущий', () async {
    api.slow = Completer();
    final first = series.recordOpen(showId: 4, title: 'Орбита', season: 1, episode: 1);
    await Future<void>.delayed(Duration.zero);
    final second = series.recordOpen(showId: 4, title: 'Орбита', season: 1, episode: 2);
    final third = series.advance(4, season: 1, episode: 3);
    expect(series.progressOf(4)?.episode, 3);
    await Future<void>.delayed(Duration.zero);
    expect(api.saved, [1]);
    api.slow!.complete();
    await Future.wait([first, second, third]);
    expect(api.saved, [1, 3]);
  });
  for (final size in const [Size(320, 568), Size(844, 390), Size(1366, 768)]) {
    testWidgets('Режим кино и поворот сохраняют WebView, $size', (tester) async {
      await render(tester, size: size, scale: 1.3);
      final before = tester.state(view);
      final label = size.width > size.height ? 'Показать серии' : 'Скрыть серии';
      await tap(tester, size.width >= 1366 ? find.text(label) : find.byTooltip(label));
      expect(tester.state(view), same(before));
      tester.view.physicalSize = Size(size.height, size.width);
      await tester.pump();
      expect(tester.state(view), same(before));
      expect(changes, isEmpty);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('Android запускает HTTPS-обёртку и позволяет сменить режим', (tester) async {
    await render(tester);
    final params = tester.widget<InAppWebView>(view).platform.params;
    expect(params.initialUrlRequest, isNull);
    expect(params.initialData!.baseUrl!.scheme, 'https');
    expect(params.initialData!.data, contains('<iframe'));
    expect(params.initialSettings!.contentBlockers, isEmpty);
    expect(params.shouldInterceptRequest, isNotNull);
    await tap(tester, find.byTooltip('Источник видео'));
    expect(find.text('Скачать'), findsOneWidget);
    await tap(tester, find.text('Режим совместимости'));
    final next = tester.widget<InAppWebView>(view).platform.params;
    expect(next.initialData, isNull);
    expect(next.initialUrlRequest!.url, isNotNull);
    await tester.pumpWidget(const SizedBox());
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('На ПК серии можно скрыть при ошибке, а плеер вернуть без смены источника', (tester) async {
    api.offline = true;
    await render(tester, size: const Size(1920, 998));
    await tap(tester, find.byTooltip('Источник видео'));
    await tap(tester, find.widgetWithText(CheckedPopupMenuItem<String>, '2Embed'));
    final before = tester.state(view);
    final url = tester.widget<InAppWebView>(view).platform.params.initialUrlRequest!.url;
    expect(find.text('Открыть в браузере'), findsOneWidget);
    expect(tester.getSize(view).width, 1920);
    await tap(tester, find.text('Показать серии'));
    expect(find.text('Не удалось загрузить серии'), findsOneWidget);
    expect(tester.getSize(view).width, lessThan(1920));
    await tap(tester, find.byTooltip('Закрыть список серий'));
    expect(tester.getSize(view).width, 1920);
    await tap(tester, find.text('Показать серии'));
    await tap(tester, find.text('Скрыть серии'));
    expect(find.text('Не удалось загрузить серии'), findsNothing);
    expect(tester.getSize(view).width, 1920);
    expect(tester.state(view), same(before));
    await tap(tester, find.text('Вернуться к плееру'));
    expect(tester.state(view), isNot(same(before)));
    expect(tester.widget<InAppWebView>(view).platform.params.initialUrlRequest!.url, url);
    expect(changes, [(1, 1, '2embed')]);
    await tester.pumpWidget(const SizedBox());
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('При недоступном каталоге используем сохранённые серии', (tester) async {
    api.offline = true;
    await LocalStore.writeList(series.cacheKey('episodes::4::1'), [
      {'episode_number': 1, 'name': 'Из кэша'},
    ]);
    await render(tester);
    expect(find.text('Из кэша'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Переход на другую серию, смена источника и граница сезонов', (tester) async {
    await render(tester);
    await tap(tester, find.text('Следующая'));
    expect(changes.last, (1, 2, 'vidsrc_sh'));
    await tap(tester, find.byTooltip('Источник видео'));
    await tap(tester, find.widgetWithText(CheckedPopupMenuItem<String>, 'Videasy'));
    expect(changes.last, (1, 2, 'videasy'));
    await tap(tester, find.text('Сезон 2'));
    expect(changes.last, (2, 1, 'videasy'));
    expect(tester.widget<PlayerVideo>(find.byType(PlayerVideo)).embedUrl, endsWith('/tv/4/2/1'));
    expect(find.text('Возвращение'), findsOneWidget);
    expect(find.text('Следующая'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Отметка и просмотр списка другого сезона не сбрасывают видео', (tester) async {
    await series.recordOpen(showId: 4, title: 'Орбита', season: 1, episode: 1);
    await render(tester);
    final before = tester.state(view);
    await tap(tester, find.byTooltip('Отметить просмотренной').first);
    expect(series.isSeen(4, 1, 1), isTrue);
    expect(series.progressOf(4)?.episode, 2);
    expect(find.text('1 из 2 просмотрено'), findsOneWidget);
    await tap(tester, find.byTooltip('Выбрать сезон'));
    await tap(tester, find.text('Сезон 2'));
    expect(find.text('Возвращение'), findsOneWidget);
    expect(tester.state(view), same(before));
    expect(changes, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Повторная загрузка серий после ошибки', (tester) async {
    api.offline = true;
    await render(tester);
    expect(find.text('Не удалось загрузить серии'), findsOneWidget);
    api.offline = false;
    await tap(tester, find.text('Повторить'));
    expect(find.text('Точка отсчёта'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Оценка фильма сохраняет отзыв', (tester) async {
    await render(tester, type: 'movie', size: const Size(320, 568));
    await tap(tester, find.text('Оценить'));
    await tap(tester, find.text('9'));
    expect(api.rating?['review'], 'Мой отзыв');
    expect(api.rating?['rating'], 9);
    expect(find.text('9 / 10'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Трейлер без источников и серий. Загрузка не заслоняет видео бессрочно', (tester) async {
    await render(tester, type: 'trailer');
    expect(find.byTooltip('Источник видео'), findsNothing);
    expect(find.byTooltip('Выбрать сезон'), findsNothing);
    final before = tester.state(view);
    await tester.pump(const Duration(seconds: 16));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tap(tester, find.text('Повторить'));
    expect(tester.state(view), isNot(same(before)));
    await tester.pumpWidget(const SizedBox());
  });
}
