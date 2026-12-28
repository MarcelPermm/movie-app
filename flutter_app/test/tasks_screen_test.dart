import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/core/api_client.dart';
import 'package:movie_app/core/local_store.dart';
import 'package:movie_app/core/session.dart';
import 'package:movie_app/data/goal_repository.dart';
import 'package:movie_app/data/task_repository.dart';
import 'package:movie_app/models/json.dart';
import 'package:movie_app/screens/tasks_screen.dart';
import 'package:movie_app/theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Api extends ApiClient {
  _Api(super.session);

  Completer<void>? delay;
  int requests = 0;

  @override
  Future<dynamic> send(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
    bool queueOnFailure = false,
  }) async {
    if (method != 'GET') return null;
    requests++;
    if (delay != null) await delay!.future;
    if (path == '/tasks') {
      final day = query!['date']!;
      return [
        {'id': 1, 'date': day, 'title': 'Забрать посылку', 'time_str': '17:00'},
        {'id': 2, 'date': day, 'title': 'Согласовать смету', 'time_str': '11:30', 'priority': 'high', 'tag': 'работа'},
        {
          'id': 3,
          'date': day,
          'title': 'Пробежка в парке',
          'recurrence': 'daily',
          'done_today': true,
          'time_str': '08:00',
        },
        {'id': 4, 'date': day, 'title': 'Купить билеты в кино', 'time_str': '19:00'},
        {'id': 5, 'date': day, 'title': 'Отправить макеты', 'status': 'done', 'tag': 'работа'},
        {'id': 6, 'date': day, 'title': 'Отменено', 'status': 'cancelled'},
      ];
    }
    if (path == '/goals') {
      final week = query!['period_key'];
      return [
        {'id': 7, 'period_key': week, 'text': 'Составить план поездки'},
        {'id': 8, 'period_key': week, 'text': 'Подготовить презентацию', 'tag': 'работа'},
        {'id': 9, 'period_key': week, 'text': 'Прочитать книгу', 'done': true},
      ];
    }
    return [];
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Api api;
  late TaskRepository tasks;
  late WeekGoalRepository goals;
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStore.init();
  });
  setUp(() async {
    await LocalStore.clear();
    api = _Api(Session());
    tasks = TaskRepository(api: api, session: api.session);
    goals = WeekGoalRepository(api: api, session: api.session);
  });

  Future<void> render(WidgetTester tester, {double width = 390, double scale = 1}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 844);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: tasks),
          ChangeNotifierProvider.value(value: goals),
        ],
        child: MaterialApp(
          theme: buildAppTheme(),
          debugShowCheckedModeBanner: false,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: const Scaffold(
            body: Stack(fit: StackFit.expand, children: [AppBackdrop(), TasksScreen()]),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('Календарь меняет день и неделю, возвращает к сегодняшним задачам', (tester) async {
    await render(tester);
    final today = tasks.day;
    final monday = weekStart(today);
    final next = DateTime(monday.year, monday.month, monday.day + 7);
    await tester.tap(find.byTooltip('Следующая неделя'));
    await tester.pumpAndSettle();
    expect(goals.periodKey, ymd(next));
    await tester.tap(find.byKey(ValueKey('day-${ymd(next)}')));
    await tester.pumpAndSettle();
    expect(ymd(tasks.day), ymd(next));
    expect(tasks.tasks.first.date, ymd(next));
    await tester.tap(find.byTooltip('Сегодня'));
    await tester.pumpAndSettle();
    expect(ymd(tasks.day), ymd(today));
    expect(goals.periodKey, ymd(monday));
  });

  testWidgets('Приоритет, отметки, фильтр и сворачивание сделанных дел', (tester) async {
    await render(tester, width: 1180);
    expect(find.text('Отменено'), findsNothing);
    expect(find.text('40%'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Согласовать смету')).dy,
      lessThan(tester.getTopLeft(find.text('Забрать посылку')).dy),
    );
    await tester.tap(find.text('Работа · 2'));
    await tester.pumpAndSettle();
    expect(find.text('Забрать посылку'), findsNothing);
    expect(find.text('Составить план поездки'), findsNothing);
    expect(find.text('50%'), findsOneWidget);
    await tester.tap(find.text('Согласовать смету'));
    await tester.pumpAndSettle();
    expect(find.text('Перенести на дату'), findsOneWidget);
    await tester.tapAt(const Offset(8, 8));
    await tester.pumpAndSettle();
    final task = tasks.tasks.firstWhere((v) => v.title == 'Согласовать смету');
    await tester.tap(find.byKey(ValueKey('check-${task.id}')));
    await tester.pumpAndSettle();
    expect(find.text('100%'), findsOneWidget);
    await tester.tap(find.text('Выполнено · 2'));
    await tester.pumpAndSettle();
    expect(find.text('Согласовать смету'), findsNothing);
    await tester.tap(find.text('Подготовить презентацию'));
    await tester.pumpAndSettle();
    expect(goals.goals.where((g) => g.done), hasLength(2));
  });

  testWidgets('Задача со временем и приоритетом', (tester) async {
    await render(tester);
    await tester.tap(find.byTooltip('Новая задача'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Запись к врачу');
    await tester.tap(find.text('Время'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Выбрать'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Важно').last);
    await tester.tap(find.text('Добавить'));
    await tester.pumpAndSettle();
    final added = tasks.tasks.last;
    expect(added.title, 'Запись к врачу');
    expect(added.timeStr, '09:00');
    expect(added.isHighPriority, isTrue);
  });

  for (final theme in AppThemeId.values) {
    testWidgets('Узкий экран и увеличенный шрифт · ${theme.name}', (tester) async {
      final before = AppTheme.notifier.value;
      addTearDown(() => AppTheme.notifier.value = before);
      AppTheme.notifier.value = theme;
      await render(tester, width: 320, scale: 1.3);
      await tester.tap(find.byTooltip('Предыдущая неделя'));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, -850));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Новая задача'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  test('Запрос за старую дату не подменяет новый день или неделю', () async {
    api.delay = Completer<void>();
    final loading = Future.wait([tasks.refresh(), goals.refresh()]);
    await Future<void>.delayed(Duration.zero);
    expect(api.requests, 2);
    final selected = tasks.day.add(const Duration(days: 14));
    await tasks.setDay(selected);
    await goals.showPeriodOf(selected);
    api.delay!.complete();
    await loading;
    expect(tasks.tasks.first.date, ymd(selected));
    expect(goals.goals.first.periodKey, ymd(weekStart(selected)));
    expect(api.requests, 4);
  });
}
