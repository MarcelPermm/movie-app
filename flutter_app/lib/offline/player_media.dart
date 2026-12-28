import 'package:flutter/foundation.dart';

import '../core/ad_block.dart';
import 'catalog.dart';

/// Bounded, in-memory view of a single playback session. Seeing a request
/// does not imply the file can be saved. Never fetch or persist anything here.
class PlayerMedia extends ValueNotifier<DownloadOffer?> {
  PlayerMedia() : super(null);

  final _video = <String, VideoChoice>{};
  final _tracks = <String, CaptionChoice>{};

  static final _format = RegExp(r'\.(m3u8|mp4|m4v|webm|srt|vtt)$', caseSensitive: false);
  static final _skip = RegExp(
    r'(?:^|[\/_.-])(ads?|trailer|teaser|sample|preview|preroll|intro|promo|init|frag(?:ment)?\d*|seg(?:ment)?\d*|chunk\d*|audio|thumbs?|sprite)(?:[\/_.-]|$)',
    caseSensitive: false,
  );
  static final _host = RegExp(r'^(?:[a-z0-9-]+\.)+[a-z]{2,63}$');
  static final _language = RegExp(
    r'(?:^|[\/_.-])(ru|rus|russian|en|eng|english|es|spa|spanish)(?:[\/_.-]|$)',
    caseSensitive: false,
  );
  static const _languages = {
    'ru': 'ru',
    'rus': 'ru',
    'russian': 'ru',
    'en': 'en',
    'eng': 'en',
    'english': 'en',
    'es': 'es',
    'spa': 'es',
    'spanish': 'es',
  };
  static const _titles = {'ru': 'Русские', 'en': 'Английские', 'es': 'Испанские'};
  static final _quality = RegExp(
    r'(?:^|[\/_.-])(240|360|480|540|720|1080|1440|2160)p?(?:[\/_.-]|$)',
    caseSensitive: false,
  );

  void clear() {
    _video.clear();
    _tracks.clear();
    value = null;
  }

  void observe(Uri uri) {
    if (uri.scheme != 'https' ||
        uri.userInfo.isNotEmpty ||
        uri.port != 443 ||
        uri.hasFragment ||
        uri.toString().length > 4096 ||
        !_host.hasMatch(uri.host) ||
        const ['.local', '.localhost', '.internal', '.lan', '.home', '.arpa'].any(uri.host.endsWith)) {
      return;
    }
    final ext = _format.firstMatch(uri.path)?[1]?.toLowerCase();
    if (ext == null || AdBlock.blocksResource(uri) || _skip.hasMatch(uri.path)) return;
    final url = uri.toString();
    if (ext == 'srt' || ext == 'vtt') {
      final part = uri.queryParameters['lang'] ?? uri.queryParameters['language'] ?? uri.path;
      final language = _languages[_language.firstMatch(part)?[1]?.toLowerCase()] ?? 'und';
      if (_tracks.containsKey(language)) return;
      _tracks[language] = CaptionChoice(language, _titles[language] ?? 'Субтитры плеера', url);
    } else {
      if (_video.length >= 8 || _video.containsKey(url)) return;
      final format = ext == 'm3u8'
          ? 'HLS'
          : ext == 'webm'
          ? 'WebM'
          : 'MP4';
      final height = _quality.firstMatch(uri.path)?[1];
      final base = height == null ? format : '$format · ${height}p';
      final similar = _video.values.where((v) => v.title == base || v.title.startsWith('$base №')).length;
      _video[url] = VideoChoice(similar == 0 ? base : '$base №${similar + 1}', url);
    }
    if (_video.isNotEmpty) {
      value = DownloadOffer('', _video.values.toList(), _tracks.values.toList(), source: VideoSource.player);
    }
  }
}
