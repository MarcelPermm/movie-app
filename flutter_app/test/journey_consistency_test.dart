import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movie_app/core/account_sync.dart';
import 'package:movie_app/core/api_client.dart';
import 'package:movie_app/core/life_store.dart';
import 'package:movie_app/core/local_ledger.dart';
import 'package:movie_app/core/local_store.dart';
import 'package:movie_app/core/progress_sync.dart';
import 'package:movie_app/core/session.dart';
import 'package:movie_app/core/sync_queue.dart';
import 'package:movie_app/data/budget_repository.dart';
import 'package:movie_app/data/trip_repository.dart';
import 'package:movie_app/models/json.dart';
import 'package:movie_app/models/trip.dart';
import 'package:movie_app/widgets/trip_memory.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Trips extends ApiClient {
  _Trips(super.session);
  final payments = <int, Map<String, dynamic>>{};
  final ids = <String, int>{};
  bool lostReply = false, refuse = false;
  final trip = const Trip(id: 7, name: 'Тест');
  @override
  Future<dynamic> send(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
    bool queueOnFailure = false,
  }) async {
    if (refuse && method != 'GET') throw ApiException('Отказ', statusCode: 422);
    if (method == 'POST') {
      final ref = body!['client_ref'] as String;
      final id = ids.putIfAbsent(ref, () => ids.length + 1);
      payments.putIfAbsent(id, () => {...body, 'trip_id': 7, 'id': id});
      if (lostReply) {
        if (!queueOnFailure) throw ApiException('Нет сети');
        await SyncQueue.enqueue(
          PendingOp(method: method, path: path, body: body),
          user: session.userId,
        );
        return null;
      }
      return payments[id];
    }
    if (method == 'PATCH') {
      final id = int.parse(path.split('/').last);
      payments[id]!.addAll(body!);
      return payments[id];
    }
    final rows = [...payments.values, if (payments.isNotEmpty) payments.values.first];
    if (path == '/trips') return [trip.toJson()];
    if (path == '/trips/7/expenses') return rows;
    if (path == '/budget/events') {
      return {
        'events': [trip.toJson()],
        'expenses': rows,
      };
    }
    return [];
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const account = {'id': 88, 'username': 'demo', 'budget_session': 'fixture'};
  Session install() => Session(
    ledger: LocalLedger(read: (_) => null, write: (_, _) {}),
  );
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStore.init();
    await LocalStore.clear();
    LocalStore.bind(null);
  });
  test('Offline trip, stop, payment, edit and removal resolve IDs in order across retries', () async {
    final session = install();
    await session.signIn(account);
    var offline = true, lostReply = true;
    final log = <String>[];
    final paid = <int, Map<String, dynamic>>{};
    final ids = <String, int>{};
    final api = ApiClient(
      session,
      transport: MockClient((req) async {
        if (offline) throw http.ClientException('Нет сети');
        final path = req.url.path;
        expect(path, isNot(contains('/-')));
        log.add('${req.method} $path');
        final body = req.bodyBytes.isEmpty ? {} : jsonDecode(utf8.decode(req.bodyBytes));
        http.Response ok(Object data) => http.Response.bytes(utf8.encode(jsonEncode(data)), 200);
        if (path == '/trips' && req.method == 'POST') return ok({...body, 'id': 17});
        if (path == '/trips/17/expenses') {
          if (req.method == 'GET') return ok(paid.values.toList());
          final id = ids.putIfAbsent(body['client_ref'], () => 60 + ids.length);
          paid.putIfAbsent(id, () => {...body, 'id': id, 'trip_id': 17});
          if (lostReply) throw http.ClientException('Не получен ответ');
          return ok(paid[id]!);
        }
        final id = int.parse(path.split('/').last);
        if (req.method == 'DELETE') return ok(paid.remove(id)!);
        paid[id]!.addAll(Map<String, dynamic>.from(body));
        return ok(paid[id]!);
      }),
    );
    final trips = TripRepository(api: api, session: session);
    final budget = BudgetRepository(api: api, session: session);
    addTearDown(() {
      trips.dispose();
      budget.dispose();
      api.dispose();
    });
    await trips.addTrip(name: 'Город');
    final initial = trips.trips.single.id;
    const moment = '/2026-11-01T21:00/night';
    await LocalStore.writeMap('organizer::u88', {
      'stop-$initial$moment': 'Поезд',
      'stopDetails-$initial/night': {'address': 'Вокзал'},
      'packing-$initial': ['Книга'],
    });
    await trips.addExpense(initial, amount: 500, day: TripExpense.withStop('', 'night'));
    await trips.updateExpense(trips.expensesOf(initial).single, amount: 700);
    await Future<void>.delayed(const Duration(milliseconds: 3));
    await trips.addExpense(initial, amount: 900);
    await trips.removeExpense(trips.expensesOf(initial).last);
    expect(trips.pendingWrites, 5);
    expect(budget.tripCents, 70000);
    offline = false;
    await SyncQueue.flush(api);
    expect(trips.pendingWrites, 4);
    expect(trips.tripById(initial)!.id, 17);
    expect(budget.tripSpending.single.tripId, 17);
    expect(LocalStore.readMap('organizer::u88')?['stop-17$moment'], 'Поезд');
    expect(LocalStore.readMap('organizer::u88')?['packing-17'], ['Книга']);
    lostReply = false;
    await trips.loadTree(initial, forceRefresh: true);
    expect(trips.pendingWrites, 0);
    expect(log.where((s) => s.startsWith('PATCH')), ['PATCH /trip-expenses/60']);
    expect(log.where((s) => s.startsWith('DELETE')), ['DELETE /trip-expenses/61']);
    expect(paid, hasLength(1));
    expect(paid[60]!['amount'], 700);
    expect(trips.expensesOf(17).single.stopId, 'night');
    expect(budget.tripSpending.single.expense.id, 60);
    expect(budget.tripCents, 70000);
  });
  test('A refund, repeated POST after lost response, duplicated GET and changing the bank month', () async {
    final session = install();
    await session.signIn(account);
    final api = _Trips(session);
    final trips = TripRepository(api: api, session: session);
    final budget = BudgetRepository(api: api, session: session);
    addTearDown(() {
      trips.dispose();
      budget.dispose();
      api.dispose();
    });
    final m = budget.month;
    await trips.load();
    await trips.loadTree(7);
    for (final (day, value) in [(1, 5000), (5, 600), (6, 900), (6, -200)]) {
      api.lostReply = value == -200;
      await trips.addExpense(
        7,
        amount: value,
        date: DateTime(m.year, m.month, day),
        day: value == 5000 ? TripExpense.withStop('День 2', 'station') : '',
      );
    }
    expect(api.payments, hasLength(4));
    expect(trips.pendingWrites, 1);
    expect(budget.totalCents, 630000);
    await trips.loadTree(7, forceRefresh: true);
    expect(trips.expensesOf(7), hasLength(4));
    api.lostReply = false;
    for (int i = 0; i < 2; i++) {
      await trips.loadTree(7, forceRefresh: true);
      await budget.refresh();
      expect(budget.lastError, isNull);
      expect(trips.pendingWrites, 0);
      expect(api.ids, hasLength(4));
      expect(trips.expensesOf(7), hasLength(4));
      expect(trips.actualOf(trips.tripById(7)!), 6300);
      expect(budget.tripSpending, hasLength(4));
      expect(budget.totalCents, 630000);
    }
    final advance = trips.expensesOf(7).first;
    expect(advance.dayLabel, 'День 2');
    expect(advance.stopId, 'station');
    final newDay = DateTime(m.year, m.month + 1, 9);
    await trips.updateExpense(advance, date: newDay);
    expect(budget.totalCents, 130000);
    await budget.shiftMonth(1);
    expect(budget.totalCents, 500000);
    expect(budget.tripSpending.single.expense.date, ymd(newDay));
    expect(budget.tripSpending.single.expense.stopId, 'station');
    expect(TripExpense.withStop(advance.day, null), 'День 2');
    await budget.updateTripExpense(budget.tripSpending.single, amount: 4500);
    expect(trips.expensesOf(7).firstWhere((e) => e.id == advance.id).amount, 4500);
    expect(trips.actualOf(trips.tripById(7)!), 5800);
    api.refuse = true;
    await expectLater(trips.addExpense(7, amount: 100, date: newDay), throwsStateError);
    expect(budget.totalCents, 450000);
    await expectLater(trips.updateExpense(budget.tripSpending.single.expense, amount: 2000), throwsStateError);
    expect(budget.totalCents, 450000);
    expect(trips.actualOf(trips.tripById(7)!), 5800);
  });
  test('Offline diary survives session restart and a round trip through three client stores', () async {
    int revision = 0;
    Map<String, dynamic>? cloud;
    bool online = false;
    http.Response ok(Object result) => http.Response.bytes(utf8.encode(jsonEncode(result)), 200);
    AccountSync attach(Session s) => AccountSync(
      s,
      httpClient: MockClient((req) async {
        if (!online) throw http.ClientException('offline');
        if (req.method == 'GET') {
          final q = req.url.queryParameters;
          return ok({
            'user': 88,
            'revision': 1,
            'document': q['known_budget'] == '1'
                ? null
                : {'user': 88, 'version': 1, 'expenses': [], 'travel': [], 'trips': [], 'review': [], 'plans': {}},
            'changes': {},
            'progress_revision': revision,
            'progress': q['known_progress'] == '$revision' ? null : cloud,
          });
        }
        expect(req.url.path, '/budget/cloud/progress');
        final d = jsonDecode(utf8.decode(req.bodyBytes));
        expect(d['revision'], revision);
        expect(jsonEncode(d), isNot(contains('private-only')));
        cloud = d['document'];
        return ok({'user': 88, 'revision': ++revision});
      }),
    );
    final pc = install();
    await pc.signIn(account);
    final offline = attach(pc);
    await LifeStore.saveEntry(88, 'demo', {'date': '2026-01-02', 'txt': 'До правки', 'm': 3});
    await LocalStore.writeMap('tripMemories::u88', {'7/2026-01-02': 'private-only'});
    await LocalStore.writeMap('diaryDrafts::u88', {'new': 'private-only'});
    await offline.refresh();
    expect(cloud, isNull);
    offline.dispose();
    LocalStore.bind(null);
    final restarted = install()
      ..restore()
      ..budgetTicket = 'fixture';
    expect(LifeStore.diary['demo']['txt'], 'До правки');
    online = true;
    final reconnect = attach(restarted);
    await reconnect.refresh();
    expect(cloud!['organizer']['diaryV6'], hasLength(1));
    final disk = ProgressStore(88).snapshot(), base = ProgressStore(88).base!;
    reconnect.dispose();
    for (final device in ['browser', 'android', 'pc']) {
      await LocalStore.clear();
      final client = install();
      await client.signIn(account);
      if (device == 'pc') {
        await LocalStore.writeMap('organizer::u88', disk['organizer']);
        await LocalStore.writeMap('progressBase::u88', base);
      }
      final sync = attach(client);
      await sync.refresh();
      if (device == 'browser') {
        expect(LifeStore.diary['demo']['txt'], 'До правки');
        await LifeStore.saveEntry(88, 'demo', {...LifeStore.diary['demo'], 'txt': 'После правки', 'hidden': true});
      }
      await sync.refresh();
      expect(LifeStore.diary, hasLength(1));
      expect(LifeStore.diary['demo']['txt'], 'После правки');
      expect(LifeStore.diary['demo']['hidden'], true);
      sync.dispose();
    }
    expect(revision, 2);
  });
  test('Hiding concurrently with an edit conceals the new text, including conflict copies', () {
    ProgressMap doc(String txt, String rev, [bool hide = false]) => {
      'organizer': {
        'diaryV6': {
          'key': {'txt': txt, 'revisionId': rev, if (hide) 'hidden': true},
        },
      },
    };
    final old = doc('first', 'old'), edited = doc('second', 'a'), hidden = doc('first', 'b', true);
    for (final (a, b) in [(edited, hidden), (hidden, edited), (edited, doc('third', 'c', true))]) {
      final out = mergeProgress(old, a, b);
      final Map rows = out['organizer']['diaryV6'];
      expect(rows, hasLength(a == hidden || b == hidden ? 1 : 2));
      expect(rows.values.every((v) => v['hidden'] == true), true);
      expect(rows.values.any((v) => v['txt'] == 'second'), true);
      expect(mergeProgress(out, out, out), out);
    }
  });
  testWidgets('A postcard stays local and is covered after profile change', (tester) async {
    LocalStore.bind(88);
    await LifeStore.saveEntry(88, 'diary', {'txt': 'Тайна', 'hidden': true});
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: TripMemory(tripId: 7, day: '2026-01-02')),
      ),
    );
    Future<void> tap(String label) async {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    await tap('Открытка дня');
    expect(find.text('Тайна'), findsNothing);
    await tester.enterText(find.byType(TextField), 'Деталь');
    await tap('Сохранить открытку');
    expect(find.text('Деталь'), findsNothing);
    expect(jsonEncode(ProgressStore(88).snapshot()), isNot(contains('Деталь')));
    await tap('Открытка дня');
    expect(find.text('Деталь'), findsOneWidget);
    LocalStore.bind(77);
    await tester.pumpAndSettle();
    expect(find.text('Деталь'), findsNothing);
    expect(find.text('Показать'), findsNothing);
  });
}
