import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:movie_app/core/api_client.dart';
import 'package:movie_app/core/local_store.dart';
import 'package:movie_app/data/reading_progress.dart';
import 'package:movie_app/models/book.dart';
import 'package:movie_app/screens/ai_suggest_screen.dart';
import 'package:movie_app/screens/search_screen.dart';

import 'package:provider/provider.dart';
import 'package:movie_app/core/session.dart';
import 'package:movie_app/data/book_repository.dart';
import 'package:movie_app/data/discover_repository.dart';
import 'package:movie_app/data/series_repository.dart';
import 'package:movie_app/data/movie_repository.dart';
import 'package:movie_app/models/movie.dart';
import 'package:movie_app/models/series.dart';
import 'package:movie_app/screens/books_screen.dart';
import 'package:movie_app/screens/movies_screen.dart';

class _User extends Session {
  @override
  int get userId => 73;
}

class _FixtureApi extends ApiClient {
  _FixtureApi(super.session);
  final lateFilm = Completer<List<dynamic>>();
  @override
  Future<dynamic> send(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
    bool queueOnFailure = false,
  }) async {
    if (path == '/watchlist') {
      if (query?['media_type'] == 'movie') return lateFilm.future;
      return [
        {'id': 8, 'title': 'Сериал', 'media_type': 'tv'},
      ];
    }
    if (path == '/books/popular') throw ApiException('Нет сети');
    return [];
  }
}

class _Discover extends DiscoverRepository {
  _Discover({required super.api, required super.session});
  @override
  Future<void> load({bool forceRefresh = false}) async {}
  @override
  bool get isEmpty => false;
  @override
  List<Movie> get heroSlides => const [Movie(id: 1, title: 'Тестовая подборка')];
}

class _Series extends SeriesRepository {
  _Series({required super.api, required super.session});
  @override
  List<TvProgress> get progress => const [
    TvProgress(showId: 8, title: 'Самая длинная история из трёх городов', season: 2, episode: 12),
  ];
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStore.init();
    LocalStore.bind(73);
  });

  test('Смена типа во время загрузки не заменяет сериалы фильмами', () async {
    final session = _User(), api = _FixtureApi(session);
    final repo = MovieRepository(api: api, session: session);
    final refresh = repo.refresh();
    await Future<void>.delayed(Duration.zero);
    await repo.setMediaType('tv');
    api.lateFilm.complete([
      {'id': 1, 'title': 'Фильм'},
    ]);
    await refresh;
    expect(repo.watchlist.single.title, 'Сериал');
    expect(repo.watchlist.single.isTv, isTrue);
  });

  testWidgets('На телефоне просмотр впереди дневника, доступна следующая серия', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final session = _User(), api = _FixtureApi(session);
    api.lateFilm.complete([]);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(
            create: (_) => MovieRepository(api: api, session: session),
          ),
          ChangeNotifierProvider<DiscoverRepository>(
            create: (_) => _Discover(api: api, session: session),
          ),
          ChangeNotifierProvider<SeriesRepository>(
            create: (_) => _Series(api: api, session: session),
          ),
        ],
        child: const MaterialApp(home: Scaffold(body: MoviesScreen())),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Продолжить · S2E12'), findsOneWidget);
    expect(find.text('Мои списки'), findsOneWidget);
    expect(find.text('Скачанное'), findsOneWidget);
    expect(find.text('Подробнее'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Мои списки'));
    await tester.pumpAndSettle();
    expect(find.text('Дневник'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Закладка доступна, когда книжный каталог не отвечает', (tester) async {
    final session = _User(), api = _FixtureApi(session);
    final repo = BookRepository(api: api, session: session);
    await ReadingProgress.save(
      73,
      const Book(bookId: 'opaque', title: 'Пример'),
      15,
      note: 'Вернуться',
    );
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: repo,
        child: const MaterialApp(home: Scaffold(body: BooksScreen())),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Пример'), findsOneWidget);
    expect(find.text('Страница 15'), findsOneWidget);
    expect(find.text('Вернуться'), findsOneWidget);
    expect(find.text('Повторить'), findsOneWidget);
    expect(repo.read, isEmpty);
    expect(tester.takeException(), isNull);
  });

  test('Страница и заметки остаются отдельными для каждой книги и пользователя', () async {
    const a = Book(bookId: 'A', title: 'Первый том', pageCount: 120);
    const b = Book(bookId: 'B', title: 'Второй том');
    await ReadingProgress.save(73, a, 60, note: 'заметка');
    expect(ReadingProgress.find(73, 'A')!.fraction, 0.5);
    await ReadingProgress.save(73, a, 73, note: 'цитата');
    await ReadingProgress.save(73, a, 60, note: 'исправлено', moveBookmark: false);
    final progress = ReadingProgress.find(73, 'A')!;
    expect(progress.notes, {'60': 'исправлено', '73': 'цитата'});
    expect(progress.page, 73);
    await ReadingProgress.save(73, b, 91);
    expect(ReadingProgress.find(73, 'B')!.label, 'Страница 91');
    expect(ReadingProgress.all(74), isEmpty);
    await expectLater(ReadingProgress.save(73, a, 121), throwsArgumentError);
    LocalStore.bind(74);
    await expectLater(ReadingProgress.save(73, a, 24), throwsStateError);
    expect(ReadingProgress.find(73, 'A')!.page, 73);
  });

  testWidgets('Медленный ответ поиска не заменяет новый и не возвращается после очистки', (tester) async {
    final requests = <String, Completer<List<SearchResult>>>{};
    await tester.pumpWidget(
      MaterialApp(
        home: SearchScreen(
          hint: 'Поиск',
          onPick: (_, _) {},
          onSearch: (query) => (requests[query] = Completer<List<SearchResult>>()).future,
        ),
      ),
    );
    Future<void> type(String q) async {
      await tester.enterText(find.byType(TextField), q);
      await tester.pump(const Duration(milliseconds: 410));
    }

    await type('А');
    await type('Б');
    requests['Б']!.complete([const SearchResult(title: 'Новый', payload: 0)]);
    await tester.pumpAndSettle();
    requests['А']!.complete([const SearchResult(title: 'Устаревший', payload: 1)]);
    await tester.pumpAndSettle();
    expect(find.text('Новый'), findsOneWidget);
    expect(find.text('Устаревший'), findsNothing);
    await type('В');
    await tester.tap(find.byTooltip('Очистить поиск'));
    requests['В']!.complete([const SearchResult(title: 'Ненужный', payload: 2)]);
    await tester.pumpAndSettle();
    expect(find.text('Ненужный'), findsNothing);
    expect(find.text('Начни вводить название'), findsOneWidget);
  });

  testWidgets('Повтор рекомендации сохраняет исходный вопрос', (tester) async {
    final asked = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AiSuggestTab<String>(
            prompt: 'Ищем книги',
            fetch: (query) async {
              asked.add(query);
              if (asked.length == 1) throw ApiException('Нет связи');
              return ['Результат'];
            },
            cardBuilder: (_, s) => Text(s),
          ),
        ),
      ),
    );
    expect(find.text('Ищем книги'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Научпоп до 200 страниц');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Попробовать ещё раз'));
    await tester.pumpAndSettle();
    expect(asked, ['Научпоп до 200 страниц', 'Научпоп до 200 страниц']);
    expect(find.text('Результат'), findsOneWidget);
  });
}
