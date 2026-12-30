import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:movie_app/screens/hub_screens.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/core/api_client.dart';
import 'package:movie_app/academy/academy_screen.dart';
import 'package:movie_app/core/local_store.dart';
import 'package:movie_app/core/organizer.dart';
import 'package:movie_app/screens/today_screen.dart';
import 'package:movie_app/screens/trip_tools.dart';
import 'package:movie_app/models/trip.dart';
import 'package:movie_app/core/session.dart';
import 'package:movie_app/main.dart' show withRepositories;
import 'package:movie_app/screens/tasks_screen.dart';
import 'package:movie_app/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Offline extends ApiClient {
  _Offline(super.session);

  @override
  Future<dynamic> send(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
    bool queueOnFailure = false,
  }) async {
    throw ApiException('Нет сети');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStore.init();
  });

  Future<void> open(WidgetTester tester, Size size) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    final session = Session();
    await session.signIn({'id': 9, 'username': 'Тест'});
    final api = _Offline(session);
    addTearDown(api.dispose);
    await tester.pumpWidget(withRepositories(api));
    await tester.pumpAndSettle();
  }

  testWidgets('Desktop planner keeps state when switching or collapsing the menu offline', (tester) async {
    await open(tester, const Size(1440, 900));
    expect(find.byType(TasksScreen, skipOffstage: false), findsNothing);
    await tester.tap(find.text('Задачи').first);
    await tester.pumpAndSettle();
    final tasks = tester.state(find.byType(TasksScreen));
    expect(MaterialLocalizations.of(tasks.context).firstDayOfWeekIndex, 1);
    await tester.tap(find.byTooltip('Следующая неделя'));
    await tester.pumpAndSettle();
    for (final section in {'Деньги': 'Новая трата', 'Поездки': 'Новая поездка'}.entries) {
      await tester.tap(find.text(section.key).first);
      await tester.pumpAndSettle();
      expect(find.byTooltip(section.value), findsOneWidget);
    }
    await tester.tap(find.byTooltip('Свернуть меню'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Задачи'));
    await tester.pumpAndSettle();
    expect(tester.state(find.byType(TasksScreen)), same(tasks));
    expect(find.byTooltip('Сегодня').evaluate().length, greaterThan(1));
    await tester.tap(find.byTooltip('Развернуть меню'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Тест'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Подключение'));
    await tester.pumpAndSettle();
    expect(find.text('Проверить'), findsOneWidget);
    await tester.tap(find.text('Закрыть'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));
  });

  for (final wide in [true, false]) {
    testWidgets('Языки открываются без сети из меню и из ежедневника, wide=$wide', (tester) async {
      await open(tester, wide ? const Size(1440, 900) : const Size(390, 844));
      await tester.ensureVisible(find.byType(AcademyToday));
      await tester.tap(find.byType(AcademyToday));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 420));
      expect(find.byType(AcademyScreen), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      if (!wide) {
        await tester.tap(find.text('Ещё').first);
        await tester.pumpAndSettle();
      }
      await tester.ensureVisible(find.text('Языки').first);
      await tester.tap(find.text('Языки').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
      expect(find.byType(AcademyScreen), findsOneWidget);
      expect(find.text('Начать урок'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 3));
    });
  }

  testWidgets('A small window has access to both money tabs', (tester) async {
    await open(tester, const Size(390, 844));
    await tester.tap(find.text('Деньги'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Новая трата'), findsOneWidget);
    await tester.tap(find.text('Поездки').first);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Новая поездка'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });

  test('Общая подпись бюджета при отсутствии плана и с точностью до копейки', () {
    expect(budgetCaption(0, 84932, 'май'), 'Потрачено за май');
    expect(budgetCaption(10, 1000, 'май'), 'Осталось на май');
    expect(budgetCaption(10, 1001, 'май'), 'Перерасход за май');
  });

  test('Ближайшее событие только этой поездки', () {
    const trip = Trip(id: 18, name: 'Дорога');
    final events = {
      'stop-18/2026-11-04T13:00/a': 'Отель',
      'stop-18/2026-11-04T11:00/b': 'Поезд',
      'stop-11/2026-11-04T12:00/c': 'Другая поездка',
    };
    expect(nextStop(trip, now: DateTime(2026, 11, 4, 11, 30), data: events), 'Сегодня · 13:00 · Отель');
    expect(nextStop(trip, now: DateTime(2026, 11, 5), data: events), isNull);
  });

  testWidgets('Смена ширины сохраняет навигацию и состояние задач', (tester) async {
    AppTheme.notifier.value = AppThemeId.classic;
    addTearDown(() => AppTheme.notifier.value = AppThemeId.glass);
    await open(tester, const Size(1440, 900));
    await tester.tap(find.text('Задачи').first);
    await tester.pumpAndSettle();
    final instance = tester.state(find.byType(TasksScreen));
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(tester.state(find.byType(TasksScreen)), same(instance));
    await tester.tap(find.text('Деньги'));
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(1420, 900);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Новая трата'), findsOneWidget);
    await tester.tap(find.text('Задачи').first);
    await tester.pumpAndSettle();
    expect(tester.state(find.byType(TasksScreen)), same(instance));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Меню меняется и не теряет остальные разделы', (tester) async {
    await open(tester, const Size(360, 740));
    await Organizer.set('pins', ['Задачи', 'Книги']);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Книги').last);
    await tester.pumpAndSettle();
    expect(find.text('Книги'), findsNWidgets(2));
    await tester.tap(find.text('Ещё').first);
    await tester.pumpAndSettle();
    expect(find.text('Кино'), findsOneWidget);
    await Organizer.set('pins', null);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));
    expect(tester.takeException(), isNull);
  });

  testWidgets('V6 · смена темы через меню сохраняет экран, поиск ведёт в открытый раздел', (tester) async {
    await open(tester, const Size(1340, 850));
    addTearDown(() => AppTheme.notifier.value = AppThemeId.classic);
    await tester.tap(find.text('Задачи').first);
    await tester.pumpAndSettle();
    final state = tester.state(find.byType(TasksScreen));
    await tester.tap(find.text('Ещё').first);
    await tester.pumpAndSettle();
    for (final name in ['Бумага', 'Пульс', 'Кадр']) {
      await tester.tap(find.descendant(of: find.byType(ThemePicker), matching: find.text(name)));
      await tester.pumpAndSettle();
      expect(AppTheme.spec.name, name);
      expect(LocalStore.readMap('app::theme')?['id'], AppTheme.spec.id.name);
      expect(tester.state(find.byType(TasksScreen, skipOffstage: false)), same(state));
    }
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'задач');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(tester.state(find.byType(TasksScreen)), same(state));
    expect(tester.takeException(), isNull);
  });

  for (final theme in AppThemeId.values) {
    testWidgets('Compact desktop navigation in ${theme.name}', (tester) async {
      AppTheme.notifier.value = theme;
      addTearDown(() => AppTheme.notifier.value = AppThemeId.glass);
      await open(tester, const Size(940, 630));
      await tester.pump(const Duration(seconds: 3));
    });
  }
}
