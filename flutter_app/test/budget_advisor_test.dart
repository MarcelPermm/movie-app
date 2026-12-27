import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movie_app/core/api_client.dart';
import 'package:movie_app/core/chat_gateway.dart';
import 'package:movie_app/core/local_ledger.dart';
import 'package:movie_app/core/local_store.dart';
import 'package:movie_app/core/session.dart';
import 'package:movie_app/data/budget_analysis.dart';
import 'package:movie_app/data/budget_chat.dart';
import 'package:movie_app/data/budget_history.dart';
import 'package:movie_app/data/budget_limits.dart';
import 'package:movie_app/data/budget_plan.dart';
import 'package:movie_app/data/budget_repository.dart';
import 'package:movie_app/models/json.dart';
import 'package:movie_app/screens/budget_advisor_screen.dart';
import 'package:movie_app/screens/budget_chat_screen.dart';
import 'package:movie_app/screens/budget_plan_screen.dart';
import 'package:movie_app/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Api extends ApiClient {
  _Api(super.session);
  bool offline = false;
  int trips = 0;
  @override
  Future<dynamic> get(String path, {Map<String, String>? query}) async {
    if (offline) throw ApiException('offline');
    if (path == '/budget/categories') {
      return [
        {'id': 1, 'name': 'Кафе / Ресторан'},
        {'id': 2, 'name': 'кафе/ресторан'},
        {'id': 3, 'name': 'Продукты'},
        {'id': 4, 'name': 'Подписки / Игры'},
        {'id': 5, 'name': 'Доставка еды'},
        {'id': 6, 'name': 'Аптека / Здоровье'},
      ];
    }
    if (path == '/trips') {
      return [
        {'id': 17, 'name': 'Город'},
      ];
    }
    if (path == '/trips/17/expenses') {
      trips++;
      return [
        {'id': 12, 'trip_id': 17, 'amount': 3300, 'date': '2027-01-03'},
        {'id': 13, 'trip_id': 17, 'amount': 0, 'planned_amount': 555, 'date': '2027-01-03'},
        {'id': 14, 'trip_id': 17, 'amount': 1500, 'date': '2026-12-31'},
      ];
    }
    if (path == '/budget/expenses') {
      final date = ymd(DateTime(int.parse(query!['year']!), int.parse(query['month']!), 1));
      return [
        for (final (i, amount) in [1200, 2300, 6230, 950, 1800, 1270].indexed)
          {
            'id': i + 1,
            'amount': amount,
            'date': date,
            'category_id': i + 1,
            'merchant': 'Секретный магазин',
          },
      ];
    }
    return [];
  }
}

class _Repo extends BudgetRepository {
  _Repo(_Api client) : super(api: client, session: client.session);
  @override
  DateTime get month => DateTime(2027, 1);
}

BudgetScenario demo() {
  final a = BudgetAnalysis([
    SpendMonth(DateTime(2027, 1), DateTime(2027, 1, 7), [
      (label: 'Кафе', cents: 1234599, trip: false, date: '2027-01-03'),
      (label: 'Частное имя', cents: 630001, trip: false, date: '2027-01-01'),
    ], 0),
  ]);
  return BudgetScenario(a, selected: {a.flexible.first.key}, income: 5010288, target: 4900010);
}

http.Response response() => http.Response.bytes(
  utf8.encode(
    jsonEncode({
      'choices': [
        {
          'message': {'content': 'Учтено [[total]], экономия [[saving]].'},
        },
      ],
    }),
  ),
  200,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const preview = bool.fromEnvironment('PREVIEW_ADVISOR');
  const marker = ValueKey('advisor-boundary');
  late _Api api;
  late _Repo repo;
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStore.init();
    if (!preview) return;
    for (final f in {
      'Jost': 'Jost',
      'Manrope': 'Manrope',
      'Plex Sans': 'IBMPlexSans',
      'Prata': 'Prata',
      'MaterialIcons': 'MaterialIcons',
    }.entries) {
      final loader = FontLoader(f.key);
      for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
        final font = File(
          f.key == 'MaterialIcons'
              ? 'build/unit_test_assets/fonts/MaterialIcons-Regular.otf'
              : 'assets/fonts/${f.value}-$w.ttf',
        );
        if (font.existsSync()) loader.addFont(Future.value(ByteData.sublistView(font.readAsBytesSync())));
        if (f.key == 'MaterialIcons') break;
      }
      await loader.load();
    }
  });
  setUp(() async {
    await LocalStore.clear();
    final session = Session(
      ledger: LocalLedger(
        read: (id) => jsonEncode({
          'user': id,
          'version': 1,
          'expenses': [
            {'id': -1, 'date': '2027-01-01', 'amount_cents': 303, 'category_id': 1},
            {'id': -2, 'date': '2027-01-08', 'amount_cents': 82791},
            {'id': -3, 'date': '2027-01-33', 'amount': 99999},
          ],
          'trips': [
            {'id': -4, 'name': 'Город'},
          ],
          'travel': [
            {'id': -5, 'trip_id': -4, 'date': '2027-01-03', 'amount_cents': 73},
          ],
          'review': [
            {'date': '2027-01-01', 'label': 'На сверке', 'group': 'X', 'cents': 100000, 'page': 1},
          ],
        }),
        write: (_, _) => fail('Unexpected write'),
      ),
    );
    await session.signIn({'id': 44});
    api = _Api(session);
    repo = _Repo(api);
  });
  tearDown(() {
    repo.dispose();
    api.dispose();
    AppTheme.notifier.value = AppThemeId.glass;
  });

  test('Январь, граница года, копейки, дубли категорий, даты оплат и сверка', () async {
    final history = BudgetHistory(repo, today: DateTime(2027, 1, 7));
    final months = await history.refresh();
    expect(months.map((m) => m.start.month), [11, 12, 1]);
    expect(months.first.start.year, 2026);
    expect(months.last.end.day, 7);
    expect(months.last.held, 1);
    expect(api.trips, 1);
    expect(months.map((m) => m.total), [1375000, 1525000, 1705376]);
    expect(repo.month, DateTime(2027, 1));
    expect(repo.readCache(repo.cacheKey('budget::expenses::2026-12')), isEmpty);
    final a = BudgetAnalysis(months);
    expect(a.comparison, (days: 3, delta: 303, percent: 0));
    expect(a.lines.singleWhere((l) => l.key == '#trips').cents, 480073);
    expect(a.flexible.first.count, 7);
    expect(a.flexible.first.cents, 1050303);
    expect(a.flexible, hasLength(3));
    final s = BudgetScenario(a, selected: a.lines.map((l) => l.key).toSet(), percent: 10);
    expect(s.saving, 187530);
    expect(s.left, isNull);
    expect(s.shareable, contains('Отдельно за последний месяц'));
    expect(a.report(s), isNot(contains('Секретный магазин')));
    expect(a.report(s), contains('На сверке — 1'));
    expect(a.report(s), contains('01.11.2026 — 07.01.2027'));
    expect(a.report(s), isNot(contains('5010288')));
  });

  test('Нет сети, пустой кэш, недостающий месяц и смена профиля', () async {
    final history = BudgetHistory(repo, today: DateTime(2027, 1, 7));
    await repo.writeCache(repo.cacheKey('budget::expenses::2026-11'), [
      {'date': '2026-11-01', 'amount': 33},
    ]);
    await repo.writeCache(repo.cacheKey('budget::trips::2026-11'), []);
    api.offline = true;
    final months = await history.refresh();
    expect(months.first.missing, isFalse);
    expect(months.first.offline, isTrue);
    expect(months.first.total, 3300);
    expect(months[1].missing, isTrue);
    expect(months.last.total, 376);
    expect(BudgetAnalysis(months).coverage, contains('декабрь'));
    expect(BudgetAnalysis(months).comparison, isNull);
    api.offline = false;
    final pending = history.refresh();
    await repo.session.signOut();
    expect(await pending, isEmpty);
  });

  test('Точные суммы остаются на устройстве, включая повторные запросы', () async {
    final s = demo();
    expect(s.saving, 185190);
    expect(s.left, -1754322);
    expect(s.after, -1569132);
    final requests = <http.Request>[];
    final chat = BudgetChat(
      s,
      transport: () => MockClient((req) async {
        requests.add(req);
        return response();
      }),
    );
    addTearDown(chat.close);
    expect(BudgetChat.validate('1111 2222 3333 4444'), isNotNull);
    await expectLater(chat.send('test@example.com'), throwsA(isA<ChatFailure>()));
    expect(requests, isEmpty);
    for (var i = 0; i < 6; i++) {
      await chat.send('Вопрос $i');
    }
    final last = requests.last;
    final body = utf8.decode(last.bodyBytes);
    expect(last.url.host, 'vireonix.ai');
    expect(last.followRedirects, isFalse);
    expect(last.headers['Authorization'], isNull);
    expect(body, contains('Кафе и доставка'));
    expect(body, isNot(matches(RegExp('user_id|Частное имя|1234599|5010288|4900010|₽|2027|Вопрос 1'))));
    expect(jsonDecode(body)['messages'], hasLength(8));
    expect(chat.display(chat.turns.last.answer), contains('1 851,90 ₽'));
    expect(chat.display('[[meals]]'), '12 345,99 ₽');
  });

  Future<void> render(WidgetTester t, Widget screen, Size size) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = size;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(),
        builder: (context, child) => RepaintBoundary(
          key: marker,
          child: MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(size.width < 350 ? 1.2 : 1)),
            child: child!,
          ),
        ),
        home: screen,
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> snap(WidgetTester t, String tag) async {
    if (!preview) return;
    final box = t.renderObject<RenderRepaintBoundary>(find.byKey(marker));
    await t.runAsync(() async {
      final image = await box.toImage();
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      File('build/advisor-$tag.png').writeAsBytesSync(data!.buffer.asUint8List());
      image.dispose();
    });
  }

  Future<void> tap(WidgetTester t, String label) async {
    final finder = find.text(label).first;
    await t.ensureVisible(finder);
    await t.pumpAndSettle();
    await t.tap(finder);
    await t.pumpAndSettle();
  }

  for (final width in [320.0, 1180.0]) {
    testWidgets('Черновик, ручная правка и явное подтверждение $width', (t) async {
      final live = BudgetRepository(api: api, session: api.session);
      addTearDown(live.dispose);
      await live.load();
      final target = nextBudgetMonth(DateTime.now());
      final id = api.session.userId!;
      await render(t, BudgetAdvisorScreen(repository: live), Size(width, 870));
      await tap(t, planTitle(target));
      await t.enterText(find.byType(TextField).first, '34000');
      await t.enterText(find.byType(TextField).last, '39000');
      await tap(t, 'Рассчитать лимиты');
      expect(find.text('Укажите сумму в пределах дохода'), findsOneWidget);
      await t.enterText(find.byType(TextField).last, '5000');
      await t.pumpAndSettle();
      await snap(t, 'plan-input-${width.round()}');
      await tap(t, 'Рассчитать лимиты');
      await snap(t, 'plan-draft-${width.round()}');
      expect(t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Проверить')).onPressed, isNull);
      await tap(t, 'Выбрать все');
      await tap(t, 'Кафе / Ресторан');
      await t.enterText(find.byType(TextField), '2400');
      await tap(t, 'В черновик');
      expect(MonthlyLimits.read(id, target).entries, isEmpty);
      await tap(t, 'Выбрать все');
      await tap(t, 'Проверить');
      expect(find.text('Подтвердить лимиты'), findsOneWidget);
      await tap(t, 'Назад');
      expect(MonthlyLimits.read(id, target).entries, isEmpty);
      await tap(t, 'Проверить');
      await tap(t, 'Подтвердить лимиты');
      expect(find.text('Разбор бюджета'), findsOneWidget);
      expect(MonthlyLimits.read(id, target).entries.singleWhere((l) => l.ids.contains(1)).rubles, 2400);
      expect(live.regularPlan, 0);
      await live.shiftMonth(1);
      expect(live.budgetCategories.singleWhere((c) => c.id == 1).planMonthly, 2400);
      expect(t.takeException(), isNull);
    });

    testWidgets('Сценарии по периодам и обсуждение $width', (t) async {
      // A real device may run the suite before January 2027.
      final live = BudgetRepository(api: api, session: api.session);
      addTearDown(live.dispose);
      await render(t, BudgetAdvisorScreen(repository: live), Size(width, 870));
      expect(find.text('Обсудить с ИИ'), findsOneWidget);
      await snap(t, 'month-${width.round()}');
      await tap(t, '3 месяца');
      await snap(t, 'three-${width.round()}');
      await tap(t, '10%');
      await t.ensureVisible(find.byType(TextField).first);
      await t.enterText(find.byType(TextField).first, '65000');
      await t.enterText(find.byType(TextField).last, '3000');
      await t.pumpAndSettle();
      expect(find.text('После учтённых расходов и накоплений'), findsOneWidget);
      // Высота карточек зависит от шрифта и ширины экрана.
      final feed = find.descendant(of: find.byType(ListView).first, matching: find.byType(Scrollable)).first;
      await t.scrollUntilVisible(find.text('Месяц'), -400, scrollable: feed);
      await t.pumpAndSettle();
      await tap(t, 'Месяц');
      expect(t.widget<TextField>(find.byType(TextField).first).controller!.text, isEmpty);
      await tap(t, 'Обсудить с ИИ');
      expect(find.text('С чего начнём?'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('ИИ возвращает проверяемый вариант в черновик без записи', (t) async {
    await repo.load();
    final history = await BudgetHistory(repo, today: DateTime(2027, 1, 7)).refresh();
    final target = DateTime(2027, 2);
    final plan = BudgetPlan.create(
      catalog: repo.categories,
      history: history,
      month: target,
      trips: 0,
      limits: const MonthlyLimits(),
    );
    final original = plan.propose(income: 50000, savings: 5000);
    int calls = 0;
    PlanDraft? returned;
    await render(
      t,
      Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              returned = await Navigator.of(context).push<PlanDraft>(
                MaterialPageRoute(
                  builder: (_) => BudgetChatScreen.planning(
                    plan: original,
                    transport: () => MockClient((r) async {
                      calls++;
                      return http.Response.bytes(
                        utf8.encode(
                          jsonEncode({
                            'choices': [
                              {
                                'message': {
                                  'content': jsonEncode({
                                    'reply': 'Предлагаю пересмотреть заказы из кафе.',
                                    'factors': {'meals': 80},
                                  }),
                                },
                              },
                            ],
                          }),
                        ),
                        200,
                      );
                    }),
                  ),
                ),
              );
            },
            child: const Text('Войти'),
          ),
        ),
      ),
      const Size(1080, 820),
    );
    await tap(t, 'Войти');
    await t.enterText(find.byType(TextField), 'Где сэкономить?');
    await t.tap(find.byTooltip('Отправить'));
    await t.pumpAndSettle();
    expect(calls, 0);
    await tap(t, 'Разрешить и отправить');
    expect(calls, 1);
    await snap(t, 'plan-chat');
    await tap(t, 'Перенести в черновик');
    expect(returned!.caps[1], 2800);
    expect(original.caps[1], 3500);
    expect(MonthlyLimits.read(44, target).entries, isEmpty);
  });

  testWidgets('Отмена и согласие, ошибка, повтор и два сообщения', (t) async {
    int calls = 0;
    final screen = BudgetChatScreen(
      scenario: demo(),
      transport: () => MockClient((req) async {
        calls++;
        return calls == 1 ? http.Response('', 429) : response();
      }),
    );
    await render(t, screen, const Size(420, 840));
    await t.enterText(find.byType(TextField), 'Как копить?');
    Future<void> send() async {
      await t.tap(find.byTooltip('Отправить'));
      await t.pumpAndSettle();
    }

    await send();
    expect(find.text('Что увидит Vireonix'), findsOneWidget);
    await tap(t, 'Отмена');
    expect(calls, 0);
    await send();
    await tap(t, 'Разрешить и отправить');
    expect(calls, 1);
    expect(find.textContaining('Лимит запросов'), findsOneWidget);
    await send();
    await t.enterText(find.byType(TextField), 'Ещё варианты?');
    await send();
    expect(calls, 3);
    expect(find.byType(AlertDialog), findsNothing);
    await snap(t, 'chat');
  });
}
