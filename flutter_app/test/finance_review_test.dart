import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/core/account_sync.dart';
import 'package:movie_app/core/api_client.dart';
import 'package:movie_app/core/local_ledger.dart';
import 'package:movie_app/core/local_store.dart';
import 'package:movie_app/core/session.dart';
import 'package:movie_app/data/budget_repository.dart';
import 'package:movie_app/screens/statement_review.dart';
import 'package:movie_app/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

const candidate = {
  'date': '2025-06-03',
  'label': 'Чайная',
  'cents': 15545,
  'group': 'Возможно, учтено',
  'page': 2,
};

class _Api extends ApiClient {
  _Api(super.session);
  @override
  Future<dynamic> send(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
    bool queueOnFailure = false,
  }) async {
    expect(method, 'GET');
    if (path == '/budget/events') return {'events': [], 'expenses': []};
    return [
      {'date': '2025-06-03', 'merchant': 'Утром', 'amount': 160, 'id': 55},
    ];
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStore.init();
  });
  late LocalLedger ledger;
  late String raw;
  late bool fail;
  setUp(() {
    fail = false;
    raw = jsonEncode({
      'version': 1,
      'user': 7,
      'expenses': [],
      'trips': [],
      'travel': [],
      'review': [candidate, candidate],
    });
    ledger = LocalLedger(
      read: (_) => raw,
      write: (_, value) {
        if (fail) throw StateError('storage');
        raw = value;
      },
    )..open(7);
  });
  test('Сверка хранит копейки, различает две одинаковые оплаты и переживает повторный импорт', () {
    final row = ledger.review.first;
    ledger.decideReview(7, row, ReviewAction.added, categoryId: 77, reason: 'Это моя покупка');
    expect(() => ledger.decideReview(7, row, ReviewAction.added), throwsStateError);
    ledger.open(7);
    expect(ledger.review.first.decision?['reason'], 'Это моя покупка');
    expect(ledger.regular.single.cents, 15545);
    ledger.appendReview(7, [
      {...candidate, 'page': 5},
      candidate,
    ]);
    expect(ledger.review.length, 2);
    expect(ledger.pendingReviewCount, 1);
    ledger.decideReview(7, ledger.review.last, ReviewAction.added);
    expect(ledger.regular.map((e) => e.id).toSet().length, 2);
    ledger.decideReview(7, ledger.review.first, ReviewAction.pending);
    expect(ledger.regular.single.categoryId, isNull);
    ledger.decideReview(7, ledger.review.first, ReviewAction.deferred);
    ledger.decideReview(7, ledger.review.first, ReviewAction.matched, matchedId: 4);
    expect(ledger.pendingReviewCount, 0);
    expect(ledger.regular.single.cents, 15545);
  });
  test('Ошибка записи, смена пользователя и отмена после правок не уничтожают данные', () {
    final row = ledger.review.first;
    fail = true;
    expect(() => ledger.decideReview(7, row, ReviewAction.added), throwsStateError);
    expect(ledger.regular, isEmpty);
    fail = false;
    expect(() => ledger.decideReview(8, row, ReviewAction.added), throwsStateError);
    ledger.decideReview(7, row, ReviewAction.added);
    ledger.updateExpense(ledger.regular.single.copyWith(merchant: 'Исправлено'));
    expect(() => ledger.decideReview(7, ledger.review.first, ReviewAction.pending), throwsStateError);
    expect(ledger.regular.single.label, 'Исправлено');
  });
  test(
    'Два разных решения на разных устройствах объединяются, конфликт одной строки останавливает запись',
    () {
      final before = ledger.snapshot({});
      ledger.decideReview(7, ledger.review.last, ReviewAction.excluded);
      final here = ledger.snapshot({});
      ledger.install(7, before);
      ledger.decideReview(7, ledger.review.first, ReviewAction.added);
      final there = ledger.snapshot({});
      final doc = mergeLedger(7, before, here, there);
      expect((doc['expenses'] as List).length, 1);
      expect(ReviewRow.readAll(doc['review']).where((e) => e.resolved).length, 2);
      ledger.decideReview(7, ledger.review.last, ReviewAction.added);
      expect(() => mergeLedger(7, before, here, ledger.snapshot({})), throwsA(isA<SyncConflict>()));
    },
  );
  for (final width in [320.0, 1080.0]) {
    testWidgets('Сравнение и подтверждение с отменой на ширине $width', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(width, 730);
      addTearDown(t.view.reset);
      final session = Session(ledger: ledger);
      await session.signIn({'id': 7});
      final api = _Api(session);
      final repo = BudgetRepository(api: api, session: session);
      addTearDown(api.dispose);
      addTearDown(repo.dispose);
      await t.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: Builder(
              builder: (ctx) =>
                  TextButton(onPressed: () => showStatementReview(ctx, repo), child: const Text('Открыть')),
            ),
          ),
        ),
      );
      Future<void> tap(String s) async {
        final f = find.text(s).first;
        await t.ensureVisible(f);
        await t.pumpAndSettle();
        await t.tap(f);
        await t.pumpAndSettle();
      }

      await tap('Открыть');
      await tap('Чайная');
      expect(find.text('Утром'), findsOneWidget);
      await tap('Добавить…');
      expect(find.textContaining('315,45'), findsOneWidget);
      expect(ledger.regular, isEmpty);
      await tap('Добавить 155,45 ₽');
      expect(ledger.regular.single.cents, 15545);
      await tap('Отменить');
      expect(ledger.regular, isEmpty);
      expect(t.takeException(), isNull);
    });
  }
}
