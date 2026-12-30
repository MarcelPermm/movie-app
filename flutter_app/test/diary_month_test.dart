import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/core/life_store.dart';
import 'package:movie_app/core/local_store.dart';
import 'package:movie_app/diary/diary_screen.dart';
import 'package:movie_app/models/json.dart';
import 'package:movie_app/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const user = 19500;
  final now = DateUtils.dateOnly(DateTime.now());
  final date = ymd(now);
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStore.init();
  });
  setUp(() async {
    await LocalStore.clear();
    LocalStore.bind(user);
  });
  tearDown(() {
    LocalStore.bind(null);
    AppTheme.notifier.value = AppThemeId.classic;
  });
  Future<void> show(WidgetTester t, {double width = 390, double scale = 1}) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = Size(width, 840);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: MediaQuery(
            data: MediaQueryData(
              size: t.view.physicalSize,
              textScaler: TextScaler.linear(scale),
              disableAnimations: scale > 1,
            ),
            child: const DiaryScreen(),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> press(WidgetTester t, Finder target) async {
    await t.pumpAndSettle();
    await Scrollable.ensureVisible(t.element(target), alignment: .33);
    await t.pumpAndSettle();
    await t.tap(target);
    await t.pumpAndSettle();
  }

  Future<void> hit(WidgetTester t, String label) => press(t, find.text(label).first);
  Future<void> add(String key, Map<String, dynamic> row) =>
      LifeStore.saveEntry(user, key, {'date': date, 'time': '10:30', ...row});

  for (final theme in AppTheme.specs.keys) {
    for (final width in [320.0, 390.0, 430.0, 768.0, 1024.0, 1440.0, 1920.0]) {
      testWidgets('Месяц, разные отметки и возврат в день · ${theme.name} · $width', (t) async {
        AppTheme.notifier.value = theme;
        await add('a', {
          'm': 3,
          'energy': 0,
          'levels': {'2': 9},
          'tags': [5, 2],
        });
        await add('b', {
          'm': 0,
          'energy': 2,
          'levels': {'1': 6},
          'time': '21:40',
        });
        await add('c', {'txt': 'Вечером дождь'});
        await add('d', {
          'm': 4,
          'hidden': true,
          'energy': 1,
          'tags': [4],
          'levels': {'3': 5},
          'txt': 'Личное',
        });
        await show(t, width: width, scale: width == 320 || width == 1024 ? 2 : 1);
        await hit(t, 'Месяц');
        expect(find.bySemanticsLabel('Дней с записями · 1'), findsOneWidget);
        expect(find.bySemanticsLabel('Записей · 3'), findsOneWidget);
        expect(find.bySemanticsLabel('Отметок настроения · 2'), findsOneWidget);
        expect(find.bySemanticsLabel('Хватает · 0 из 2'), findsOneWidget);
        expect(find.bySemanticsLabel('Дом · 1 из 1'), findsOneWidget);
        expect(find.bySemanticsLabel('Тревога · 1 из 3'), findsOneWidget);
        expect(find.text('Злость'), findsNothing);
        expect(find.text('Спорт'), findsNothing);
        expect(find.text('Личное'), findsNothing);
        final day = find.byKey(ValueKey('month-$date'));
        expect(t.getSemantics(day).label, contains('Хорошо, Тяжело'));
        await press(t, day);
        expect(find.text('Вечером дождь'), findsOneWidget);
        expect(find.text('Личное'), findsNothing);
        expect(t.takeException(), isNull);
      });
    }
  }

  testWidgets('Пустой месяц, переход по годам, приватность и смена профиля', (t) async {
    await show(t);
    await hit(t, 'Месяц');
    expect(find.textContaining('Записей за этот месяц пока нет'), findsOneWidget);
    await press(t, find.byTooltip('Предыдущий месяц'));
    await hit(t, 'Текущий месяц');
    await press(t, find.byTooltip('Выбрать дату'));
    expect(find.byType(DatePickerDialog), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    final back = t.getCenter(find.byTooltip('Вернуться в дневник'));
    expect(back.dx, lessThan(t.getCenter(find.text('Месяц')).dx));
    final yearAgo = DateTime(now.year - 1, now.month, now.day);
    await add('a', {'date': ymd(yearAgo), 'm': 3, 'txt': 'Старая запись'});
    await add('b', {
      'm': 3,
      'levels': {'9': 3},
      'txt': 'Сейчас',
    });
    await t.pumpAndSettle();
    expect(find.text('Вдохновение'), findsOneWidget);
    await add('b', {
      'm': 3,
      'levels': {'9': 3},
      'txt': 'Сейчас',
      'hidden': true,
    });
    await t.pumpAndSettle();
    expect(find.text('Вдохновение'), findsNothing);
    if (yearAgo.day == now.day) {
      await press(t, find.textContaining('год назад'));
      expect(find.text('Старая запись'), findsOneWidget);
      await hit(t, 'Месяц');
    }
    await press(t, find.byTooltip('Скрыть записи'));
    expect(find.text('Дневник скрыт'), findsOneWidget);
    expect(find.text('Месяц в записях'), findsNothing);
    LocalStore.bind(user + 1);
    await t.pumpAndSettle();
    expect(find.text('Старая запись'), findsNothing);
    expect(find.text('Сейчас'), findsNothing);
    expect(t.takeException(), isNull);
  });

  const paths = [
    'Мой день',
    'Приятный момент',
    'Тревога',
    'Усталость',
    'Злость',
    'Неопределённость',
    'Одиночество',
    'Сложный выбор',
  ];
  for (final (index, label) in paths.indexed) {
    testWidgets('$label · пауза и возврат после закрытия', (t) async {
      await show(t, width: 320, scale: 2);
      await hit(t, 'Вопросы');
      await hit(t, label);
      await t.enterText(find.byType(TextFormField).last, 'Важная деталь');
      await hit(t, 'Дальше');
      await hit(t, 'Пропустить');
      await hit(t, 'Остановиться');
      expect(LifeStore.diary, isEmpty);
      await t.pumpWidget(const SizedBox.shrink());
      await show(t);
      await hit(t, 'Продолжить разбор');
      expect(find.textContaining('$label · 3 из '), findsOneWidget);
      await hit(t, 'Назад');
      await hit(t, 'Назад');
      expect(find.text('Важная деталь'), findsOneWidget);
      await hit(t, 'Сохранить');
      final saved = LifeStore.diary.values.single;
      expect(saved['path'], index + 6);
      expect(saved['answers'].first, 'Важная деталь');
      expect(saved['m'], -1);
      await hit(t, label);
      expect(find.text('Важная деталь'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('Длинная заметка, быстрый переход ко вчера и старые ответы остаются', (t) async {
    final long = 'Длинная заметка. ' * 110;
    await add('old', {
      'path': 0,
      'txt': long,
      'answers': ['Ситуация'],
      'otherAnswers': {
        '2': ['Воспоминание'],
      },
    });
    await show(t, width: 1440);
    await hit(t, 'Читать целиком');
    await hit(t, 'Свернуть текст');
    await hit(t, 'Вчера');
    expect(find.text('Читать целиком'), findsNothing);
    await hit(t, 'Сегодня');
    await press(t, find.byTooltip('Изменить запись'));
    await hit(t, 'Вопросы');
    await hit(t, 'Тревога');
    await t.enterText(find.byType(TextFormField).last, 'Ответ');
    await hit(t, 'Сохранить');
    final saved = LifeStore.diary.values.single;
    expect(saved['txt'], long.trim());
    expect(saved['answers'].first, 'Ответ');
    expect(saved['otherAnswers']['0'].first, 'Ситуация');
    expect(saved['otherAnswers']['2'].first, 'Воспоминание');
    expect(t.takeException(), isNull);
  });
}
