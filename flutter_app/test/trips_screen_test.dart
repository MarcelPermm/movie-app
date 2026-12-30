import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/core/api_client.dart';
import 'package:movie_app/core/local_store.dart';
import 'package:movie_app/core/session.dart';
import 'package:movie_app/data/trip_repository.dart';
import 'package:movie_app/models/json.dart';
import 'package:movie_app/models/trip.dart';
import 'package:movie_app/screens/trip_detail_screen.dart';
import 'package:movie_app/screens/trips_screen.dart';
import 'package:movie_app/theme.dart';
import 'package:movie_app/widgets/trip_postcard.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class TripApi extends ApiClient {
  final bool empty;
  TripApi(super.session, {this.empty = false});

  @override
  Future<dynamic> get(String path, {Map<String, String>? query}) async {
    if (empty) return [];
    final now = DateTime.now();
    String date(int days) => ymd(DateTime(now.year, now.month, now.day + days));
    if (path == '/trips') {
      return [
        Trip(
          id: 4,
          name: 'Карелия',
          emoji: '🚗',
          startDate: date(-21),
          endDate: date(-18),
          actualTotal: 31400,
          plannedTotal: 36000,
        ),
        Trip(
          id: 5,
          name: 'Санкт-Петербург',
          emoji: '🚂',
          startDate: date(55),
          endDate: date(59),
          actualTotal: 7900,
          plannedTotal: 32000,
        ),
        Trip(id: 1, name: 'Большой Кавказ', eventType: 'group', startDate: date(12), endDate: date(20)),
        Trip(
          id: 2,
          parentId: 1,
          name: 'Тбилиси',
          startDate: date(12),
          endDate: date(16),
          actualTotal: 18200,
          plannedTotal: 57000,
        ),
        Trip(
          id: 3,
          parentId: 1,
          name: 'Батуми',
          startDate: date(17),
          endDate: date(20),
          actualTotal: 14600,
          plannedTotal: 43000,
        ),
        const Trip(id: 6, name: 'Алтай', emoji: '🏔️'),
      ].map((t) => t.toJson()).toList();
    }
    if (path == '/trips/2/expenses') {
      return [
        TripExpense(
          id: 1,
          tripId: 2,
          date: date(12),
          amount: 18200,
          category: 'Дорога',
          note: 'Билеты на самолёт',
        ).toJson(),
        TripExpense(
          id: 2,
          tripId: 2,
          date: date(13),
          plannedAmount: 6000,
          category: 'Экскурсии',
        ).toJson(),
      ];
    }
    if (path == '/trips/3/expenses') {
      return [
        TripExpense(
          id: 3,
          tripId: 3,
          date: date(17),
          amount: 14600,
          category: 'Жильё',
          note: 'Бронь отеля',
        ).toJson(),
      ];
    }
    return [];
  }
}

Widget tripApp(TripRepository repo, {double scale = 1}) => ChangeNotifierProvider.value(
  value: repo,
  child: MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: buildAppTheme(),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
      child: Stack(fit: StackFit.expand, children: [const AppBackdrop(), child!]),
    ),
    home: const Scaffold(body: TripsScreen()),
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStore.init();
  });

  Future<void> render(WidgetTester tester, double width, {bool empty = false, double scale = 1}) async {
    await LocalStore.clear();
    final api = TripApi(Session(), empty: empty);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 860);
    addTearDown(tester.view.reset);
    final repo = TripRepository(api: api, session: api.session);
    await tester.pumpWidget(tripApp(repo, scale: scale));
    await tester.pumpAndSettle();
  }

  test('Календарные дни включают последний день, в датах виден переход года', () {
    const trip = Trip(id: 1, name: 'Отпуск', startDate: '2026-12-31', endDate: '2027-01-02');
    final current = TripSchedule(trip, DateTime(2027, 1, 2, 23, 59));
    expect(current.phase, TripPhase.active);
    expect(current.dates, '31 дек 2026 — 2 янв 2027  ·  3 дня');
    expect(TripSchedule(trip, DateTime(2027, 1, 3)).phase, TripPhase.past);
    expect(TripSchedule(trip, DateTime(2026, 12, 30)).status, 'Завтра');
  });

  for (final width in [320.0, 390.0, 1180.0]) {
    testWidgets('Сводка, маршрут, траты и города при ширине $width', (tester) async {
      await render(tester, width, scale: width == 320 ? 1.2 : 1);
      expect(tester.takeException(), isNull);
      expect(find.text('Тбилиси'), findsOneWidget);
      expect(find.text('Батуми'), findsOneWidget);
      expect(find.text('Осталось 67 200 ₽'), findsOneWidget);
      await tester.tap(find.text('Большой Кавказ'));
      await tester.pumpAndSettle();
      expect(find.byType(TripDetailScreen), findsOneWidget);
      expect(find.text('Запланировано ещё 6 000 ₽'), findsOneWidget);
      final detailList = find.descendant(
        of: find.byKey(const ValueKey('trip-detail-scroll')),
        matching: find.byType(Scrollable),
      ).first;
      // The day strip has its own scrollable. Scroll the active detail pane.
      await tester.scrollUntilVisible(find.text('По категориям'), 200, scrollable: detailList);
      expect(find.text('По категориям'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
        find.text('Билеты на самолёт'),
        220,
        scrollable: detailList,
      );
      await Scrollable.ensureVisible(
        tester.element(find.byTooltip('Изменить город').first),
        alignment: 0.35,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Тбилиси').last);
      await tester.pumpAndSettle();
      expect(find.textContaining('2 траты'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Фильтры не теряют поездки без дат и не дублируют главную', (tester) async {
    await render(tester, 390);
    for (final (filter, name) in [
      ('Прошли', 'Карелия'),
      ('Без дат', 'Алтай'),
      ('Впереди', 'Большой Кавказ'),
    ]) {
      await tester.tap(find.text(filter));
      await tester.pumpAndSettle();
      expect(find.text(name), findsOneWidget);
      expect(find.text('Тбилиси'), filter == 'Впереди' ? findsOneWidget : findsNothing);
      expect(tester.takeException(), isNull);
    }
    await tester.tap(find.byTooltip('Действия с поездкой').first);
    await tester.pumpAndSettle();
    expect(find.text('Добавить поездку как город'), findsOneWidget);
    expect(find.text('Изменить'), findsOneWidget);
    expect(find.text('Удалить'), findsOneWidget);
  });

  testWidgets('Пустое состояние открывает форму на узком экране', (tester) async {
    await render(tester, 320, empty: true);
    await tester.tap(find.text('Создать поездку'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final theme in AppThemeId.values) {
    testWidgets('Маршрут и форма траты в теме ${theme.name}', (tester) async {
      final previous = AppTheme.notifier.value;
      addTearDown(() => AppTheme.notifier.value = previous);
      AppTheme.notifier.value = theme;
      await render(tester, 390);
      await tester.tap(find.text('Большой Кавказ'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Добавить трату'));
      await tester.pumpAndSettle();
      expect(find.text('Трата в поездке'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
