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
import 'package:movie_app/screens/budget_screen.dart';
import 'package:movie_app/theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Api extends ApiClient {
  _Api(super.session, this.trips, this.rows);
  final List<Map<String, dynamic>> trips, rows;
  final writes = <String>[];

  @override
  Future<dynamic> send(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
    bool queueOnFailure = false,
  }) async {
    if (method != 'GET') {
      writes.add('$method $path');
      rows.first.addAll(body!);
    }
    return switch (path) {
      '/budget/events' => {'events': trips, 'expenses': rows},
      '/trips' => trips,
      '/trips/1/expenses' => rows,
      _ => [],
    };
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStore.init();
  });
  for (final local in [true, false]) {
    testWidgets('Бюджет сохраняет знак возврата поездки · локальная выписка $local', (t) async {
      await LocalStore.clear();
      addTearDown(() => LocalStore.bind(null));
      final month = DateTime.now();
      final date = ymd(DateTime(month.year, month.month, 2));
      final other = ymd(DateTime(month.year, month.month, 1));
      final id = local ? -1 : 1;
      final trips = <Map<String, dynamic>>[
        {'id': id, 'name': 'Казань', 'start_date': other},
      ];
      final rows = <Map<String, dynamic>>[
        {
          'id': 2 * id,
          'trip_id': id,
          'date': date,
          'amount': -200,
          'category': 'Катер',
          if (local) 'amount_cents': -20035,
        },
        if (!local) {'id': 3, 'trip_id': id, 'date': other, 'amount': 900, 'category': 'Отель'},
      ];
      String? storage = local
          ? jsonEncode({
              'version': 1,
              'user': 9703,
              'trips': trips,
              'travel': rows,
              'expenses': [
                {'id': -3, 'date': other, 'amount': 100, 'amount_cents': 10025, 'merchant': 'Кафе'},
              ],
            })
          : null;
      final ledger = LocalLedger(read: (_) => storage, write: (_, data) => storage = data);
      final session = Session(ledger: ledger);
      await session.signIn({'id': 9703});
      final api = _Api(session, local ? [] : trips, local ? [] : rows);
      addTearDown(api.dispose);
      final budget = BudgetRepository(api: api, session: session);
      addTearDown(budget.dispose);
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: budget),
            ChangeNotifierProvider(
              create: (_) => TripRepository(api: api, session: session),
            ),
          ],
          child: MaterialApp(
            theme: buildAppTheme(),
            home: const Scaffold(body: BudgetScreen()),
          ),
        ),
      );
      await t.pumpAndSettle();
      final line = find.byKey(ValueKey('trip-expense-${2 * id}'));
      expect(find.descendant(of: line, matching: find.text(local ? '−200,35 ₽' : '−200 ₽')), findsOneWidget);
      await t.ensureVisible(line);
      await t.pumpAndSettle();
      await t.tap(line);
      await t.pumpAndSettle();
      expect(find.text('Изменить возврат'), findsOneWidget);
      expect(find.text('Без поездки'), findsNothing);
      final amount = find.byType(TextField).first;
      expect(t.widget<TextField>(amount).controller!.text, local ? '200,35' : '200');
      await t.enterText(amount, '0');
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();
      expect(find.text('Укажи сумму возврата больше нуля'), findsOneWidget);
      expect(api.writes, isEmpty);
      await t.enterText(amount, local ? '100,25' : '−100');
      expect(t.widget<TextField>(amount).controller!.text, local ? '100,25' : '100');
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();
      expect(budget.totalCents, local ? 0 : 80000);
      expect(budget.tripSpending.length, local ? 1 : 2);
      expect(api.writes, local ? isEmpty : ['PATCH /trip-expenses/2']);
      if (local) {
        ledger.open(9703);
        expect(ledger.travel.first.cents, -10025);
      } else {
        expect(rows.first['amount'], -100);
      }
      // Нулевой баланс не должен приводить к делению на ноль на круговой
      // диаграмме, а отрицательный день — к отрицательной высоте столбца.
      await t.ensureVisible(find.text('Аналитика'));
      await t.pumpAndSettle();
      await t.tap(find.text('Аналитика'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.text('100%'), findsOneWidget);
      final refund = find.byKey(ValueKey('spend-$date'));
      await t.ensureVisible(refund);
      await t.pumpAndSettle();
      await t.tap(refund);
      await t.pumpAndSettle();
      expect(find.text('Все дни'), findsOneWidget);
      expect(line, findsOneWidget);
      expect(find.byKey(ValueKey(local ? 'expense--3' : 'trip-expense-3')), findsNothing);
      expect(t.takeException(), isNull);
    });
  }
}
