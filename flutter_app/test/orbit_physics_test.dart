import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/games/orbit_logic.dart';

void main() {
  test('Оба игрока могут пройти каждый сектор несколькими способами', () {
    for (var i = 0; i < orbitSectors.length; i++) {
      final game = OrbitMatch(sectorIndex: i);
      expect(game.simulate().result, isNot(OrbitResult.hit), reason: game.sector.title);
      final second = OrbitMatch(sectorIndex: i, turn: 1);
      var hits = 0;
      final powers = <int>{};
      for (int p = 20; p <= 100; p += 8) {
        for (int a = -60; a <= 60; a += 2) {
          game.aim(a.toDouble(), p.toDouble());
          final shot = game.simulate();
          if (shot.result != OrbitResult.hit) continue;
          powers.add(p);
          hits++;
          second.aim(a.toDouble(), p.toDouble());
          expect(second.simulate().result, OrbitResult.hit);
        }
      }
      expect(hits, greaterThan(4), reason: game.sector.title);
      expect(powers.length, greaterThan(1), reason: game.sector.title);
    }
  });

  test('Планета отклоняет снаряд, предпросмотр совпадает с полётом', () {
    final g = OrbitMatch();
    final preview = g.simulate(limit: g.previewLength);
    g.fire();
    final shot = g.flight!;
    expect(shot.path.take(preview.path.length), orderedEquals(preview.path));
    final start = shot.path.first;
    final tangent = (shot.path.last - start).direction;
    expect(tangent, greaterThan(g.bearing + .01));
    expect(shot.at(1), shot.path.last);
    g.aim(0, 100);
    g.fire();
    expect(g.flight, same(shot));
    expect(g.angle, 24);
  });

  test('Столкновение и уход за границу передают ход, прицел каждого сохранён', () {
    final g = OrbitMatch();
    g.point(g.origin + const Offset(300, 0));
    g.fire();
    expect(g.flight!.result, OrbitResult.planet);
    g.finish();
    expect(g.turn, 1);
    g.aim(70, 100);
    g.fire();
    expect(g.flight!.result, OrbitResult.lost);
    g.finish();
    expect(g.turn, 0);
    expect(g.angle, 0);
    expect(g.previewLength, greaterThan(375));
    expect(g.scores, [0, 0]);
  });

  test('Три попадания завершают дуэль, повторный зачёт исключён', () {
    final g = OrbitMatch();
    for (int round = 0; round < 3; round++) {
      for (int a = -60; a <= 60; a++) {
        g.aim(a.toDouble(), 68);
        if (g.simulate().result == OrbitResult.hit) break;
      }
      g.fire();
      expect(g.flight!.result, OrbitResult.hit, reason: g.sector.title);
      g.finish();
      g.finish();
      if (round == 2) break;
      expect(g.turn, 1);
      g.aim(78, 100);
      g.fire();
      g.finish();
    }
    expect(g.winner, 0);
    g.fire();
    expect(g.flight, isNull);
    expect(g.scores, [3, 0]);
  });
}
