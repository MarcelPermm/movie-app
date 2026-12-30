import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/core/local_store.dart';
import 'package:movie_app/core/organizer.dart';
import 'package:movie_app/core/progress_sync.dart';
import 'package:movie_app/core/trip_aliases.dart';
import 'package:movie_app/models/trip.dart';
import 'package:movie_app/screens/trip_tools.dart';
import 'package:movie_app/theme.dart';
import 'package:movie_app/widgets/travel_story.dart';
import 'package:movie_app/widgets/trip_cover.dart' show coverType;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStore.init();
    await LocalStore.clear();
    LocalStore.bind(41);
    await Organizer.update({
      'diaryV6': {
        'id': {'hidden': true, 'txt': 'Личное письмо'},
      },
    });
    await LocalStore.writeMap('tripMemories::u41', {'7/2026-01-02': 'Фраза в открытке'});
    await LocalStore.writeMap('tripWallet::u41', {
      '7/ticket': {'note': 'Код брони'},
    });
  });
  const trip = Trip(id: 7, name: 'Карелия', startDate: '2026-01-02', endDate: '2026-01-03', plannedTotal: 9000);
  const items = [
    TripExpense(tripId: 7, id: 1, date: '2025-12-31', amount: 5000),
    TripExpense(tripId: 7, id: 2, date: '2026-01-02', amount: 600),
    TripExpense(tripId: 7, id: 3, date: '2026-01-02', amount: 900),
    TripExpense(tripId: 7, id: 4, date: '2026-01-02', amount: -200),
    TripExpense(tripId: 7, id: 5, date: '2026-01-04', amount: 1200),
    TripExpense(tripId: 7, id: 6, date: '2026-01-03', amount: 0, plannedAmount: 398),
  ];
  final stops = [
    TripStop(7, 'a', DateTime.utc(2026, 1, 3, 2), 'Ночной поезд', offset: 180),
    TripStop(7, 'b', DateTime.utc(2026, 1, 2, 10), 'Вокзал', address: 'ул. Тестовая, 2'),
  ];
  test('Только даты с данными. Раздельные авансы, возвраты, последующие и план', () {
    final book = TripChapters(trip, stops, [...items, items.first]);
    expect(book.dates, ['2026-01-02', '2026-01-03']);
    expect(book.daily('2026-01-02'), 130000);
    expect(book.daily('2026-01-03'), 0);
    expect([book.net, book.spent, book.refunds, book.advance, book.later], [750000, 150000, -20000, 500000, 120000]);
    expect(TripChapters(trip, [], []).dates, isEmpty);
  });
  test('Индекс маршрутов обновляется при синхронизации, удалении и смене профиля', () async {
    await Organizer.update({
      'stop-7/a': 'Прогулка',
      'privacy': true,
      'stopDetails-7/boat': {'address': 'Причал'},
    });
    await Organizer.set('cover-7', 7);
    expect(coverType(7), isNull);
    await Organizer.set('cover-7', 'alps');
    expect(coverType(7), 'alps');
    final index = Organizer.travel;
    expect(identical(index, Organizer.travel), isTrue);
    expect(index, isNot(contains('diaryV6')));
    expect(index['stop-7/a'], 'Прогулка');
    expect(() => index['stopDetails-7/boat']['address'] = 'Изменить', throwsUnsupportedError);
    await LocalStore.writeMap('organizer::u41', {'stop-7/a': 'Новый план'}, installing: true);
    expect(Organizer.travel['stop-7/a'], 'Новый план');
    LocalStore.bind(43);
    expect(Organizer.travel, isEmpty);
    LocalStore.bind(41);
    expect(Organizer.travel['stop-7/a'], 'Новый план');
    await LocalStore.remove('organizer::u41');
    expect(Organizer.travel, isEmpty);
  });
  test('Забывает только вложения удалённой поездки и её городов', () async {
    await LocalStore.writeMap('tripWallet::u41', {'7/code': 'old', '8/hotel': 'child', '70/abc': 'stay'});
    await LocalStore.writeMap('tripWallet::u42', {'7/else': 'another'});
    await LocalStore.writeMap('localPostcard-7::u41', {'image': 'old'});
    await TripAliases.forgetAttachments(41, {7, 8});
    expect(LocalStore.readMap('tripWallet::u41'), {'70/abc': 'stay'});
    expect(LocalStore.readMap('tripWallet::u42'), {'7/else': 'another'});
    expect(LocalStore.readMap('tripMemories::u41'), isEmpty);
    expect(LocalStore.readMap('localPostcard-7::u41'), isNull);
  });

  testWidgets('Офлайн без списка платежей не показывает фиктивный ноль', (t) async {
    await t.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: TravelStoryButton(trip: trip, expenses: [], stops: [], hidden: false, complete: false),
        ),
      ),
    );
    await t.tap(find.text('История поездки'));
    await t.pumpAndSettle();
    await t.tap(find.text('Итоги поездки'));
    await t.pumpAndSettle();
    expect(find.textContaining('полного списка'), findsOneWidget);
    expect(find.text('Остаток'), findsNothing);
    expect(find.textContaining('платежей пока нет'), findsNothing);
  });
  test('Местные вложения по устойчивому номеру поездки исключены из прогресса', () async {
    const temp = -1842903355263;
    for (final name in ['tripWallet', 'tripMemories']) {
      await LocalStore.writeMap('$name::u41', {'$temp/a': 'Билет номера 42', '42/old': 'Личная заметка'});
    }
    await LocalStore.writeMap('localPostcard-$temp::u41', {'image': 'Снимок'});
    await Organizer.set('cover-$temp', 'alps');
    await TripAliases.record(41, '/trips', '$temp:ref', 8);
    final snapshot = ProgressStore(41).snapshot().toString();
    expect(snapshot, contains('cover-8'));
    expect(snapshot, isNot(contains('Билет номера 42')));
    expect(snapshot, isNot(contains('Снимок')));
    await LocalStore.clearSession();
    expect(LocalStore.readMap('localPostcard-8::u41')?['image'], 'Снимок');
    for (final name in ['tripWallet', 'tripMemories']) {
      expect(LocalStore.readMap('$name::u41'), {'8/a': 'Билет номера 42', '42/old': 'Личная заметка'});
    }
  });
  Future<void> open(WidgetTester t, int width, AppThemeId theme, {bool hide = false}) async {
    AppTheme.notifier.value = theme;
    addTearDown(() => AppTheme.notifier.value = AppThemeId.classic);
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = Size(width.toDouble(), width == 320 ? 568 : 900);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(disableAnimations: width == 320, textScaler: TextScaler.linear(width == 320 ? 2 : 1)),
          child: child!,
        ),
        home: Scaffold(
          body: Center(
            child: TravelStoryButton(trip: trip, stops: stops, expenses: items, hidden: hide),
          ),
        ),
      ),
    );
    await t.tap(find.text('История поездки'));
    await t.pumpAndSettle();
  }

  void private() {
    for (final txt in ['Код брони', 'Фраза в открытке', 'Личное письмо']) {
      expect(find.textContaining(txt), findsNothing);
    }
  }

  for (final w in [320, 390, 430, 768, 1024, 1440, 1920]) {
    for (final spec in AppTheme.specs.keys) {
      testWidgets('Главы и итог · $w · ${spec.name}', (t) async {
        await open(t, w, spec);
        private();
        for (int i = 0; i < 3; i++) {
          await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
          await t.pumpAndSettle();
          private();
          if (i == 0) expect(find.text('ул. Тестовая, 2'), findsOneWidget);
          if (i == 1) expect(find.text('Ночной поезд'), findsOneWidget);
        }
        expect(find.textContaining('7 500'), findsOneWidget);
        expect(t.takeException(), isNull);
        await t.tap(find.byTooltip('Все главы'));
        await t.pumpAndSettle();
        await t.tap(find.text('Обложка').last);
        await t.pumpAndSettle();
        expect(find.text('По дням'), findsOneWidget);
      });
    }
  }
  testWidgets('Пролистывание, скрытые суммы и смена профиля', (t) async {
    await open(t, 390, AppThemeId.classic, hide: true);
    for (int i = 0; i < 3; i++) {
      await t.fling(find.byType(PageView), const Offset(-340, 0), 900);
      await t.pumpAndSettle();
      expect(find.textContaining('₽'), findsNothing);
      private();
    }
    expect(find.text('ИТОГИ ПОЕЗДКИ'), findsOneWidget);
    LocalStore.bind(62);
    await t.pumpAndSettle();
    expect(find.text('Профиль изменился'), findsOneWidget);
  });
}
