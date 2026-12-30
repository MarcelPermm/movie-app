import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/core/life_store.dart';
import 'package:movie_app/core/local_store.dart';
import 'package:movie_app/core/progress_sync.dart';
import 'package:movie_app/core/trip_aliases.dart';
import 'package:movie_app/diary/diary_screen.dart';
import 'package:movie_app/models/json.dart';
import 'package:movie_app/models/trip.dart';
import 'package:movie_app/screens/trip_tools.dart';
import 'package:movie_app/screens/trip_wallet_store.dart';
import 'package:movie_app/theme.dart';
import 'package:movie_app/widgets/travel_story.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const uid = 32041;
  const trip = Trip(id: 14, name: 'МАРШРУТ ПЕРВОГО ПРОФИЛЯ');
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStore.init();
  });
  setUp(() async {
    await LocalStore.clear();
    LocalStore.bind(uid);
  });
  tearDown(() => LocalStore.bind(null));

  Future<void> openDiary(WidgetTester t) async {
    await t.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: const Scaffold(body: DiaryScreen()),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, Finder f) async {
    await Scrollable.ensureVisible(t.element(f), alignment: .35);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  test('В историю попадают точки и платежи только своей поездки', () {
    final book = TripChapters(
      trip,
      [
        TripStop(14, 'same', DateTime.utc(2026, 8, 1), 'Причал'),
        TripStop(145, 'same', DateTime.utc(2026, 8, 2), 'Другой маршрут'),
      ],
      const [
        TripExpense(id: 1, tripId: 14, date: '2026-08-01', amountCents: 12055),
        TripExpense(id: 1, tripId: 145, date: '2026-08-01', amount: 800),
        TripExpense(id: 2, tripId: 145, date: '', amount: -500),
      ],
    );
    expect(book.dates, ['2026-08-01']);
    expect(book.net, 12055);
    expect(book.daily('2026-08-01'), 12055);
    expect(book.refunds, 0);
  });

  test('История группы учитывает только её города и различает одинаковые номера платежей', () {
    final book = TripChapters(
      const Trip(id: 10, name: 'Маршрут', eventType: 'group'),
      [
        TripStop(14, 'a', DateTime.utc(2026, 5, 1), 'Свой город'),
        TripStop(140, 'a', DateTime.utc(2026, 5, 1), 'Чужой город'),
      ],
      const [
        TripExpense(id: 1, tripId: 14, date: '2026-05-01', amount: 90),
        TripExpense(id: 1, tripId: 15, date: '2026-05-01', amount: -20),
        TripExpense(id: 1, tripId: 140, date: '2026-05-01', amount: 500),
      ],
      children: {14, 15},
    );
    expect(book.events.values.single.single.title, 'Свой город');
    expect(book.net, 7000);
    expect(book.daily('2026-05-01'), 7000);
    expect(book.refunds, -2000);
  });

  testWidgets('Смена профиля между нажатием и первым кадром истории скрывает старый маршрут', (t) async {
    await t.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: const Scaffold(
          body: TravelStoryButton(trip: trip, stops: [], expenses: [], hidden: false),
        ),
      ),
    );
    await t.tap(find.text('История поездки'));
    LocalStore.bind(uid + 1);
    await t.pumpAndSettle();
    expect(find.text(trip.name), findsNothing);
    expect(find.textContaining('Профиль изменился'), findsOneWidget);
  });

  testWidgets('Дневник V6 без revisionId сохраняет семь ответов после перезапуска и правки', (t) async {
    final answers = List.generate(7, (i) => 'Ответ ${i + 1}');
    final old = {
      'date': ymd(DateTime.now()),
      'time': '00:03',
      'txt': 'Старая запись',
      'm': 0,
      'path': 0,
      'answers': answers,
      'energy': 0,
      'tags': [0, 9],
      'levels': {'0': 10, '9': 1},
    };
    await LocalStore.writeMap('organizer::u$uid', {
      'diaryV6': {'old': old},
      'packing-14': 29,
    });
    await openDiary(t);
    await tap(t, find.byTooltip('Изменить запись'));
    await t.enterText(find.byType(TextFormField).first, 'Новая редакция');
    await t.pumpAndSettle();
    expect(jsonEncode(ProgressStore(uid).snapshot()), isNot(contains('Новая редакция')));
    await t.pumpWidget(const SizedBox.shrink());
    LocalStore.bind(null);
    await LocalStore.clearSession();
    LocalStore.bind(uid + 1);
    await openDiary(t);
    expect(find.text('Новая редакция'), findsNothing);
    LocalStore.bind(uid);
    await t.pumpAndSettle();
    expect(find.text('Новая редакция'), findsOneWidget);
    await tap(t, find.text('Сохранить'));
    final saved = LifeStore.diary.values.single;
    for (final key in old.keys.where((k) => k != 'txt')) {
      expect(saved[key], old[key], reason: key);
    }
    expect(saved['txt'], 'Новая редакция');
    expect(LocalStore.readMap('organizer::u$uid')?['packing-14'], 29);
    expect(LocalStore.readMap('diaryDrafts::u$uid')?['drafts'], isEmpty);
  });

  testWidgets('Скрытие сохраняет силу при повреждённой дате исходной записи', (t) async {
    await LocalStore.writeMap('diaryDrafts::u$uid', {
      'drafts': [
        {'id': 'row', 'date': ymd(DateTime.now()), 'time': '11:00', 'txt': 'Черновик с устройства'},
      ],
    });
    await LifeStore.saveEntry(uid, 'row', {
      'date': '2026-02-30',
      'time': '11:00',
      'hidden': true,
      'txt': 'Запись',
    });
    await openDiary(t);
    expect(find.text('Черновик с устройства'), findsNothing);
    await tap(t, find.text('Скрытые записи'));
    expect(find.text('Черновик с устройства'), findsOneWidget);
  });

  test('Повторная выдача номера поездки сохраняет соседние ключи и новую редакцию билета', () async {
    const temp = -2000001001;
    final wallet = TripWallet(uid, temp);
    await wallet.save(const WalletItem('a', 'Местный билет'));
    await TripWallet(uid, -20000010010).save(const WalletItem('a', 'Другой билет'));
    await LocalStore.writeMap('organizer::u$uid', {
      'stop-$temp/2026-08-01T10:00/a': 'Причал',
      'stopDetails-$temp/a': {'offset': 180},
      'packing--20000010010': 3,
    });
    await TripAliases.record(uid, '/trips', '$temp:stub', trip.id);
    await wallet.save(const WalletItem('a', 'Новый билет'));
    await TripAliases.record(uid, '/trips', '$temp:stub', trip.id);
    expect(TripWallet(uid, 14).items().single.title, 'Новый билет');
    expect(TripWallet(uid, -20000010010).items().single.title, 'Другой билет');
    expect(TripAliases.resolve(uid, '/trips/$temp/expenses'), '/trips/14/expenses');
    expect(TripAliases.trip(uid + 1, temp), temp);
    final snapshot = ProgressStore(uid).snapshot();
    expect(snapshot['organizer']['stopDetails-14/a']['offset'], 180);
    expect(snapshot['organizer']['packing--20000010010'], 3);
    expect(jsonEncode(snapshot), isNot(contains('билет')));
  });
}
