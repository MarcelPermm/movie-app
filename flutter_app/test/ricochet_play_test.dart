import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/games/ricochet_physics.dart';
import 'package:movie_app/games/ricochet_game.dart';
import 'package:movie_app/theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const preview = bool.fromEnvironment('PREVIEW_RICOCHET');
  const marker = ValueKey('ricochet-stage');
  setUpAll(() async {
    if (!preview) return;
    for (final f in {
      'Jost': 'Jost',
      'Manrope': 'Manrope',
      'Plex Sans': 'IBMPlexSans',
      'Prata': 'Prata',
      'MaterialIcons': 'MaterialIcons',
    }.entries) {
      final loader = FontLoader(f.key);
      for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
        final file = File(
          f.key == 'MaterialIcons'
              ? 'build/unit_test_assets/fonts/MaterialIcons-Regular.otf'
              : 'assets/fonts/${f.value}-$weight.ttf',
        );
        if (file.existsSync()) loader.addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
        if (f.key == 'MaterialIcons') break;
      }
      await loader.load();
    }
  });

  Future<void> snap(WidgetTester t, String name) async {
    if (!preview) return;
    await t.pump();
    final box = t.renderObject<RenderRepaintBoundary>(find.byKey(marker));
    await t.runAsync(() async {
      final image = await box.toImage();
      final raw = await image.toByteData(format: ui.ImageByteFormat.png);
      File('build/ricochet-$name.png').writeAsBytesSync(raw!.buffer.asUint8List());
      image.dispose();
    });
  }

  test('Все трассы проходимы на три звезды, физика одинакова при разных частотах кадров', () {
    const routes = <List<(int, int)>>[
      [(-90, 975)],
      [(-39, 825)],
      [(-56, 700)],
      [(-160, 800), (-90, 850)],
      [(-85, 875), (-28, 900), (-11, 750)],
      [(-90, 650)],
      [(35, 800), (-16, 675)],
      [(165, 725), (-147, 875), (-138, 975)],
      [(-90, 750)],
      [(-177, 525), (-104, 1050)],
      [(-126, 1000)],
      [(13, 1000), (129, 925)],
    ];
    expect(routes.length, Circuit.all.length);
    for (int i = 0; i < routes.length; i++) {
      final level = Circuit.all[i];
      double? duration;
      for (final hz in [30, 60, 144, 8]) {
        final game = Ricochet(level);
        for (final (angle, power) in routes[i]) {
          final v = Offset.fromDirection(angle * math.pi / 180, power.toDouble());
          final start = game.pos;
          expect(game.predict(v), isNotEmpty);
          expect(game.pos, start);
          expect(game.shoot(v), true);
          expect(game.shoot(v), false);
          while (game.moving) {
            game.step(1 / hz);
          }
        }
        expect(game.won, true, reason: level.name);
        expect(level.stars(game.hits), 3);
        expect(level.stars(game.hits + level.par), lessThan(3));
        duration ??= game.time;
        expect(game.time, duration);
        if (level.gates.isNotEmpty) expect(game.jumps, greaterThan(0));
        if (i == 1) expect(game.rebounds, greaterThan(0));
      }
    }
  });

  test('Удар о борт, потеря скорости и остановка', () {
    final game = Ricochet(Circuit.all.first);
    expect(game.shoot(Offset.zero), false);
    expect(game.shoot(const Offset(double.nan, 250)), false);
    game.shoot(const Offset(-850, 0));
    game.step(.25);
    expect(game.velocity.dx, inInclusiveRange(0, 850));
    expect(game.pos.dx, greaterThanOrEqualTo(Ricochet.radius));
    game.step(6);
    expect(game.moving, false);
    expect(game.won, false);
    expect(game.hits, 1);
  });

  for (final size in const [Size(360, 640), Size(1280, 760), Size(640, 360)]) {
    testWidgets('Рикошет на $size, отмена, победа, выбор уровня и перезапуск', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = size;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildAppTheme(),
          home: const RepaintBoundary(key: marker, child: RicochetScreen()),
        ),
      );
      await t.pumpAndSettle();
      final area = t.getRect(find.byKey(const ValueKey('ricochet-table')));
      final p = area.center;
      final kind = size.width > 800 ? ui.PointerDeviceKind.mouse : ui.PointerDeviceKind.touch;
      final drag = await t.startGesture(p, kind: kind);
      await drag.moveBy(const Offset(0, 146));
      await t.pump();
      expect(find.textContaining('Сила 100%'), findsOneWidget);
      if (size.width == 360) await snap(t, 'aim');
      await drag.cancel();
      await t.pumpAndSettle();
      expect(find.textContaining('Ударов  0'), findsOneWidget);
      final shot = await t.startGesture(p, kind: kind);
      await shot.moveBy(const Offset(0, 146));
      await shot.up();
      await t.pumpAndSettle(const Duration(milliseconds: 30));
      expect(find.text('Личный рекорд!'), findsOneWidget);
      await t.tap(find.text('Следующий уровень'));
      await t.pumpAndSettle();
      await t.tap(find.text('2. От борта'));
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Орбита'));
      await t.pumpAndSettle();
      await t.tap(find.text('Орбита'));
      await t.pumpAndSettle();
      expect(find.text('12. Орбита'), findsOneWidget);
      if (size.width == 360) await snap(t, 'orbit');
      await t.dragFrom(p, const Offset(-60, 80));
      await t.pump();
      await t.tap(find.byTooltip('Заново'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 190));
      expect(find.text('Начать заново?'), findsOneWidget);
      await t.tap(find.text('Начать заново'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 230));
      await t.pumpAndSettle();
      expect(find.textContaining('Ударов  0'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
