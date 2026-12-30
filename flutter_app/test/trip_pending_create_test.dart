import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movie_app/core/api_client.dart';
import 'package:movie_app/core/local_ledger.dart';
import 'package:movie_app/core/local_store.dart';
import 'package:movie_app/core/session.dart';
import 'package:movie_app/core/sync_queue.dart';
import 'package:movie_app/data/trip_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Session session;
  late ApiClient api;
  late TripRepository trips;
  late Completer<void> started, reply;
  late List<String> requests;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStore.init();
    await LocalStore.clear();
    LocalStore.bind(null);
    session = Session(
      ledger: LocalLedger(read: (_) => null, write: (_, _) {}),
    );
    await session.signIn({'id': 88, 'username': 'fixture'});
    started = Completer<void>();
    reply = Completer<void>();
    requests = [];
    api = ApiClient(
      session,
      transport: MockClient((req) async {
        final path = req.url.path;
        requests.add('${req.method} $path');
        final body = req.bodyBytes.isEmpty
            ? {}
            : jsonDecode(utf8.decode(req.bodyBytes));
        http.Response ok(Object row) =>
            http.Response.bytes(utf8.encode(jsonEncode(row)), 200);
        if (req.method == 'POST') {
          if (!started.isCompleted) {
            started.complete();
            await reply.future;
          }
          if (path == '/trips') return ok({...body, 'id': 17});
          if (path == '/trips/17/expenses') {
            return ok({...body, 'id': 63, 'trip_id': 17});
          }
        }
        if (req.method == 'PATCH') return ok(body);
        return http.Response('', 404);
      }),
    );
    trips = TripRepository(api: api, session: session);
    addTearDown(() {
      trips.dispose();
      api.dispose();
    });
  });

  test(
    'Правка, билет и платёж до ответа POST остаются у созданной поездки',
    () async {
      final pending = trips.addTrip(name: 'Город');
      await started.future;
      final draft = trips.trips.single;
      await LocalStore.writeMap('tripWallet::u88', {
        '${draft.id}/one': 'fixture',
      });
      await trips.updateTrip(draft, name: 'Новый город');
      await trips.addExpense(draft.id, amount: 120);
      reply.complete();
      await pending;
      await SyncQueue.flush(api);
      expect(trips.pendingWrites, 0);
      expect(trips.tripById(draft.id)?.id, 17);
      expect(trips.trips.single.name, 'Новый город');
      expect(trips.trips.single.actualTotal, 120);
      expect(trips.expensesOf(17).single.id, 63);
      expect(LocalStore.readMap('tripWallet::u88'), {'17/one': 'fixture'});
      expect(requests, [
        'POST /trips',
        'PATCH /trips/17',
        'POST /trips/17/expenses',
      ]);
      await trips.updateTrip(draft, name: 'Поздняя правка');
      expect(trips.trips.single.name, 'Поздняя правка');
    },
  );

  test(
    'Платёж из формы, открытой до ответа POST, получает постоянный id',
    () async {
      final pending = trips.addTrip(name: 'Город');
      await started.future;
      final temp = trips.trips.single.id;
      reply.complete();
      await pending;
      await trips.addExpense(temp, amount: 250);
      expect(trips.expensesOf(17).single.id, 63);
      expect(trips.trips.single.actualTotal, 250);
      expect(requests, ['POST /trips', 'POST /trips/17/expenses']);
    },
  );

  test('Смена профиля во время POST не переносит данные владельца', () async {
    final pending = trips.addTrip(name: 'Город');
    await started.future;
    await session.signIn({'id': 89, 'username': 'another'});
    reply.complete();
    await pending;
    expect(LocalStore.readList('cache::trips::u89'), isNull);
    expect(LocalStore.readMap('tripAliases::u89'), isNull);
    expect(SyncQueue.pendingFor(89), 0);
  });
}
