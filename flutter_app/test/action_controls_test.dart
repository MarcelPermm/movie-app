import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/games/air_hockey.dart';
import 'package:movie_app/games/logic_action.dart';
import 'package:movie_app/games/racing_games.dart';

void main() {
  test('Шайба получает импульс при быстром пересечении траектории битой', () {
    final g = AirHockey();
    g.mallets[1] = const Offset(.2, 1.2);
    g.puck = const Offset(.39, 1.2);
    g.moveMallet(1, const Offset(.98, 1.2), .1);
    g.step(.1);
    expect(g.puckVel.dx, greaterThan(1));
    expect(g.puck.dx, greaterThan(g.mallets[1].dx));
    expect(g.puckVel.distance, lessThanOrEqualTo(AirHockey.maxSpeed));
  });

  test('Касание стойки отбивает шайбу вместо ложного гола', () {
    final g = AirHockey();
    g.puck = const Offset(.316, .105);
    g.puckVel = const Offset(0, -2.7);
    expect(g.step(.05), -1);
    expect(g.puckVel.dy, greaterThan(0));
    expect(g.puckVel.dx, greaterThan(0));
    expect(g.scores, [0, 0]);
  });

  test('Неподвижная бита не сохраняет импульс предыдущего замаха', () {
    final g = AirHockey();
    g.moveMallet(1, const Offset(.5, 1.1), .05);
    g.step(.05);
    g.puck = g.mallets[1] - const Offset(0, .114);
    g.puckVel = Offset.zero;
    g.step(.016);
    expect(g.puckVel, Offset.zero);
  });

  test('Бот сам разыгрывает шайбу и не выходит за свою половину', () {
    final bot = HockeyBot();
    final g = AirHockey();
    for (int i = 0; i < 240; i++) {
      final old = g.mallets.first;
      bot.move(g, 1 / 120);
      g.step(1 / 120);
      expect(g.mallets.first.dy, lessThan(g.length / 2));
      expect((g.mallets.first - old).distance, lessThanOrEqualTo(.011));
      if (g.puckVel.dy > .1) return;
    }
    fail('Бот не добрался до шайбы');
  });

  test('Устойчивость физики при разной частоте кадров', () {
    AirHockey simulate(int fps) {
      final g = AirHockey();
      g.puck = const Offset(.47, .83);
      g.puckVel = const Offset(2.3, -.011);
      for (int i = 0; i < fps; i++) {
        g.step(1 / fps);
      }
      return g;
    }

    final low = simulate(30), high = simulate(144);
    expect((low.puck - high.puck).distance, lessThan(.02));
    expect((low.puckVel - high.puckVel).distance, lessThan(.02));
  });

  test('Длинный матч с пересечениями и отскоками', () {
    final g = AirHockey(target: 10000);
    final rng = math.Random(39);
    for (int i = 0; i < 2500; i++) {
      final dt = 1 / (15 + rng.nextInt(120));
      for (int p = 0; p < 2; p++) {
        g.moveMallet(p, Offset(rng.nextDouble(), rng.nextDouble() * g.length), dt);
      }
      g.step(dt);
      expect(g.puck.dx, inInclusiveRange(AirHockey.puckR, 1 - AirHockey.puckR));
      expect(g.puck.dy, inInclusiveRange(-AirHockey.puckR, g.length + AirHockey.puckR));
      expect(g.puckVel.distance, lessThanOrEqualTo(AirHockey.maxSpeed + 1e-8));
    }
    expect(g.impacts, greaterThan(20));
  });

  for (final game in [
    const AirHockeyScreen(vsBot: true),
    const LightCyclesScreen(players: 4),
    const TapRaceScreen(players: 4),
  ]) {
    testWidgets('Клавиатура и пауза на ПК · ${game.runtimeType}', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(1280, 800);
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(home: game));
      await t.pump();
      await t.sendKeyEvent(LogicalKeyboardKey.space);
      await t.pump();
      await t.pump(const Duration(milliseconds: 2200));
      await t.sendKeyDownEvent(LogicalKeyboardKey.keyA);
      await t.pump(const Duration(milliseconds: 42));
      await t.sendKeyUpEvent(LogicalKeyboardKey.keyA);
      await t.pump(const Duration(milliseconds: 120));
      if (game is TapRaceScreen) expect(find.text('1'), findsOneWidget);
      await t.sendKeyEvent(LogicalKeyboardKey.space);
      await t.pump();
      expect(find.text('Продолжить'), findsOneWidget);
      await t.tap(find.text('Продолжить'));
      await t.pump();
      expect(find.text('Продолжить'), findsNothing);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    });
  }
}
