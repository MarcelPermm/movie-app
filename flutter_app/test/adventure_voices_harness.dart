import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/core/local_store.dart';
import 'package:movie_app/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _marker = ValueKey('voices-preview');

void prepareAdventure() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStore.init();
    for (final f in {
      'Manrope': 'Manrope',
      'Jost': 'Jost',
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
  setUp(() async {
    await LocalStore.clear();
    LocalStore.bind(55);
  });
  tearDown(() => AppTheme.notifier.value = AppThemeId.glass);
}

Future<void> openAdventure(
  WidgetTester t,
  Widget home, {
  bool wide = false,
  AppThemeId theme = AppThemeId.glass,
}) async {
  AppTheme.notifier.value = theme;
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = wide ? const Size(1440, 940) : const Size(320, 810);
  addTearDown(t.view.reset);
  await t.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(),
      debugShowCheckedModeBanner: false,
      builder: (context, child) => RepaintBoundary(
        key: _marker,
        child: MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(disableAnimations: true, textScaler: TextScaler.linear(wide ? 1 : 1.3)),
          child: child!,
        ),
      ),
      home: home,
    ),
  );
  await t.pumpAndSettle();
  expect(t.takeException(), isNull);
}

Future<void> preview(WidgetTester t, String tag) async {
  if (!const bool.fromEnvironment('PREVIEW_VOICES')) return;
  final box = t.renderObject<RenderRepaintBoundary>(find.byKey(_marker));
  await t.runAsync(() async {
    final image = await box.toImage();
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    File('build/voices-$tag.png').writeAsBytesSync(data!.buffer.asUint8List());
    image.dispose();
  });
}

Future<void> press(WidgetTester t, String label, {bool settle = true}) async {
  final f = find.text(label).first;
  expect(f, findsOneWidget, reason: label);
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  if (settle) {
    await t.pumpAndSettle();
  } else {
    await t.pump();
  }
  expect(t.takeException(), isNull);
}
