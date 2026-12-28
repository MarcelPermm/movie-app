import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/games/logic_sports.dart';
import 'package:movie_app/games/sports_games.dart';
import 'package:movie_app/theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const preview = bool.fromEnvironment('PREVIEW_SPORTS');
  const marker = ValueKey('sports-stage');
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

  test('Прямой жест не подкручивает шар при изменении скорости', () {
    final shot = BowlingShot.fromPath([const Offset(.4, 5), const Offset(.46, 3.2), const Offset(.5, 2)])!;
    expect(shot.spin, closeTo(0, 1e-9));
    expect(BowlingShot.fromPath([const Offset(.4, 5), const Offset(.5, 5)]), isNull);
  });
  test('Кегли при 30, 60 и 144 Гц и потерянных кадрах', () {
    BowlingLane roll(double dt) {
      final lane = BowlingLane()..launch(aimX: .45, velocity: const Offset(.09, -5), spin: -.08);
      while (!lane.step(dt)) {}
      return lane;
    }

    final first = roll(1 / 60);
    expect(first.standing, lessThan(8));
    for (final dt in [1 / 30, 1 / 144, 1 / 9]) {
      final lane = roll(dt);
      expect(lane.standing, first.standing);
      for (int i = 0; i < lane.pins.length; i++) {
        expect(lane.pins[i].pos, first.pins[i].pos);
      }
    }
    final gutter = BowlingLane()..launch(aimX: .05, velocity: const Offset(-1, -4), spin: .6);
    while (!gutter.step(.11)) {}
    expect(gutter.inGutter, true);
    expect(gutter.standing, 10);
    gutter.clearFallen();
    expect(gutter.inGutter, false);
  });
  test('Траектория учитывает песок, закругления и не влияет на положение мяча', () {
    final hole = GolfHole.all[1];
    final test = GolfBall(hole);
    const velocity = Offset(-.9, -2);
    final path = test.preview(velocity);
    expect(test.pos, hole.start);
    test.hit(velocity);
    for (final pos in path) {
      test.step(1 / 35);
      expect(test.pos, pos);
    }
    while (!test.step(1 / 60)) {}
    for (final hz in [9, 30, 144]) {
      final other = GolfBall(hole)..hit(velocity);
      while (!other.step(1 / hz)) {}
      expect(other.pos, test.pos);
    }
    final sand = GolfBall(GolfHole.all[3])..hit(const Offset(0, -1.5));
    while (!sand.step(1 / 30)) {}
    expect(sand.pos.dy, greaterThan(.4));
    final fast = GolfBall(GolfHole.all.first)..hit(const Offset(0, -2.4));
    fast.step(.7);
    expect(fast.sunk, false);
  });

  Future<void> render(WidgetTester t, Widget game) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(480, 800);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(),
        home: RepaintBoundary(key: marker, child: game),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> snap(WidgetTester t, String name) async {
    if (!preview) return;
    await t.pump();
    final box = t.renderObject<RenderRepaintBoundary>(find.byKey(marker));
    await t.runAsync(() async {
      final image = await box.toImage();
      final raw = await image.toByteData(format: ui.ImageByteFormat.png);
      File('build/sports-$name.png').writeAsBytesSync(raw!.buffer.asUint8List());
      image.dispose();
    });
  }

  testWidgets('Дартс, бросок мышью и передача хода', (t) async {
    await render(t, const DartsScreen(players: 1, mode: DartsMode.rounds));
    for (int i = 0; i < 3; i++) {
      final gesture = await t.startGesture(Offset(240 + i * 24, 385), kind: ui.PointerDeviceKind.mouse);
      await t.pump();
      await t.pump(const Duration(milliseconds: 450));
      if (i == 2) await snap(t, 'darts');
      await gesture.up();
      await t.pumpAndSettle();
    }
    expect(find.text('Следующий ход'), findsOneWidget);
    await t.tap(find.text('Следующий ход'));
    await t.pumpAndSettle();
    expect(find.text('Раунд 2 из 5'), findsOneWidget);
  });
  testWidgets('Боулинг, жест, отмена и удар', (t) async {
    await render(t, const BowlingScreen(players: 1));
    final gesture = await t.startGesture(const Offset(240, 717));
    await gesture.moveTo(const Offset(240, 390));
    await t.pump();
    await snap(t, 'bowling');
    await gesture.cancel();
    await t.pumpAndSettle();
    expect(find.textContaining('потяни вверх'), findsOneWidget);
    await t.dragFrom(const Offset(240, 717), const Offset(0, -360));
    await t.pump(const Duration(milliseconds: 20));
    expect(find.textContaining('Сбито'), findsOneWidget);
    await t.pumpAndSettle(const Duration(milliseconds: 30));
    await t.pump(const Duration(milliseconds: 1000));
    await t.pumpAndSettle();
    expect(find.textContaining('потяни вверх'), findsOneWidget);
  });
  testWidgets('Мини-гольф, касание без движения и полноценный замах', (t) async {
    await render(t, const MiniGolfScreen(players: 1));
    await t.tapAt(const Offset(110, 360));
    await t.pumpAndSettle();
    expect(find.textContaining('удар 1'), findsOneWidget);
    final gesture = await t.startGesture(const Offset(225, 380));
    await gesture.moveTo(const Offset(225, 461));
    await t.pump();
    await snap(t, 'golf');
    await gesture.up();
    await t.pumpAndSettle(const Duration(milliseconds: 30));
    expect(find.textContaining('С первого удара'), findsOneWidget);
    await t.pump(const Duration(milliseconds: 1000));
    await t.pumpAndSettle();
    expect(find.textContaining('Стенка'), findsOneWidget);
  });
  testWidgets('Пенальти, решение после полёта и сброс во время результата', (t) async {
    await render(t, const PenaltyScreen());
    final zones = find.byIcon(Icons.sports_handball_rounded);
    await t.tap(zones.first);
    await t.pumpAndSettle();
    final pitch = t.getRect(find.byType(AspectRatio));
    final shot = await t.startGesture(pitch.center);
    await shot.moveTo(pitch.topLeft + Offset(pitch.width * .82, pitch.height * .26));
    await t.pump();
    await snap(t, 'aim');
    await shot.up();
    await t.pump();
    await t.pump(const Duration(milliseconds: 350));
    await snap(t, 'penalty');
    await t.pump(const Duration(milliseconds: 250));
    expect(find.text('ГОЛ!'), findsOneWidget);
    await t.tap(find.byTooltip('Заново'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 190));
    expect(find.text('Начать заново?'), findsOneWidget);
    await t.tap(find.text('Начать заново'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 230));
    await t.pump(const Duration(milliseconds: 1200));
    await t.pumpAndSettle();
    expect(find.byIcon(Icons.check_circle_rounded), findsNothing);
  });
}
