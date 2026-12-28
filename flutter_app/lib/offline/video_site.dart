import 'catalog.dart';
import 'player_media.dart';

enum VideoSite {
  vk('VK Видео', 'vkvideo.ru'),
  rutube('RUTUBE', 'rutube.ru'),
  ok('ОК Видео', 'ok.ru'),
  daily('Dailymotion', 'www.dailymotion.com');

  const VideoSite(this.title, this.host);
  final String title, host;

  Uri search(DownloadTarget target) {
    final name = target.title.replaceAll(RegExp(r'[«»":,!?·–—\s]+'), ' ').trim();
    final query = target.series
        ? '$name сезон ${target.season} серия ${target.episode}'
        : [name, ?target.year].join(' ');
    final q = Uri.encodeComponent(query);
    final path = switch (this) {
      vk => '/search?q=$q',
      rutube => '/search/?query=$q',
      ok => '/video/search?st.query=$q',
      daily => '/search/$q/videos',
    };
    return Uri.parse('https://$host$path');
  }

  bool owns(Uri uri) =>
      _secure(uri) &&
      (this == daily
          ? const {'dailymotion.com', 'www.dailymotion.com', 'm.dailymotion.com'}.contains(uri.host)
          : uri.host == host || uri.host == 'www.$host' || uri.host == 'm.$host');

  static bool _secure(Uri uri) =>
      uri.scheme == 'https' && uri.port == 443 && uri.userInfo.isEmpty && uri.toString().length <= 4096;

  /// Only public IDs may leave the web view. Never reuse a share link's query,
  /// access key, fragment or arbitrary redirect target.
  Uri? video(Uri uri) {
    if (!_secure(uri)) return null;
    if (this == ok) {
      if (!owns(uri)) return null;
      final id = RegExp(r'^/video(?:embed)?/(\d{1,20})/?$').firstMatch(uri.path)?[1];
      return id == null ? null : Uri.https(host, '/video/$id');
    }
    if (this == daily) {
      final short = uri.host == 'dai.ly';
      if (!short && !owns(uri)) return null;
      final id =
          (short
                  ? RegExp(r'^/([a-zA-Z0-9]{5,14})/?$')
                  : RegExp(r'^/(?:embed/)?video/([a-zA-Z0-9]{5,14})(?:_[^/]*)?/?$'))
              .firstMatch(uri.path)?[1];
      return id == null ? null : Uri.https(host, '/video/$id');
    }
    if (this == rutube) {
      if (!owns(uri)) return null;
      final id = RegExp(r'^/(?:video|play/embed)/([a-f0-9]{32})/?$').firstMatch(uri.path)?[1];
      return id == null ? null : Uri.https(host, '/video/$id/');
    }
    if (!owns(uri) && !const {'vk.com', 'www.vk.com', 'm.vk.com', 'vk.ru', 'm.vk.ru'}.contains(uri.host)) {
      return null;
    }
    String path;
    try {
      if (uri.path == '/video_ext.php') {
        final owner = uri.queryParameters['oid'];
        final id = uri.queryParameters['id'];
        if (!RegExp(r'^-?\d{1,15}$').hasMatch(owner ?? '') || !RegExp(r'^\d{1,15}$').hasMatch(id ?? '')) {
          return null;
        }
        return Uri.https(host, '/video${owner}_$id');
      }
      path = uri.queryParameters['z']?.split('/').first ?? uri.path;
    } on FormatException {
      return null;
    }
    final id = RegExp(r'^/?(video-?\d+_\d+)/?$').firstMatch(path)?[1];
    return id == null ? null : Uri.https(host, '/$id');
  }

  static (VideoSite, Uri)? parse(String input) {
    final uri = Uri.tryParse(input.trim());
    if (uri == null) return null;
    for (final site in values) {
      final page = site.video(uri);
      if (page != null) return (site, page);
    }
    return null;
  }

  bool mediaHost(Uri uri) {
    if (this == ok) return _secure(uri) && (owns(uri) || uri.host.endsWith('.okcdn.ru'));
    if (this == daily) return _secure(uri) && (owns(uri) || uri.host.endsWith('.dmcdn.net'));
    final domains = this == vk
        ? const [
            'vkvideo.ru',
            'vk.com',
            'vk.ru',
            'vkuser.net',
            'vkuservideo.net',
            'vk-cdn.net',
            'okcdn.ru',
            'userapi.com',
          ]
        : const ['rutube.ru', 'rtbcdn.ru', 'rutubelist.ru'];
    return _secure(uri) && domains.any((d) => uri.host == d || uri.host.endsWith('.$d'));
  }

  /// No traffic sniffing. Only visible download links on the chosen page or a
  /// single visible media element with a known, matching runtime are candidates.
  DownloadOffer? files(Uri page, DownloadTarget target, List rows) {
    if (video(page) == null) return null;
    final media = PlayerMedia();
    try {
      for (final row in rows.take(12)) {
        if (row is! List || row.length != 3 || row[1] is! String) continue;
        final uri = Uri.tryParse(row[1] as String);
        if (uri == null || !mediaHost(uri)) continue;
        if (row[0] == 'video' && row[2] is num && _matchesTime(target, row[2])) {
          media.observe(uri);
        } else if (row[0] == 'download') {
          media.observe(uri);
        }
      }
      return media.value;
    } finally {
      media.dispose();
    }
  }

  static bool _matchesTime(DownloadTarget target, num seconds) {
    final minutes = target.minutes;
    return minutes != null &&
        minutes > 0 &&
        seconds > 0 &&
        (seconds - 60 * minutes).abs() <= (minutes * 3).clamp(15, 480);
  }

  static String _words(String text) =>
      text.toLowerCase().replaceAll(RegExp(r'[^\p{L}\d]+', unicode: true), ' ').trim();
  static final _clock = RegExp(r'(?:^|[^\d:])((?:(\d{1,2}):)?(\d{1,2}):([0-5]\d))(?![:\d])');
  static final _extra = RegExp(
    r'трейлер|тизер|пересказ|краткое содержание|разбор|обзор|реакция|trailer|teaser|recap|review',
  );

  /// Results are hints, not a guarantee of title, rights, or availability.
  Map<Uri, String> matches(DownloadTarget target, List rows) {
    final hits = <Uri, String>{};
    final titles = [target.title, ?target.originalTitle].map(_words).where((s) => s.isNotEmpty);
    for (final row in rows.take(80)) {
      if (row is! List || row.length != 2 || row[0] is! String || row[1] is! String) continue;
      final location = Uri.tryParse(row[0]);
      final url = location == null ? null : video(location);
      if (url == null || hits.containsKey(url)) continue;
      final text = row[1] as String;
      final words = ' ${_words(text)} ';
      if (!titles.any((s) => words.contains(' $s ')) || _extra.hasMatch(words)) continue;
      if (target.series) {
        final s = target.season, e = target.episode;
        final season = '(?:сезон 0*$s|0*$s сезон)';
        final episode = '(?:серия 0*$e|0*$e серия)';
        if (!RegExp(' (?:s0*$s ?e0*$e|$season $episode) ').hasMatch(words)) continue;
      } else if (target.year != null && !words.contains(' ${target.year} ')) {
        continue;
      }
      final time = _clock.firstMatch(text);
      if (time == null) continue;
      final seconds = int.parse(time[2] ?? '0') * 3600 + int.parse(time[3]!) * 60 + int.parse(time[4]!);
      if (!_matchesTime(target, seconds)) continue;
      hits[url] = time[1]!;
      if (hits.length == 4) break;
    }
    return hits;
  }
}

// Public links and rendered HTML only. Do not read cookies, internal objects,
// network logs or encrypted/opaque streams. Return the current page in the same
// snapshot so a single-page navigation cannot attach an old file to a new page.
const videoSiteSnapshot = r'''
(() => {
  const visible = e => e.getClientRects().length && getComputedStyle(e).visibility === 'visible';
  const page = location.href;
  const rows = [];
  if (/^\/(?:video\/)?search(?:\/|$)/.test(location.pathname) && !new URL(page).searchParams.has('z')) {
    for (const a of document.links) {
      if (!/^\/video(?:-?\d+_\d+|\/[0-9a-zA-Z]+\/?)$/.test(a.pathname) || !visible(a)) continue;
      const label = a.pathname.startsWith('/video/') ? a.parentElement?.parentElement : a;
      rows.push([a.href, (label?.innerText || a.innerText || '').slice(0,220)]);
      if (rows.length >= 80) break;
    }
  } else if (/^\/video/.test(location.pathname) || new URL(page).searchParams.has('z')) {
    if (/автор убрал это видео из открытого доступа|видео (?:недоступно|удалено)|доступ к видео ограничен/i.test(document.title)) {
      return {page,rows,unavailable:true};
    }
    const players = Array.from(document.querySelectorAll('video')).filter(visible);
    if (players.some(v => v.mediaKeys || v.controlsList?.contains('nodownload'))) {
      return {page,rows,restricted:true};
    } else {
      for (const a of document.querySelectorAll('a[download][href]')) {
        if (visible(a) && /^https:/.test(a.href)) rows.push(['download',a.href,0]);
        if (rows.length >= 8) break;
      }
      const v = players[0];
      if (players.length === 1 && /^https:/.test(v.currentSrc) && isFinite(v.duration)) {
        rows.push(['video',v.currentSrc,v.duration]);
      }
    }
  }
  return {page,rows};
})()
''';
