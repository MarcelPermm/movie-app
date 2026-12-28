import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movie_app/offline/catalog.dart';

void main() {
  http.Response reply(Object o) => http.Response.bytes(utf8.encode(jsonEncode(o)), 200);
  const domain = 'https://upload.wikimedia.org/wikipedia/commons/a/a1/';
  const file = 'My Film.webm';

  test('Find movie and present only complete, directly downloadable variants and matching tracks', () async {
    final queries = <String>[];
    final catalog = DownloadCatalog(
      client: MockClient((request) async {
        expect(request.followRedirects, isFalse);
        expect(request.headers.containsKey('authorization'), isFalse);
        expect(request.url.toString(), isNot(contains('private')));
        if (request.url.host == 'query.wikidata.org') {
          queries.add(request.url.queryParameters['query']!);
          return reply({
            'results': {
              'bindings': [
                {
                  'file': {'value': 'http://commons.wikimedia.org/wiki/Special:FilePath/My%20Film.webm'},
                },
                {
                  'file': {
                    'value': 'http://commons.wikimedia.org/wiki/Special:FilePath/My%20Film%20trailer.webm',
                  },
                },
                {
                  'file': {'value': 'http://elsewhere.org/wiki/Special:FilePath/My%20Film.webm'},
                },
              ],
            },
          });
        }
        expect(request.url.host, 'commons.wikimedia.org');
        expect(request.url.queryParameters['titles'], 'File:$file');
        return reply({
          'query': {
            'pages': [
              {
                'title': 'File:$file',
                'videoinfo': [
                  {
                    'duration': 602,
                    'height': 1080,
                    'mime': 'video/webm',
                    'size': 22222222,
                    'url': '${domain}Film.webm?utm_source=foo',
                    'derivatives': [
                      {
                        'src': '${domain}Film.480.webm',
                        'type': 'video/webm; codecs="vp9, opus"',
                        'transcodekey': '480p.vp9.webm',
                        'bandwidth': 800000,
                      },
                      {
                        'src': 'https://example.org/film.mp4',
                        'type': 'video/mp4',
                        'transcodekey': '720p.mp4',
                      },
                      {
                        'src': '${domain}Film.m3u8',
                        'type': 'application/x-mpegURL',
                        'transcodekey': '360p.m3u8',
                      },
                    ],
                    'timedtext': [
                      for (final code in ['es', 'en', 'ru', 'fr'])
                        {
                          'src':
                              'https://commons.wikimedia.org/w/api.php?action=timedtext&lang=$code&title=File%3AMy_Film.webm&trackformat=vtt',
                          'srclang': code,
                          'kind': 'subtitles',
                        },
                      {
                        'src':
                            'https://commons.wikimedia.org/w/api.php?action=timedtext&lang=tr&title=File%3ADifferent.webm&trackformat=vtt',
                        'srclang': 'tr',
                        'kind': 'subtitles',
                      },
                    ],
                  },
                ],
              },
            ],
          },
        });
      }),
    );
    addTearDown(catalog.close);
    final match = await catalog.find(const DownloadTarget(100, 'private', minutes: 10));
    expect(queries.single, contains('wdt:P4947 "100"'));
    expect(match!.videos.map((e) => e.title), ['Оригинал · 1080p', '480p']);
    expect(match.videos.first.url, '${domain}Film.webm');
    expect(match.tracks.map((e) => e.language), ['ru', 'en', 'es', 'fr']);
    expect(match.tracks.first.title, 'Русские');
    expect(await catalog.find(const DownloadTarget(100, 'private', minutes: 90)), isNull);
  });
  test('An episode never falls back to a movie with the same number', () async {
    final queries = <String>[];
    final catalog = DownloadCatalog(
      client: MockClient((r) async {
        queries.add(r.url.queryParameters['query']!);
        return reply({
          'results': {'bindings': []},
        });
      }),
    );
    addTearDown(catalog.close);
    const target = DownloadTarget(123, 'test', season: 4, episode: 7);
    expect(await catalog.find(target), isNull);
    expect(queries.single, contains('P4983 "123"'));
    expect(queries.single, contains('P1545 "4"'));
    expect(queries.single, contains('P1545 "7"'));
    expect(queries.single, isNot(contains('P4947')));
  });

  test('Catalogue connection errors do not masquerade as unavailable movies', () async {
    final catalog = DownloadCatalog(client: MockClient((r) async => http.Response('', 503)));
    addTearDown(catalog.close);
    await expectLater(catalog.find(const DownloadTarget(123, 'movie')), throwsFormatException);
  });

  test('Dune 3 with only community captions never turns into a video offer', () async {
    final catalog = DownloadCatalog(
      client: MockClient((r) async {
        expect(r.url.toString(), isNot(contains('private')));
        expect(r.headers.containsKey('authorization'), isFalse);
        switch (r.url.host) {
          case 'query.wikidata.org':
            return reply({
              'results': {'bindings': []},
            });
          case 'archive.org':
            expect(r.url.path, '/advancedsearch.php');
            return reply({
              'response': {
                'docs': [
                  {'title': 'Dune Part Three Trailer', 'identifier': 'trailer'},
                  {'title': 'Dune Part Three', 'identifier': '../wrong'},
                ],
              },
            });
          case 'video.blender.org':
            return reply({'data': []});
          case 'opensubtitles-v3.strem.io':
            expect(r.url.path, '/subtitles/movie/tt31378509.json');
            return reply({
              'subtitles': [
                for (final id in [1, 2, 2, 3, 4]) {'lang': 'eng', 'url': 'https://subs5.strem.io/en/$id'},
                {'lang': 'rus', 'url': 'https://subs5.strem.io.evil.org/en/1'},
                {'lang': 'spa', 'url': 'https://subs5.strem.io/en/5'},
              ],
            });
        }
        fail('Unexpected network request');
      }),
    );
    addTearDown(catalog.close);
    final results = await catalog.search(
      const DownloadTarget(
        1170608,
        'private',
        originalTitle: 'Dune: Part Three',
        minutes: 150,
        year: 2026,
        imdbId: 'tt31378509',
      ),
    );
    expect(results.offers, isEmpty);
    expect(results.unavailable, isEmpty);
    expect(results.subtitles.map((t) => t.language), ['en', 'es']);
    expect(results.subtitles.first.alternatives.length, 2);
  });

  test(
    'Studio files require the exact film, official channel, allowed downloads and a trusted host',
    () async {
      const id = 'a69d68a5-a0e0-4a80-9d66-49f093c97aaf';
      var enabled = true;
      final data = {
        'name': 'Sprite Fright - Open Movie by Blender Studio',
        'uuid': id,
        'duration': 630,
        'originallyPublishedAt': '2021-10-29',
      };
      final catalog = DownloadCatalog(
        client: MockClient((r) async {
          if (r.url.host == 'query.wikidata.org') return http.Response('', 503);
          if (r.url.host == 'archive.org') {
            return reply({
              'response': {'docs': []},
            });
          }
          expect(r.url.host, 'video.blender.org');
          if (r.url.path.contains('video-channels')) {
            return reply({
              'data': [
                {...data, 'name': 'Sprite Fright - Trailer', 'uuid': 'wrong'},
                {...data, 'duration': 120, 'uuid': 'wrong'},
                data,
              ],
            });
          }
          if (r.url.path.endsWith('/captions')) {
            return reply({
              'data': [
                {
                  'language': {'id': 'es'},
                  'fileUrl': 'https://video.blender.org/object-storage/captions/test-es.vtt',
                },
                {
                  'language': {'id': 'ru'},
                  'fileUrl': 'https://evil.org/track-ru.vtt',
                },
              ],
            });
          }
          expect(r.url.path, '/api/v1/videos/$id');
          return reply({
            ...data,
            'downloadEnabled': enabled,
            'channel': {'host': 'video.blender.org', 'name': 'blender_open_movies'},
            'files': [
              for (final host in ['video.blender.org', 'localhost'])
                {
                  'resolution': {'id': 804, 'label': '1080p'},
                  'size': 1000000,
                  'fileUrl': 'https://$host/object-storage/web_videos/$id-804.mp4',
                },
            ],
          });
        }),
      );
      addTearDown(catalog.close);
      const target = DownloadTarget(891761, 'movie', year: 2021, minutes: 11, originalTitle: 'Sprite Fright');
      final result = await catalog.search(target);
      expect(result.unavailable, ['Wikidata']);
      final item = result.offers.single;
      expect(item.source, VideoSource.studio);
      expect(item.videos.single.title, '1080p');
      expect(Uri.parse(item.videos.single.url).host, 'video.blender.org');
      expect(item.tracks.single.language, 'es');
      enabled = false;
      expect((await catalog.search(target)).offers, isEmpty);
    },
  );

  test(
    'Archive series require matching episode, duration and license. Native tracks take priority',
    () async {
      var licensed = true;
      final catalog = DownloadCatalog(
        client: MockClient((r) async {
          if (r.url.host == 'query.wikidata.org') {
            return reply({
              'results': {
                'bindings': [
                  {
                    'imdb': {'value': 'tt1234567'},
                  },
                ],
              },
            });
          }
          if (r.url.host == 'opensubtitles-v3.strem.io') {
            expect(r.url.path, '/subtitles/series/tt1234567:2:3.json');
            return reply({
              'subtitles': [
                {'lang': 'eng', 'url': 'https://subs5.strem.io/en/55', 'episode': 3},
                {'lang': 'rus', 'url': 'https://subs5.strem.io/en/21', 'episode': 4},
              ],
            });
          }
          expect(r.url.host, 'archive.org');
          if (r.url.path == '/advancedsearch.php') {
            expect(r.url.queryParameters['q'], contains('show s02e03'));
            return reply({
              'response': {
                'docs': [
                  {'identifier': 'incorrect', 'title': 'Show S02E04'},
                  {'identifier': 'match', 'title': 'Show S02E03'},
                ],
              },
            });
          }
          expect(r.url.path, '/metadata/match');
          return reply({
            'metadata': {
              'identifier': 'match',
              'title': 'Show S02E03',
              'year': 2024,
              'mediatype': 'movies',
              if (licensed) 'licenseurl': 'https://creativecommons.org/licenses/by/4.0/',
            },
            'files': [
              for (final name in ['Show S02E03.mp4', 'Show S02E04.mp4', 'Show S02E03 trailer.mp4'])
                {'name': name, 'height': '720', 'length': '1210.5', 'size': '424242'},
              {'name': 'Show S02E03.ia.mp4', 'height': '480', 'length': '14', 'size': '3300'},
              {'name': 'Show S02E03.en.srt'},
              {'name': 'Show S02E04.es.srt'},
            ],
          });
        }),
      );
      addTearDown(catalog.close);
      const target = DownloadTarget(
        425,
        'Шоу',
        originalTitle: 'Show',
        year: 2024,
        minutes: 20,
        season: 2,
        episode: 3,
      );
      final result = await catalog.search(target);
      expect(result.unavailable, isEmpty);
      expect(result.offers.single.videos.single.url, 'https://archive.org/download/match/Show%20S02E03.mp4');
      expect(result.subtitles.single.language, 'en');
      expect(result.forOffer(result.offers.single).single.external, isFalse);
      licensed = false;
      expect((await catalog.search(target)).offers, isEmpty);
    },
  );
}
