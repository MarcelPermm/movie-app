import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/core/api_client.dart';
import 'package:movie_app/core/local_store.dart';
import 'package:movie_app/core/organizer.dart';
import 'package:movie_app/core/session.dart';
import 'package:movie_app/data/trip_repository.dart';
import 'package:movie_app/models/trip.dart';
import 'package:movie_app/screens/trip_detail_screen.dart';
import 'package:movie_app/theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RouteApi extends ApiClient {
  _RouteApi() : super(Session());

  @override
  Future<dynamic> get(String path, {Map<String, String>? query}) async {
    if (path == '/trips') {
      return [const Trip(id: 61, name: 'Зимний маршрут', startDate: '2020-01-01', endDate: '2020-02-01').toJson()];
    }
    return [const TripExpense(id: 5, tripId: 61, date: '2020-01-18', category: 'Кафе', amount: 270).toJson()];
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStore.init();
  });
  setUp(() async {
    await LocalStore.clear();
    LocalStore.bind(810);
    await Organizer.update({
      'stop-61/2020-01-18T11:20/train': 'Поезд',
      'stopDetails-61/train': {'offset': 300},
      'stop-61/2020-01-18T10:35/bus': 'Автобус',
      'stopDetails-61/bus': {'offset': 180},
    });
  });
  tearDown(() {
    LocalStore.bind(null);
    AppTheme.notifier.value = AppThemeId.classic;
  });

  Finder key(String name) => find.byKey(ValueKey(name));

  Future<void> show(WidgetTester t, Size size, {double scale = 1}) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = size;
    addTearDown(t.view.reset);
    final api = _RouteApi();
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
          home: const TripDetailScreen(tripId: 61, initialDay: '2020-01-18'),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  testWidgets('Переход из календаря к середине маршрута и реальный интервал при смене часового пояса', (t) async {
    await show(t, const Size(1440, 900));
    expect(key('trip-day-2020-01-18').hitTestable(), findsOneWidget);
    expect(find.text('1 ч 15 мин'), findsOneWidget);
    expect(t.getCenter(key('event-train')).dy, lessThan(t.getCenter(key('event-bus')).dy));
    expect(t.getCenter(key('trip-detail-art')).dx, lessThan(t.getCenter(key('trip-day-strip')).dx));
    await t.tap(key('trip-next-day'));
    await t.pumpAndSettle();
    expect(find.text('19 января'), findsOneWidget);
    expect(key('event-train'), findsNothing);
    await t.tap(key('trip-prev-day'));
    await t.pumpAndSettle();
    expect(key('event-train'), findsOneWidget);
    await t.tap(find.byTooltip('Скрыть суммы'));
    await t.pumpAndSettle();
    expect(find.bySemanticsLabel(RegExp('₽')), findsNothing);
    expect(find.textContaining('₽'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('Две страницы при 1920 и шрифте 200%, переход между разделами сохраняет день', (t) async {
    await show(t, const Size(1920, 1080), scale: 2);
    expect(t.getCenter(key('trip-detail-art')).dx, lessThan(t.getCenter(key('trip-day-strip')).dx));
    await t.tap(key('trip-tab-1'));
    await t.pumpAndSettle();
    expect(find.text('Операции за 18 января'), findsOneWidget);
    await t.tap(key('trip-next-day'));
    await t.pumpAndSettle();
    await t.tap(key('trip-tab-0'));
    await t.pumpAndSettle();
    expect(find.text('19 января'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  for (final theme in AppTheme.specs.keys) {
    testWidgets('Крупные подписи и закреплённые разделы на экране 320 × 568 · ${theme.name}', (t) async {
      AppTheme.notifier.value = theme;
      await show(t, const Size(320, 568), scale: 2);
      await expectLater(t, meetsGuideline(androidTapTargetGuideline));
      await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
      final scroller = find.descendant(of: key('trip-detail-scroll'), matching: find.byType(Scrollable)).first;
      await t.scrollUntilVisible(key('event-bus'), 140, scrollable: scroller);
      await t.pumpAndSettle();
      expect(key('trip-tab-1').hitTestable(), findsOneWidget);
      expect(key('trip-wallet').hitTestable(), findsOneWidget);
      await t.tap(key('trip-tab-1'));
      await t.pumpAndSettle();
      expect(find.text('Вся поездка'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
