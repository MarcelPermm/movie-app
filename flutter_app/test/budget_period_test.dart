import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/core/api_client.dart';
import 'package:movie_app/core/local_store.dart';
import 'package:movie_app/core/session.dart';
import 'package:movie_app/data/budget_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Pending extends ApiClient {
  _Pending(this.waitFor) : super(Session());

  final String waitFor;
  final requested = Completer<void>();
  final release = Completer<void>();

  @override
  Future<dynamic> get(String path, {Map<String, String>? query}) async {
    if (path == waitFor && !requested.isCompleted) {
      requested.complete();
      await release.future;
    }
    if (path == '/budget/expenses') {
      return [
        {'id': 1, 'category_id': 1, 'amount': int.parse(query!['month']!)},
      ];
    }
    if (path == '/budget/events') {
      return [
        {
          'id': 4,
          'name': 'Маршрут',
          'start_date': '${query!['year']}-${query['month']!.padLeft(2, '0')}-05',
          'planned_total': int.parse(query['month']!),
        },
      ];
    }
    return [];
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStore.init();
  });
  for (final path in ['/budget/expenses', '/budget/events', '/trips/4/expenses']) {
    test('Switching month with $path pending keeps the final month in cache', () async {
      await LocalStore.clear();
      final api = _Pending(path);
      addTearDown(api.dispose);
      final repo = BudgetRepository(api: api, session: api.session);
      final loading = repo.load();
      await api.requested.future;
      await repo.shiftMonth(1);
      await repo.shiftMonth(1);
      api.release.complete();
      await loading;
      expect(repo.ownTotal, repo.month.month);
      expect(repo.tripPlan, repo.month.month);
      await repo.load();
      expect(repo.ownTotal, repo.month.month);
      expect(repo.tripPlan, repo.month.month);
    });
  }
}
