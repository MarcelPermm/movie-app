import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:movie_app/core/local_store.dart';
import 'package:movie_app/core/life_store.dart';
import 'package:movie_app/diary/diary_screen.dart';
import 'package:movie_app/theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStore.init();
  });
  setUp(() async {
    await LocalStore.clear();
    LocalStore.bind(987);
  });
  tearDown(() {
    LocalStore.bind(null);
    AppTheme.notifier.value = AppThemeId.glass;
  });
  Future<void> open(
    WidgetTester t, {
    double width = 390,
    bool reduced = false,
    double height = 840,
    double scale = 1,
  }) async {
    t.view.physicalSize = Size(width, height);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: MediaQuery(
            data: MediaQueryData(
              size: Size(width, height),
              textScaler: TextScaler.linear(scale),
              disableAnimations: reduced,
            ),
            child: const DiaryScreen(),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, Finder f) async {
    await t.pumpAndSettle();
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  Future<void> hit(WidgetTester t, String label) => tap(t, find.text(label).first);
  final glass = find.byKey(const ValueKey('diary-glass'));

  for (final width in [320.0, 390.0, 1280.0]) {
    testWidgets('Стакан и история · $width', (t) async {
      await open(t, width: width, reduced: width == 390);
      expect(glass, findsNothing);
      await hit(t, 'Сила чувств');
      await hit(t, 'Радость');
      expect(find.text('Нажми или потяни'), findsOneWidget);
      expect(LifeStore.diary, isEmpty);
      await t.dragFrom(t.getCenter(glass), Offset(0, -t.getSize(glass).height * .22));
      await t.pumpAndSettle();
      expect(find.text('Радость  8/10'), findsOneWidget);
      await t.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await t.pumpAndSettle();
      expect(find.text('Радость  9/10'), findsOneWidget);
      await hit(t, 'Радость');
      await hit(t, 'Спокойствие');
      await tap(t, find.byTooltip('Сильнее'));
      expect(find.text('Спокойствие  1/10'), findsOneWidget);
      await tap(t, glass);
      await tap(t, find.byTooltip('Слабее'));
      expect(find.text('Спокойствие  4/10'), findsOneWidget);
      await hit(t, 'Хорошо');
      await t.enterText(find.byType(TextFormField).first, 'Запись за день');
      await hit(t, 'Энергия и день');
      await hit(t, 'Сон');
      await hit(t, 'Много');
      await hit(t, 'Вопросы');
      await hit(t, 'Другие вопросы');
      await tap(t, find.text('Поддержать себя').last);
      await t.enterText(find.byType(TextFormField).at(1), 'Один шаг');
      await hit(t, 'Сохранить');
      expect(LifeStore.diary.length, 1);
      final row = LifeStore.diary.values.single;
      expect(row['m'], 3);
      expect(row['energy'], 2);
      expect(row['levels'], {'0': 9, '2': 4});
      expect(row['tags'], [1]);
      expect(row['answers'].first, 'Один шаг');
      expect(find.text('Запись за день'), findsOneWidget);
      expect(find.textContaining('Дней с записями · 1 из 7'), findsOneWidget);
      await tap(t, find.byTooltip('Изменить запись'));
      await t.enterText(find.byType(TextFormField).first, 'Исправлено');
      await hit(t, 'Сохранить');
      expect(LifeStore.diary.values.single['txt'], 'Исправлено');
      await tap(t, find.byTooltip('Скрыть записи'));
      expect(find.text('Исправлено'), findsNothing);
      expect(find.text('Дневник скрыт'), findsOneWidget);
      expect(LocalStore.readMap('diaryHidden::u987')?['hidden'], true);
      await hit(t, 'Показать записи');
      await tap(t, find.byTooltip('Действия с записью'));
      await hit(t, 'Удалить запись');
      await hit(t, 'Удалить');
      expect(LifeStore.diary, isEmpty);
      await hit(t, 'Вернуть удалённую запись');
      expect(LifeStore.diary.values.single['txt'], 'Исправлено');
      expect(t.takeException(), isNull);
    });
  }
  testWidgets('Разные профили, новая версия записи и черновики', (t) async {
    await open(t, width: 390);
    await t.enterText(find.byType(TextFormField), 'Первая версия');
    await hit(t, 'Сохранить');
    final id = LifeStore.diary.keys.single;
    await tap(t, find.byTooltip('Изменить запись'));
    await t.enterText(find.byType(TextFormField), 'Моя правка');
    await LifeStore.saveEntry(987, id, {...LifeStore.diary[id], 'txt': 'Другая версия'});
    await t.pumpAndSettle();
    await hit(t, 'Сохранить');
    await hit(t, 'Сохранить копию');
    expect(LifeStore.diary.values.map((v) => v['txt']), unorderedEquals(['Моя правка', 'Другая версия']));
    await t.enterText(find.byType(TextFormField), 'Личный черновик');
    await tap(t, find.byTooltip('Скрыть записи'));
    await hit(t, 'Показать записи');
    expect(find.text('Личный черновик'), findsOneWidget);
    LocalStore.bind(988);
    await t.pumpAndSettle();
    expect(find.text('Личный черновик'), findsNothing);
    expect(find.text('Моя правка'), findsNothing);
    LocalStore.bind(null);
    await t.pumpAndSettle();
    expect(find.textContaining('Войди в аккаунт'), findsOneWidget);
  });

  for (final theme in AppTheme.specs.keys) {
    for (final width in [320.0, 390.0, 768.0, 1024.0, 1440.0]) {
      testWidgets('Без прокрутки · два нажатия · $theme · $width', (t) async {
        AppTheme.notifier.value = theme;
        final small = width == 320;
        await open(
          t,
          width: width,
          height: small ? 568 : 800,
          reduced: small,
          scale: small
              ? 2
              : width == 768
              ? 1.5
              : 1,
        );
        final label = small ? 'Отлично' : 'Тяжело';
        final save = find.text('Сохранить');
        final before = t.getCenter(save);
        await t.tap(find.byTooltip(label));
        await t.pumpAndSettle();
        expect(t.getCenter(save), before);
        expect(LifeStore.diary, isEmpty);
        await t.tap(save);
        await t.pumpAndSettle();
        expect(LifeStore.diary.values.single['m'], small ? 4 : 0);
        expect(LifeStore.diary.values.single['txt'], '');
        expect(LifeStore.diary.values.single['levels'], isEmpty);
        expect(LifeStore.diary.values.single['energy'], -1);
        expect(t.takeException(), isNull);
      });
    }
  }

  for (final reduced in [true, false]) {
    testWidgets('Погода меняется с клавиатуры и не записывает оценку сама · без анимации $reduced', (t) async {
      await open(t, reduced: reduced);
      final window = find.byKey(const ValueKey('diary-window'));
      final motion = find.descendant(of: window, matching: find.byType(TweenAnimationBuilder<double>));
      final painting = find.descendant(of: window, matching: find.byType(CustomPaint));
      CustomPainter print() => t.widget<CustomPaint>(painting).painter!;
      final initial = print();
      final cloud = find.byTooltip('Тяжело');
      Focus.of(t.element(find.descendant(of: cloud, matching: find.byType(Text)))).requestFocus();
      await t.pump();
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pump();
      final duration = t.widget<TweenAnimationBuilder<double>>(motion).duration;
      expect(duration == Duration.zero, reduced);
      expect(duration, lessThanOrEqualTo(const Duration(milliseconds: 500)));
      await t.pumpAndSettle();
      expect(print().shouldRepaint(initial), isTrue);
      final night = print();
      await t.tap(find.byTooltip('Отлично'));
      await t.pumpAndSettle();
      expect(print().shouldRepaint(night), isTrue);
      await t.tap(find.byTooltip('Отлично'));
      await t.pumpAndSettle();
      expect(print().shouldRepaint(initial), isFalse);
      expect(LifeStore.diary, isEmpty);
      await t.tap(find.byTooltip('Скрыть записи'));
      await t.pumpAndSettle();
      expect(window, findsNothing);
    });
  }

  testWidgets('Вопросы по одному, остановка и возврат к черновику после перезапуска', (t) async {
    await open(t, width: 320, reduced: true);
    await hit(t, 'Вопросы');
    await hit(t, 'Другие вопросы');
    await hit(t, 'Разобрать по шагам');
    expect(find.text('Что произошло?'), findsOneWidget);
    expect(find.text('Какие чувства появились?'), findsNothing);
    await t.enterText(find.byType(TextFormField).last, 'Перенесли встречу');
    await hit(t, 'Дальше');
    await hit(t, 'Пропустить');
    expect(find.text('Какая мысль возникла?'), findsOneWidget);
    await hit(t, 'Остановиться');
    expect(LifeStore.diary, isEmpty);
    expect(LocalStore.readMap('organizer::u987'), isNull);
    await t.pumpWidget(const SizedBox.shrink());
    await open(t);
    await hit(t, 'Продолжить разбор');
    expect(find.text('Какая мысль возникла?'), findsOneWidget);
    await hit(t, 'Назад');
    await hit(t, 'Назад');
    expect(find.text('Перенесли встречу'), findsOneWidget);
    await hit(t, 'Вопросы');
    await hit(t, 'Другие вопросы');
    await hit(t, 'Следующий шаг');
    await t.enterText(find.byType(TextFormField).last, 'Написать');
    await hit(t, 'Сохранить');
    final data = LifeStore.diary.values.single;
    expect(data['m'], -1);
    expect(data['answers'], ['Написать']);
    expect(data['otherAnswers']['3'].first, 'Перенесли встречу');
    expect(LocalStore.readMap('diaryDrafts::u987')?['drafts'], isEmpty);
  });

  testWidgets('Скрытие исключает текст из выдачи, черновика, календаря и сводки', (t) async {
    await open(t);
    await t.enterText(find.byType(TextFormField), 'Личная строка');
    await hit(t, 'Сохранить');
    await tap(t, find.byTooltip('Действия с записью'));
    await hit(t, 'Скрыть запись');
    await hit(t, 'Скрыть');
    expect(LifeStore.diary.values.single['hidden'], true);
    expect(find.text('Личная строка'), findsNothing);
    expect(find.text('Всего записей · 0'), findsOneWidget);
    await hit(t, 'Все записи');
    await t.enterText(find.byType(TextField).last, 'личная');
    await t.pumpAndSettle();
    expect(find.text('Личная строка'), findsNothing);
    await hit(t, 'Скрытые записи');
    expect(find.text('Личная строка'), findsOneWidget);
    expect(find.byKey(const ValueKey('diary-summary')), findsNothing);
    await tap(t, find.byTooltip('Действия с записью'));
    await hit(t, 'Вернуть в дневник');
    await hit(t, 'Вернуть');
    await tap(t, find.byTooltip('Вернуться в дневник'));
    expect(find.text('Личная строка'), findsOneWidget);
    expect(find.text('Всего записей · 1'), findsOneWidget);
  });

  testWidgets('Две тысячи записей · первые 30, прокрутка и поиск по всей истории', (t) async {
    final now = DateTime.now();
    await LocalStore.writeMap('organizer::u987', {
      'diaryV6': {
        for (var i = 0; i < 2000; i++)
          'demo-$i': {
            'date': DateUtils.addDaysToDate(now, -i).toIso8601String().substring(0, 10),
            'time': '12:00',
            'txt': 'Заметка №$i',
            'm': i % 5,
            if (i == 1998) 'hidden': true,
          },
      },
    });
    await open(t);
    await hit(t, 'Все записи');
    expect(find.byTooltip('Изменить запись'), findsNWidgets(30));
    await t.drag(find.byType(SingleChildScrollView).first, const Offset(0, -440));
    await t.pumpAndSettle();
    await hit(t, 'Показать ещё');
    expect(find.byTooltip('Изменить запись'), findsNWidgets(60));
    await t.enterText(find.byType(TextField).last, 'зАмЕтКа №199');
    await t.pumpAndSettle();
    expect(find.text('Заметка №1999'), findsOneWidget);
    expect(find.text('Заметка №1998'), findsNothing);
    expect(t.takeException(), isNull);
  });
}
