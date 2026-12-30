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
  Future<void> open(WidgetTester t, {double width = 390, bool reduced = false}) async {
    t.view.physicalSize = Size(width, 840);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: MediaQuery(
            data: MediaQueryData(size: Size(width, 840), disableAnimations: reduced),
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
      expect(find.text('Пример · потяни'), findsOneWidget);
      expect(LifeStore.diary, isEmpty);
      await t.dragFrom(t.getCenter(glass), Offset(0, -t.getSize(glass).height * .22));
      await t.pumpAndSettle();
      expect(find.text('Радость  8/10'), findsOneWidget);
      await t.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await t.pumpAndSettle();
      expect(find.text('Радость  9/10'), findsOneWidget);
      await hit(t, 'Радость');
      await hit(t, 'Спокойствие');
      await tap(t, find.byTooltip('Слабее'));
      expect(find.text('Спокойствие  4/10'), findsOneWidget);
      await hit(t, 'Хорошо');
      await t.enterText(find.byType(TextFormField).first, 'Запись за день');
      await hit(t, 'Посмотреть детали');
      await hit(t, 'Сон');
      await hit(t, 'Много');
      await hit(t, 'Без вопросов');
      await tap(t, find.text('Поддержать себя').last);
      await t.enterText(find.byType(TextFormField).at(1), 'Один шаг');
      await hit(t, 'Добавить запись');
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
      await tap(t, find.byTooltip('Удалить запись'));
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
    await hit(t, 'Добавить запись');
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
}
