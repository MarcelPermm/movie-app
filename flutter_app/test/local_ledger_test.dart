import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/core/api_client.dart';
import 'package:movie_app/core/local_ledger.dart';
import 'package:movie_app/core/local_store.dart';
import 'package:movie_app/core/session.dart';
import 'package:movie_app/data/budget_repository.dart';
import 'package:movie_app/data/trip_repository.dart';
import 'package:movie_app/models/json.dart';
import 'package:movie_app/screens/statement_review.dart';
import 'package:movie_app/theme.dart';
import 'package:movie_app/widgets/common.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Remote extends ApiClient {
  _Remote(super.session);
  final log = <String>[];
  @override
  Future<dynamic> send(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
    bool queueOnFailure = false,
  }) async {
    log.add('$method $path');
    if (path == '/budget/expenses') {
      return [
        {'id': 5, 'amount': 100, 'date': ymd(DateTime.now())},
      ];
    }
    return [];
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Session session;
  late TripRepository trips;
  late BudgetRepository budget;
  late _Remote api;
  late String data;
  final today = ymd(DateTime.now());
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStore.init();
  });
  setUp(() async {
    await LocalStore.clear();
    data = jsonEncode({
      'version': 1,
      'user': 42,
      'expenses': [
        {'id': -10, 'date': today, 'amount': 501, 'merchant': 'Магазин'},
      ],
      'trips': [
        {'id': -40, 'name': 'Город', 'start_date': today, 'end_date': today},
      ],
      'travel': [
        {'id': -41, 'trip_id': -40, 'date': today, 'category': 'Кафе', 'amount': 620},
      ],
      'review': [
        {'label': 'Перевод', 'group': 'СБП', 'cents': 123456, 'date': today, 'page': 1},
      ],
    });
    session = Session(
      ledger: LocalLedger(read: (_) => data, write: (_, s) => data = s),
    );
    await session.signIn({'id': 42});
    api = _Remote(session);
    trips = TripRepository(api: api, session: session);
    budget = BudgetRepository(api: api, session: session);
  });
  tearDown(() {
    trips.dispose();
    budget.dispose();
    api.dispose();
  });
  test('Local entries survive a server refresh without appearing in its cache', () async {
    expect(budget.total, 1121);
    await budget.load(forceRefresh: true);
    await trips.refresh();
    await trips.loadTree(-40, forceRefresh: true);
    expect(budget.total, 1221);
    expect(budget.tripLines.single.spent, 620);
    expect(trips.rootTrips.single.actualTotal, 620);
    expect(budget.entriesGrouped[today], hasLength(3));
    expect(api.log.every((e) => e.startsWith('GET') && !e.contains('-40')), isTrue);
    expect(trips.readCache(trips.cacheKey('trips')), isEmpty);
    await budget.refresh();
    expect(budget.total, 1221);
    expect(session.ledger.review.single.cents, 123456);
  });
  test('Local edits, moving and deletion stay private across sessions', () async {
    await budget.updateExpense(budget.expenses.single, amount: 400);
    await trips.updateExpense(trips.expensesOf(-40).single, amount: 900);
    await trips.addExpense(-40, amount: 18);
    expect(budget.total, 1318);
    await budget.updateTripExpense(budget.tripSpending.last, amount: 100);
    await budget.removeTripExpense(budget.tripSpending.first);
    expect(trips.trips.single.actualTotal, 100);
    session.ledger.move(
      -10,
      tripId: -40,
      date: today,
      amount: 400,
      category: 'Проезд',
      note: '',
      merchant: '',
    );
    expect(budget.ownTotal, 0);
    expect(budget.tripTotal, 500);
    await session.signOut();
    expect(budget.total, 0);
    expect(trips.trips, isEmpty);
    await session.signIn({'id': 41});
    expect(budget.total, 0);
    expect(session.ledger.review, isEmpty);
    await session.signIn({'id': 42});
    expect(budget.total, 500);
    expect(session.ledger.review.single.cents, 123456);
    await trips.removeTrip(trips.trips.single);
    expect(budget.total, 0);
    expect(api.log, isEmpty);
  });
  test('Cents survive editing, moving, refresh and sign-in without per-row rounding', () async {
    await budget.updateExpense(budget.expenses.single, amount: 501, amountCents: 50149);
    await trips.updateExpense(trips.expensesOf(-40).single, amount: 620, amountCents: 62049);
    expect(budget.totalCents, 112198);
    expect(budget.total, 1122);
    expect(centsByCategoryOf(budget.expenses)[null], 50149);
    session.ledger.move(-10, tripId: -40, date: today, amount: 501, category: 'Кафе', note: '', merchant: '');
    await session.signOut();
    await session.signIn({'id': 42});
    expect(budget.ownCents, 0);
    expect(trips.actualCentsOf(trips.rootTrips.single), 112198);
    expect(budget.tripLines.single.categoryCents['Кафе'], 112198);
    await budget.updateTripExpense(budget.tripSpending.last, note: 'Чек');
    await budget.refresh();
    expect(budget.totalCents, 122198);
    expect(api.log.every((v) => v.startsWith('GET')), isTrue);
    expect(formatCents(budget.totalCents), '1 221,98 ₽');
    expect(formatCents(-1), '−0,01 ₽');
    expect(formatCents(180000), '1 800 ₽');
    expect(parseMoneyCents('1 221,98'), 122198);
    expect(parseMoneyCents('0.5'), 50);
    expect(parseMoneyCents('1,123'), isNull);
    expect(parseMoneyCents(editableMoney(61903)), 61903);
  });

  testWidgets('A review search never adds a transaction', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: Builder(
            builder: (ctx) => TextButton(
              onPressed: () => showStatementReview(ctx, session.ledger.review),
              child: const Text('Открыть'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Открыть'));
    await tester.pumpAndSettle();
    expect(find.text('Перевод'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Кафе');
    await tester.pumpAndSettle();
    expect(find.text('Ничего не найдено'), findsOneWidget);
    expect(budget.total, 1121);
    expect(api.log, isEmpty);
  });
}
