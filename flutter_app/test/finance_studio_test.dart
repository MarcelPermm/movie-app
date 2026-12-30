import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/core/api_client.dart';
import 'package:movie_app/core/local_ledger.dart';
import 'package:movie_app/core/organizer.dart';
import 'package:movie_app/data/wishlist_repository.dart';
import 'package:movie_app/screens/wishlist_screen.dart';
import 'package:movie_app/core/local_store.dart';
import 'package:movie_app/core/session.dart';
import 'package:movie_app/data/budget_repository.dart';
import 'package:movie_app/data/trip_repository.dart';
import 'package:movie_app/screens/budget_screen.dart';
import 'package:movie_app/screens/trip_detail_screen.dart';
import 'package:movie_app/models/json.dart';
import 'package:movie_app/theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Api extends ApiClient {
  _Api(super.session);
  final writes = <String>[];
  @override
  Future<dynamic> send(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
    bool queueOnFailure = false,
  }) async {
    if (method != 'GET') writes.add(path);
    if (path == '/wishlist/56') {
      return [
        {'id': 44, 'title': 'Наушники', 'price': 12000},
      ];
    }
    final now = DateTime.now();
    String day(int n) => ymd(DateTime(now.year, now.month, n));
    if (path == '/budget/categories') {
      return [
        {'id': 1, 'name': 'Кафе', 'plan_monthly': 1000},
        {'id': 2, 'name': 'Продукты', 'plan_monthly': 2000},
      ];
    }
    if (path == '/budget/expenses') {
      return [
        for (final (i, name, sum) in [(1, 'Cafe', 111), (2, ' cafe ', 222), (3, 'Market', 730)])
          {'id': i, 'date': day(i), 'category_id': i == 3 ? 2 : 1, 'merchant': name, 'amount': sum},
      ];
    }
    if (path == '/trips') {
      return [
        {'id': 4, 'name': 'Выходные', 'start_date': '2027-01-02', 'end_date': '2027-01-04', 'planned_total': 6500},
      ];
    }
    if (path == '/trips/4/expenses') {
      return [
        for (final (i, kind, sum) in [
          (1, 'Аванс', 1100),
          (2, 'Музей', 400),
          (4, 'Отель', 4200),
          (5, 'Такси', 600),
        ])
          {'id': i, 'date': '2027-01-0$i', 'trip_id': 4, 'category': kind, 'amount': sum},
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
  Future<void> render(WidgetTester t, AppThemeId theme, double width, {bool trip = false}) async {
    await LocalStore.clear();
    final before = AppTheme.notifier.value;
    AppTheme.notifier.value = theme;
    addTearDown(() => AppTheme.notifier.value = before);
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = Size(width, 860);
    addTearDown(t.view.reset);
    final api = _Api(Session());
    addTearDown(api.dispose);
    final trips = TripRepository(api: api, session: api.session);
    if (trip) await trips.load();
    await t.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => trips),
          ChangeNotifierProvider(
            create: (_) => BudgetRepository(api: api, session: api.session),
          ),
        ],
        child: MaterialApp(
          theme: buildAppTheme(),
          builder: (context, widget) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(width < 360 ? 1.15 : 1)),
            child: widget!,
          ),
          home: trip ? const TripDetailScreen(tripId: 4) : const Scaffold(body: BudgetScreen()),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Finder menuItem(String name) =>
      find.ancestor(of: find.text(name), matching: find.byWidgetPredicate((w) => w is CheckedPopupMenuItem));

  Future<void> tap(WidgetTester t, Finder f) async {
    await Scrollable.ensureVisible(t.element(f.first), alignment: .4);
    await t.pumpAndSettle();
    await t.tap(f.first);
    await t.pumpAndSettle();
  }

  testWidgets('Исполнение желания и отмена сохраняют накопления и не добавляют расход', (t) async {
    await LocalStore.clear();
    final user = Session(
      ledger: LocalLedger(read: (_) => null, write: (_, _) {}),
    );
    await user.signIn({'id': 56});
    final api = _Api(user);
    addTearDown(api.dispose);
    await Organizer.set('wish-44', {'saved': 112233});
    await t.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => WishlistRepository(api: api, session: user),
        child: MaterialApp(
          theme: buildAppTheme(),
          home: const Scaffold(body: WishlistScreen()),
        ),
      ),
    );
    await t.pumpAndSettle();
    await tap(t, find.byTooltip('Отметить исполненным'));
    expect(Organizer.data['wish-44']['fulfilled'], true);
    await tap(t, find.byTooltip('Вернуть в желания'));
    expect(Organizer.data['wish-44']['fulfilled'], false);
    expect(Organizer.data['wish-44']['saved'], 112233);
    expect(api.writes, isEmpty);
    expect(t.takeException(), isNull);
  });

  for (final (id, width) in [(AppThemeId.classic, 390.0), (AppThemeId.bento, 320.0), (AppThemeId.paper, 1180.0)]) {
    testWidgets('Группировка без повторного учёта, сортировка и скрытие сумм $id', (t) async {
      await render(t, id, width);
      await tap(t, find.text('Сгруппировать'));
      await tap(t, menuItem('По заведениям'));
      expect(find.text('Операций · 2'), findsOneWidget);
      expect(find.text('333 ₽'), findsWidgets);
      await tap(t, find.byTooltip('Сортировка'));
      await tap(t, menuItem('По частоте'));
      expect(t.getTopLeft(find.text('Операций · 2')).dy, lessThan(t.getTopLeft(find.text('Операций · 1')).dy));
      await tap(t, find.text('Операций · 2'));
      expect(find.text('111 ₽'), findsOneWidget);
      expect(find.text('222 ₽'), findsOneWidget);
      await tap(t, find.byTooltip('Скрыть суммы'));
      expect(find.text('Суммы скрыты'), findsOneWidget);
      expect(find.text('333 ₽'), findsNothing);
      expect(t.takeException(), isNull);
    });
    testWidgets('В поездке отдельно аванс, пустой день и оплата после возвращения $id', (t) async {
      await render(t, id, width, trip: true);
      await tap(t, find.text(width > 800 ? 'По дням' : 'Расходы'));
      expect(find.text('4 600 ₽'), findsOneWidget);
      expect(find.text('1 100 ₽'), findsOneWidget);
      expect(find.text('600 ₽'), findsOneWidget);
      await tap(t, find.byKey(const ValueKey('trip-day-2027-01-03')));
      expect(find.text('В этот день расходов пока нет.'), findsOneWidget);
      await tap(t, find.text('Трата за 3 января'));
      expect(find.text('Трата в поездке'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
