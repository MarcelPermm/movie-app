import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/games/hoops_physics.dart';
import 'package:movie_app/games/hoops_game.dart';
import 'package:movie_app/theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const preview = bool.fromEnvironment('PREVIEW_HOOPS');
  const marker = ValueKey('hoops-stage');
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
      File('build/hoops-$name.png').writeAsBytesSync(raw!.buffer.asUint8List());
      image.dispose();
    });
  }

  Offset aim(Offset start) {
    const t = 1.05;
    return (HoopsBall.hoop - start) / t - const Offset(0, HoopsBall.gravity * t / 2);
  }

  test('Все восемь позиций проходимы при разном времени кадров', () {
    for (final start in HoopsMatch.spots) {
      final v = aim(start);
      expect(v.distance, lessThan(HoopsBall.maxSpeed));
      expect(HoopsBall.preview(start, v).length, greaterThan(10));
      for (final hz in [9, 30, 60, 144]) {
        final b = HoopsBall(start, v);
        while (!b.done) {
          b.step(1 / hz);
        }
        expect(b.made, isTrue, reason: 'старт $start');
        expect(b.goalTime, closeTo(1.05, .005));
        expect(b.rimHits, 0);
      }
    }
  });
  test('Касание щита, отскок от обода, пересечение снизу', () {
    final bank = HoopsBall(const Offset(381, 107), const Offset(240, 45));
    bank.step(.21);
    expect(bank.boards, 1);
    expect(bank.velocity.dx, lessThan(0));
    final rim = HoopsBall(const Offset(351, 139), const Offset(0, 200));
    rim.step(.16);
    expect(rim.rimHits, 1);
    expect(rim.velocity.dy, lessThan(0));
    final below = HoopsBall(const Offset(390, 230), const Offset(0, -330));
    below.step(.2);
    expect(below.pos.dy, lessThan(195));
    expect(below.made, isFalse);
  });
  test('Бонус только в соло, равные попытки и ничья', () {
    final solo = HoopsMatch(1);
    expect([true, true, true, true, false, true].map(solo.record).toList(), [2, 3, 4, 4, 0, 2]);
    for (final tie in [false, true]) {
      final m = HoopsMatch(2);
      for (int i = 0; i < HoopsMatch.spots.length; i++) {
        expect(m.round, i);
        expect(m.turn, 0);
        expect(m.record(true), 2);
        expect(m.round, i);
        expect(m.turn, 1);
        expect(m.over, false);
        m.record(i != 0 || tie);
      }
      expect(m.over, true);
      expect(m.winner, tie ? -1 : 0);
      expect(m.record(true), 0);
    }
  });
  for (final size in const [Size(360, 640), Size(1280, 760), Size(640, 360)]) {
    testWidgets('Баскетбол $size, попадание и сброс', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = size;
      addTearDown(t.view.reset);
      final solo = size.width == 360;
      await t.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildAppTheme(),
          home: RepaintBoundary(
            key: marker,
            child: HoopsScreen(players: solo ? 1 : 2),
          ),
        ),
      );
      await t.pumpAndSettle();
      final area = t.getRect(find.byKey(const ValueKey('hoops-court')));
      final scale = area.width / 500;
      final start = HoopsMatch.spots.first;
      final p = area.topLeft + start * scale;
      final kind = size.width > 800 ? ui.PointerDeviceKind.mouse : ui.PointerDeviceKind.touch;
      final shot = await t.startGesture(p, kind: kind);
      await shot.moveBy(aim(start) * (math.min(186.0, 164 * scale) / HoopsBall.maxSpeed));
      await t.pump();
      expect(find.textContaining('Сила'), findsOneWidget);
      if (solo) await snap(t, 'aim');
      await shot.up();
      await t.pump();
      for (int i = 0; i < 12; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(find.textContaining('Чистое попадание'), findsOneWidget);
      if (solo) await snap(t, 'goal');
      await t.pumpAndSettle();
      await t.pump(const Duration(milliseconds: 760));
      await t.pumpAndSettle();
      expect(find.textContaining(solo ? 'Бросок  2 из 8' : 'Синий  1 из 8'), findsOneWidget);
      await t.dragFrom(p, const Offset(10, -90));
      await t.pump();
      await t.tap(find.byTooltip('Заново'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 190));
      expect(find.text('Начать заново?'), findsOneWidget);
      await t.tap(find.text('Начать заново'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 230));
      await t.pumpAndSettle();
      expect(find.textContaining(solo ? 'Бросок  1 из 8' : 'Красный  1 из 8'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
