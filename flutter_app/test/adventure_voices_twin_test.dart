import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/adventures/adventure.dart';
import 'package:movie_app/adventures/story_store.dart';
import 'package:movie_app/adventures/twin.dart';
import 'package:movie_app/adventures/twin_game.dart';
import 'package:movie_app/core/local_store.dart';
import 'package:movie_app/core/organizer.dart';
import 'package:movie_app/theme.dart';

import 'adventure_voices_harness.dart';

void main() {
  prepareAdventure();
  final start = DateTime(2026, 5, 21, 20);
  final during = start.add(const Duration(minutes: 14, seconds: 59));
  final deadline = start.add(const Duration(minutes: 15));
  TwinGame trained() {
    final game = TwinGame()..memories = [Plan.movie, Plan.movie, Plan.movie];
    for (final choice in [Plan.lesson, Plan.lesson, Plan.book]) {
      game
        ..begin(start)
        ..finish(choice, start);
    }
    return game;
  }

  test('Двойник выбирает самое частое, при равенстве — более недавнее', () {
    final game = TwinGame()..memories = [Plan.book, Plan.lesson, Plan.lesson];
    expect(game.nextGuess().twin, Plan.lesson);
    expect(game.nextGuess().repeat, Plan.book);
    game
      ..begin(start)
      ..finish(Plan.book, start);
    expect(game.nextGuess().twin, Plan.book);
    expect(game.nextGuess().tie, isTrue);
    expect(game.duels, isEmpty);
  });

  test('Причины и оба прогноза зафиксированы до выбора. Счёт, лимит в день, отмена', () {
    for (final choice in [Plan.lesson, Plan.book, Plan.game]) {
      final game = trained()..begin(start);
      final round = game.active!;
      expect(round.guess.twin, Plan.lesson);
      expect(round.guess.repeat, Plan.book);
      expect(round.guess.fromMemory, 0);
      game.begin(during, demo: true);
      expect(game.active, same(round));
      final back = TwinGame.restore(game.snapshot(), during);
      expect(back.active!.guess.reason, round.guess.reason);
      back
        ..finish(choice, during)
        ..finish(Plan.other, during);
      expect(back.duels, hasLength(1));
      expect(back.twinScore, choice == Plan.lesson ? 1 : 0);
      expect(back.repeatScore, choice == Plan.book ? 1 : 0);
      expect(back.differences, 1);
      expect(back.canDuel(during), isFalse);
      expect(back.canDuel(start.add(const Duration(days: 1))), isTrue);
      back.undo();
      expect(back.canDuel(during), isTrue);
      expect(back.observations, [Plan.book, Plan.lesson, Plan.lesson]);
    }
  });

  test('Последняя секунда, конец окна, возврат после дедлайна, сдвиг часов', () {
    final game = TwinGame()..begin(start);
    game.finish(Plan.book, during);
    expect(game.observations, [Plan.book]);
    game
      ..begin(start)
      ..finish(Plan.lesson, deadline);
    expect(game.expired, isTrue);
    expect(game.observations, [Plan.book]);
    game.begin(start);
    expect(TwinGame.restore(game.snapshot(), deadline).active, isNull);
    game
      ..checkTime(during)
      ..finish(Plan.book, start);
    expect(game.expired, isTrue);
    expect(game.observations, [Plan.book]);
  });

  test('Открытая попытка, пропуск и совпадение не дают очко, объём журнала ограничен', () {
    final game = trained();
    game
      ..begin(start)
      ..reveal(start)
      ..finish(Plan.lesson, start)
      ..begin(start)
      ..finish(null, start);
    expect(game.duels, isEmpty);
    expect(game.observations, hasLength(3));
    game
      ..begin(start)
      ..finish(Plan.lesson, start);
    for (int i = 1; i < 25; i++) {
      final day = start.add(Duration(days: i));
      game
        ..begin(day)
        ..finish(Plan.lesson, day);
    }
    expect(game.history, hasLength(14));
    expect(game.observations, hasLength(7));
    expect(game.duels, hasLength(7));
    expect(game.differences, 0);
    expect(game.twinScore, 0);
    expect(game.repeatScore, 0);
  });

  for (final wide in [false, true]) {
    testWidgets('Тренировка и дуэль без сохранения, ${wide ? 1440 : 320}px', (t) async {
      await openAdventure(
        t,
        TwinScreen(clock: () => start),
        wide: wide,
        theme: wide ? AppThemeId.glass : AppThemeId.bento,
      );
      await preview(t, 'twin-$wide');
      await press(t, 'Сыграть без истории');
      await press(t, 'Проверить сейчас');
      await press(t, 'Кино');
      expect(find.textContaining('Оставим это пробой'), findsOneWidget);
      for (final label in ['Урок', 'Урок', 'Книга', 'Урок']) {
        await press(t, find.text('Начать дуэль').evaluate().isEmpty ? 'Начать попытку' : 'Начать дуэль');
        await preview(t, 'seal-$wide');
        await press(t, 'Сначала я сделаю выбор');
        await press(t, label);
      }
      expect(find.text('Очко двойнику!'), findsOneWidget);
      expect(find.text('1 – 0'), findsOneWidget);
      await preview(t, 'duel-$wide');
      await press(t, 'Журнал · 5');
      await press(t, 'Это не моё действие');
      expect(find.text('0 – 0'), findsOneWidget);
      expect(StoryStore.read(Adventure.twin), isEmpty);
      await t.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('Память по согласию, возврат, перескок профиля, очистка только двойника', (t) async {
    final home = TwinScreen(clock: () => start);
    await openAdventure(t, home, theme: AppThemeId.paper);
    await press(t, 'Настроить двойника');
    for (final option in ['Книга', 'Урок', 'Урок']) {
      final chip = find.widgetWithText(ActionChip, option);
      await t.ensureVisible(chip);
      await t.pumpAndSettle();
      await t.tap(chip);
      await t.pumpAndSettle();
    }
    await press(t, 'Запомнить мои попытки на этом устройстве');
    await press(t, 'Начать попытку');
    await t.pumpWidget(const SizedBox.shrink());
    expect(Organizer.data, isEmpty);
    expect(StoryStore.read(Adventure.twin)['active']['twin'], 'lesson');
    LocalStore.bind(56);
    expect(StoryStore.read(Adventure.twin), isEmpty);
    LocalStore.bind(55);
    await openAdventure(t, home, theme: AppThemeId.classic);
    await press(t, 'Показать догадку сейчас');
    await press(t, 'Проверить сейчас');
    await press(t, 'Урок');
    await press(t, 'Забыть мои данные');
    await press(t, 'Отмена');
    expect(StoryStore.read(Adventure.twin)['history'], hasLength(1));
    await press(t, 'Забыть мои данные');
    await press(t, 'Забыть');
    expect(StoryStore.read(Adventure.twin), isEmpty);
    expect(find.text('Сыграть без истории'), findsOneWidget);
  });

  testWidgets('При истечении времени экран выбора закрывается без записи результата', (t) async {
    var clock = start;
    await openAdventure(t, TwinScreen(clock: () => clock));
    await press(t, 'Сыграть без истории');
    await press(t, 'Проверить сейчас');
    clock = deadline;
    await t.pump(const Duration(seconds: 2));
    expect(find.text('Без зачёта'), findsOneWidget);
    await press(t, 'Новая проба');
    await press(t, 'Прекратить проверку');
    expect(find.text('Без зачёта'), findsOneWidget);
  });
}
