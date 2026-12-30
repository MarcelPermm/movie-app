import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/core/local_store.dart';
import 'package:movie_app/core/organizer.dart';
import 'package:movie_app/adventures/rpg_station.dart';
import 'package:movie_app/adventures/hero_journal.dart';
import 'package:movie_app/models/json.dart';
import 'package:movie_app/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const first = RadioFact(RadioSource.task, '1');
  const second = RadioFact(RadioSource.task, '2');
  const third = RadioFact(RadioSource.lesson, 'en/medium/1');
  final station = const RadioStation()
      .connect(first)
      .answer(RadioPath.trust)
      .connect(second)
      .align(3, 3)
      .answer(RadioPath.trust)
      .connect(third)
      .answer(RadioPath.range);
  test('Новый уровень после пяти различных дел. Нельзя дважды получить опыт за одну задачу.', () {
    final start = RadioHero(station, {});
    expect(start.xp, 30);
    expect(start.profession, RadioSkill.care);
    expect(start.canClaim(second), isFalse);
    const more = RadioFact(RadioSource.lesson, 'en/medium/3');
    final next = RadioHero(station, {RadioHero.key: start.including(more)});
    expect(next.xp, 40);
    expect(next.job, 'Универсал');
    expect(next.canClaim(more), isFalse);
    final level = RadioHero(station, {
      RadioHero.key: next.including(const RadioFact(RadioSource.lesson, 'es/basic/3')),
    });
    expect(level.level, 2);
    expect(level.profession, RadioSkill.speech);
    expect(level.broadcast, isNot(start.broadcast));
  });
  test('Равные навыки дают универсала независимо от порядка профессий', () {
    final balanced = const RadioStation()
        .connect(first)
        .answer(RadioPath.range)
        .connect(third)
        .align(2, 2)
        .answer(RadioPath.range)
        .connect(const RadioFact(RadioSource.list, '25'))
        .answer(RadioPath.trust);
    expect(RadioHero(balanced, {}).job, 'Универсал');
  });
  testWidgets('Паспорт показывает личную запись по запросу и сохраняет только код события', (t) async {
    SharedPreferences.setMockInitialValues({});
    await LocalStore.init();
    LocalStore.bind(566);
    final day = ymd(DateTime.now());
    await LocalStore.writeList('cache::tasks::$day::u566', [
      {'id': 77, 'date': day, 'status': 'done', 'title': 'Личная задача'},
      {'id': 78, 'date': day, 'status': 'todo', 'title': 'Ещё не готово'},
    ]);
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 700);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: ListView(children: [HeroJournal(station: station)]),
        ),
      ),
    );
    await t.tap(find.text('Проверить дела'));
    await t.pumpAndSettle();
    expect(find.text('Личная задача'), findsNothing);
    final item = find.text('Задача · +10');
    expect(item, findsOneWidget);
    await t.ensureVisible(item);
    await t.tap(item);
    await t.pumpAndSettle();
    expect(find.text('Личная задача'), findsOneWidget);
    await t.tap(find.text('Засчитать'));
    await t.pumpAndSettle();
    expect(find.textContaining('40 опыта'), findsOneWidget);
    expect(Organizer.data.toString(), isNot(contains('Личная задача')));
    expect(Organizer.data[RadioHero.key]['task/77'], true);
    expect(item, findsNothing);
    expect(t.takeException(), isNull);
  });
}
