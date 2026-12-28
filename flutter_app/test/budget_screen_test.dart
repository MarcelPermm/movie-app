import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/core/api_client.dart';
import 'package:movie_app/core/local_store.dart';
import 'package:movie_app/core/session.dart';
import 'package:movie_app/data/budget_repository.dart';
import 'package:movie_app/data/trip_repository.dart';
import 'package:movie_app/models/json.dart';
import 'package:movie_app/screens/budget_category_screen.dart';
import 'package:movie_app/screens/budget_screen.dart';
import 'package:movie_app/theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Api extends ApiClient {
  _Api(super.session);
  bool empty = false;
  bool extra = false;
  Map<String, dynamic>? saved;

  @override
  Future<dynamic> send(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
    bool queueOnFailure = false,
  }) async {
    if (method == 'POST') {
      saved = body;
      return {'id': 100, ...?body};
    }
    if (empty) return [];
    final now = DateTime.now();
    String date(int d) => ymd(DateTime(now.year, now.month, d));
    if (path == '/budget/categories') {
      return [
        {'id': 1, 'name': 'Продукты', 'emoji': '🛒', 'plan_monthly': 21000},
        {'id': 2, 'name': 'Кафе', 'emoji': '🍽️', 'plan_monthly': 12000},
        {'id': 3, 'name': 'Транспорт', 'emoji': '🚕', 'plan_monthly': 9000},
      ];
    }
    if (path == '/budget/events') {
      return [
        {
          'id': 5,
          'name': 'Санкт-Петербург',
          'start_date': date(12),
          'end_date': date(15),
          'planned_total': 16000,
        },
      ];
    }
    if (path == '/trips/5/expenses') {
      return [
        {'id': 5, 'trip_id': 5, 'date': date(12), 'category': 'Отель', 'amount': 8200},
      ];
    }
    if (path == '/budget/expenses') {
      return [
        for (final (id, day, cat, merchant, amount) in [
          (1, 23, 1, 'ВкусВилл', 2110),
          (2, 23, 2, 'Кофейня «Смена»', 2180),
          (3, 22, 3, 'Такси', 850),
          (4, 21, 1, 'Лента', 3920),
          (5, 20, 2, 'Веранда', 3650),
          (6, 18, 3, 'Проездной', 2900),
          (7, 16, 1, 'Доставка', 8040),
          if (extra) (8, 15, 83, 'Прочее', 120000),
        ])
          {'id': id, 'date': date(day), 'category_id': cat, 'merchant': merchant, 'amount': amount},
      ];
    }
    return [];
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Api api;
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStore.init();
  });
  setUp(() async {
    await (await SharedPreferences.getInstance()).clear();
    api = _Api(Session());
  });
  tearDown(() => AppTheme.notifier.value = AppThemeId.glass);

  Future<void> render(WidgetTester tester, {double width = 1180, double scale = 1}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 844);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      RepaintBoundary(
        key: const ValueKey('budget'),
        child: MultiProvider(
          providers: [
            ChangeNotifierProvider(
              create: (_) => BudgetRepository(api: api, session: api.session),
            ),
            ChangeNotifierProvider(
              create: (_) => TripRepository(api: api, session: api.session),
            ),
          ],
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: buildAppTheme(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
              child: Stack(fit: StackFit.expand, children: [const AppBackdrop(), child!]),
            ),
            home: const Scaffold(body: BudgetScreen()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('На телефоне три последние операции, повтор заполняет магазин, аналитику можно раскрыть', (
    tester,
  ) async {
    await render(tester, width: 390);
    expect(find.text('Последние траты'), findsOneWidget);
    expect(find.byTooltip('Повторить трату'), findsNWidgets(3));
    expect(find.text('Лента'), findsNothing);
    await tester.tap(find.byTooltip('Повторить трату').first);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField).first).controller!.text, isEmpty);
    expect(find.text('ВкусВилл'), findsWidgets);
    expect(api.saved, isNull);
    await tester.tapAt(const Offset(7, 8));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Аналитика'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Аналитика'));
    await tester.pumpAndSettle();
    expect(find.text('Скрыть аналитику'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('Вход в разбор из бюджета и возврат к исходному месяцу', (tester) async {
    await render(tester);
    await tester.tap(find.byTooltip('Разобрать бюджет с ИИ'));
    await tester.pumpAndSettle();
    expect(find.text('Разбор бюджета'), findsOneWidget);
    await tester.tap(find.text('3 месяца'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Потрачено 31 850 ₽ из 58 000 ₽'), findsOneWidget);
  });

  testWidgets('Диаграмма фильтрует расходы и оставляет общий план без изменений', (tester) async {
    await render(tester);
    expect(find.text('26 150 ₽'), findsOneWidget);
    expect(find.text('Потрачено 31 850 ₽ из 58 000 ₽'), findsOneWidget);
    final center = tester.getCenter(find.text('8'));
    await tester.tapAt(center + const Offset(65, 8));
    await tester.pumpAndSettle();
    expect(find.text('ВкусВилл'), findsOneWidget);
    expect(find.text('Такси'), findsNothing);
    expect(find.text('26 150 ₽'), findsOneWidget);
    await tester.tap(find.byTooltip('Сбросить фильтр'));
    await tester.pumpAndSettle();
    expect(find.text('Такси'), findsOneWidget);
    await tester.tap(find.byTooltip('Фильтр по категории'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Поездки').last);
    await tester.pumpAndSettle();
    expect(find.text('Отель'), findsOneWidget);
    expect(find.text('ВкусВилл'), findsNothing);
  });

  testWidgets('История открывается целиком, выбор сбрасывается при смене месяца', (tester) async {
    await render(tester);
    expect(find.text('Отель'), findsNothing);
    await tester.ensureVisible(find.text('Все траты за месяц'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Все траты за месяц'));
    await tester.pumpAndSettle();
    expect(find.text('Отель'), findsOneWidget);
    await tester.drag(find.byType(ListView).first, const Offset(0, 1000));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Продукты').first);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Сбросить фильтр'), findsOneWidget);
    api.empty = true;
    await tester.tap(find.byIcon(Icons.chevron_left));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Сбросить фильтр'), findsNothing);
    expect(find.text('Добавить первую'), findsOneWidget);
  });

  testWidgets('Из категории можно записать трату в неё же', (tester) async {
    await render(tester);
    await tester.tap(find.text('Продукты').last);
    await tester.pumpAndSettle();
    expect(find.byType(BudgetCategoryScreen), findsOneWidget);
    expect(find.text('14 070 ₽'), findsOneWidget);
    await tester.tap(find.text('Добавить трату'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '125');
    await tester.tap(find.text('Добавить трату').last);
    await tester.pumpAndSettle();
    expect(api.saved?['category_id'], 1);
    expect(find.text('14 195 ₽'), findsOneWidget);
  });

  testWidgets('У пустого месяца есть создание траты и плана', (tester) async {
    api.empty = true;
    await render(tester, width: 320);
    expect(find.text('Создать категорию'), findsOneWidget);
    expect(find.text('Добавить первую'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final theme in AppThemeId.values) {
    testWidgets('Перерасход и расходы без категории на узком экране $theme', (tester) async {
      AppTheme.notifier.value = theme;
      api.extra = true;
      await render(tester, width: 320, scale: 1.2);
      expect(find.text('Перерасход'), findsOneWidget);
      expect(find.text('93 850 ₽'), findsOneWidget);
      await tester.tap(find.text('Без категории').first);
      await tester.pumpAndSettle();
      expect(find.text('Прочее'), findsOneWidget);
      await tester.drag(find.byType(ListView).first, const Offset(0, -1000));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
