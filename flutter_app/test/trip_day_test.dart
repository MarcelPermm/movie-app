import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/core/api_client.dart';
import 'package:movie_app/core/local_ledger.dart';
import 'package:movie_app/core/local_store.dart';
import 'package:movie_app/core/organizer.dart';
import 'package:movie_app/core/session.dart';
import 'package:movie_app/data/trip_repository.dart';
import 'package:movie_app/models/trip.dart';
import 'package:movie_app/screens/trip_detail_screen.dart';
import 'package:movie_app/screens/trip_tools.dart';
import 'package:movie_app/theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Api extends ApiClient {
  _Api(super.session, this.group);
  final bool group;
  final rows = <Map<String, dynamic>>[
    for (final (id, day, price) in [(1, 1, 5000), (2, 2, 600), (3, 2, 900), (4, 3, -200)])
      TripExpense(
        id: id,
        tripId: 77,
        date: '2020-01-0$day',
        amount: price,
        category: 'Заказ $id',
        day: id == 3 ? TripExpense.withStop('дорога', 'bus') : '',
      ).toJson(),
  ];
  @override
  Future<dynamic> get(String path, {Map<String, String>? query}) async => path == '/trips'
      ? [
          Trip(
            id: 77,
            eventType: group ? 'group' : 'trip',
            name: 'Тюмень',
            startDate: '2020-01-02',
            endDate: '2020-01-04',
            plannedTotal: 9050,
          ).toJson(),
        ]
      : rows;
  @override
  Future<dynamic> post(
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
    bool queueOnFailure = true,
  }) async {
    rows.add({...body!, 'id': rows.length + 1, 'trip_id': 77});
    return rows.last;
  }

  @override
  Future<dynamic> patch(
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
    bool queueOnFailure = true,
  }) async {
    final row = rows.firstWhere((e) => e['id'].toString() == path.split('/').last);
    row.addAll(body!);
    return row;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStore.init();
  });
  Finder key(String value) => find.byKey(ValueKey(value));
  Future<void> touch(WidgetTester t, Finder finder, {bool scroll = false}) async {
    if (scroll) await Scrollable.ensureVisible(t.element(finder), alignment: .3);
    await t.pumpAndSettle();
    await t.tap(finder);
    await t.pumpAndSettle();
  }

  Future<TripRepository> open(
    WidgetTester t, {
    double width = 390,
    double scale = 1,
    int many = 0,
    bool group = false,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = Size(width, width == 320 ? 568 : 844);
    addTearDown(t.view.reset);
    await LocalStore.clear();
    final session = Session(ledger: LocalLedger(read: (_) => null, write: (_, _) {}));
    await session.signIn({'id': 71, 'username': 'trip_fixture'});
    await Organizer.update({
      'stop-77/2020-01-03T00:10/bus': 'Ночной автобус',
      'stopDetails-77/bus': {'offset': 300, 'address': 'Автовокзал, перрон 7'},
      for (int i = 0; i < many; i++) 'stop-77/2020-01-02T10:30/p$i': 'Остановка $i',
    });
    final api = _Api(session, group);
    final repo = TripRepository(api: api, session: api.session);
    addTearDown(api.dispose);
    await repo.load();
    await t.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => repo,
        child: MaterialApp(
          theme: buildAppTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true, textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: const TripDetailScreen(tripId: 77),
        ),
      ),
    );
    await t.pumpAndSettle();
    return repo;
  }

  test('Передвижение ночью сохраняет местную дату и ID события', () {
    final arrival = TripStop(4, 'a', DateTime.utc(2030, 1, 2, 0, 10), 'Приезд', offset: 180);
    final departure = TripStop(4, 'b', DateTime.utc(2030, 1, 1, 23, 30), 'Выезд', offset: 240);
    final doc = {...arrival.changes(), ...departure.changes()};
    final stops = TripStop.read([4], data: doc);
    expect(stops.map((s) => s.title), ['Выезд', 'Приезд']);
    expect(TripStop.next(stops, DateTime.utc(2030, 1, 1, 20))?.day, '2030-01-02');
    expect(stops.last.instant, DateTime.utc(2030, 1, 1, 21, 10));
    final move = TripStop(4, 'a', DateTime.utc(2030, 1, 3), 'Приезд', offset: 300);
    doc.addAll(move.changes(replacing: stops.last));
    expect(TripStop.read([4], data: doc).where((s) => s.id == 'a').single.day, '2030-01-03');
  });

  testWidgets('Из расхода к событию и назад, сохраняются исходный день и позиция', (t) async {
    final repo = await open(t);
    expect(find.text('6 300 ₽'), findsOneWidget);
    await touch(t, key('day-ledger'));
    final link = key('payment-event-3');
    await Scrollable.ensureVisible(t.element(link), alignment: .45);
    await t.pumpAndSettle();
    final controller = t.widget<ListView>(key('trip-detail-scroll')).controller!;
    final at = controller.offset;
    expect(at, greaterThan(0));
    await touch(t, link);
    expect(find.text('Автовокзал, перрон 7'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(controller.offset, closeTo(at, .5));
    expect(find.text('Операции за 2 января'), findsOneWidget);
    expect(repo.expensesOf(77)[2].date, '2020-01-02');
  });

  testWidgets('Пустой день, событие без оплаты, ручная привязка и возврат', (t) async {
    final repo = await open(t);
    await touch(t, key('trip-day-2020-01-04'));
    expect(find.text('Событий пока нет'), findsOneWidget);
    await touch(t, find.text('Добавить событие'), scroll: true);
    await t.enterText(key('event-name'), 'Музей');
    await touch(t, key('trip-save'));
    expect(repo.expensesOf(77), hasLength(4));
    expect(TripStop.read([77]).last.day, '2020-01-04');
    await touch(t, key('trip-add-expense'));
    await t.enterText(key('expense-value'), '360');
    await touch(t, key('refund'), scroll: true);
    await touch(t, key('choose-event'), scroll: true);
    await touch(t, key('choose-event-bus'));
    await touch(t, key('trip-save'));
    final entry = repo.expensesOf(77).last;
    expect(entry.cents, -36000);
    expect(entry.stopId, 'bus');
    expect(entry.date, '2020-01-04');
    await repo.loadTree(77, forceRefresh: true);
    await t.pumpAndSettle();
    expect(repo.expensesOf(77), hasLength(5));
    expect(repo.expensesOf(77).last.date, '2020-01-04');
    expect(repo.expensesOf(77).last.stopId, 'bus');
  });

  testWidgets('Перенос оплаты не переносит событие и сохраняет исходную пометку', (t) async {
    final repo = await open(t);
    await touch(t, key('day-ledger'));
    await touch(t, find.descendant(of: key('trip-expense-3'), matching: find.text('Заказ 3')), scroll: true);
    await touch(t, key('payment-date'), scroll: true);
    await touch(t, find.descendant(of: find.byType(DatePickerDialog), matching: find.text('4')));
    await touch(t, find.text('OK'));
    await touch(t, key('trip-save'));
    await repo.loadTree(77, forceRefresh: true);
    await t.pumpAndSettle();
    final payment = repo.expensesOf(77).singleWhere((e) => e.id == 3);
    expect(payment.date, '2020-01-04');
    expect(payment.stopId, 'bus');
    expect(payment.dayLabel, 'дорога');
    expect(TripStop.read([77]).single.day, '2020-01-03');
    expect(repo.expensesOf(77).fold<int>(0, (sum, e) => sum + e.cents), 630000);
  });

  testWidgets('Скрытие убирает графики, подписи и сумму черновика. Отмена не удаляет скрытый черновик', (t) async {
    await open(t);
    await touch(t, key('trip-add-expense'));
    await t.enterText(key('expense-value'), '84739');
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await touch(t, find.byTooltip('Скрыть суммы'));
    await touch(t, key('day-ledger'));
    expect(find.textContaining('₽'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.bySemanticsLabel(RegExp('₽')), findsNothing);
    await touch(t, key('trip-add-expense'));
    expect(find.text('84739'), findsNothing);
    await touch(t, find.byTooltip('Отмена'));
    await touch(t, find.byTooltip('Показать суммы'));
    await touch(t, key('trip-add-expense'));
    expect(find.text('84739'), findsOneWidget);
  });

  testWidgets('320 × 568, шрифт 200%, клавиатура и запись без автоматической связи', (t) async {
    final repo = await open(t, width: 320, scale: 2);
    await touch(t, key('trip-add-expense'));
    t.view.viewInsets = const FakeViewPadding(bottom: 242);
    await t.pumpAndSettle();
    await t.enterText(key('expense-value'), '78');
    expect(t.getBottomRight(key('trip-save')).dy, lessThanOrEqualTo(568 - 242));
    await touch(t, key('trip-save'));
    t.view.resetViewInsets();
    await t.pumpAndSettle();
    expect(repo.expensesOf(77).last.stopId, isNull);
    expect(repo.expensesOf(77).last.cents, 7800);
    expect(t.takeException(), isNull);
  });

  testWidgets('Лента из 1200 событий строит только видимые строки', (t) async {
    await open(t, many: 1200, width: 1024);
    expect(find.textContaining('Остановка ').evaluate().length, lessThan(30));
    await t.drag(key('trip-detail-scroll'), const Offset(0, -3400));
    await t.pumpAndSettle();
    expect(find.textContaining('Остановка ').evaluate().length, inInclusiveRange(2, 35));
    expect(t.takeException(), isNull);
  });

  testWidgets('В группе без городов доступна прямая трата без создания города', (t) async {
    final repo = await open(t, group: true);
    await touch(t, key('trip-add-expense'));
    await t.enterText(key('expense-value'), '120');
    await touch(t, key('trip-save'));
    final trip = repo.tripById(77)!;
    expect(trip.isGroup, isTrue);
    expect(repo.citiesOf(77), isEmpty);
    expect(repo.expensesOfTree(trip), hasLength(5));
    expect(repo.actualCentsOf(trip), 642000);
  });
}
