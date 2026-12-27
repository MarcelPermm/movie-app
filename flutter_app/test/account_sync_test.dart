import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movie_app/core/account_sync.dart';
import 'package:movie_app/core/local_ledger.dart';
import 'package:movie_app/core/local_store.dart';
import 'package:movie_app/core/session.dart';
import 'package:movie_app/data/budget_limits.dart';
import 'package:shared_preferences/shared_preferences.dart';

LedgerDocument sample({int a = 25, int b = 90}) => LocalLedger.normalize(71, {
  'user': 71,
  'version': 1,
  'expenses': [
    {'id': -1, 'date': '2024-02-16', 'amount': a, 'amount_cents': a * 100 + 1, 'note': 'чай'},
    {'id': -2, 'date': '2024-02-11', 'amount': b},
  ],
  'travel': [],
  'trips': [],
  'review': [
    {'date': '2024-02-02', 'label': 'test', 'group': 'other', 'page': 1, 'cents': 250},
  ],
  'plans': {
    '2024-02': {'6,7': 555},
  },
});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStore.init();
    await LocalStore.clear();
  });
  Future<Session> phone({bool legacy = false}) async {
    String? stored;
    final s = Session(
      ledger: LocalLedger(
        read: (_) => stored,
        write: (_, data) {
          stored = data;
        },
      ),
    );
    await s.signIn({'id': 71, 'username': 'tester', if (!legacy) 'budget_session': 'mocked'});
    return s;
  }

  http.Response ok(Object data) => http.Response.bytes(utf8.encode(jsonEncode(data)), 200);

  test('passwordless upgrade restores account, limits and review without uploading duplicates', () async {
    final s = await phone(legacy: true);
    final paths = <String>[];
    final sync = AccountSync(
      s,
      httpClient: MockClient((req) async {
        paths.add('${req.method} ${req.url.path}');
        if (req.url.path == '/auth/login') {
          expect(jsonDecode(req.body), {'username': 'tester', 'password': '', 'budget_sync': true});
          return ok({'id': 71, 'budget_session': 'mocked'});
        }
        expect(req.headers['Authorization'], 'Bearer mocked');
        return ok({'user': 71, 'revision': 1, 'document': sample()});
      }),
    );
    addTearDown(sync.dispose);
    await sync.refresh();
    expect(s.budgetStatus.value, startsWith('Обновлено'));
    expect(s.ledger.regular.first.cents, 2501);
    expect(s.ledger.regular.first.note, 'чай');
    expect(s.ledger.review.single.cents, 250);
    expect(MonthlyLimits.read(71, DateTime(2024, 2)).entries.single.rubles, 555);
    s.ledger.open(71);
    expect(s.ledger.base, sample());
    await sync.refresh();
    expect(paths, ['POST /auth/login', 'GET /budget/cloud', 'GET /budget/cloud']);
  });

  test('stale revision retries, preserving other device edit, local deletion and monthly plan', () async {
    final s = await phone();
    var doc = sample(), revision = 1, writes = 0;
    final sync = AccountSync(
      s,
      httpClient: MockClient((req) async {
        if (req.method == 'PUT') {
          final update = jsonDecode(req.body);
          expect(update['revision'], revision);
          if (++writes == 1) {
            doc = sample(b: 45);
            revision++;
            return http.Response('', 409);
          }
          doc = update['document'];
          return ok({'revision': ++revision});
        }
        return ok({'user': 71, 'revision': revision, 'document': doc});
      }),
    );
    addTearDown(sync.dispose);
    await sync.refresh();
    s.ledger.removeExpense(-1);
    await MonthlyLimits([
      MonthLimit([6, 7], 333),
    ]).write(71, DateTime(2024, 2));
    await sync.refresh();
    expect(s.budgetStatus.value, startsWith('Обновлено'));
    expect(writes, 2);
    expect(doc['expenses'].length, 1);
    expect(doc['expenses'].single['amount'], 45);
    expect(doc['plans']['2024-02']['6,7'], 333);
    expect(s.ledger.regular.single.amount, 45);
    await sync.refresh();
    expect(writes, 2);
  });

  test('a mismatched account cannot populate or overwrite the local ledger', () async {
    final s = await phone();
    final sync = AccountSync(
      s,
      httpClient: MockClient((_) async => ok({'user': 999, 'revision': 1, 'document': sample()})),
    );
    addTearDown(sync.dispose);
    await sync.refresh();
    expect(s.ledger.regular, isEmpty);
    expect(s.budgetTicket, isNull);
    expect(LocalStore.budgetPlans(71), isEmpty);
  });

  test('simultaneous changes to one expense or overlapping groups are not silently overwritten', () {
    expect(() => mergeLedger(71, sample(), sample(a: 50), sample(a: 34)), throwsA(isA<SyncConflict>()));
    final other = sample()
      ..['plans'] = {
        '2024-02': {'7,8': 200},
      };
    expect(() => mergeLedger(71, null, sample(), other), throwsA(isA<SyncConflict>()));
    final remote = sample()..['plans'] = {};
    expect(mergeLedger(71, sample(), sample(), remote)['plans'], isEmpty);
  });

  test('independent expenses in a trip recompute the total', () {
    LedgerDocument trip(int a, int b) => LocalLedger.normalize(71, {
      ...sample(),
      'trips': [
        {'id': -3, 'name': 'Test'},
      ],
      'travel': [
        {'id': -4, 'trip_id': -3, 'amount': a, 'date': '2024-02-14'},
        {'id': -5, 'trip_id': -3, 'amount': b, 'date': '2024-02-15'},
      ],
    });
    final doc = mergeLedger(71, trip(1, 2), trip(3, 2), trip(1, 4));
    expect(doc['trips'].single['actual_total'], 7);
  });
}
