import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/offline/library.dart';
import 'package:movie_app/screens/offline_screen.dart';

class _EmptyLibrary extends MovieFiles {
  _EmptyLibrary() : super(Directory.systemTemp);
  @override
  Future<List<SavedMovie>> list() async => [];
}

void main() {
  testWidgets('offline form on a narrow phone keeps the episode and offers subtitles', (tester) async {
    tester.view.physicalSize = const Size(335, 649);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const title = 'Орбита · Сезон 1 · Серия 3';
    await tester.pumpWidget(
      MaterialApp(
        home: OfflineScreen(library: _EmptyLibrary(), title: title, videoUrl: 'https://example.org/demo.mp4'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(title), findsOneWidget);
    expect(find.text('Выбрать SRT или VTT'), findsOneWidget);
    await tester.tap(find.text('Файл'));
    await tester.pumpAndSettle();
    expect(find.text('Выбрать MP4 или WebM'), findsOneWidget);
    await tester.tap(find.text('Сохранить'));
    await tester.pumpAndSettle();
    expect(find.text('Укажите видео.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
