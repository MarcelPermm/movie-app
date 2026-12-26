import 'dart:async';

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
import 'package:movie_app/screens/movie_detail_screen.dart';
import 'package:movie_app/theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
  });

  Future<void> render(
    WidgetTester tester, {
    double width = 390,
    bool tv = true,
    double scale = 1,
  }) async {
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
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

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
    await tester.scrollUntilVisible(
      find.text('Продолжить'),
      180,
      scrollable: find.byType(Scrollable).first,
    );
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
