import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/core/local_store.dart';
import 'package:movie_app/games/daily_game.dart';
import 'package:movie_app/games/daily_logic.dart';
import 'package:movie_app/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStore.init();
  });
  setUp(() async => LocalStore.clear());
  test('Проверка повторов учитывает точные буквы раньше других', () {
    const x = MatchKind.exact, a = MatchKind.absent, o = MatchKind.other;
    expect(checkWord('КАССА', 'ААССА'), [a, x, x, x, x]);
    expect(checkWord('АЛЛЕЯ', 'ЯЛЛАА'), [o, x, x, o, a]);
    expect(checkWord('СЁМГА', 'СЕМГА'), [x, a, x, x, x]);
    expect(dailyKeys.join().split('').toSet().length, 33);
    expect(dailyWords.keys.every((word) => word.length == 5 && DailyRound.valid(word)), isTrue);
    expect(
      List.generate(dailyWords.length, (i) => DailyRound.today(i, null).answer).toSet().length,
      dailyWords.length,
    );
  });
  test('Шесть ходов, запрет дублей и перенос на следующий день', () {
    final round = DailyRound.today(78, null);
    for (final word in ['АБВГД', 'АБВГЕ', 'АБВГЁ', 'АБВГЖ', 'АБВГЗ', 'АБВГИ']) {
      round.input = word;
      expect(round.submit(), isTrue);
      round.input = word;
      expect(round.submit(), isFalse);
      round.reveal();
    }
    final saved = round.export(78);
    final restored = DailyRound.today(78, saved);
    expect(restored.hint, isNotNull);
    expect(restored.done, isTrue);
    expect(DailyRound.today(79, saved).attempts, isEmpty);
    final win = DailyRound('ЧАЙКА')..input = 'ЧАЙКА';
    expect(win.submit(), isTrue);
    expect(win.won, isTrue);
  });
  Future<void> open(WidgetTester t, Size size) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = size;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(theme: buildAppTheme(), home: const DailyScreen()));
    await t.pumpAndSettle();
  }

  testWidgets('Ё и Й с клавиатуры, возврат из тренировки и сохранение', (t) async {
    await open(t, const Size(390, 780));
    await t.sendKeyEvent(LogicalKeyboardKey.backquote);
    await t.sendKeyEvent(LogicalKeyboardKey.keyQ);
    await t.sendKeyEvent(LogicalKeyboardKey.keyA, character: 'я');
    await t.tap(find.text('Б'));
    await t.tap(find.text('А'));
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pumpAndSettle();
    expect(LocalStore.readMap('games::word-day')?['moves'], ['ЁЙЯБА']);
    await t.tap(find.text('Тренировка'));
    await t.pumpAndSettle();
    await t.tap(find.text('П'));
    await t.pump();
    await t.tap(find.descendant(of: find.byType(SegmentedButton<bool>), matching: find.text('Слово дня')));
    await t.pumpAndSettle();
    expect(find.textContaining('Попытка 2'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await open(t, const Size(800, 640));
    expect(find.textContaining('Попытка 2'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
  for (final size in [const Size(320, 540), const Size(650, 320), const Size(1440, 860)]) {
    testWidgets('Размер $size и экранная клавиатура', (t) async {
      await open(t, size);
      final word = DailyRound.today(dailyId(DateTime.now()), null).answer;
      for (final ch in word.split('')) {
        await t.tap(find.text(ch).last);
        await t.pump();
      }
      await t.tap(find.text('Проверить'));
      await t.pumpAndSettle();
      expect(find.textContaining('Угадано'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });
  }
}
