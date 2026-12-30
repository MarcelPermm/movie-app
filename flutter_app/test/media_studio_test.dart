import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/core/api_client.dart';
import 'package:movie_app/core/local_store.dart';
import 'package:movie_app/core/session.dart';
import 'package:movie_app/data/book_repository.dart';
import 'package:movie_app/data/discover_repository.dart';
import 'package:movie_app/data/movie_repository.dart';
import 'package:movie_app/data/reading_progress.dart';
import 'package:movie_app/models/book.dart';
import 'package:movie_app/models/movie.dart';
import 'package:movie_app/screens/books_screen.dart';
import 'package:movie_app/screens/movies_screen.dart';
import 'package:movie_app/screens/overview_screen.dart';
import 'package:movie_app/theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Account extends Session {
  _Account(this.userId);
  @override
  final int userId;
}

class _Fixture extends ApiClient {
  _Fixture(super.session);
  @override
  Future<dynamic> send(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
    bool queueOnFailure = false,
  }) async {
    if (path == '/books/popular') {
      return [
        {'book_id': 'book', 'title': 'Другая книга', 'author': 'Автор'},
      ];
    }
    return [];
  }
}

class _Catalog extends DiscoverRepository {
  _Catalog({required super.api, required super.session});
  @override
  Future<void> load({bool forceRefresh = false}) async {}
  @override
  List<Movie> get popularMovies => List.generate(
    6,
    (i) => Movie(
      id: i + 1,
      title: 'Очень длинное название фильма с продолжением ${i + 1}',
      overview: 'Описание фильма с длинным заголовком для проверки на узких экранах',
      releaseYear: DateTime.now().year,
      voteCount: 340,
      voteAverage: 8.1,
      genres: const ['Фантастика', 'Приключения'],
    ),
  );
  @override
  List<Movie> get popularTv => const [Movie(id: 1, title: 'Тестовый сериал', mediaType: 'tv')];
  @override
  List<Movie> get heroSlides => popularMovies.take(5).toList();
  @override
  bool get isEmpty => false;
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStore.init();
  });
  for (final theme in [AppThemeId.classic, AppThemeId.paper, AppThemeId.bento]) {
    for (final width in [320.0, 390.0, 1280.0]) {
      testWidgets('Кино и книги · ${theme.name} · $width', (tester) async {
        tester.view.physicalSize = Size(width, 820);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final old = AppTheme.notifier.value;
        AppTheme.notifier.value = theme;
        addTearDown(() => AppTheme.notifier.value = old);
        final session = _Account(theme.index * 2000 + width.toInt()), api = _Fixture(session);
        LocalStore.bind(session.userId);
        final library = MovieRepository(api: api, session: session);
        Widget shell(Widget child) => MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: library),
            ChangeNotifierProvider<DiscoverRepository>(
              create: (_) => _Catalog(api: api, session: session),
            ),
            ChangeNotifierProvider<BookRepository>(
              create: (_) => BookRepository(api: api, session: session),
            ),
          ],
          child: MaterialApp(
            theme: buildAppTheme(),
            home: Scaffold(body: child),
          ),
        );
        await tester.pumpWidget(shell(const MoviesScreen()));
        await tester.pumpAndSettle();
        expect(find.text('Подробнее'), findsOneWidget);
        expect(find.text('Смотреть'), findsOneWidget);
        await tester.tap(find.byTooltip('Следующий кадр'));
        await tester.pumpAndSettle();
        final hero = find.byType(MediaSpotlight);
        expect(tester.widget<MediaSpotlight>(hero.first).movie.id, 2);
        await tester.tap(find.descendant(of: hero, matching: find.byTooltip('В список')).first);
        await tester.pumpAndSettle();
        expect(library.isInWatchlist(2), isTrue);
        await tester.tap(find.descendant(of: hero, matching: find.byTooltip('Убрать из списка')).first);
        await tester.pumpAndSettle();
        expect(library.isInWatchlist(2), isFalse);
        await tester.tap(find.text('Сериалы'));
        await tester.pumpAndSettle();
        expect(find.text('Тестовый сериал'), findsWidgets);
        expect(tester.takeException(), isNull);
        await ReadingProgress.save(
          session.userId,
          const Book(bookId: 'a', title: 'История длинной поездки', author: 'Автор книги', pageCount: 368),
          184,
          note: 'Цитата',
        );
        await tester.pumpWidget(shell(const BooksScreen()));
        await tester.pumpAndSettle();
        expect(find.text('50%'), findsOneWidget);
        expect(find.text('Цитата'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  }
}
