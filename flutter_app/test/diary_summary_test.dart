import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/core/life_store.dart';
import 'package:movie_app/core/local_store.dart';
import 'package:movie_app/diary/diary_screen.dart';
import 'package:movie_app/models/json.dart';
import 'package:movie_app/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const profile = 9701;
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStore.init();
  });
  setUp(() async {
    await LocalStore.clear();
    LocalStore.bind(profile);
  });
  tearDown(() {
    LocalStore.bind(null);
    AppTheme.notifier.value = AppThemeId.classic;
  });
  final today = DateUtils.dateOnly(DateTime.now());
  String date(int delta) => ymd(DateUtils.addDaysToDate(today, delta));
  Finder day(int delta) => find.byKey(ValueKey('summary-${date(delta)}'));
  Future<void> record(int delta, String time, int mood, {bool hidden = false}) =>
      LifeStore.saveEntry(profile, '$delta-$time', {
        'date': date(delta),
        'time': time,
        'txt': hidden ? 'СЕКРЕТ' : 'Заметка $delta-$time',
        'm': mood,
        'hidden': hidden,
        'tags': [if (hidden) 6 else 2],
      });

  Future<void> show(WidgetTester t, {double width = 390, double scale = 1}) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = Size(width, 844);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: MediaQuery(
            data: MediaQueryData(
              size: t.view.physicalSize,
              textScaler: TextScaler.linear(scale),
              disableAnimations: true,
            ),
            child: const DiaryScreen(),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  void expectSummary(int days, int records, int moods) {
    expect(find.text('Дней с записями · $days из 7'), findsOneWidget);
    expect(find.text('Всего записей · $records'), findsOneWidget);
    expect(find.text('Отметок настроения · $moods'), findsOneWidget);
  }

  testWidgets('Пустая неделя и одна заметка без настроения', (t) async {
    await record(-7, '12:40', 4);
    await record(-1, '14:20', 0, hidden: true);
    await show(t);
    expectSummary(0, 0, 0);
    expect(find.text('Поездка'), findsNothing);
    await record(-6, '09:00', -1);
    await t.pumpAndSettle();
    expectSummary(1, 1, 0);
    await t.ensureVisible(day(-1));
    await t.pumpAndSettle();
    expect(t.getSemantics(day(-1)).label, contains('нет записей'));
    expect(find.bySemanticsLabel(RegExp('СЕКРЕТ')), findsNothing);
  });

  for (final theme in AppTheme.specs.keys) {
    for (final width in [320.0, 390.0, 768.0, 1024.0, 1440.0]) {
      testWidgets('Даты недели, смена настроений и фокус · ${theme.name} · $width', (t) async {
        AppTheme.notifier.value = theme;
        await record(-2, '08:00', 0);
        await record(-2, '18:00', 3);
        await record(-2, '21:00', 4, hidden: true);
        await record(0, '10:00', 2);
        await show(t, width: width, scale: width == 320 || width == 1024 ? 2 : 1);
        expectSummary(2, 3, 3);
        for (var i = -6; i <= 0; i++) {
          final size = t.getSize(day(i));
          expect(size.width, greaterThanOrEqualTo(48));
          expect(size.height, greaterThanOrEqualTo(48));
        }
        await t.ensureVisible(day(-2));
        await t.pumpAndSettle();
        final label = t.getSemantics(day(-2)).label;
        expect(label, contains('записей 2, отметок настроения 2, Тяжело, Хорошо'));
        expect(label, isNot(contains('Отлично')));
        final labelFinder = find.descendant(of: day(-2), matching: find.byType(Text)).first;
        Focus.of(t.element(labelFinder)).requestFocus();
        await t.pumpAndSettle();
        await t.sendKeyEvent(LogicalKeyboardKey.enter);
        await t.pumpAndSettle();
        expect(find.text('Заметка -2-08:00'), findsOneWidget);
        expect(find.text('СЕКРЕТ'), findsNothing);
        expectSummary(1, 2, 2);
        expect(t.takeException(), isNull);
      });
    }
  }
}
