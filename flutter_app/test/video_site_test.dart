import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/offline/catalog.dart';
import 'package:movie_app/offline/library.dart';
import 'package:movie_app/offline/video_site.dart';
import 'package:movie_app/screens/offline_screen.dart';

class _Platform extends InAppWebViewPlatform {
  @override
  PlatformInAppWebViewWidget createPlatformInAppWebViewWidget(
    PlatformInAppWebViewWidgetCreationParams params,
  ) => _WebView(params);
}

class _WebView extends PlatformInAppWebViewWidget {
  _WebView(super.params) : super.implementation();
  @override
  Widget build(BuildContext context) => const ColoredBox(color: Colors.black);
  @override
  void dispose() {}
  @override
  T controllerFromPlatform<T>(PlatformInAppWebViewController controller) => throw UnimplementedError();
}

class _Controller extends Fake implements InAppWebViewController {
  Map snapshot = {};
  @override
  Future<dynamic> evaluateJavascript({required String source, ContentWorld? contentWorld}) async => snapshot;
}

class _Downloads extends DownloadCatalog {
  @override
  Future<DownloadResults> search(DownloadTarget target) async => const DownloadResults(
    subtitles: [CaptionChoice('en', 'Английские', 'https://subs5.strem.io/en/1', external: true)],
  );
}

void main() {
  const movie = DownloadTarget(
    1,
    'Дюна: Часть вторая',
    originalTitle: 'Dune: Part Two',
    year: 2024,
    minutes: 166,
  );
  const show = DownloadTarget(2, 'Сериал', season: 2, episode: 3, minutes: 42);
  const vk = VideoSite.vk, rt = VideoSite.rutube;
  const link = 'https://vkvideo.ru/video-1_2';
  const rutube = 'https://rutube.ru/video/0123456789abcdef0123456789abcdef/';
  const file = 'https://cdn.vkuservideo.net/path/720.mp4';

  test('В запрос попадает название с годом или конкретная серия', () {
    expect(vk.search(movie).queryParameters, {'q': 'Дюна Часть вторая 2024'});
    expect(rt.search(show).queryParameters, {'query': 'Сериал сезон 2 серия 3'});
    expect(rt.search(const DownloadTarget(3, 'Иван & Анна #2')).queryParameters, {'query': 'Иван & Анна #2'});
  });

  test('Публичная ссылка без ключей, параметров и посторонних доменов', () {
    for (final url in [
      '$link?access_key=private#comment',
      'https://vk.com/feed?z=video-1_2%2Fmore',
      'https://m.vk.ru/video-1_2',
    ]) {
      expect(VideoSite.parse(url), (vk, Uri.parse(link)));
    }
    expect(VideoSite.parse('$rutube?id=1'), (rt, Uri.parse(rutube)));
    for (final invalid in [
      'https://vkvideo.ru.evil.org/video-1_2',
      'https://secret@vkvideo.ru/video-1_2',
      'https://vkvideo.ru:8000/video-1_2',
      'http://vkvideo.ru/video-1_2',
      'https://vkvideo.ru/search?z=%ff',
      'https://rutube.ru/video/not-a-video/',
      'https://example.org/?z=video-1_2',
    ]) {
      expect(VideoSite.parse(invalid), isNull);
    }
  });

  test('Подсказки отбрасывают короткие ролики, обзоры, повторы и другой год', () {
    final result = vk.matches(movie, [
      [link, 'Трейлер · Дюна Часть вторая 2024 2:46:56'],
      ['https://vkvideo.ru/video1_1', 'Дюна: Часть вторая 2024 2:39'],
      ['https://vkvideo.ru/video1_2', 'Дюна: Часть вторая 2023 2:46:56'],
      ['https://vkvideo.ru/video1_3', 'Обзор · Дюна Часть вторая 2024 2:45:55'],
      ['https://vkvideo.ru/video1_4', 'Совсем другое кино 2024 2:47:00'],
      [link, 'Dune: Part Two (2024)\n4K\n2:47:00'],
      ['$link?ref=home', 'Дюна: Часть вторая (2024) 2:47:00'],
    ]);
    expect(result, {Uri.parse(link): '2:47:00'});
    expect(
      rt.matches(movie, [
        [rutube, '16+\n02:46:56\nДюна: Часть вторая (фильм, 2024)'],
      ]),
      {Uri.parse(rutube): '02:46:56'},
    );
  });

  test('Подбор проверяет оба номера в серии', () {
    for (final title in ['сезон 2 серия 3', '2 сезон 3 серия', 'S02E03']) {
      expect(
        vk.matches(show, [
          [link, 'Сериал $title 42:03'],
        ]),
        isNotEmpty,
      );
    }
    for (final title in ['сезон 12 серия 3', '2 сезон 30 серия', 'S02E04', 'сезон 2']) {
      expect(
        vk.matches(show, [
          [link, 'Сериал $title 42:03'],
        ]),
        isEmpty,
      );
    }
  });

  test('Ссылки принимаются только на странице видео, без рекламы и чужих CDN', () {
    final page = Uri.parse(link);
    final rows = [
      ['video', file, 10016],
    ];
    expect(vk.files(vk.search(movie), movie, rows), isNull);
    expect(rt.files(page, movie, rows), isNull);
    expect(
      vk.files(page, movie, [
        ['download', 'https://example.org/vkvideo.ru/movie.mp4', 0],
        ['download', 'https://cdn.vkuservideo.net/ads/preview.mp4', 0],
        ['video', file, 150],
        ['video', 'blob:https://vkvideo.ru/stream', 10016],
        ['video', 'https://video.advert.example/film.mp4', 10016],
      ]),
      isNull,
    );
    final offer = vk.files(page, movie, rows)!;
    expect(offer.source, VideoSource.player);
    expect(offer.videos.single.url, file);
    expect(offer.file, isEmpty);
    expect(
      rt
          .files(Uri.parse(rutube), movie, [
            ['download', 'https://cdn.rtbcdn.ru/movie.webm', 0],
          ])!
          .videos
          .single
          .title,
      'WebM',
    );
  });

  testWidgets('Выбор записи возвращает к субтитрам без автоматического скачивания', (t) async {
    InAppWebViewPlatform.instance = _Platform();
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 610);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MovieDownloadSheet(
            target: movie,
            library: MovieFiles(Directory.systemTemp),
            catalog: _Downloads.new,
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('VK Видео'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    final p = t.widget<InAppWebView>(find.byType(InAppWebView)).platform.params;
    final c = _Controller();
    p.onWebViewCreated!(c);
    c.snapshot = {
      'page': vk.search(movie).toString(),
      'rows': [
        [link, 'Дюна: Часть вторая (2024) 2:46:56'],
      ],
    };
    p.onLoadStop!(c, p.initialUrlRequest!.url);
    await t.pumpAndSettle();
    expect(find.text('1 · 2:46:56'), findsOneWidget);
    expect(find.text('К выбору субтитров'), findsNothing);
    c.snapshot = {
      'page': link,
      'unavailable': true,
      'rows': [
        ['video', file, 10016],
      ],
    };
    p.onUpdateVisitedHistory!(c, WebUri(link), false);
    await t.pumpAndSettle();
    expect(find.text('К результатам поиска'), findsOneWidget);
    expect(find.text('К выбору субтитров'), findsNothing);
    c.snapshot.remove('unavailable');
    await t.tap(find.byTooltip('Проверить ещё раз'));
    await t.pumpAndSettle();
    await t.tap(find.text('К выбору субтитров'));
    await t.pumpAndSettle();
    expect(find.text('Скачать'), findsOneWidget);
    expect(find.text('Английские'), findsOneWidget);
    expect(find.text('MP4 · 720p'), findsOneWidget);
    await t.ensureVisible(find.text('Добавить свой файл или ссылку'));
    await t.pumpAndSettle();
    await t.tap(find.text('Добавить свой файл или ссылку'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('К результатам'));
    await t.pumpAndSettle();
    expect(find.text('MP4 · 720p'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
