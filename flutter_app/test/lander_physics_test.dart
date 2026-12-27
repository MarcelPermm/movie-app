import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/games/lander_logic.dart';

void main() {
  test('Все площадки достижимы обычной тягой с запасом топлива', () {
    for (int i = 0; i < landingSites.length; i++) {
      final ship = Lander(i);
      for (int j = 0; j < 350 && ship.flying; j++) {
        final dx = ship.site.center - ship.x;
        final speed = math.min(87.0, math.sqrt(dx.abs() * 120));
        final side = dx.abs() > 4 && dx.sign * ship.vx < speed ? dx.sign.toInt() : 0;
        ship.update(.05, thrust: ship.vy > math.min(80, 26 + (Lander.deck - ship.y) * .55), side: side);
      }
      expect(ship.status, LandingStatus.landed, reason: '$i x=${ship.x}, v=${ship.vy}, fuel=${ship.fuel}');
      expect(ship.fuel, greaterThan(0));
    }
  });
  test('Шаги одинаковы при разных частотах экрана', () {
    Lander play(int hz) {
      final ship = Lander();
      for (int i = 0; i < hz * 2; i++) {
        ship.update(1 / hz, side: i < hz ? 1 : 0, thrust: i < hz / 4);
      }
      return ship;
    }

    final a = play(24), b = play(120);
    expect([a.x, a.y, a.fuel], [b.x, b.y, b.fuel]);
  });
  test('Опасная скорость, край площадки и пустые баки', () {
    Lander near() => Lander()
      ..x = 460
      ..y = 589.9
      ..vy = 25;
    expect(
      (near()
            ..vx = 55
            ..update(.1))
          .status,
      LandingStatus.tooFast,
    );
    expect(
      (near()
            ..vy = 85
            ..update(.1))
          .status,
      LandingStatus.tooFast,
    );
    expect(
      (near()
            ..x = 355
            ..update(.1))
          .status,
      LandingStatus.rocks,
    );
    expect((near()..update(.1)).status, LandingStatus.landed);
    final dry = Lander()
      ..fuel = 0
      ..update(1, thrust: true, side: 1);
    expect(dry.vy, greaterThan(0));
    expect(dry.vx, 0);
    expect(dry.burning, false);
  });
}
