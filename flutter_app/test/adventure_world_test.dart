import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/adventures/adventure.dart';
import 'package:movie_app/adventures/parallel.dart';
import 'package:movie_app/adventures/parallel_month.dart';
import 'package:movie_app/adventures/rpg.dart';
import 'package:movie_app/adventures/rpg_station.dart';
import 'package:movie_app/adventures/story_store.dart';
import 'package:movie_app/core/local_store.dart';
import 'package:movie_app/models/json.dart';
import 'package:movie_app/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

const budget = MonthBudget();
const uid = 157;
const secret = 'Личный текст';
String get day => ymd(DateTime.now());
String get tasks => 'cache::tasks::$day::u$uid';
Map<String, dynamic> task(int id, {String status = 'done'}) => {
  'id': id,
  'date': day,
  'title': secret,
  'status': status,
};

Future<void> seed() async {
  await LocalStore.writeList(tasks, [task(17), task(18, status: 'cancelled'), task(-31)]);
  await LocalStore.writeMap('academy::u$uid', {
    'es': {
      'basic': {
        'scores': {'0': 82, '1': -1, '400': 91},
      },
    },
  });
  await LocalStore.writeList('cache::notebook::notes::u$uid', [
    {'id': 51, 'body': secret},
    {'id': 54, 'body': '  '},
  ]);
  await LocalStore.writeList('cache::notebook::lists::u$uid', [
    {'id': 1, 'name': secret},
  ]);
  await LocalStore.writeList('cache::notebook::items::1::u$uid', [
    {'id': 15, 'list_id': 1, 'title': secret, 'done': false},
  ]);
}

Future<void> open(
  WidgetTester t,
  Widget page, {
  double width = 320,
  AppThemeId theme = AppThemeId.paper,
}) async {
  t.view.physicalSize = Size(width, 780);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  AppTheme.notifier.value = theme;
  await t.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(),
      builder: (ctx, child) => MediaQuery(
        data: MediaQuery.of(ctx).copyWith(textScaler: TextScaler.linear(1.3)),
        child: child!,
      ),
      home: page,
    ),
  );
  await t.pumpAndSettle();
}

Future<void> press(WidgetTester t, String text, {bool prefix = false}) async {
  final f = prefix ? find.textContaining(text).first : find.text(text).first;
  expect(f, findsOneWidget, reason: 'Нужна кнопка «$text»');
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStore.init();
  });
  setUp(() async {
    await LocalStore.clear();
    LocalStore.bind(uid);
  });
  tearDown(() => LocalStore.bind(null));

  test('День 30 · все 36 сочетаний, точная арифметика, сохранение и замена печати', () {
    int count = 0;
    for (final town in Town.values) {
      for (final e in Errand.values) {
        for (final twist in PlotTwist.values) {
          final m = StoryMonth(twist).chooseTown(town, budget).chooseErrand(e, budget).open();
          final before = (town == Town.home ? 960 : 450) + e.delta + twist.delta;
          for (final card in [Postcard.invite, Postcard.portrait]) {
            count++;
            final sent = StoryMonth.load(m.send(card, budget).save());
            expect(sent.life.day, card.cost > before ? 27 : 30);
            final end = sent.life.day == 27 ? sent.send(Postcard.exchange, budget) : sent;
            expect(end.life.balance(budget, end.twist), before - (card.cost <= before ? card.cost : 0));
            expect(end.life.late, e == Errand.shoot);
            expect(end.twist, twist);
          }
        }
      }
    }
    expect(count, 36);
  });

  test('Границы калькулятора и долг не блокируют обе бесплатные надписи', () {
    for (final invalid in ['', '  ', '-1', '5.0', '2,3', '123456789', '9e6']) {
      expect(MonthBudget.parse(invalid), isNull);
    }
    expect(MonthBudget.parse('1 234 567'), 1234567);
    expect(MonthBudget.parse('0'), 0);
    for (final amount in [160, 159, 0, -150]) {
      final b = MonthBudget(reserve: 0, home: (income: 200, rent: 200 - amount, daily: 0, move: 0));
      final start = const StoryMonth(PlotTwist.keys).chooseTown(Town.home, b);
      if (amount < 120) expect(start.chooseErrand(Errand.film, b).life.day, 10);
      final m = start.chooseErrand(Errand.walk, b).open();
      expect(m.send(Postcard.portrait, b).life.day, amount >= 160 ? 30 : 27);
      for (final card in [Postcard.invite, Postcard.exchange]) {
        expect(m.send(card, b).life.balance(b, PlotTwist.keys), amount);
      }
    }
  });

  test('Валенсия · отмотка сохраняет первую жизнь, событие и нужные решения', () {
    final home = const StoryMonth(
      PlotTwist.flood,
    ).chooseTown(Town.home, budget).chooseErrand(Errand.film, budget).open().send(Postcard.portrait, budget);
    expect(home.life.balance(budget, home.twist), 440);
    final moved = StoryMonth.load(home.rewind(1).chooseTown(Town.valencia, budget).save());
    expect(moved.life.day, 27);
    expect(moved.life.balance(budget, moved.twist), 90);
    final late = moved.send(Postcard.invite, budget).rewind(10).chooseErrand(Errand.shoot, budget);
    expect(late.life.balance(budget, late.twist), 510);
    final portrait = late.rewind(27).send(Postcard.portrait, budget);
    expect(portrait.life.balance(budget, portrait.twist), 350);
    expect(portrait.original!.balance(budget, portrait.twist), 440);
    expect(portrait.original!.late, isFalse);
  });

  testWidgets('Второй стул · узкий экран, ведомость, пауза, сравнение, отмена сброса', (t) async {
    await StoryStore.save(Adventure.parallel, const StoryMonth(PlotTwist.flood).save(), owner: uid);
    await open(t, const ParallelScreen());
    await press(t, 'Из чего складывается');
    expect(find.text('Жильё'), findsOneWidget);
    await press(t, 'Готово');
    await press(t, 'Остаться дома');
    await press(t, 'Оцифровать старую плёнку');
    await press(t, 'Подтвердить выбор');
    await t.pumpWidget(const SizedBox());
    await open(t, const ParallelScreen(), theme: AppThemeId.classic);
    expect(find.text('Течь в мастерской'), findsOneWidget);
    await press(t, 'К открытию выставки');
    await press(t, 'Напечатать двойной портрет');
    expect(find.text('440 мон.'), findsOneWidget);
    await press(t, '440 мон.');
    expect(find.text('16 · Течь в мастерской'), findsOneWidget);
    await press(t, '440 мон.');
    await press(t, 'Уехать в Валенсию');
    expect(find.text('В игре не хватает 70 мон.'), findsOneWidget);
    await press(t, 'Место за тобой');
    final divider = find.byType(Slider);
    await t.ensureVisible(divider);
    await t.pumpAndSettle();
    final split = t.widget<Slider>(divider).value;
    await t.drag(divider, const Offset(70, 0));
    await t.pumpAndSettle();
    expect(t.widget<Slider>(divider).value, greaterThan(split));
    expect(find.text('90 мон.'), findsOneWidget);
    expect(find.text('440 мон.'), findsOneWidget);
    await press(t, 'Сменить занятие 10-го');
    await press(t, 'Взять заказ на съёмку');
    await press(t, 'Подтвердить выбор');
    expect(find.text('510 мон.'), findsOneWidget);
    await press(t, 'Изменить открытку 27-го');
    await press(t, 'Напечатать двойной портрет');
    expect(find.text('350 мон.'), findsOneWidget);
    await press(t, 'Ещё один месяц');
    await press(t, 'Отмена');
    expect(find.text('350 мон.'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('Личные числа не попадают в сохранение, сброс исключает случайную потерю', (t) async {
    await open(t, const ParallelScreen(), theme: AppThemeId.bento);
    await press(t, 'Мои числа');
    final field = find.byType(TextFormField).first;
    await t.enterText(field, '-5');
    await press(t, 'Применить');
    expect(find.textContaining('Целое число'), findsOneWidget);
    await t.enterText(field, '9 812 340');
    await press(t, 'Применить');
    await press(t, 'Переехать в Валенсию');
    await press(t, 'Пройти по адресам');
    await press(t, 'Подтвердить выбор');
    await press(t, 'К открытию выставки');
    await press(t, 'Теперь твоя очередь');
    expect(StoryStore.read(Adventure.parallel), isEmpty);
    await press(t, 'Вернуть пример');
    await press(t, 'Отмена');
    expect(find.text('А если бы…'), findsOneWidget);
    await press(t, 'Вернуть пример');
    await t.tap(find.text('Вернуть пример').last);
    await t.pumpAndSettle();
    expect(find.text('Остаться дома'), findsOneWidget);
    expect(StoryStore.read(Adventure.parallel), isEmpty);
    expect(t.takeException(), isNull);
  });

  test('Нулевая частота · восемь веток, три награды, защита повторного зачёта', () {
    final endings = <String>{};
    for (int mask = 0; mask < 8; mask++) {
      var s = const RadioStation();
      for (int i = 0; i < 3; i++) {
        final f = RadioFact(RadioSource.task, '${i + 1}');
        s = RadioStation.load(s.connect(f).save());
        if (i == 1) {
          expect(s.needsAlignment, isTrue);
          expect(s.align(3, 4).answer(RadioPath.range).count, 1);
          s = RadioStation.load(s.align(3, 3).save());
        }
        final path = RadioPath.values[(mask >> i) & 1];
        s = RadioStation.load(s.answer(path).save());
        expect(s.turns.last.path, path);
        expect(s.available(f), isFalse);
        expect(s.trust + s.range, i + 1);
        expect(s.answer(path).count, i + 1);
      }
      endings.add(s.ending);
      expect(s.finished, isTrue);
    }
    expect(endings, {'Наушники', 'Общий двор', 'Две дорожки'});
  });

  test('Зачёт не повторяется при правке или смене пользователя. Номер повтора зависит от дня', () async {
    await seed();
    final a = RadioArchive(uid);
    expect(a.facts.map((f) => f.token), ['task/17', 'lesson/es/basic/0', 'note/51']);
    expect(a.pending, isTrue);
    final s = const RadioStation().connect(a.facts[2]).answer(RadioPath.range);
    expect(s.available(const RadioFact(RadioSource.note, '55')), isFalse);
    final yesterday = ymd(DateTime.now().subtract(const Duration(days: 1)));
    final recurring = {...task(65), 'recurrence': 'daily', 'done_today': true};
    await LocalStore.writeList('cache::tasks::$yesterday::u$uid', [task(17), recurring]);
    await LocalStore.writeList(tasks, [task(17)..['title'] = 'Новая запись', recurring]);
    await LocalStore.writeList('cache::notebook::items::1::u$uid', [
      {'id': 15, 'list_id': 1, 'title': secret, 'done': true},
    ]);
    final current = RadioArchive(uid).facts.map((f) => f.token);
    expect(current.where((f) => f == 'task/17'), hasLength(1));
    expect(current, containsAll(['list/1', 'task/65/$day', 'task/65/$yesterday']));
    LocalStore.bind(999);
    expect(a.reveal(a.facts.first), isNull);
    expect(RadioArchive(uid).facts, isEmpty);
    expect(await StoryStore.save(Adventure.rpg, s.save(), owner: uid), isFalse);
  });

  testWidgets('RPG · задача, урок, заметка, выход посреди вопроса и все три эфира', (t) async {
    await seed();
    await open(t, const RpgScreen(), theme: AppThemeId.glass);
    await press(t, 'Подключить мои дела');
    expect(find.textContaining(secret), findsNothing);
    await press(t, 'Задача №', prefix: true);
    await t.pumpWidget(const SizedBox());
    await open(t, const RpgScreen(), theme: AppThemeId.bento);
    await press(t, 'Оставлю линию закрытой');
    expect(find.text('Циферблат'), findsOneWidget);
    await press(t, 'Подключить эфир 2');
    expect(find.textContaining('Задача №'), findsNothing);
    await press(t, 'Урок №', prefix: true);
    await press(t, 'Проверить');
    expect(find.textContaining('вразнобой'), findsOneWidget);
    await press(t, 'Совместить по звуку');
    await press(t, 'Открыть слушателям только бой часов');
    await press(t, 'Подключить эфир 3');
    await press(t, 'Заметка №', prefix: true);
    await press(t, 'Пусть ответит сам');
    expect(find.text('Двойной переключатель'), findsOneWidget);
    final doc = StoryStore.read(Adventure.rpg);
    expect(jsonEncode(doc), isNot(contains(secret)));
    expect(RadioStation.load(doc).trust, 2);
    await press(t, 'Журнал эфиров');
    expect(find.textContaining('Архивист Гриша'), findsOneWidget);
    expect(find.textContaining(secret), findsNothing);
    await press(t, 'Повторить без наград');
    await press(t, 'Ремонтник Витя');
    await press(t, 'Позову район. Адрес не прозвучит');
    expect(StoryStore.read(Adventure.rpg), doc);
    expect(t.takeException(), isNull);
  });

  testWidgets('RPG · отменённая задача не даёт лампу, версия из профиля заменяет черновик', (t) async {
    await seed();
    await open(t, const RpgScreen());
    await press(t, 'Подключить мои дела');
    await press(t, 'Задача №', prefix: true);
    await LocalStore.writeList(tasks, [task(17, status: 'cancelled')]);
    await press(t, 'Оставлю линию закрытой');
    expect(find.textContaining('Дело больше'), findsOneWidget);
    expect(RadioStation.load(StoryStore.read(Adventure.rpg)).count, 0);
    await press(t, 'Выбрать другое дело');
    expect(find.textContaining('Задача №'), findsNothing);
    await press(t, 'Урок №', prefix: true);
    final remote = const RadioStation()
        .connect(const RadioFact(RadioSource.note, '51'))
        .answer(RadioPath.range);
    await StoryStore.save(Adventure.rpg, remote.save(), owner: uid);
    await t.pumpAndSettle();
    expect(find.textContaining('новая версия'), findsOneWidget);
    expect(find.text('Ночной маршрут'), findsOneWidget);
    expect(StoryStore.read(Adventure.rpg), remote.save());
    expect(t.takeException(), isNull);
  });

  testWidgets('RPG · показ исходной записи по запросу и смена аккаунта поверх просмотра', (t) async {
    await seed();
    await open(t, const RpgScreen());
    await press(t, 'Подключить мои дела');
    final reveal = find.byTooltip('Показать на устройстве').first;
    await t.ensureVisible(reveal);
    await t.pumpAndSettle();
    await t.tap(reveal);
    await t.pumpAndSettle();
    expect(find.text(secret), findsOneWidget);
    LocalStore.bind(911);
    LocalStore.progressInstalled.value++;
    await t.pumpAndSettle();
    expect(find.text(secret), findsNothing);
    await press(t, 'Закрыть');
    expect(find.text('Аккаунт сменился'), findsOneWidget);
    expect(StoryStore.read(Adventure.rpg), isEmpty);
    expect(t.takeException(), isNull);
  });

  testWidgets('Репетиция RPG на широком экране без доступа к архиву и наград', (t) async {
    await open(t, const RpgScreen(), width: 1440, theme: AppThemeId.classic);
    await press(t, 'Начать репетицию');
    await press(t, 'Ремонтник Витя');
    await press(t, 'Оставлю линию закрытой');
    await press(t, 'Подключить эфир 2');
    await press(t, 'Ремонтник Витя');
    await press(t, 'Совместить по звуку');
    await press(t, 'Дать взрослому наушники');
    await press(t, 'Подключить эфир 3');
    await press(t, 'Ремонтник Витя');
    await press(t, 'Пусть ответит сам');
    expect(find.text('Наушники'), findsOneWidget);
    expect(find.text('Значок кита'), findsNothing);
    expect(StoryStore.read(Adventure.rpg), isEmpty);
    await press(t, 'К основному эфиру');
    expect(find.text('Начать репетицию'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
