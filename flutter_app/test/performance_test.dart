import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/academy/progress.dart';
import 'package:movie_app/core/api_client.dart';
import 'package:movie_app/core/local_store.dart';
import 'package:movie_app/core/session.dart';
import 'package:movie_app/data/series_repository.dart';
import 'package:movie_app/data/discover_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Api extends ApiClient {
  _Api(super.session);
  final times = <String, int>{};
  final clock = Stopwatch();
  bool slow = false;
  final gates = <String, Completer<void>>{};
  final errors = <String>{};
  @override
  Future<dynamic> send(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
    bool queueOnFailure = false,
  }) async {
    final label = path + (query?['media_type'] ?? '');
    times[label] = clock.elapsedMilliseconds;
    if (slow) {
      await Future<void>.delayed(
        Duration(
          milliseconds: switch (path) {
            '/tv/progress' => 65,
            '/tv/follows' => 170,
            '/tv/upcoming' => 250,
            '/popular' => 95,
            _ => 150,
          },
        ),
      );
    }
    if (gates.containsKey(label)) await gates[label]!.future;
    if (errors.contains(label)) throw ApiException('offline');
    return switch (path) {
      '/tv/progress' => [
        {'show_id': 1, 'title': 'Test', 'episode': 2},
      ],
      '/tv/follows' => [
        {'show_id': 1},
      ],
      '/popular' || '/recommendations' => [
        {'id': 1, 'title': 'Test'},
      ],
      _ => [],
    };
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Api api;
  late SeriesRepository series;
  late DiscoverRepository discover;
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStore.init();
  });
  setUp(() async {
    await LocalStore.clear();
    final session = Session();
    await session.signIn({'id': 5150});
    api = _Api(session);
    series = SeriesRepository(api: api, session: session);
    discover = DiscoverRepository(api: api, session: session);
  });
  tearDown(() {
    series.dispose();
    discover.dispose();
    api.dispose();
    api.session.dispose();
  });

  test('Прогресс виден до подписок, ошибка подписок не мешает новым сериям', () async {
    final gate = api.gates['/tv/follows'] = Completer<void>();
    api.errors.add('/tv/follows');
    final pending = series.refresh();
    await Future<void>.delayed(Duration.zero);
    expect(series.progressOf(1)?.episode, 2);
    expect(api.times.containsKey('/tv/upcoming'), isTrue);
    expect(series.syncing, isTrue);
    gate.complete();
    await pending;
    expect(series.lastError, 'offline');
    expect(series.syncing, isFalse);
  });
  test('Запоздалый ответ не откатывает серию, выбранную в плеере', () async {
    final gate = api.gates['/tv/progress'] = Completer<void>();
    final pending = series.refresh();
    await Future<void>.delayed(Duration.zero);
    await series.recordOpen(showId: 1, title: 'Test', season: 1, episode: 4);
    gate.complete();
    await pending;
    expect(series.progressOf(1)?.episode, 4);
  });
  test('Подборки независимы и не попадают в другой профиль', () async {
    final gate = api.gates['/populartv'] = Completer<void>();
    final pending = discover.refresh();
    await Future<void>.delayed(Duration.zero);
    expect(discover.popularMovies, isNotEmpty);
    expect(discover.recommendations, isNotEmpty);
    await api.session.signIn({'id': 5151});
    gate.complete();
    await pending;
    expect(discover.popularTv, isEmpty);
    expect(LocalStore.readList('cache::discover::popular::tv::u5151'), isNull);
  });
  test('Повторение обновляется при ответе, смене дня и смене ученика', () async {
    var date = DateTime(2026, 1, 1);
    final a = Academy(5150, clock: () => date);
    addTearDown(a.dispose);
    expect(a.dueCount, 0);
    await a.finish(0, 4, 5, {0});
    expect(a.dueCount, 1);
    expect(identical(a.deck, a.deck), isTrue);
    a.corrected(0);
    expect(a.dueCount, 0);
    date = date.add(const Duration(days: 1));
    expect(a.dueCount, 1);
    await a.recall(a.deck.single, true);
    expect(a.dueCount, 0);
    a.open(5151);
    expect(a.deck, isEmpty);
  });
  if (const bool.fromEnvironment('BENCH')) {
    test('Локальные замеры, одинаковая задержка тестового API', () async {
      api.slow = true;
      for (int run = 0; run < 5; run++) {
        await LocalStore.clear();
        series.dispose();
        discover.dispose();
        series = SeriesRepository(api: api, session: api.session);
        discover = DiscoverRepository(api: api, session: api.session);
        int? visible;
        series.addListener(() {
          if (series.progress.isNotEmpty) visible ??= api.clock.elapsedMilliseconds;
        });
        api.clock
          ..reset()
          ..start();
        await series.refresh();
        final tv = api.clock.elapsedMilliseconds;
        api.clock.reset();
        await discover.refresh();
        final films = api.clock.elapsedMilliseconds;
        await LocalStore.writeList(
          'study::en::u5150',
          List.generate(1500, (i) => {'word': 'word$i', 'meaning': 'перевод $i', 'missed': i % 7 == 0}),
        );
        final a = Academy(5150);
        expect(a.deck.length, 1500);
        api.clock.reset();
        int due = 0;
        for (int i = 0; i < 50; i++) {
          due += a.deck.where((e) => e.due <= a.today).length;
        }
        final vocab = api.clock.elapsedMicroseconds / 1000;
        expect(due, 75000);
        api.clock.reset();
        for (int i = 0; i < 50; i++) {
          due += a.dueCount;
        }
        final cached = api.clock.elapsedMicroseconds / 1000;
        expect(due, 150000);
        a.dispose();
        // ignore: avoid_print
        print('BENCH progress=$visible series=$tv discover=$films deck50=$vocab cached50=$cached');
      }
    });
  }
}
