import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movie_app/core/api_client.dart';
import 'package:movie_app/core/chat_gateway.dart';
import 'package:movie_app/core/local_ledger.dart';
import 'package:movie_app/core/local_store.dart';
import 'package:movie_app/core/session.dart';
import 'package:movie_app/data/budget_analysis.dart';
import 'package:movie_app/data/budget_history.dart';
import 'package:movie_app/data/budget_limits.dart';
import 'package:movie_app/data/budget_plan.dart';
import 'package:movie_app/data/budget_plan_chat.dart';
import 'package:movie_app/data/budget_repository.dart';
import 'package:movie_app/models/budget.dart';
import 'package:movie_app/models/json.dart';
import 'package:shared_preferences/shared_preferences.dart';

const catalog = [
  BudgetCategory(id: 1, name: 'Кафе', planMonthly: 5000),
  BudgetCategory(id: 2, name: ' кафе '),
  BudgetCategory(id: 3, name: 'Здоровье', planMonthly: 6200),
  BudgetCategory(id: 4, name: 'Жильё', planMonthly: 21000),
  BudgetCategory(id: 5, name: 'Подписки / Игры', planMonthly: 1000),
  BudgetCategory(id: 6, name: 'Личное название'),
  BudgetCategory(id: 7, name: 'Путешествия', planMonthly: 88000),
];
final target = DateTime(2027, 1);
BudgetPlan sample({MonthlyLimits limits = const MonthlyLimits()}) => BudgetPlan.create(
  catalog: catalog,
  month: target,
  limits: limits,
  trips: 3000,
  history: [
    for (int m = 10; m <= 12; m++)
      SpendMonth(DateTime(2026, m), DateTime(2026, m, 24), [
        (date: '2026-$m-01', cents: m == 10 ? 9900000 : 270000, trip: false, label: 'Кафе'),
        (date: '2026-$m-03', cents: 30000, trip: false, label: ' КАФЕ '),
        (date: '2026-$m-04', cents: 68000, trip: false, label: 'Подписки / Игры'),
        (date: '2026-$m-05', cents: 4100000, trip: true, label: 'Поездки'),
        if (m == 11) (date: '2026-$m-10', cents: 90000, trip: false, label: 'Личное название'),
      ], 2),
  ],
);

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
    if (method != 'GET') fail('Plans must stay on the device');
    if (path == '/budget/categories') return catalog.map((c) => c.toJson()).toList();
    if (path == '/budget/events') {
      return [
        {'id': 51, 'name': 'Поездка', 'start_date': '2027-01-04', 'planned_total': 3000},
        {'id': 52, 'name': 'Раньше', 'start_date': '2026-12-31', 'planned_total': 6000},
      ];
    }
    if (path == '/budget/expenses') {
      return [
        for (int i = 1; i <= 2; i++)
          {
            'id': i,
            'category_id': i,
            'amount': 500,
            'date': ymd(DateTime(int.parse(query!['year']!), int.parse(query['month']!), 1)),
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
  setUp(() => LocalStore.clear());
  test('Медиана, дубли, доля редкой покупки, год и исключения', () {
    final p = sample();
    expect(nextBudgetMonth(DateTime(2026, 12, 31)), target);
    expect(p.held, 6);
    expect(p.samples, 3);
    expect(p.categories.length, 5);
    expect(p.categories.singleWhere((c) => c.id == 1).ids, [1, 2]);
    final d = p.propose(income: 50000, savings: 5000);
    expect(d.caps, {1: 3000, 3: 6200, 4: 21000, 5: 700, 6: 300});
    expect(d.total, 34200);
    expect(d.remaining, 10800);
    expect(d.committed({}), p.existingTotal);
    expect(d.committed({1}), p.existingTotal - 2000);
    expect(d.changes({1}).single.ids, [1, 2]);
  });

  test('Дефицит, пропорции, ручные и подтверждённые лимиты защищены', () {
    final p = sample();
    final low = p.propose(income: 20000, savings: 0);
    expect(low.remaining, -10500);
    expect(low.caps[1], 0);
    expect(low.caps[4], 21000);
    final tight = p.propose(income: 33350, savings: 1000);
    expect(tight.caps[1], 1500);
    expect(tight.caps[5], 350);
    expect(tight.remaining, 0);
    final saved = sample(
      limits: MonthlyLimits([
        MonthLimit([1, 2], 2000),
      ]),
    );
    final d = saved.propose(income: 40000, savings: 1000, edited: {5: 805});
    expect(d.adjust({SpendGroup.media: 0, SpendGroup.meals: 50}).caps[1], 2000);
    expect(d.adjust({SpendGroup.media: 0}).caps[5], 805);
    expect(d.movable, isEmpty);
  });

  test('Лимиты не меняют сервер, соседние месяцы, второй профиль и шаблон', () async {
    final session = Session(ledger: LocalLedger(read: (_) => null));
    await session.signIn({'id': 44});
    final api = _Api(session);
    final repo = BudgetRepository(api: api, session: session);
    addTearDown(repo.dispose);
    addTearDown(api.dispose);
    await repo.load();
    final base = repo.regularPlan;
    final next = nextBudgetMonth(repo.month);
    expect((await upcomingTrips(repo, target)).rubles, 3000);
    await repo.confirmLimits(
      user: 44,
      target: next,
      changes: [
        MonthLimit([1, 2], 2000),
      ],
    );
    expect(repo.regularPlan, base);
    await repo.shiftMonth(1);
    expect(repo.regularPlan, base - 3000);
    expect(repo.budgetSpentCents[1], 100000);
    expect(repo.budgetSpentCents[2], isNull);
    expect(repo.limitOwner(2), 1);
    expect(repo.categories.first.planMonthly, 5000);
    await repo.refresh();
    expect(repo.regularPlan, base - 3000);
    await repo.confirmLimits(
      user: 44,
      target: next,
      changes: [
        MonthLimit([3], 4000),
      ],
    );
    expect(repo.regularPlan, base - 5200);
    await repo.shiftMonth(1);
    expect(repo.regularPlan, base);
    await session.signOut();
    await session.signIn({'id': 45});
    expect(MonthlyLimits.read(45, next).entries, isEmpty);
    await expectLater(
      repo.confirmLimits(
        user: 44,
        target: next,
        changes: [
          MonthLimit([3], 10),
        ],
      ),
      throwsStateError,
    );
    await session.signIn({'id': 44});
    await repo.shiftMonth(-1);
    expect(repo.regularPlan, base - 5200);
    await repo.confirmLimits(user: 44, target: next, changes: const [], clear: true);
    expect(repo.regularPlan, base);
    expect(repo.limitOwner(2), 2);
  });

  test('Некорректные изменения не применяются', () {
    for (final bad in [
      MonthLimit([1, 4], 1),
      MonthLimit([1], -1),
      MonthLimit([99], 1),
      MonthLimit([7], 0),
      MonthLimit([1, 1], 5),
    ]) {
      expect(() => const MonthlyLimits().replace([bad], catalog), throwsStateError);
    }
  });

  test('ИИ получает только доли, проверяет схему и не применяет изменения напрямую', () async {
    final d = sample().propose(income: 73829, savings: 6543);
    final bodies = <String>[];
    final answers = [
      {'meals': 90},
      {'groceries': 0},
      {'meals': -3},
      {'media': 200},
      {'meals': 100, 'media': 80},
    ];
    final coach = PlanChat(
      d,
      transport: () => MockClient((r) async {
        bodies.add(utf8.decode(r.bodyBytes));
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'choices': [
                {
                  'message': {
                    'content': jsonEncode({'reply': 'Предлагаю такой план.', 'factors': answers.removeAt(0)}),
                  },
                },
              ],
            }),
          ),
          200,
        );
      }),
    );
    addTearDown(coach.close);
    await coach.send('Рассчитай лимиты');
    expect(coach.draft.caps[1], 2700);
    expect(d.caps[1], 3000);
    for (int i = 0; i < 3; i++) {
      await expectLater(coach.send('Исправь'), throwsA(isA<ChatFailure>()));
      expect(coach.draft.caps[1], 2700);
    }
    await coach.send('Оставь кафе и сократи подписки');
    expect(coach.draft.caps[1], 3000);
    expect(coach.draft.caps[5], 560);
    expect(coach.turns.length, 2);
    expect(bodies.last, contains('Рассчитай лимиты'));
    expect(bodies.join(), isNot(matches(RegExp('Личное название|Здоровье|73829|6543|21000|₽|2026|user_id'))));
    expect(MonthlyLimits.read(44, target).entries, isEmpty);
  });
}
