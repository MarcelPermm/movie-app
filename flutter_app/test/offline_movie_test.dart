import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movie_app/core/ad_block.dart';
import 'package:movie_app/core/player_page.dart';
import 'package:movie_app/offline/catalog.dart';
import 'package:movie_app/offline/library.dart';
import 'package:movie_app/offline/player_media.dart';

void main() {
  group('files', () {
    final media = Uint8List.fromList([
      0,
      0,
      0,
      32,
      ...ascii.encode('ftypisom'),
      ...List.generate(512, (i) => i % 256),
    ]);
    final subtitles = utf8.encode('1\n00:00:01,500 --> 00:00:03,002\nПривет &lt;b&gt;\n');
    late MovieFiles files;
    setUp(() async {
      files = MovieFiles(await Directory.systemTemp.createTemp('offline-test-'));
    });
    tearDown(() async {
      await files.root.delete(recursive: true);
    });

    test('Проверка перед поездкой отличает рабочую пару, повреждённые субтитры и один VTT', () async {
      final item=await MovieTransfer().save(files,title:'Серия',video:XFile.fromData(media),
          subtitles:XFile.fromData(subtitles));
      expect(await checkLocalMovie(item),TripReadiness.ready);
      await item.subs.writeAsString('WEBVTT');
      expect(await checkLocalMovie(item),TripReadiness.badCaptions);
      await item.subs.writeAsString(asVtt(utf8.decode(subtitles)));
      await item.video.delete();
      expect(await checkLocalMovie(item),TripReadiness.badVideo);
      final videoOnly=await MovieTransfer().save(files,title:'Видео',video:XFile.fromData(media));
      expect(await checkLocalMovie(videoOnly),TripReadiness.noCaptions);
    });

    test('local import with SRT and local offline player, seeking and isolation', () async {
      final saved = await MovieTransfer().save(
        files,
        title: 'A',
        video: XFile.fromData(media),
        subtitles: XFile.fromData(subtitles),
      );
      expect((await files.list()).single.captions, isTrue);
      final host = await OfflineHost.start(saved);
      try {
        final base = Uri.parse(host.url);
        final page = await http.get(base);
        expect(page.statusCode, 200);
        expect(page.body, contains('src="captions"'));
        final sub = await http.get(base.resolve('captions'));
        expect(sub.body, contains('00:00:01.500 --> 00:00:03.002'));
        expect(sub.body, contains('Привет &lt;b&gt;'));
        final video = base.resolve('video');
        expect((await http.get(video)).bodyBytes, media);
        final r = await http.get(video, headers: {'Range': 'bytes=5-13'});
        expect(r.statusCode, 206);
        expect(r.bodyBytes, media.sublist(5, 14));
        expect(
          (await http.get(video, headers: {'Range': 'bytes=-12'})).bodyBytes,
          media.sublist(media.length - 12),
        );
        expect((await http.get(video, headers: {'Range': 'bytes=980-'})).statusCode, 416);
        expect((await http.get(base.resolve('/video'))).statusCode, 404);
        expect((await http.get(base.resolve('info.json'))).statusCode, 404);
      } finally {
        await host.close();
      }
      await files.remove(saved);
      expect(await files.list(), isEmpty);
    });

    test('Episode downloads reopen with independent numbered tracks and no external URLs', () async {
      final received = <String>[];
      final job = MovieTransfer(
        client: MockClient((r) async {
          received.add(r.url.path);
          if (r.url.path == '/episode.webm') {
            return http.Response.bytes([26, 69, 223, 163, ...media], 200);
          }
          return http.Response.bytes(
            utf8.encode('WEBVTT\n\n00:00:01.000 --> 00:00:02.500\n${r.url.path}\n'),
            200,
          );
        }),
      );
      const target = DownloadTarget(12, 'Путешествия', season: 3, episode: 2);
      await job.save(
        files,
        title: target.name,
        mediaKey: target.key,
        sourceFile: 'Test.webm',
        video: 'https://example.org/episode.webm',
        tracks: const [
          CaptionChoice('en', 'Английские', 'https://example.org/en.vtt'),
          CaptionChoice('es', 'Испанские', 'https://example.org/es.vtt'),
        ],
      );
      expect(received, ['/en.vtt', '/es.vtt', '/episode.webm']);
      final item = (await files.list()).single;
      expect(item.mediaKey, 'tv/12/3/2');
      expect(item.mime, 'video/webm');
      expect(item.languages, 'EN · ES');
      expect(item.title, 'Путешествия · Сезон 3 · Серия 2');
      expect(item.sourceFile, 'Test.webm');
      expect(await File('${item.folder.path}/info.json').readAsString(), isNot(contains('example.org')));
      final host = await OfflineHost.start(item);
      try {
        final base = Uri.parse(host.url);
        final page = await http.get(base);
        expect(page.body, contains('srclang="en" label="Английские" default'));
        expect(page.body, contains('src="captions-1" srclang="es"'));
        expect((await http.get(base.resolve('captions'))).body, contains('/en.vtt'));
        expect((await http.get(base.resolve('captions-1'))).body, contains('/es.vtt'));
        expect((await http.get(base.resolve('captions-2'))).statusCode, 404);
      } finally {
        await host.close();
      }
    });

    test(
      'Offline CC selection, delay and reset survive a fresh player without changing the original VTT',
      () async {
        final item = await MovieTransfer().save(
          files,
          title: 'Episode',
          video: XFile.fromData(media),
          subtitles: XFile.fromData(subtitles),
        );
        final original = await item.subs.readAsString();
        final first = await OfflineHost.start(item);
        try {
          expect(first.track, 0);
          await first.setCaptions(0, 5200);
          await expectLater(first.setCaptions(4, 10), throwsArgumentError);
          await expectLater(first.setCaptions(-1, 70000), throwsArgumentError);
        } finally {
          await first.close();
        }
        final next = await OfflineHost.start((await files.list()).single);
        try {
          expect(next.delay, 5200);
          final page = await http.get(Uri.parse(next.url));
          expect(page.body, contains('window.setCaptions(0, 5200)'));
          await next.setCaptions(-1, 0);
          expect(next.applyCaptions, 'window.setCaptions(-1, 0)');
          expect((await http.get(Uri.parse(next.url))).body, isNot(contains(' default>')));
          expect(await item.subs.readAsString(), original);
        } finally {
          await next.close();
        }
      },
    );

    test('External subtitle fallback, archive redirect and correct source after reopening', () async {
      final paths = <String>[];
      final job = MovieTransfer(
        client: MockClient((r) async {
          paths.add(r.url.path);
          if (r.url.path == '/en/1') return http.Response('not subtitles', 200);
          if (r.url.path == '/en/2') return http.Response.bytes(subtitles, 200);
          if (r.url.host == 'archive.org') {
            return http.Response('', 302, headers: {'location': 'https://dn1.us.archive.org/film.mp4'});
          }
          return http.Response.bytes(media, 200);
        }),
      );
      await job.save(
        files,
        title: 'Test',
        video: 'https://archive.org/download/film/film.mp4',
        source: VideoSource.archive,
        sourceFile: 'film',
        tracks: const [
          CaptionChoice(
            'en',
            'Английские',
            'https://subs5.strem.io/en/1',
            alternatives: ['https://subs5.strem.io/en/2'],
            external: true,
          ),
        ],
      );
      expect(paths, ['/en/1', '/en/2', '/download/film/film.mp4', '/film.mp4']);
      final saved = (await files.list()).single;
      expect(saved.source.credits(saved.sourceFile!).toString(), 'https://archive.org/details/film');
      expect(await saved.subs.readAsString(), startsWith('WEBVTT'));
      expect(await File('${saved.folder.path}/info.json').readAsString(), isNot(contains('strem.io')));
    });
    test('A stand-alone subtitle export returns WebVTT and never creates a video', () async {
      final transfer = MovieTransfer(client: MockClient((_) async => http.Response.bytes(subtitles, 200)));
      final result = await transfer.subtitleVtt(
        const CaptionChoice('ru', 'Русские', 'https://subs5.strem.io/en/111', external: true),
      );
      expect(result, startsWith('WEBVTT\n\n00:00:01.500 --> 00:00:03.002'));
      expect(await files.list(), isEmpty);
    });
    test('Open HLS VOD selects 720p and writes initialization and complete fMP4 parts in order', () async {
      List<int> box(String type, int value) => [0, 0, 0, 12, ...ascii.encode(type), 0, 0, 0, value];
      final init = [...box('ftyp', 0), ...box('moov', 1)];
      final a = [...box('moof', 2), ...box('mdat', 3)];
      final b = [...box('moof', 4), ...box('mdat', 5)];
      final paths = <String>[];
      final transfer = MovieTransfer(
        client: MockClient((r) async {
          paths.add(r.url.path);
          switch (r.url.path) {
            case '/v/main.m3u8':
              return http.Response(
                '#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=1300000,RESOLUTION=1280x720\nlow/stream.m3u8\n#EXT-X-STREAM-INF:BANDWIDTH=3000000,RESOLUTION=1920x1080\nhigh/stream.m3u8',
                200,
              );
            case '/v/low/stream.m3u8':
              return http.Response(
                '#EXTM3U\n#EXT-X-MAP:URI="init.mp4"\n#EXTINF:3.0,\na.m4s\n#EXTINF:3.0,\nb.m4s\n#EXT-X-ENDLIST\n',
                200,
              );
            case '/v/low/init.mp4':
              return http.Response.bytes(init, 200);
            case '/v/low/a.m4s':
              return http.Response.bytes(a, 200);
            case '/v/low/b.m4s':
              return http.Response.bytes(b, 200);
          }
          fail('Unexpected host or path');
        }),
      );
      final saved = await transfer.save(
        files,
        title: 'Open playlist',
        video: 'https://example.org/v/main.m3u8?x=1',
      );
      expect(saved.mime, 'video/mp4');
      expect(await saved.video.readAsBytes(), [...init, ...a, ...b]);
      expect(paths.length, 5);
    });

    test('HLS rejects live, protected, redirected, incomplete and cross-origin playlists', () async {
      for (final mode in ['live', 'protected', 'origin', 'partial', 'redirect', 'ts', 'audio']) {
        final seen = <String>[];
        final transfer = MovieTransfer(
          client: MockClient((r) async {
            seen.add(r.url.host);
            if (r.url.path == '/init.mp4') return http.Response.bytes(media.sublist(0, 12), 200);
            if (mode == 'redirect') {
              return http.Response('', 302, headers: {'location': 'https://other.net/stream.m3u8'});
            }
            return http.Response(
              [
                '#EXTM3U',
                if (mode == 'protected') '#EXT-X-KEY:METHOD=AES-128,URI="key"',
                if (mode == 'audio') '#EXT-X-MEDIA:TYPE=AUDIO,URI="audio.m3u8"',
                if (mode != 'ts') '#EXT-X-MAP:URI="init.mp4"',
                '#EXTINF:5,',
                mode == 'origin' ? 'https://other.net/part.m4s' : 'part.m4s',
                if (mode != 'live') '#EXT-X-ENDLIST',
              ].join('\n'),
              200,
            );
          }),
        );
        await expectLater(
          transfer.save(files, title: 'invalid', video: 'https://example.org/main.m3u8'),
          throwsFormatException,
        );
        expect(seen, List.filled(mode == 'partial' ? 2 : 1, 'example.org'));
        expect(await files.root.list().isEmpty, isTrue);
      }
    });
    test('Observed player media filter, direct download and offline privacy', () async {
      final paths = PlayerMedia();
      addTearDown(paths.dispose);
      for (final link in [
        'https://127.0.0.1/self.mp4',
        'https://user:pass@server.net/private.m3u8',
        'http://video.example.org/movie.mp4',
        'https://device.local/video.m3u8',
        'https://cdn.example.org/m/preview.mp4',
        'https://cdn.example.org/movie/seg0002.mp4',
        'https://cdn.example.org/ads/clip.mp4',
        'https://cdn.example.org/movie.mpd',
      ]) {
        paths.observe(Uri.parse(link));
      }
      expect(paths.value, isNull);
      final video = Uri.parse('https://cdn.example.org/full.mp4?id=private');
      paths.observe(video);
      paths.observe(video);
      paths.observe(Uri.parse('https://cdn.example.org/movie.eng.vtt'));
      final offer = paths.value!;
      expect(offer.tracks.single.language, 'en');
      final transfer = MovieTransfer(
        client: MockClient((r) async {
          expect(r.headers.containsKey('authorization'), isFalse);
          expect(r.headers.containsKey('cookie'), isFalse);
          return http.Response.bytes(r.url == video ? media : subtitles, 200);
        }),
      );
      final saved = await transfer.save(
        files,
        title: 'Test',
        source: offer.source,
        video: offer.videos.single.url,
        tracks: offer.tracks,
        mediaKey: 'movie/321',
      );
      final info = await File('${saved.folder.path}/info.json').readAsString();
      expect(info, isNot(contains('private')));
      expect(info, isNot(contains('example.org')));
      expect((await files.list()).single.sourceFile, isNull);
      expect((await files.list()).single.languages, 'EN');
    });
    test('Short HLS clips are rejected before the first video fragment', () async {
      var requests = 0;
      final job = MovieTransfer(
        client: MockClient((r) async {
          requests++;
          return http.Response(
            '#EXTM3U\n#EXT-X-MAP:URI="init.mp4"\n#EXTINF:30,\nfrag.m4s\n#EXT-X-ENDLIST',
            200,
          );
        }),
      );
      await expectLater(
        job.save(
          files,
          title: 'Test',
          expectedMinutes: 166,
          source: VideoSource.player,
          video: 'https://example.org/clip.m3u8',
        ),
        throwsFormatException,
      );
      expect(requests, 1);
      expect(await files.root.list().isEmpty, isTrue);
    });
    test('Catalogue redirects cannot leave the source', () async {
      for (final host in ['archive.org', 'video.blender.org', 'commons.wikimedia.org']) {
        final seen = <String>[];
        final job = MovieTransfer(
          client: MockClient((r) async {
            seen.add(r.url.host);
            return http.Response('', 302, headers: {'location': 'https://example.org/fake.mp4'});
          }),
        );
        await expectLater(
          job.save(files, title: 'Film', video: 'https://$host/video.mp4'),
          throwsFormatException,
        );
        expect(seen, [host]);
        expect(await files.list(), isEmpty);
      }
    });
    test('HTTPS download with a redirect never stores links or sends credentials', () async {
      final job = MovieTransfer(
        client: MockClient((r) async {
          expect(r.headers.containsKey('authorization'), isFalse);
          expect(r.headers.containsKey('cookie'), isFalse);
          if (r.url.path == '/movie') {
            return http.Response('', 302, headers: {'location': '/movie.mp4?expires=test'});
          }
          return http.Response.bytes(r.url.path == '/sub' ? subtitles : media, 200);
        }),
      );
      final movie = await job.save(
        files,
        title: 'Test',
        video: 'https://example.org/movie',
        subtitles: 'https://example.org/sub',
      );
      expect(await movie.video.length(), media.length);
      expect(await File('${movie.folder.path}/info.json').readAsString(), isNot(contains('example.org')));
    });
    test(
      'unsupported page, downgrade, invalid subtitles, cancellation and incomplete files leave no partial items',
      () async {
        for (final mode in ['page', 'http', 'sub', 'cancel', 'short']) {
          final job = MovieTransfer(
            client: MockClient((_) async {
              if (mode == 'http') {
                return http.Response('', 302, headers: {'location': 'http://example.com/test.mp4'});
              }
              if (mode == 'page') return http.Response('page', 200, headers: {'content-type': 'text/html'});
              return http.Response.bytes(mode == 'short' ? media.sublist(0, 20) : media, 200);
            }),
          );
          await expectLater(
            job.save(
              files,
              title: 'test',
              video: 'https://example.org/file',
              subtitles: mode == 'sub' ? XFile.fromData(Uint8List(3)) : null,
              progress: (n, t) {
                if (mode == 'cancel') job.cancel();
              },
            ),
            throwsFormatException,
          );
          expect(await files.root.list().toList(), isEmpty);
        }
      },
    );
    test('Android resource filter leaves video alone and limits pages to known sites', () {
      expect(AdBlock.blocksResource(Uri.parse('https://cdn.example.org/video.mp4?ad=1')), isFalse);
      expect(AdBlock.blocksResource(Uri.parse('https://media.doubleclick.net/banner')), isTrue);
      expect(AdBlock.blocksResource(Uri.parse('https://cdn.example.org/ads/popup.js')), isTrue);
      expect(embedAllowed('https://vidsrc.to/embed'), isTrue);
      expect(embedAllowed('https://vidsrc.fake/embed'), isFalse);
      expect(embedAllowed('https://2embed.cc.invalid/embed'), isFalse);
      expect(playerNetworkMessage('net::ERR_CERT_AUTHORITY_INVALID'), contains('сертификат'));
      expect(playerNetworkMessage('net::ERR_NAME_NOT_RESOLVED'), contains('DNS'));
    });
  });
}
