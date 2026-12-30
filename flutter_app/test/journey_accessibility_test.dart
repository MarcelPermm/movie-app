import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/core/api_client.dart';
import 'package:movie_app/core/life_store.dart';
import 'package:movie_app/core/local_store.dart';
import 'package:movie_app/core/organizer.dart';
import 'package:movie_app/core/session.dart';
import 'package:movie_app/data/trip_repository.dart';
import 'package:movie_app/diary/diary_screen.dart';
import 'package:movie_app/models/json.dart';
import 'package:movie_app/models/trip.dart';
import 'package:movie_app/screens/trips_screen.dart';
import 'package:movie_app/theme.dart';
import 'package:movie_app/widgets/trip_postcard.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

String _day(int delta) => ymd(DateUtils.addDaysToDate(DateTime.now(), delta));

class _TravelApi extends ApiClient {
  _TravelApi(super.session);

  @override
  Future<dynamic> get(String path, {Map<String, String>? query}) async {
    if (path == '/trips') {
      return [
        Trip(id: 11, name: 'Казань', startDate: _day(-1), endDate: _day(2), plannedTotal: 18000).toJson(),
        Trip(id: 12, name: 'Выборг', startDate: _day(3), endDate: _day(5)).toJson(),
        Trip(id: 13, name: 'Карелия', startDate: _day(-10), endDate: _day(-7)).toJson(),
      ];
    }
    if (path == '/trips/11/expenses') {
      return [TripExpense(id: 64, tripId: 11, date: _day(0), amount: 6300, category: 'Билет').toJson()];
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
  setUp(() async {
    await LocalStore.clear();
    LocalStore.bind(9702);
  });
  tearDown(() {
    LocalStore.bind(null);
    AppTheme.notifier.value = AppThemeId.classic;
  });

  Future<void> open(WidgetTester t, double width, Widget home, {TripRepository? repo}) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = Size(width, 844);
    addTearDown(t.view.reset);
    final app = MaterialApp(
      theme: buildAppTheme(),
      builder: (c, child) => MediaQuery(
        data: MediaQuery.of(
          c,
        ).copyWith(disableAnimations: true, textScaler: TextScaler.linear(width == 320 ? 1.45 : 1)),
        child: child!,
      ),
      home: Scaffold(body: home),
    );
    await t.pumpWidget(repo == null ? app : ChangeNotifierProvider.value(value: repo, child: app));
    await t.pumpAndSettle();
  }

  Future<void> checkTargets(WidgetTester t) async {
    await expectLater(t, meetsGuideline(androidTapTargetGuideline));
    await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
  }

  Future<void> click(WidgetTester t, Finder finder) async {
    await t.ensureVisible(finder);
    await t.pumpAndSettle();
    await t.tap(finder);
    await t.pumpAndSettle();
  }

  for (final theme in AppTheme.specs.keys) {
    for (final width in [320.0, 390.0]) {
      testWidgets('Размер и подписи, маска, клавиатура в поездке · ${theme.name} · $width', (t) async {
        AppTheme.notifier.value = theme;
        final api = _TravelApi(Session());
        addTearDown(api.dispose);
        final repo = TripRepository(api: api, session: api.session);
        addTearDown(repo.dispose);
        await Organizer.set('stop-11/${_day(0)}T23:59/boat', 'Катер');
        await open(t, width, const TripsScreen(), repo: repo);
        expect(find.textContaining('23:59 · Катер'), findsOneWidget);
        await checkTargets(t);
        await click(t, find.byTooltip('Скрыть суммы'));
        expect(find.byType(TripBudget), findsNothing);
        expect(find.byType(LinearProgressIndicator), findsNothing);
        expect(find.bySemanticsLabel(RegExp('₽')), findsNothing);
        await click(t, find.byTooltip('Действия с поездкой').first);
        await click(t, find.text('Изменить'));
        expect(find.textContaining('Бюджет скрыт'), findsOneWidget);
        expect(find.text('18000'), findsNothing);
        await t.sendKeyEvent(LogicalKeyboardKey.escape);
        await t.pumpAndSettle();
        await click(t, find.text('Казань'));
        expect(find.byTooltip('Показать суммы'), findsOneWidget);
        await checkTargets(t);
        await click(t, find.byKey(const ValueKey('day-ledger')));
        expect(find.bySemanticsLabel(RegExp('₽')), findsNothing);
        expect(find.byType(LinearProgressIndicator), findsNothing);
        final button = find.byKey(const ValueKey('trip-add-expense'));
        final focus = Focus.of(t.element(find.descendant(of: button, matching: find.byType(Text)).first));
        focus.requestFocus();
        await t.pumpAndSettle();
        expect(focus.hasPrimaryFocus, isTrue);
        await t.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await t.sendKeyEvent(LogicalKeyboardKey.tab);
        await t.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await t.pumpAndSettle();
        expect(focus.hasPrimaryFocus, isFalse);
        await t.sendKeyEvent(LogicalKeyboardKey.tab);
        await t.pumpAndSettle();
        expect(focus.hasPrimaryFocus, isTrue);
        await t.sendKeyEvent(LogicalKeyboardKey.enter);
        await t.pumpAndSettle();
        expect(find.text('Трата в поездке'), findsOneWidget);
        expect(t.testTextInput.isVisible, isTrue);
        await t.sendKeyEvent(LogicalKeyboardKey.escape);
        await t.pumpAndSettle();
        expect(find.text('Трата в поездке'), findsNothing);
        await t.pumpWidget(const SizedBox.shrink());
        await t.pumpAndSettle();
      });

      testWidgets('Подписи, отключение движения и стрелки стакана · ${theme.name} · $width', (t) async {
        AppTheme.notifier.value = theme;
        await open(t, width, const DiaryScreen());
        await checkTargets(t);
        await click(t, find.text('Сила чувств'));
        await click(t, find.text('Тревога'));
        final glass = find.byKey(const ValueKey('diary-glass'));
        await t.ensureVisible(glass);
        await t.pumpAndSettle();
        final slider = find.bySemanticsLabel('Тревога · сила чувства');
        expect(t.getSemantics(slider).value, 'Не выбрано');
        final size = t.getSize(glass);
        await t.tapAt(t.getTopLeft(glass) + Offset(size.width / 2, size.height * .335));
        await t.pump();
        expect(t.getSemantics(slider).value, '7 из 10');
        await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await t.pump();
        expect(t.getSemantics(slider).value, '6 из 10');
        expect(
          t
              .widget<TweenAnimationBuilder<double>>(
                find.descendant(of: glass, matching: find.byType(TweenAnimationBuilder<double>)),
              )
              .duration,
          Duration.zero,
        );
        await click(t, find.byTooltip('Сильнее'));
        await click(t, find.text('Сохранить'));
        final saved = LifeStore.diary.values.single;
        expect(saved['levels'], {'1': 7});
        expect(saved['energy'], -1);
        expect(saved['m'], -1);
      });
    }
  }
}
