import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/theme.dart';
import 'package:movie_app/widgets/city_postcard.dart';
import 'package:movie_app/widgets/northern_postcard.dart';
import 'package:movie_app/widgets/trip_landscape.dart';
import 'package:movie_app/widgets/trip_postcard.dart';

void main() {
  const scenes = ['Казань', 'Выборг', 'Карелия', 'Москва', 'Горы', 'Рассвет', 'Вечер'];
  Widget art(String name) => TripArt(
    destination: name,
    phase: name == 'Карелия' ? TripPhase.past : TripPhase.active,
    cover: scenes.indexOf(name) >= 4 ? name : null,
  );
  testWidgets('Обложка пользователя, миниатюра и панорама без анимации', (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final size in const [Size(78, 60), Size(116, 160), Size(390, 116), Size(1090, 238)]) {
      tester.view.physicalSize = Size(size.width * scenes.length, size.height);
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Row(
            children: [
              for (final scene in scenes)
                Expanded(
                  child: SizedBox(height: size.height, child: art(scene)),
                ),
            ],
          ),
        ),
      );
      for (final (i, type) in [
        CityPostcard,
        NorthernPostcard,
        NorthernPostcard,
        CityPostcard,
        TripLandscape,
        TripLandscape,
        TripLandscape,
      ].indexed) {
        final painter = tester.widget<CustomPaint>(find.byType(CustomPaint).at(i)).painter;
        expect(painter.runtimeType, type);
        expect(tester.getSize(find.byType(TripArt).at(i)), size);
      }
      expect(tester.takeException(), isNull);
      expect(tester.binding.hasScheduledFrame, isFalse);
    }
  });
  testWidgets('Ручной выбор приоритетнее города и даты. Смена темы обновляет неизменный виджет', (t) async {
    final before = AppTheme.notifier.value;
    addTearDown(() => AppTheme.notifier.value = before);
    AppTheme.notifier.value = AppThemeId.classic;
    await t.pumpWidget(const TripArt(destination: 'Казань', phase: TripPhase.future, cover: 'Вечер'));
    TripLandscape drawing() => t.widget<CustomPaint>(find.byType(CustomPaint)).painter! as TripLandscape;
    final initial = drawing();
    expect(initial.light, isFalse);
    expect(initial.cable, isFalse);
    expect(initial.edition, AppThemeId.classic);
    AppTheme.notifier.value = AppThemeId.paper;
    await t.pump();
    expect(drawing().edition, AppThemeId.paper);
    expect(drawing().shouldRepaint(initial), isTrue);
    expect(drawing().shouldRepaint(drawing()), isFalse);
  });
  if (const bool.fromEnvironment('TRIP_ART_PROOFS')) {
    for (final width in [390, 1440]) {
      testWidgets('Лист иллюстраций $width', (t) async {
        final initialTheme = AppTheme.notifier.value;
        addTearDown(() {
          t.view.reset();
          AppTheme.notifier.value = initialTheme;
        });
        final columns = width == 390 ? 1 : 2;
        final h = width == 390 ? 167.0 : 270.0;
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = Size(width * 1.0, h * (columns == 1 ? 7 : 4));
        for (final theme in AppTheme.specs.keys) {
          AppTheme.notifier.value = theme;
          const key = ValueKey('print');
          await t.pumpWidget(
            Directionality(
              textDirection: TextDirection.ltr,
              child: RepaintBoundary(
                key: key,
                child: ColoredBox(
                  color: AppColors.bg,
                  child: Wrap(
                    children: [
                      for (final name in [...scenes, if (columns > 1) 'Казань'])
                        SizedBox(
                          width: width / columns,
                          height: h,
                          child: Padding(padding: const EdgeInsets.all(4), child: art(name)),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          );
          await t.pumpAndSettle();
          final page = t.renderObject<RenderRepaintBoundary>(find.byKey(key));
          await t.runAsync(() async {
            final image = await page.toImage();
            final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
            image.dispose();
            File('build/${theme.name}-$width-art.png').writeAsBytesSync(bytes!.buffer.asUint8List());
          });
        }
      });
    }
  }
}
