import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movie_app/core/ad_block.dart';
import 'package:movie_app/core/player_page.dart';
import 'package:movie_app/offline/library.dart';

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
