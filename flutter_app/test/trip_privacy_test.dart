import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/core/api_client.dart';
import 'package:movie_app/core/local_store.dart';
import 'package:movie_app/core/organizer.dart';
import 'package:movie_app/core/session.dart';
import 'package:movie_app/data/trip_repository.dart';
import 'package:movie_app/models/json.dart';
import 'package:movie_app/models/trip.dart';
import 'package:movie_app/screens/trip_detail_screen.dart';
import 'package:movie_app/theme.dart';
import 'package:movie_app/widgets/trip_memory.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

String _day(int d) => ymd(DateUtils.addDaysToDate(DateTime.now(), d));

class _TripStub extends ApiClient {
  _TripStub(super.session);
  @override
  Future<dynamic> get(String path, {Map<String, String>? query}) async {
    if (path == '/trips') {
      return [
        Trip(id: 70, name: 'Казань', startDate: _day(-2), endDate: _day(3), plannedTotal: 50000).toJson(),
      ];
    }
    if (path == '/trips/70/expenses') {
      return [
        for (var i = 1; i <= 28; i++)
          TripExpense(
            id: i,
            tripId: 70,
            date: _day(0),
            amount: i == 25 ? 1731 : 10,
            category: 'Оплата $i',
            day: i == 25 ? TripExpense.withStop('', 'boat') : '',
          ).toJson(),
      ];
    }
    return [];
  }

  @override
  Future<dynamic> post(
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
    bool queueOnFailure = true,
  }) async => {...?body, 'id': 901, 'trip_id': 70};
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStore.init();
  });
  setUp(() async {
    await LocalStore.clear();
    LocalStore.bind(7481);
    await LocalStore.writeMap('tripMemories::u7481', {
      '70/${_day(0)}': 'СВОЯ ОТКРЫТКА',
      '70/${_day(-1)}': 'ПРОШЛЫЙ ДЕНЬ',
      '701/${_day(0)}': 'ДРУГАЯ ПОЕЗДКА',
    });
    await Organizer.update({
      'stop-70/${_day(1)}T04:30/boat': 'Ночной катер',
      'stopDetails-70/boat': {'offset': 180, 'address': 'Тестовая пристань'},
      'diaryV6': {
        'secret': {'date': _day(0), 'time': '03:15', 'hidden': true, 'txt': 'ЛИЧНЫЙ ДНЕВНИК'},
      },
    });
  });
  tearDown(() => LocalStore.bind(null));

  Future<void> show(
    WidgetTester t, {
    bool memory = false,
    double scale = 1,
    double width = 320,
    double height = 568,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = Size(width, height);
    addTearDown(t.view.reset);
    final api = _TripStub(Session());
    addTearDown(api.dispose);
    final repo = TripRepository(api: api, session: api.session);
    addTearDown(repo.dispose);
    await repo.load();
    await t.pumpWidget(
      ChangeNotifierProvider.value(
        value: repo,
        child: MaterialApp(
          theme: buildAppTheme(),
          builder: (c, child) => MediaQuery(
            data: MediaQuery.of(c).copyWith(disableAnimations: true, textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: memory
              ? Scaffold(body: TripMemory(tripId: 70, day: _day(0)))
              : const TripDetailScreen(tripId: 70),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, Finder f) async {
    await t.tap(f);
    await t.pumpAndSettle();
  }

  final add = find.byKey(const ValueKey('trip-add-expense'));
  final value = find.byKey(const ValueKey('expense-value'));
  final hide = find.byTooltip('Скрыть суммы');

  testWidgets('Открытка и архив не читают дневник, другие поездки и профили', (t) async {
    await show(t, memory: true, scale: 1.5);
    expect(find.text('СВОЯ ОТКРЫТКА'), findsNothing);
    await tap(t, find.text('Открытка дня'));
    expect(find.text('СВОЯ ОТКРЫТКА'), findsOneWidget);
    await t.ensureVisible(find.text('Все открытки поездки'));
    await tap(t, find.text('Все открытки поездки'));
    expect(find.text('ПРОШЛЫЙ ДЕНЬ'), findsOneWidget);
    expect(find.text('ДРУГАЯ ПОЕЗДКА'), findsNothing);
    expect(find.text('ЛИЧНЫЙ ДНЕВНИК'), findsNothing);
    LocalStore.bind(7482);
    await t.pumpAndSettle();
    expect(find.text('ПРОШЛЫЙ ДЕНЬ'), findsNothing);
    expect(find.text('Открытка скрыта'), findsOneWidget);
    expect(find.text('Показать'), findsNothing);
  });

  testWidgets('Открытка при повреждённом локальном поле', (t) async {
    await LocalStore.writeMap('tripMemories::u7481', {'70/${_day(0)}': 5});
    await show(t, memory: true);
    await tap(t, find.text('Открытка дня'));
    expect(t.takeException(), isNull);
    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets('Короткий экран, 200% · форма траты открывается за одно касание', (t) async {
    await show(t, scale: 2);
    expect(find.text('СВОЯ ОТКРЫТКА'), findsNothing);
    expect(find.text('ЛИЧНЫЙ ДНЕВНИК'), findsNothing);
    await tap(t, add);
    expect(value, findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('Скрытие сумм после сохранения убирает прежнее сообщение', (t) async {
    await show(t);
    await tap(t, add);
    await t.enterText(value, '84739');
    await tap(t, find.byKey(const ValueKey('trip-save')));
    expect(find.text('Записано'), findsOneWidget);
    await tap(t, hide);
    expect(find.textContaining('₽'), findsNothing);
  });

  testWidgets('Скрытие сумм не раскрывает сумму предыдущего черновика', (t) async {
    await show(t);
    await tap(t, add);
    await t.enterText(value, '84739');
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(value, findsNothing);
    await tap(t, hide);
    await tap(t, add);
    expect(find.text('84739'), findsNothing);
    await t.enterText(value, '490');
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await tap(t, find.byTooltip('Показать суммы'));
    await tap(t, add);
    expect(find.text('84739'), findsOneWidget);
  });

  testWidgets('Платёж → событие другого дня → назад сохраняет всю прокрутку', (t) async {
    await show(t, width: 390, height: 844);
    final ledger = find.byKey(const ValueKey('day-ledger'));
    await tap(t, ledger);
    final link = find.byKey(const ValueKey('payment-event-25'));
    final scroll = find.byKey(const ValueKey('trip-detail-scroll'));
    final list = find.descendant(of: scroll, matching: find.byType(Scrollable)).first;
    await t.scrollUntilVisible(link, 340, scrollable: list, maxScrolls: 40);
    await t.pumpAndSettle();
    final position = t.state<ScrollableState>(list).position.pixels;
    expect(position, greaterThan(300));
    await tap(t, link);
    expect(find.text('Тестовая пристань'), findsOneWidget);
    await tap(t, find.byTooltip('Закрыть'));
    expect(t.state<ScrollableState>(list).position.pixels, closeTo(position, .1));
    expect(link.hitTestable(), findsOneWidget);
    await tap(t, hide);
    expect(find.textContaining('₽'), findsNothing);
    expect(find.bySemanticsLabel(RegExp('₽')), findsNothing);
  });

  testWidgets('Открытка · сохранение остаётся локальным, сворачивание скрывает текст', (t) async {
    await show(t, memory: true, width: 390, height: 840);
    await tap(t, find.text('Открытка дня'));
    await t.enterText(find.byType(TextField), 'ПРОВЕРКА БЕЗ СЕТИ');
    await tap(t, find.text('Сохранить открытку'));
    expect(find.text('ПРОВЕРКА БЕЗ СЕТИ'), findsNothing);
    expect(Organizer.data.toString(), isNot(contains('ПРОВЕРКА БЕЗ СЕТИ')));
    expect(LocalStore.readMap('tripMemories::u7481')?['70/${_day(0)}'], 'ПРОВЕРКА БЕЗ СЕТИ');
    await tap(t, find.text('Открытка дня'));
    expect(find.text('ПРОВЕРКА БЕЗ СЕТИ'), findsOneWidget);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await t.pumpAndSettle();
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
    expect(find.text('ПРОВЕРКА БЕЗ СЕТИ'), findsNothing);
    await tap(t, find.text('Показать'));
    expect(find.text('ПРОВЕРКА БЕЗ СЕТИ'), findsOneWidget);
  });
}
