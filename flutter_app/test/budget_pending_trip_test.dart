import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movie_app/core/api_client.dart';
import 'package:movie_app/core/local_ledger.dart';
import 'package:movie_app/core/local_store.dart';
import 'package:movie_app/core/session.dart';
import 'package:movie_app/core/sync_queue.dart';
import 'package:movie_app/core/trip_aliases.dart';
import 'package:movie_app/data/budget_repository.dart';
import 'package:movie_app/models/trip.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _DelayedPost extends ApiClient {
  _DelayedPost(super.session, {required super.transport});
  final sent = Completer<void>();
  final reply = Completer<void>();

  @override
  Future<dynamic> post(
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
    bool queueOnFailure = true,
  }) async {
    expect(path, '/trips/7/expenses');
    sent.complete();
    await reply.future;
    return {...body!, 'id': 42, 'trip_id': 7};
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const trip = Trip(id: 7, name: 'Город');
  late Session session;
  late _DelayedPost api;
  late BudgetRepository budget;
  final requests = <String>[];
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStore.init();
    await LocalStore.clear();
    session = Session(ledger: LocalLedger(read: (_) => null, write: (_, _) {}));
    await session.signIn({'id': 81});
    requests.clear();
    api = _DelayedPost(
      session,
      transport: MockClient((request) async {
        if (request.method == 'GET') return http.Response('[]', 200);
        requests.add('${request.method} ${request.url.path}');
        return http.Response('{}', 200);
      }),
    );
    budget = BudgetRepository(api: api, session: session);
    await LocalStore.writeList('cache::trips::u81', [trip.toJson()]);
  });
  tearDown(() {
    budget.dispose();
    api.dispose();
    LocalStore.bind(null);
  });

  for (final remove in [false, true]) {
    test('Запоздалый ответ на трату в бюджете сохраняет ${remove ? "удаление" : "правку"}', () async {
      final pending = budget.addTripExpense(trip: trip, date: DateTime.now(), amount: 100);
      await api.sent.future;
      await budget.refresh();
      final row = budget.tripSpending.single;
      expect(row.expense.id, isNegative);
      if (remove) {
        await budget.removeTripExpense(row);
      } else {
        await budget.updateTripExpense(row, amount: 350, note: 'Уточнение');
      }
      expect(budget.pendingWrites, 1);
      final ids = session.tripIdsChanged.value;
      final paid = session.tripPaymentsChanged.value;
      api.reply.complete();
      await pending;
      expect(session.tripIdsChanged.value, ids + 1);
      expect(session.tripPaymentsChanged.value, paid + 1);
      expect(TripAliases.resolve(81, '/trip-expenses/${row.expense.id}'), '/trip-expenses/42');
      expect(budget.tripTotal, remove ? 0 : 350);
      final entries = LocalStore.readList('cache::trip::7::expenses::u81')!;
      expect(LocalStore.readList('cache::trips::u81')!.single['actual_total'], remove ? 0 : 350);
      if (remove) {
        expect(budget.tripSpending, isEmpty);
        expect(entries, isEmpty);
      } else {
        expect(budget.tripSpending.single.expense.id, 42);
        expect(budget.tripSpending.single.expense.note, 'Уточнение');
        expect(entries.single['id'], 42);
        expect(entries.single['amount'], 350);
      }
      await SyncQueue.flush(api);
      expect(requests, [remove ? 'DELETE /trip-expenses/42' : 'PATCH /trip-expenses/42']);
      expect(budget.pendingWrites, 0);
    });
  }

  test('Ответ после смены владельца не меняет бюджет новой сессии', () async {
    final pending = budget.addTripExpense(trip: trip, date: DateTime.now(), amount: 100);
    await api.sent.future;
    await session.signIn({'id': 82});
    await budget.load();
    final ids = session.tripIdsChanged.value;
    final paid = session.tripPaymentsChanged.value;
    api.reply.complete();
    await pending;
    expect(budget.tripSpending, isEmpty);
    expect(LocalStore.readList('cache::trip::7::expenses::u82'), isNull);
    expect(session.tripIdsChanged.value, ids);
    expect(session.tripPaymentsChanged.value, paid);
  });
}
