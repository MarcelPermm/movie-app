import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/games/air_hockey.dart';
import 'package:movie_app/games/racing_games.dart';
import 'package:movie_app/theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const preview = bool.fromEnvironment('ACTION_PREVIEWS');
  const boundary = ValueKey('action-frames');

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
        final font = File(
          f.key == 'MaterialIcons'
              ? 'build/unit_test_assets/fonts/MaterialIcons-Regular.otf'
              : 'assets/fonts/${f.value}-$weight.ttf',
        );
        if (font.existsSync()) loader.addFont(Future.value(ByteData.sublistView(font.readAsBytesSync())));
        if (f.key == 'MaterialIcons') break;
      }
      await loader.load();
    }
  });

  Future<void> render(WidgetTester t, Widget game, Size size) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = size;
    addTearDown(t.view.reset);
    debugDefaultTargetPlatformOverride = size.width >= 1000 ? TargetPlatform.windows : TargetPlatform.android;
    addTearDown(() {
      debugDefaultTargetPlatformOverride = null;
    });
    await t.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        debugShowCheckedModeBanner: false,
        builder: (_, child) => RepaintBoundary(key: boundary, child: child),
        home: game,
      ),
    );
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
  }

  Future<void> capture(WidgetTester t, String label) async {
    if (!preview) return;
    final box = t.renderObject<RenderRepaintBoundary>(find.byKey(boundary));
    await t.runAsync(() async {
      final image = await box.toImage();
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      File('build/action-$label.png').writeAsBytesSync(bytes!.buffer.asUint8List());
      image.dispose();
    });
  }

  for (final size in const [Size(320, 568), Size(1050, 720)]) {
    final tag = size.width.toInt();
    testWidgets('Аэрохоккей · две биты одновременно $tag', (t) async {
      await render(t, const AirHockeyScreen(), size);
      await capture(t, 'rink-$tag');
      final first = await t.startGesture(Offset(size.width * .5, size.height * .26), pointer: 1);
      final second = await t.startGesture(Offset(size.width * .5, size.height * .72), pointer: 2);
      await t.pump();
      await first.moveTo(Offset(size.width * .4, size.height * .48));
      await second.moveTo(Offset(size.width * .5, size.height * .51));
      await t.pump(const Duration(milliseconds: 70));
      await t.pump(const Duration(milliseconds: 70));
      await first.up();
      await second.up();
      expect(find.byTooltip('Пауза'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      debugDefaultTargetPlatformOverride = null;
    });
    testWidgets('Гонки · быстрые заезды и ввод $tag', (t) async {
      await render(t, const TapRaceScreen(players: 4), size);
      await capture(t, 'race-$tag');
      await t.tap(find.text('30'));
      await t.pump();
      await t.tap(find.text('Старт'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 2200));
      final first = await t.startGesture(Offset(size.width * .25, size.height * .22), pointer: 1);
      final second = await t.startGesture(Offset(size.width * .75, size.height * .75), pointer: 2);
      await t.pump(const Duration(milliseconds: 60));
      await first.up();
      await second.up();
      expect(find.text('1'), findsNWidgets(2));
      await t.pumpWidget(const SizedBox());
      debugDefaultTargetPlatformOverride = null;
    });
    testWidgets('Мотоциклы · движение и арена $tag', (t) async {
      await render(t, const LightCyclesScreen(players: 4), size);
      await t.tap(find.textContaining('Старт'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 2200));
      for (int i = 0; i < 12; i++) {
        await t.pump(const Duration(milliseconds: 96));
        if (i == 6) await t.sendKeyEvent(LogicalKeyboardKey.keyA);
      }
      await capture(t, 'cycles-$tag');
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      debugDefaultTargetPlatformOverride = null;
    });
  }
}
