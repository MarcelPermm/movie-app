import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/core/api_client.dart';
import 'package:movie_app/core/local_store.dart';
import 'package:movie_app/core/organizer.dart';
import 'package:movie_app/core/session.dart';
import 'package:movie_app/data/goal_repository.dart';
import 'package:movie_app/data/notebook_repository.dart';
import 'package:movie_app/data/task_repository.dart';
import 'package:movie_app/models/goal.dart';
import 'package:movie_app/models/notebook.dart';
import 'package:movie_app/screens/goals_screen.dart';
import 'package:movie_app/screens/notebook_screen.dart';
import 'package:movie_app/theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Notes extends NotebookRepository {
  _Notes({required super.api, required super.session});
  @override
  Future<void> load({bool forceRefresh = false}) async {}
  @override
  List<Note> get notes => const [
    Note(id: 1, title: 'Задачи', body: 'Проверить маршрут'),
    Note(id: 2, title: 'Поездка', body: 'Забрать билеты'),
  ];
}

class _Goals extends GoalRepository {
  _Goals({required super.api, required super.session});
  @override
  Future<void> load({bool forceRefresh = false}) async {}
  @override
  List<Goal> get goals => const [
    Goal(id: 1, period: 'month', periodKey: '2026-01', text: 'Спланировать поездку'),
    Goal(
      id: 2,
      period: 'month',
      periodKey: '2026-01',
      text: 'Законченное дело с длинным названием для узкого экрана',
      done: true,
    ),
  ];
  @override
  int get doneCount => 1;
}

class _Tasks extends TaskRepository {
  _Tasks({required super.api, required super.session});
  @override
  Future<int?> addLinked(String title, DateTime day) async => 42;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStore.init();
  });
  setUp(() async {
    await LocalStore.clear();
    LocalStore.bind(99);
  });
  tearDown(() => LocalStore.bind(null));
  Future<void> open(WidgetTester t, Widget screen, {double width = 390}) async {
    final session = Session();
    final api = ApiClient(session);
    addTearDown(api.dispose);
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = Size(width, 840);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<NotebookRepository>(
            create: (_) => _Notes(api: api, session: session),
          ),
          ChangeNotifierProvider<GoalRepository>(
            create: (_) => _Goals(api: api, session: session),
          ),
          ChangeNotifierProvider<TaskRepository>(
            create: (_) => _Tasks(api: api, session: session),
          ),
        ],
        child: MaterialApp(
          theme: buildAppTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.3)),
            child: child!,
          ),
          home: Scaffold(body: screen),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.tap(f);
    await t.pumpAndSettle();
  }

  testWidgets('Самая короткая заметка, поиск и закрепление на телефоне', (t) async {
    await open(t, const NotebookScreen(), width: 360);
    expect(t.getSize(find.byKey(const ValueKey('note-1'))).height, lessThan(170));
    await t.enterText(find.byType(TextField), 'билеты');
    await t.pumpAndSettle();
    expect(find.text('Поездка'), findsOneWidget);
    expect(find.text('Задачи'), findsNothing);
    await tap(t, find.byTooltip('Действия с заметкой'));
    await tap(t, find.text('Закрепить'));
    await tap(t, find.byTooltip('Очистить поиск'));
    expect(t.getTopLeft(find.text('Поездка')).dy, lessThan(t.getTopLeft(find.text('Задачи')).dy));
    expect(Organizer.data['pin-2'], isTrue);
    expect(t.takeException(), isNull);
  });
  for (final goals in [true, false]) {
    testWidgets('Связать задачу с записью без изменения статуса, цели = $goals', (t) async {
      await open(t, goals ? const GoalsScreen() : const NotebookScreen());
      if (goals) expect(find.byTooltip('Изменить цель'), findsNWidgets(2));
      await tap(t, find.byTooltip(goals ? 'Действия с целью' : 'Действия с заметкой').first);
      await tap(t, find.text('Создать задачу'));
      await t.enterText(find.byType(TextField).last, 'Купить билет');
      await t.pumpAndSettle();
      await tap(t, find.text('Создать задачу'));
      expect(Organizer.data[goals ? 'goal-1' : 'note-1'], [42]);
      expect(find.text('Купить билет'), findsOneWidget);
      if (goals) expect(find.text('Выполнено 1 из 2'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
