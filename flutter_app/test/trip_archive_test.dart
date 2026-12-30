import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/core/api_client.dart';
import 'package:movie_app/core/local_store.dart';
import 'package:movie_app/core/organizer.dart';
import 'package:movie_app/core/session.dart';
import 'package:movie_app/data/trip_repository.dart';
import 'package:movie_app/models/trip.dart';
import 'package:movie_app/screens/trip_detail_screen.dart';
import 'package:movie_app/screens/trips_screen.dart';
import 'package:movie_app/theme.dart';
import 'package:movie_app/widgets/trip_postcard.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Api extends ApiClient {
  _Api() : super(Session());
  @override
  Future<dynamic> get(String path, {Map<String, String>? query}) async {
    if (path == '/trips') {
      return [
        const Trip(
          id: 11,
          name: 'Зимняя поездка',
          emoji: '🚂',
          startDate: '2024-12-30',
          endDate: '2025-01-02',
          plannedTotal: 9800,
        ).toJson(),
        const Trip(
          id: 21,
          name: 'Выставка',
          eventType: 'event',
          startDate: '2024-12-31',
          endDate: '2024-12-31',
        ).toJson(),
      ];
    }
    return [];
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStore.init();
  });
  Future<void> show(WidgetTester t, double width, {double scale = 1}) async {
    await LocalStore.clear();
    LocalStore.bind(957);
    await Organizer.update({'stop-11/2025-01-02T14:30/example': 'Вокзал'});
    final api = _Api(), repo = TripRepository(api: api, session: api.session);
    addTearDown(api.dispose);
    addTearDown(repo.dispose);
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = Size(width, width < 360 ? 640 : 930);
    addTearDown(t.view.reset);
    await repo.load();
    await t.pumpWidget(
      ChangeNotifierProvider.value(
        value: repo,
        child: MaterialApp(
          theme: buildAppTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale), disableAnimations: true),
            child: child!,
          ),
          home: const Scaffold(body: TripsScreen()),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  Finder day(String d) => find.byKey(ValueKey('travel-day-$d'));
  for (final w in [320.0, 390.0, 1440.0]) {
    testWidgets('Поездка по календарю. Пересечение и соседний год $w', (t) async {
      await show(t, w, scale: w == 320 ? 1.6 : 1);
      expect(find.byType(TripSymbol), findsWidgets);
      if (w < 940) await tap(t, find.byTooltip('Календарь поездок'));
      await tap(t, day('2024-12-31'));
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(find.byType(TripDetailScreen), findsNothing);
      await tap(t, find.descendant(of: find.byType(BottomSheet), matching: find.text('Выставка')));
      expect(t.widget<TripDetailScreen>(find.byType(TripDetailScreen)).tripId, 21);
      await t.pageBack();
      await t.pumpAndSettle();
      await tap(t, find.byTooltip('Следующий месяц'));
      await tap(t, day('2025-01-02'));
      final result = t.widget<TripDetailScreen>(find.byType(TripDetailScreen));
      expect(result.tripId, 11);
      expect(result.initialDay, '2025-01-02');
      final event = find.byKey(const ValueKey('event-example'));
      if (event.evaluate().isEmpty) {
        final scroll = find
            .descendant(of: find.byKey(const ValueKey('trip-detail-scroll')), matching: find.byType(Scrollable))
            .first;
        await t.scrollUntilVisible(event, 180, scrollable: scroll);
      }
      expect(event, findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
  testWidgets('Фильтр по году открывает нужную половину поездки на Новый год', (t) async {
    await show(t, 1440);
    await tap(t, find.text('Прошли'));
    await tap(t, find.byTooltip('Выбрать год'));
    await tap(t, find.text('2025').last);
    expect(day('2025-01-02'), findsOneWidget);
    expect(day('2024-12-31'), findsNothing);
    await tap(t, find.byTooltip('Скрыть суммы'));
    expect(find.textContaining('₽'), findsNothing);
  });
  testWidgets('Ошибки формы не создают поездку с нулевым бюджетом', (t) async {
    await show(t, 390);
    await tap(t, find.byTooltip('Новая поездка'));
    await tap(t, find.text('Создать'));
    expect(find.text('Введи название поездки'), findsOneWidget);
    await t.enterText(find.byType(TextField).first, 'Карелия');
    await t.enterText(find.byType(TextField).last, '-123');
    await tap(t, find.text('Создать'));
    expect(find.textContaining('Бюджет в целых рублях'), findsOneWidget);
    expect(find.byType(AlertDialog), findsOneWidget);
    await tap(t, find.text('Отмена'));
    expect(find.text('Карелия'), findsNothing);
  });
}
