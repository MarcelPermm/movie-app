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
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStore.init();
  });

  Future<void> open(WidgetTester t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 844);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: const Scaffold(body: DiaryScreen()),
      ),
    );
    await t.pumpAndSettle();
  }

  setUp(() async {
    await LocalStore.clear();
    LocalStore.bind(625);
  });
  Future<void> tap(WidgetTester t, Finder widget) async {
    await Scrollable.ensureVisible(t.element(widget), alignment: .36);
    await t.pumpAndSettle();
    await t.tap(widget);
    await t.pumpAndSettle();
  }

  testWidgets('Закрытие редактора после удалённого скрытия сохраняет частный черновик', (t) async {
    await LifeStore.saveEntry(625, 'row', {'date': ymd(DateTime.now()), 'time': '09:30', 'txt': 'Старая запись'});
    await open(t);
    await tap(t, find.byTooltip('Изменить запись'));
    await t.enterText(find.byType(TextFormField).first, 'Моя правка');
    await LifeStore.saveEntry(625, 'row', {...LifeStore.diary['row'], 'hidden': true, 'txt': 'Скрытая запись'});
    await t.pumpAndSettle();
    for (final text in ['Моя правка', 'Скрытая запись', 'Старая запись']) {
      expect(find.text(text), findsNothing);
    }
    await t.pumpWidget(const SizedBox.shrink());
    await open(t);
    expect(find.text('Моя правка'), findsNothing);
    expect(find.text('Всего записей · 0'), findsOneWidget);
    await tap(t, find.text('Скрытые записи'));
    expect(find.text('Моя правка'), findsOneWidget);
    await tap(t, find.text('Сохранить'));
    await tap(t, find.text('Сохранить копию'));
    expect(LifeStore.diary.values.map((e) => e['txt']), unorderedEquals(['Моя правка', 'Скрытая запись']));
    expect(LifeStore.diary.values.every((e) => e['hidden'] == true), isTrue);
  });

  testWidgets('Переезд в более ранний часовой пояс не блокирует календарь', (t) async {
    final tomorrow = DateUtils.addDaysToDate(DateTime.now(), 1);
    await LifeStore.saveEntry(625, 'row', {'date': ymd(tomorrow), 'time': '00:10', 'txt': 'С другого устройства'});
    await open(t);
    await tap(t, find.text('Все записи'));
    await tap(t, find.byTooltip('Изменить запись'));
    await tap(t, find.byIcon(Icons.calendar_month_outlined));
    expect(t.takeException(), isNull);
    expect(find.byType(DatePickerDialog), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextFormField).first, 'Обновлено после перелёта');
    await tap(t, find.text('Сохранить'));
    final saved = LifeStore.diary.values.single;
    expect(saved['date'], ymd(tomorrow));
    expect(saved['time'], '00:10');
    expect(saved['txt'], 'Обновлено после перелёта');
  });
}
