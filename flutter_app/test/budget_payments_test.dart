import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/core/api_client.dart';
import 'package:movie_app/core/local_ledger.dart';
import 'package:movie_app/core/local_store.dart';
import 'package:movie_app/core/session.dart';
import 'package:movie_app/data/budget_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Api extends ApiClient {
  _Api(super.session, this.bundled);
  final bool bundled;
  bool failPayments = false;
  final now = DateTime.now();
  @override
  Future<dynamic> get(String path, {Map<String, String>? query}) async {
    final day = DateTime(
      now.year,
      now.month,
      1,
    ).toIso8601String().split('T').first;
    final events = [
      {
        'id': 4,
        'name': 'Route',
        'event_type': 'group',
        'start_date': '2000-01-02',
        'planned_total': 500,
      },
      {
        'id': 5,
        'name': 'City',
        'parent_id': 4,
        'start_date': '2000-01-03',
        'actual_total': 65,
      },
    ];
    final paid = [
      {'id': 31, 'trip_id': 5, 'amount': 43, 'date': day},
      {'id': 32, 'trip_id': 5, 'amount': 22, 'date': '2000-01-02'},
      {'id': 33, 'trip_id': 5, 'amount': 0, 'planned_amount': 800, 'date': day},
    ];
    if (path == '/budget/events') {
      if (failPayments) throw ApiException('timeout');
      return bundled ? {'events': events, 'expenses': paid} : [];
    }
    if (path == '/trips') return events;
    if (path == '/trips/5/expenses') return paid;
    return [];
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStore.init();
  });
  for (final bundled in [false, true]) {
    test(
      'late payment from a different month, bundled=$bundled, survives a failed refresh',
      () async {
        await LocalStore.clear();
        final s = Session(ledger: LocalLedger(read: (_) => null));
        await s.signIn({'id': 7});
        final api = _Api(s, bundled);
        final r = BudgetRepository(api: api, session: s);
        addTearDown(api.dispose);
        addTearDown(r.dispose);
        await r.load();
        expect(r.totalCents, 4300);
        expect(r.tripLines.single.trip.id, 4);
        expect(r.tripPlan, 0);
        api.failPayments = true;
        await r.load(forceRefresh: true);
        expect(r.lastError, isNotNull);
        expect(r.totalCents, 4300);
      },
    );
  }
}
