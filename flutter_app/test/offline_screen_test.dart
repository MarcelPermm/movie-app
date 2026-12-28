import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/offline/library.dart';
import 'package:movie_app/screens/offline_screen.dart';

class _EmptyLibrary extends MovieFiles {
  _EmptyLibrary() : super(Directory.systemTemp);
  List<SavedMovie> items = [];
  @override
  Future<List<SavedMovie>> list() async => items;
}

void main() {
  testWidgets('Cinema tab refreshes after a download and filters films and episodes', (tester) async {
    final files = _EmptyLibrary();
    Widget tab(String type) => MaterialApp(
      home: OfflineScreen(library: files, embedded: true, mediaType: type),
    );
    await tester.pumpWidget(tab('movie'));
    await tester.pumpAndSettle();
    expect(find.text('Кино без интернета'), findsOneWidget);
    files.items = [
      SavedMovie(
        files.root,
        'Финч',
        'video/mp4',
        1000,
        true,
        mediaKey: 'movie/522402',
        tracks: const [SavedTrack('en', 'English')],
      ),
      SavedMovie(files.root, 'Серия 2', 'video/mp4', 2000, false, mediaKey: 'tv/1/1/2'),
    ];
    MovieFiles.changes.value++;
    await tester.pumpAndSettle();
    expect(find.text('Финч'), findsOneWidget);
    expect(find.textContaining('EN'), findsOneWidget);
    expect(find.text('Серия 2'), findsNothing);
    await tester.pumpWidget(tab('tv'));
    await tester.pumpAndSettle();
    expect(find.text('Финч'), findsNothing);
    expect(find.text('Серия 2'), findsOneWidget);
    expect(find.byType(BackButton), findsNothing);
  });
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
