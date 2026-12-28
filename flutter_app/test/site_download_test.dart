import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/offline/site_download.dart';
import 'package:movie_app/offline/catalog.dart';
import 'package:movie_app/offline/video_site.dart';

void main() {
  const movie = DownloadTarget(1, 'Фильм', minutes: 90);
  final vk = Uri.parse('https://vkvideo.ru/video-10_45');
  final rt = Uri.parse('https://rutube.ru/video/0123456789abcdef0123456789abcdef/');
  final f = <String, Object?>{
    'height': 720,
    'format_id': 'url720',
    'protocol': 'https',
    'ext': 'mp4',
    'url': 'https://vk10.vkuser.net/stream?temporary=example',
  };
  final data = <String, Object?>{
    'id': '-10_45',
    'extractor': 'vk',
    'duration': 5400,
    'formats': [f],
  };

  test('Только идентификаторы открытых записей без ключей доступа', () {
    expect(VideoSite.parse('https://vk.com/video_ext.php?oid=-10&id=45&hash=removed')?.$2, vk);
    expect(VideoSite.parse('https://rutube.ru/play/embed/0123456789abcdef0123456789abcdef/?foo=1')?.$2, rt);
    expect(
      VideoSite.parse('https://ok.ru/videoembed/271?fromTime=17')?.$2.toString(),
      'https://ok.ru/video/271',
    );
    expect(
      VideoSite.parse('https://dai.ly/xyz6789?t=34')?.$2.toString(),
      'https://www.dailymotion.com/video/xyz6789',
    );
    expect(VideoSite.parse('https://vkvideo.ru/video_ext.php?oid=..&id=45'), isNull);
    expect(VideoSite.parse('https://ok.ru.example.org/video/1'), isNull);
    expect(VideoSite.parse('https://dai.ly/--extra-args'), isNull);
  });
  test('VK · прямые MP4 без расширения, сортировка, без временной ссылки', () {
    final offer = VideoSite.vk.formats(vk, movie, {
      ...data,
      'formats': [
        f,
        f,
        {...f, 'height': 1080, 'format_id': 'url1080'},
      ],
    })!;
    expect(offer.videos.map((v) => v.title), ['1080p', '720p']);
    expect(offer.videos.first.url, vk.toString());
    expect((offer.videos.last as SiteVideo).format, 'url720');
    expect(offer.source, VideoSource.player);
  });
  test('VK · английские субтитры с CDN записи, без чужих адресов и списков сегментов', () {
    final offer = VideoSite.vk.formats(vk, movie, {
      ...data,
      'subtitles': {
        'en-US': [
          {'ext': 'vtt', 'url': 'https://bad.test/en.vtt'},
          {'ext': 'vtt', 'url': 'https://cdn.vkuser.net/en.vtt'},
        ],
        'en': [
          {'ext': 'srt', 'url': 'https://cdn.vkuser.net/en.srt'},
        ],
        'es': [
          {'ext': 'm3u8', 'url': 'https://cdn.vkuser.net/es.m3u8'},
        ],
        'ru': [
          {'ext': 'srt', 'url': 'http://cdn.vkuser.net/ru.srt'},
        ],
      },
    })!;
    expect(offer.tracks.single.language, 'en');
    expect(offer.tracks.single.url, 'https://cdn.vkuser.net/en.vtt');
    expect(offer.tracks.single.external, isFalse);
  });
  test('Ограниченные записи, эфиры и отдельные дорожки не предлагаются', () {
    for (final value in [
      {'id': '56'},
      {'extractor': 'generic'},
      {'is_live': true},
      {'has_drm': true},
      {'availability': 'private'},
      {'availability': 'needs_auth'},
      {'_type': 'playlist'},
    ]) {
      expect(VideoSite.vk.formats(vk, movie, {...data, ...value}), isNull);
    }
    for (final value in [
      {'format_id': 'best/other'},
      {'acodec': 'none'},
      {'vcodec': 'none'},
      {'has_drm': true},
      {'url': 'http://vkuser.net/file'},
      {'url': 'https://vkuser.net.bad.test/file'},
      {'protocol': 'http_dash_segments'},
    ]) {
      expect(
        VideoSite.vk.formats(vk, movie, {
          ...data,
          'formats': [
            {...f, ...value},
          ],
        }),
        isNull,
      );
    }
    expect(() => VideoSite.vk.formats(vk, movie, {...data, 'duration': 101}), throwsFormatException);
  });
  test('RUTUBE · варианты HLS только с явной отметкой об отсутствии DRM', () {
    final hls = {
      ...f,
      'protocol': 'm3u8_native',
      'format_id': 'default-44-0',
      'url': 'https://river-1.rutube.ru/master.m3u8',
    };
    final row = {...data, 'id': rt.pathSegments[1], 'extractor': 'rutube'};
    expect(
      VideoSite.rutube.formats(rt, movie, {
        ...row,
        'formats': [hls],
      }),
      isNull,
    );
    final offer = VideoSite.rutube.formats(rt, movie, {
      ...row,
      'formats': [
        {...hls, 'has_drm': false},
      ],
    })!;
    expect((offer.videos.single as SiteVideo).playlist?.host, 'river-1.rutube.ru');
  });
  test('ОК · профиль hd без высоты и только с CDN сервиса', () {
    final offer = VideoSite.ok.formats(Uri.parse('https://ok.ru/video/55'), movie, {
      ...data,
      'id': '55',
      'extractor': 'Odnoklassniki',
      'formats': [
        {...f, 'height': null, 'url': 'https://vd11.okcdn.ru/short', 'format_id': 'hd'},
      ],
    });
    expect(offer?.videos.single.title, '720p');
  });
}
