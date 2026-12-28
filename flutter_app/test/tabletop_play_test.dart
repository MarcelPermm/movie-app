import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/games/board_games.dart';
import 'package:movie_app/games/battleship_game.dart';
import 'package:movie_app/games/solo_games.dart';
import 'package:movie_app/games/logic.dart';
import 'package:movie_app/games/logic_solo.dart';

void main() {
  test('Противник замечает победный ход и угрозу, оставляя поле неизменным', () {
    final a = TicTacToe();
    for (final pos in [0, 4, 1]) {
      a.play(pos);
    }
    final original = [...a.cells];
    expect(a.botMove(), 2);
    expect(a.cells, original);
    final b = ConnectFour();
    for (final col in [1, 3, 1, 3, 1]) {
      b.drop(col);
    }
    expect(b.botMove(), 1);
    expect(b.moves, 5);
    b.drop(0);
    expect(b.botMove(), 1);
    expect(b.moves, 6);
  });
  test('Два поворота между тиками не теряются', () {
    final s = Snake(rng: Random(4));
    s.steer(Dir.up);
    s.steer(Dir.left);
    s.step();
    expect(s.dir, Dir.up);
    s.step();
    expect(s.dir, Dir.left);
    expect(s.dead, isFalse);
  });
  test('Траектории плиток сохраняют исходные значения и суммы', () {
    final rng = Random(77);
    final game = Game2048(rng);
    for (var n = 0; n < 240 && !game.isOver; n++) {
      final old = game.grid.expand((r) => r).toList();
      if (!game.move(Dir.values[rng.nextInt(4)])) continue;
      final used = <int>{};
      final totals = <int, int>{};
      for (final track in game.trails) {
        expect(used.add(track.from), isTrue);
        expect(old[track.from], track.value);
        totals[track.to] = (totals[track.to] ?? 0) + track.value;
      }
      expect(used.length, old.where((v) => v != 0).length);
      for (final e in totals.entries) {
        expect(game.grid[e.key ~/ 4][e.key % 4], e.value);
      }
    }
  });

  Future<void> open(WidgetTester t, Widget game, Size size) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: game));
    await t.pump(const Duration(milliseconds: 100));
  }

  testWidgets('Простой ход с клавиатуры и ответ бота', (t) async {
    await open(t, const TicTacToeScreen(vsBot: true), const Size(860, 690));
    await t.sendKeyEvent(LogicalKeyboardKey.digit1);
    await t.pump();
    expect(find.text('Бот думает…'), findsOneWidget);
    await t.pump(const Duration(milliseconds: 590));
    expect(find.text('Ваш ход · крестики'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
  testWidgets('Перезапуск во время падения фишки отменяет ход бота', (t) async {
    await open(t, const ConnectFourScreen(vsBot: true), const Size(960, 640));
    await t.sendKeyEvent(LogicalKeyboardKey.digit2);
    await t.pump();
    expect(find.text('Бот думает…'), findsOneWidget);
    await t.tap(find.byTooltip('Заново'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 190));
    expect(find.text('Начать заново?'), findsOneWidget);
    await t.tap(find.text('Начать заново'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 230));
    await t.pump(const Duration(milliseconds: 650));
    expect(find.textContaining('Ваш ход'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
  testWidgets('Морской бой меняет закрытое поле только после передачи', (t) async {
    await open(t, const BattleshipScreen(), const Size(920, 620));
    for (int i = 0; i < 2; i++) {
      await t.tap(find.text('Готово'));
      await t.pump();
      expect(find.text('Передай телефон'), findsOneWidget);
      await t.tap(find.text('Открыть поле'));
      await t.pump();
    }
    final home = find.byKey(const ValueKey('home-0'));
    final target = find.byKey(const ValueKey('target-0'));
    final rect = t.getRect(target);
    for (int i = 0; i < 100; i++) {
      await t.tapAt(rect.topLeft + Offset(i % 10 + 1.3, i ~/ 10 + 1.3) * rect.width / 11);
      await t.pump();
      if (find.textContaining('Мимо').evaluate().isNotEmpty) break;
    }
    expect(home, findsOneWidget);
    expect(find.byKey(const ValueKey('home-1')), findsNothing);
    await t.pump(const Duration(milliseconds: 960));
    expect(find.text('Передай телефон'), findsOneWidget);
    expect(home, findsNothing);
    await t.pumpWidget(const SizedBox());
  });
  testWidgets('Змейка останавливается и возобновляет движение по пробелу', (t) async {
    await open(t, const SnakeScreen(), const Size(680, 360));
    await t.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await t.pump();
    for (var i = 0; i < 3; i++) {
      await t.pump(const Duration(milliseconds: 180));
    }
    await t.sendKeyEvent(LogicalKeyboardKey.space);
    await t.pump(const Duration(seconds: 4));
    expect(find.text('Продолжить'), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.space);
    await t.pump();
    expect(find.text('Пауза'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
  testWidgets('Сапёр запускает часы после перезапуска и принимает флажок с клавиатуры', (t) async {
    await open(t, const MinesweeperScreen(), const Size(360, 650));
    await t.sendKeyEvent(LogicalKeyboardKey.keyF);
    await t.pump();
    expect(find.text('9'), findsOneWidget);
    await t.tap(find.byTooltip('Заново'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 190));
    expect(find.text('Начать заново?'), findsOneWidget);
    await t.tap(find.text('Начать заново'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 230));
    await t.pump();
    await t.tap(find.byType(GridView));
    await t.pump(const Duration(seconds: 1));
    expect(find.text('0:01'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
  testWidgets('Судоку позволяет вводить и отменять заметки с клавиатуры', (t) async {
    await open(t, const SudokuScreen(), const Size(320, 590));
    final rect = t.getRect(find.byType(GridView));
    final undo = find.byWidgetPredicate((w) => w is IconButton && w.tooltip == 'Отменить ход · Z');
    await t.sendKeyEvent(LogicalKeyboardKey.keyN);
    for (int i = 0; i < 81; i++) {
      await t.tapAt(rect.topLeft + Offset(i % 9 + .5, i ~/ 9 + .5) * rect.width / 9);
      await t.sendKeyEvent(LogicalKeyboardKey.digit9);
      await t.pump();
      if (t.widget<IconButton>(undo).onPressed != null) break;
    }
    expect(t.widget<IconButton>(undo).onPressed, isNotNull);
    await t.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await t.pump();
    expect(t.widget<IconButton>(undo).onPressed, isNull);
    await t.pumpWidget(const SizedBox());
  });
  testWidgets('Плитки принимают последовательные ходы во время движения', (t) async {
    await open(t, const Game2048Screen(), const Size(320, 540));
    for (final key in [LogicalKeyboardKey.keyA, LogicalKeyboardKey.arrowRight, LogicalKeyboardKey.keyW]) {
      await t.sendKeyEvent(key);
      await t.pump();
      await t.pump(const Duration(milliseconds: 80));
    }
    await t.pump(const Duration(milliseconds: 210));
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });
  for (final item in <Widget>[
    const MinesweeperScreen(),
    const SudokuScreen(),
    const SnakeScreen(),
    const Game2048Screen(),
    const BattleshipScreen(),
    const TicTacToeScreen(),
    const ConnectFourScreen(),
    const DotsAndBoxesScreen(players: 4),
  ]) {
    testWidgets('${item.runtimeType} в альбомном режиме', (t) async {
      await open(t, item, const Size(680, 360));
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    });
  }
}
