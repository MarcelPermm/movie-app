import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movie_app/offline/browser_download.dart';
import 'package:movie_app/offline/catalog.dart';
import 'package:movie_app/offline/library.dart';
import 'package:movie_app/screens/offline_screen.dart';

class _Catalog extends DownloadCatalog {
  final pending = Completer<DownloadResults>();
  @override
  Future<DownloadResults> captionsFor(DownloadTarget target) {
    expect(target.key, 'movie/522402');
    return pending.future;
  }

  @override
  Future<DownloadResults> search(DownloadTarget target) => throw StateError('No video lookup needed');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const offer = MethodCall('offer', ['video/mp4', true, 48]);
  const track = CaptionChoice('en', 'Английские', 'https://subs5.strem.io/en/42', external: true);
  test('Native offer rejects non-video and cancels a dismissed chooser', () async {
    int prompts = 0;
    final browser = BrowserDownloads(1, (_) async {
      prompts++;
    });
    addTearDown(browser.dispose);
    expect(await browser.handle(const MethodCall('offer', ['text/html', true, 100])), isNull);
    expect(await browser.handle(const MethodCall('offer', ['application/octet-stream', false, 100])), isNull);
    expect(prompts, 0);
    expect(await browser.handle(offer), isNull);
    expect(prompts, 1);
  });

  test('Download writes directly to staging, waits for completion, stores EN and no remote URL', () async {
    final root = await Directory.systemTemp.createTemp('monkey-file-');
    addTearDown(() => root.delete(recursive: true));
    final library = MovieFiles(root);
    final saved = Completer<SavedMovie>();
    final browser = BrowserDownloads(2, (file) async {
      final transfer = MovieTransfer(
        client: MockClient((request) async {
          expect(request.url.toString(), track.url);
          return http.Response('1\n00:00:01,000 --> 00:00:02,000\nHello\n', 200);
        }),
      );
      saved.complete(
        transfer.save(
          library,
          title: 'Film',
          mediaKey: 'movie/522402',
          video: file,
          tracks: const [track],
          source: VideoSource.player,
        ),
      );
      await saved.future;
    });
    addTearDown(browser.dispose);
    final output = await browser.handle(offer) as String;
    expect(output, contains('.partial'));
    expect(await browser.handle(offer), isNull);
    await File(output).writeAsBytes([0, 0, 0, 24, ...'ftyp'.codeUnits, ...List.filled(40, 0)]);
    expect(await library.list(), isEmpty);
    await browser.handle(const MethodCall('done', true));
    final item = await saved.future;
    expect(item.tracks.single.language, 'en');
    expect(await item.subs.readAsString(), contains('Hello'));
    expect((await library.list()).single.mediaKey, 'movie/522402');
    expect(await File('${item.folder.path}/info.json').readAsString(), isNot(contains('https:')));
  });

  testWidgets('VidSrc waits for English before saving and honours a manual opt-out', (t) async {
    final catalog = _Catalog();
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MovieDownloadSheet(
            target: const DownloadTarget(522402, 'Финч', imdbId: 'tt3420504'),
            library: MovieFiles(Directory.systemTemp),
            provider: 'vidsrc_sh',
            incoming: const VideoChoice('MP4', 'https://example.org/video.mp4?token=private'),
            catalog: () => catalog,
          ),
        ),
      ),
    );
    expect(find.textContaining('private'), findsNothing);
    expect(t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Скачать')).onPressed, isNull);
    catalog.pending.complete(const DownloadResults(subtitles: [track]));
    await t.pumpAndSettle();
    bool selected(String label) => t.widget<FilterChip>(find.widgetWithText(FilterChip, label)).selected;
    expect(selected('Английские'), isTrue);
    expect(t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Скачать')).onPressed, isNotNull);
    await t.tap(find.text('Без субтитров'));
    await t.pumpAndSettle();
    expect(selected('Английские'), isFalse);
    expect(selected('Без субтитров'), isTrue);
  });
}
