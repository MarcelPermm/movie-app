import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/core/api_client.dart';
import 'package:movie_app/core/local_store.dart';
import 'package:movie_app/core/session.dart';
import 'package:movie_app/data/discover_repository.dart';
import 'package:movie_app/data/movie_repository.dart';
import 'package:movie_app/data/series_repository.dart';
import 'package:movie_app/models/movie.dart';
import 'package:movie_app/models/movie_details.dart';
import 'package:movie_app/offline/catalog.dart';
import 'package:movie_app/offline/library.dart';
import 'package:movie_app/offline/player_media.dart';
import 'package:movie_app/screens/offline_screen.dart';
import 'package:movie_app/screens/movie_detail_screen.dart';
import 'package:movie_app/theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Library extends MovieFiles {
  _Library() : super(Directory.systemTemp);
  @override
  Future<List<SavedMovie>> list() async => [];
}

class _Downloads extends DownloadCatalog {
  final targets = <DownloadTarget>[];
  bool available = true;
  @override
  Future<DownloadResults> search(DownloadTarget target) async {
    targets.add(target);
    if (!available) {
      return const DownloadResults(
        subtitles: [
          CaptionChoice('en', 'Английские', 'https://subs5.strem.io/en/1', external: true),
          CaptionChoice('es', 'Испанские', 'https://subs5.strem.io/es/2', external: true),
        ],
      );
    }
    return const DownloadResults(
      offers: [
        DownloadOffer(
          'Example.webm',
          [
            VideoChoice('1080p', 'https://example.org/video.webm', bytes: 300000000),
            VideoChoice('480p', 'https://example.org/low.webm', bytes: 120000000),
          ],
          [
            CaptionChoice('ru', 'Русские', 'https://example.org/ru.vtt'),
            CaptionChoice('en', 'Английские', 'https://example.org/en.vtt'),
            CaptionChoice('es', 'Испанские', 'https://example.org/es.vtt'),
          ],
        ),
        DownloadOffer(
          'alternate',
          [VideoChoice('720p', 'https://archive.org/download/alternate/a.mp4')],
          [],
          source: VideoSource.archive,
        ),
      ],
    );
  }
}

class _Api extends ApiClient {
  _Api(super.session);

  @override
  Future<dynamic> send(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
    bool queueOnFailure = false,
  }) async => [];
}

class _Catalog extends DiscoverRepository {
  _Catalog({required super.session, required super.api});

  Completer<List<Episode>>? pending;
  bool fail = false;

  @override
  Future<MovieDetails> details(int movieId, String mediaType) async => MovieDetails(
    movie: Movie(
      id: movieId,
      mediaType: mediaType,
      title: 'Удивительные приключения капитана в открытом море',
      overview: 'Два друга отправляются в дальнее плавание.',
      genres: const ['Приключения', 'Драма'],
      voteAverage: 8.6,
      voteCount: 11422,
      releaseYear: 2026,
    ),
    imdbRating: 7.6,
    imdbVoteCount: 577,
    cast: const [CastMember(id: 7, name: 'Иван Иванов', character: 'Капитан')],
    seasons: const [
      SeasonInfo(seasonNumber: 1, name: 'Первый', episodeCount: 2),
      SeasonInfo(seasonNumber: 2, name: 'Второй', episodeCount: 2),
    ],
  );

  @override
  Future<List<Episode>> episodes(int showId, int season) async {
    if (fail) throw ApiException('Offline');
    if (season == 1 && pending != null) return pending!.future;
    return [
      Episode(episodeNumber: 1, name: 'Начало сезона $season', overview: 'Длинное описание. ' * 30),
      const Episode(episodeNumber: 2, name: 'Финал'),
    ];
  }
}

void main() {
  late _Catalog catalog;
  late SeriesRepository series;
  late MovieRepository movies;
  late _Downloads downloads;
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStore.init();
    await LocalStore.clear();
    final session = Session();
    final api = _Api(session);
    catalog = _Catalog(session: session, api: api);
    series = SeriesRepository(session: session, api: api);
    movies = MovieRepository(session: session, api: api);
    downloads = _Downloads();
  });

  Future<void> render(WidgetTester tester, {double width = 390, bool tv = true, double scale = 1}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 900);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<DiscoverRepository>.value(value: catalog),
          ChangeNotifierProvider.value(value: movies),
          ChangeNotifierProvider.value(value: series),
        ],
        child: MaterialApp(
          theme: buildAppTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: MovieDetailScreen(
            movie: Movie(id: 8, title: 'Кино', mediaType: tv ? 'tv' : 'movie'),
            library: _Library(),
            downloadCatalog: () => downloads,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('Поздний поток и субтитры появляются без повторного открытия панели', (t) async {
    final media = PlayerMedia();
    addTearDown(media.dispose);
    downloads.available = false;
    await t.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: MovieDownloadSheet(
            target: const DownloadTarget(693134, 'Дюна: Часть вторая'),
            library: _Library(),
            catalog: () => downloads,
            media: media,
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Нет файла для скачивания'), findsOneWidget);
    media.observe(Uri.parse('https://cdn.example.org/ru.vtt'));
    media.observe(Uri.parse('https://cdn.example.org/720p/movie.m3u8?token=secret'));
    await t.pumpAndSettle();
    expect(find.text('HLS · 720p'), findsOneWidget);
    expect(find.text('Поток плеера · cdn.example.org'), findsOneWidget);
    expect(find.textContaining('secret'), findsNothing);
    expect(t.widget<FilterChip>(find.widgetWithText(FilterChip, 'Русские')).selected, isFalse);
    expect(t.widget<FilterChip>(find.widgetWithText(FilterChip, 'Английские')).selected, isTrue);
    await t.tap(find.text('Испанские'));
    await t.pumpAndSettle();
    media.observe(Uri.parse('https://cdn.example.org/1080p/movie.mp4'));
    await t.pumpAndSettle();
    expect(t.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'HLS · 720p')).selected, isTrue);
    expect(t.widget<FilterChip>(find.widgetWithText(FilterChip, 'Испанские')).selected, isTrue);
    expect(find.text('MP4 · 1080p'), findsOneWidget);
    media.clear();
    await t.pumpAndSettle();
    expect(find.text('Нет файла для скачивания'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('Android · поздние английские субтитры выбраны для серии, ручное выключение сохраняется', (
    t,
  ) async {
    final media = PlayerMedia();
    addTearDown(media.dispose);
    downloads.available = false;
    media.observe(Uri.parse('https://example.org/video.mp4'));
    await t.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: MovieDownloadSheet(
            target: const DownloadTarget(8, 'Сериал', season: 1, episode: 3),
            library: _Library(),
            catalog: () => downloads,
            media: media,
            preferEnglish: true,
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    bool selected(String lang) => t.widget<FilterChip>(find.widgetWithText(FilterChip, lang)).selected;
    expect(selected('Английские'), isTrue);
    expect(selected('Испанские'), isFalse);
    await t.tap(find.text('Без субтитров'));
    await t.pumpAndSettle();
    media.observe(Uri.parse('https://example.org/1080p/video.mp4'));
    await t.pumpAndSettle();
    expect(selected('Без субтитров'), isTrue);
    expect(selected('Английские'), isFalse);
  });

  testWidgets('Скачать открывает варианты качества и языки прямо в карточке фильма', (t) async {
    await render(t, width: 320, scale: 1.3, tv: false);
    expect(downloads.targets, isEmpty);
    await Scrollable.ensureVisible(t.element(find.text('Скачать')), alignment: .55);
    await t.pumpAndSettle();
    await t.tap(find.text('Скачать'));
    await t.pumpAndSettle();
    expect(downloads.targets.single.key, 'movie/8');
    expect(find.text('Субтитры'), findsOneWidget);
    expect(find.descendant(of: find.byType(BottomSheet), matching: find.byType(TextField)), findsNothing);
    bool selected(String lang) => t.widget<FilterChip>(find.widgetWithText(FilterChip, lang)).selected;
    expect(selected('Английские'), isTrue);
    for (final lang in ['Русские', 'Испанские', 'Без субтитров']) {
      await t.ensureVisible(find.text(lang));
      await t.pumpAndSettle();
      await t.tap(find.text(lang));
      await t.pumpAndSettle();
      expect(selected(lang), isTrue);
      if (lang == 'Испанские') expect(selected('Английские'), isTrue);
    }
    expect(selected('Русские'), isFalse);
    await t.ensureVisible(find.text('480p'));
    await t.pumpAndSettle();
    await t.tap(find.text('480p'));
    await t.pumpAndSettle();
    expect(find.textContaining('114 МБ'), findsOneWidget);
    await t.ensureVisible(find.text('Internet Archive'));
    await t.pumpAndSettle();
    await t.tap(find.text('Internet Archive'));
    await t.pumpAndSettle();
    expect(find.text('720p'), findsOneWidget);
    expect(find.text('480p'), findsNothing);
    expect(find.text('Английские'), findsNothing);
    expect(find.text('Internet Archive · источник и лицензия'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('Скачивание конкретной серии не сдвигает прогресс и не открывает плеер', (t) async {
    await series.recordOpen(showId: 8, title: 'Кино', season: 1, episode: 1);
    await render(t);
    downloads.available = false;
    final button = find.byTooltip('Скачать серию 2');
    await t.scrollUntilVisible(button, 200, scrollable: find.byType(Scrollable).first);
    await Scrollable.ensureVisible(t.element(button), alignment: .5);
    await t.pumpAndSettle();
    await t.tap(button);
    await t.pumpAndSettle();
    expect(downloads.targets.single.key, 'tv/8/1/2');
    expect(find.text('СЕЗОН 1   ·   СЕРИЯ 2'), findsOneWidget);
    expect(find.text('Нет файла для скачивания'), findsOneWidget);
    expect(find.text('Смотреть онлайн'), findsOneWidget);
    expect(find.text('VK Видео'), findsOneWidget);
    expect(find.text('RUTUBE'), findsOneWidget);
    expect(find.text('Язык звука'), findsOneWidget);
    expect(find.text('Файл'), findsOneWidget);
    await t.ensureVisible(find.text('Искать на английском'));
    await t.pumpAndSettle();
    await t.tap(find.text('Искать на английском'));
    await t.pumpAndSettle();
    expect(find.text('VidLink'), findsOneWidget);
    expect(find.text('2Embed'), findsOneWidget);
    expect(find.text('VidFast'), findsOneWidget);
    expect(find.text('VidSrc · .sh'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('OpenSubtitles · Английские · Испанские'), findsOneWidget);
    expect(find.text('ОК Видео'), findsOneWidget);
    expect(find.text('Dailymotion'), findsOneWidget);
    await t.ensureVisible(find.text('Добавить свой файл или ссылку'));
    await t.pumpAndSettle();
    await t.tap(find.text('Добавить свой файл или ссылку'));
    await t.pumpAndSettle();
    expect(t.widget<FilterChip>(find.widgetWithText(FilterChip, 'Английские')).selected, isTrue);
    await t.tap(find.text('Испанские'));
    await t.pumpAndSettle();
    expect(t.widget<FilterChip>(find.widgetWithText(FilterChip, 'Английские')).selected, isTrue);
    expect(t.widget<FilterChip>(find.widgetWithText(FilterChip, 'Испанские')).selected, isTrue);
    expect(find.text('Выбрать SRT или VTT'), findsNothing);
    await t.tap(find.text('По ссылке'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).at(1), 'https://vk.com/video-12_34?foo=bar');
    await t.pump();
    expect(find.text('Проверить в VK Видео'), findsOneWidget);
    await t.enterText(find.byType(TextField).at(1), 'https://example.org/episode.mp4');
    await t.pump();
    expect(find.text('Проверить в VK Видео'), findsNothing);
    await t.tap(find.byTooltip('К результатам'));
    await t.pumpAndSettle();
    expect(find.text('Нет файла для скачивания'), findsOneWidget);
    expect(series.progressOf(8)?.episode, 1);
    expect(series.isSeen(8, 1, 2), isFalse);
    expect(t.takeException(), isNull);
  });

  for (final width in [320.0, 390.0, 1280.0]) {
    testWidgets('Серии и оценка при ширине $width', (tester) async {
      await render(tester, width: width, scale: width == 320 ? 1.3 : 1);
      expect(find.text('Смотреть'), findsOneWidget);
      expect(find.text('Трейлер'), findsOneWidget);
      expect(tester.takeException(), isNull);
      final more = find.text('ещё');
      await tester.scrollUntilVisible(more, 240, scrollable: find.byType(Scrollable).first);
      await Scrollable.ensureVisible(tester.element(more), alignment: 0.5);
      await tester.pumpAndSettle();
      await tester.tap(more);
      await tester.pumpAndSettle();
      expect(find.text('свернуть'), findsOneWidget);
      expect(tester.takeException(), isNull);
      final tabs = find.text('О сериале и оценка');
      await Scrollable.ensureVisible(tester.element(tabs), alignment: 0.3);
      await tester.pumpAndSettle();
      await tester.tap(tabs);
      await tester.pumpAndSettle();
      expect(find.text('Моя оценка'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Фильм открывается с описанием и оценкой без выбора сезона', (tester) async {
    await render(tester, width: 1200, tv: false);
    expect(find.text('Сюжет'), findsOneWidget);
    expect(find.text('Серии'), findsNothing);
    await tester.tap(find.text('9'));
    await tester.pump();
    await tester.tap(find.text('Сохранить оценку'));
    await tester.pumpAndSettle();
    expect(movies.watched.single.rating, 9);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Отметка на текущей серии продвигает прогресс', (tester) async {
    await series.recordOpen(showId: 8, title: 'Кино', season: 1, episode: 1);
    await render(tester);
    final toggle = find.byTooltip('Отметить просмотренной').first;
    await tester.scrollUntilVisible(find.text('Продолжить'), 180, scrollable: find.byType(Scrollable).first);
    await Scrollable.ensureVisible(tester.element(toggle), alignment: 0.35);
    await tester.pumpAndSettle();
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(series.isSeen(8, 1, 1), isTrue);
    expect(series.progressOf(8)?.episode, 2);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 1000));
    await tester.pumpAndSettle();
    expect(find.text('Продолжить S1E2'), findsOneWidget);
  });

  testWidgets('Повторная загрузка сезона после сетевой ошибки', (tester) async {
    catalog.fail = true;
    await render(tester);
    expect(find.text('Не удалось загрузить серии'), findsOneWidget);
    catalog.fail = false;
    await tester.tap(find.text('Обновить'));
    await tester.pumpAndSettle();
    expect(find.text('Начало сезона 1'), findsOneWidget);
  });

  testWidgets('Запоздалый ответ не заменяет выбранный сезон', (tester) async {
    catalog.pending = Completer();
    await render(tester);
    await tester.tap(find.text('Сезон 1'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byType(CheckedPopupMenuItem<int>).last);
    await tester.pumpAndSettle();
    catalog.pending!.complete(const [Episode(episodeNumber: 1, name: 'Старый ответ')]);
    await tester.pumpAndSettle();
    expect(find.text('Начало сезона 2'), findsOneWidget);
    expect(find.text('Старый ответ'), findsNothing);
  });
}
