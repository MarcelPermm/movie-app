import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/academy/art.dart';

void main() {
  Widget scene(Widget child, {bool reduced = false}) => MediaQuery(
    data: MediaQueryData(disableAnimations: reduced),
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: Center(child: child),
    ),
  );

  testWidgets('Открытки всех глав рисуются в миниатюре и на широком экране', (tester) async {
    for (int chapter = 0; chapter < 12; chapter++) {
      for (final size in [const Size(78, 84), const Size(300, 180), const Size(1100, 260)]) {
        await tester.pumpWidget(
          scene(
            SizedBox.fromSize(
              size: size,
              child: ChapterArt(chapter: chapter, spanish: size.width < 100, animate: false),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
      }
    }
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('Переход к режиму без движения останавливает цикл', (tester) async {
    const illustration = SizedBox(width: 300, height: 180, child: ChapterArt(chapter: 0));
    await tester.pumpWidget(scene(illustration));
    await tester.pump(const Duration(seconds: 1));
    expect(tester.binding.hasScheduledFrame, isTrue);
    await tester.pumpWidget(scene(illustration, reduced: true));
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('Реакция и аксессуары талисмана', (tester) async {
    for (int i = 0; i < 4; i++) {
      for (final happy in [false, true]) {
        await tester.pumpWidget(scene(MonkeyBuddy(accessory: i, happy: happy)));
        await tester.pump(const Duration(milliseconds: 240));
        await tester.pumpAndSettle();
        expect(tester.getSize(find.byType(MonkeyBuddy)), const Size.square(72));
        expect(tester.takeException(), isNull);
      }
    }
  });

  if (const bool.fromEnvironment('PREVIEW_ART')) {
    testWidgets('Лист открыток', (tester) async {
      await tester.runAsync(() async {
        await (FontLoader('Jost')..addFont(
              Future.value(ByteData.sublistView(File('assets/fonts/Jost-Bold.ttf').readAsBytesSync())),
            ))
            .load();
      });
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1100, 1140);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        scene(
          RepaintBoundary(
            key: const ValueKey('art'),
            child: ColoredBox(
              color: const Color(0xff1d1241),
              child: Column(
                children: [
                  const SizedBox(height: 260, width: 1100, child: ChapterArt(chapter: 0, animate: false)),
                  for (final row in [0, 1, 2, 3])
                    Row(
                      children: [
                        for (int n = 0; n < 3; n++)
                          SizedBox(
                            width: 366,
                            height: 180,
                            child: ChapterArt(chapter: row * 3 + n, animate: false),
                          ),
                      ],
                    ),
                  Row(
                    children: [
                      for (int i = 0; i < 4; i++)
                        for (final happy in [false, true]) MonkeyBuddy(size: 136, accessory: i, happy: happy),
                    ],
                  ),
                ],
              ),
            ),
          ),
          reduced: true,
        ),
      );
      await tester.pumpAndSettle();
      final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('art')));
      await tester.runAsync(() async {
        final bytes = await (await boundary.toImage()).toByteData(format: ui.ImageByteFormat.png);
        File('build/academy-art.png').writeAsBytesSync(bytes!.buffer.asUint8List());
      });
    });
  }
}
