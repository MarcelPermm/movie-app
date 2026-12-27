import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/games/lander_game.dart';

import 'package:movie_app/theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const preview = bool.fromEnvironment('LANDER_PREVIEWS');
  const boundary = ValueKey('lander-frames');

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
      File('build/lander-$label.png').writeAsBytesSync(bytes!.buffer.asUint8List());
      image.dispose();
    });
  }

  for (final size in const [Size(320, 568), Size(1050, 720), Size(568, 320)]) {
    final tag = size.width.toInt();
    testWidgets('Старт, два двигателя и пауза · $tag', (t) async {
      await render(t, const LanderScreen(), size);
      await capture(t, '$tag');
      await t.tap(find.text('Старт'));
      await t.pump();
      for (int i = 0; i < 12; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      final up = await t.startGesture(t.getCenter(find.byKey(const Key('jet0'))), pointer: 1);
      final right = await t.startGesture(t.getCenter(find.byKey(const Key('jet1'))), pointer: 2);
      for (int i = 0; i < 4; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      await capture(t, 'flight-$tag');
      expect(find.text('100%'), findsNothing);
      await up.up();
      await right.up();
      await t.sendKeyEvent(LogicalKeyboardKey.keyP);
      await t.pump();
      expect(find.text('Продолжить'), findsOneWidget);
      await t.tap(find.text('Продолжить'));
      await t.pump();
      for (int i = 0; i < 85; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Повторить'), findsOneWidget);
      await t.tap(find.text('Повторить'));
      await t.pump();
      expect(find.text('100%'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      debugDefaultTargetPlatformOverride = null;
    });
  }
}
