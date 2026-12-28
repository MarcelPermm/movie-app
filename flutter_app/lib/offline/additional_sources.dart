part of 'catalog.dart';

String? _imdb(Object? value) => value is String && RegExp(r'^tt[0-9]{7,10}$').hasMatch(value) ? value : null;

bool _archiveId(Object? value) =>
    value is String && RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9_.-]{0,99}$').hasMatch(value);

String _words(String title) =>
    title.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ').trim();
int? _year(dynamic value) => int.tryParse(RegExp(r'^\d{4}').firstMatch('$value')?[0] ?? '');
int? _positive(dynamic value) {
  final n = int.tryParse('$value');
  return n != null && n > 0 ? n : null;
}

bool _fullLength(DownloadTarget t, dynamic duration) {
  final seconds = double.tryParse('$duration');
  if (seconds == null || !seconds.isFinite || seconds < 30) return false;
  final expected = (t.minutes ?? 0) * 60;
  return expected > 0 ? (seconds - expected).abs() <= 40 + expected * .05 : seconds >= 300;
}

bool _publicUrl(Uri? u, String host) =>
    u != null &&
    u.scheme == 'https' &&
    u.host == host &&
    u.port == 443 &&
    u.userInfo.isEmpty &&
    !u.hasFragment;

const _codes = {
  'eng': 'en',
  'spa': 'es',
  'rus': 'ru',
  'ita': 'it',
  'deu': 'de',
  'ger': 'de',
  'fra': 'fr',
  'fre': 'fr',
  'ukr': 'uk',
  'por': 'pt',
  'jpn': 'ja',
  'zho': 'zh',
  'kor': 'ko',
};

extension _AdditionalSources on DownloadCatalog {
  /// Separate from video discovery: also works for a user-selected copy of a film.
  Future<List<CaptionChoice>> _subtitles(DownloadTarget t, String id) async {
    final path = t.series ? 'series/$id:${t.season}:${t.episode}' : 'movie/$id';
    final response = await _get(Uri.https('opensubtitles-v3.strem.io', '/subtitles/$path.json'));
    final links = <String, Set<String>>{};
    for (final entry in (response['subtitles'] as List).whereType<Map>()) {
      final code = _codes[entry['lang']] ?? entry['lang'];
      if (!_preferred.contains(code)) continue;
      if (t.series &&
          ((_positive(entry['season']) ?? t.season) != t.season ||
              (_positive(entry['episode']) ?? t.episode) != t.episode)) {
        continue;
      }
      final url = Uri.tryParse(entry['url']?.toString() ?? '');
      if (url == null ||
          !RegExp(r'^subs\d*\.strem\.io$').hasMatch(url.host) ||
          !_publicUrl(url, url.host) ||
          url.pathSegments.length < 2) {
        continue;
      }
      (links[code] ??= {}).add(url.toString());
    }
    return [
      for (final code in _preferred)
        if (links[code] case final urls?)
          CaptionChoice(
            code,
            _labels[code]!,
            urls.first,
            external: true,
            alternatives: urls.skip(1).take(2).toList(),
          ),
    ];
  }

  /// Match films from the studio's own channel, never a federated mirror.
  Future<DownloadOffer?> _studio(DownloadTarget t) async {
    const host = 'video.blender.org';
    const channel = 'blender_open_movies';
    final index = await _get(Uri.https(host, '/api/v1/video-channels/$channel/videos', {'count': '100'}));
    final title = _words(t.originalTitle!);
    bool matches(Map entry) {
      final name = (entry['name'] ?? '').toString();
      final year = _year(entry['originallyPublishedAt'] ?? entry['publishedAt']);
      return title.isNotEmpty &&
          year == t.year &&
          _fullLength(t, entry['duration']) &&
          !RegExp(r'\b(teaser|trailer|making of)\b', caseSensitive: false).hasMatch(name) &&
          (_words(name) == title || _words(name.split(RegExp(r'\s[–-]\s')).first) == title);
    }

    final id = (index['data'] as List).whereType<Map>().where(matches).firstOrNull?['uuid'];
    if (id is! String || !RegExp(r'^[0-9a-f-]{36}$').hasMatch(id)) return null;
    final data = await _get(Uri.https(host, '/api/v1/videos/$id'));
    if (data['uuid'] != id ||
        !matches(data) ||
        data['downloadEnabled'] != true ||
        data['channel']?['name'] != channel ||
        data['channel']?['host'] != host) {
      return null;
    }
    final videos = <int, VideoChoice>{};
    for (final file in (data['files'] as List).whereType<Map>()) {
      final height = _positive(file['resolution']?['id']);
      final size = _positive(file['size']);
      if (height == null || size == null) continue;
      final u = Uri.tryParse(file['fileUrl']?.toString() ?? '');
      if (!_publicUrl(u, host) || u!.path != '/object-storage/web_videos/$id-$height.mp4') continue;
      final label = '${file['resolution']['label']}';
      videos[height] = VideoChoice(
        RegExp(r'^[0-9]{2,4}p$').hasMatch(label) ? label : '${height}p',
        u.toString(),
        bytes: size,
      );
    }
    if (videos.isEmpty) return null;
    final tracks = <String, CaptionChoice>{};
    final captions = await _get(Uri.https(host, '/api/v1/videos/$id/captions'));
    for (final file in (captions['data'] as List).whereType<Map>()) {
      final code = file['language']?['id'];
      final url = Uri.tryParse(file['fileUrl']?.toString() ?? '');
      if (code is! String ||
          !RegExp(r'^[a-z]{2,3}$').hasMatch(code) ||
          !_publicUrl(url, host) ||
          !url!.path.startsWith('/object-storage/captions/') ||
          !url.path.endsWith('-$code.vtt')) {
        continue;
      }
      tracks[code] = CaptionChoice(code, _labels[code] ?? code, url.toString());
    }
    final heights = videos.keys.toList()..sort((a, b) => b.compareTo(a));
    return DownloadOffer(
      id,
      [for (final h in heights) videos[h]!],
      _sortedTracks(tracks.values.toList()),
      source: VideoSource.studio,
    );
  }

  // Search only with public release metadata. The localized display title can
  // be user-entered, and is intentionally never sent to the search provider.
  Future<Set<String>> _archiveSearch(DownloadTarget t) async {
    final title = _words(t.originalTitle ?? '');
    if (title.length < 2 || title.length > 150 || t.year == null || (t.minutes ?? 0) <= 0) return {};
    String pad(int n) => n.toString().padLeft(2, '0');
    final term = t.series ? '$title s${pad(t.season!)}e${pad(t.episode!)}' : title;
    final response = await _get(
      Uri.https('archive.org', '/advancedsearch.php', {
        'q': 'title:"$term" AND mediatype:movies AND licenseurl:* AND year:${t.year}',
        'fl[]': ['identifier', 'title'],
        'rows': '6',
        'output': 'json',
      }),
    );
    return {
      for (final row in (response['response']['docs'] as List).whereType<Map>())
        if (_archiveId(row['identifier']) && _archiveTitle(t, row['title'])) row['identifier'] as String,
    };
  }

  bool _archiveTitle(DownloadTarget t, dynamic value) {
    final title = _words(t.originalTitle ?? '');
    final name = _words('$value');
    if (title.isEmpty || RegExp(r'\b(trailer|teaser|excerpt|clip|sample|promo)\b').hasMatch(name)) {
      return false;
    }
    if (!t.series) return name == title || name == '$title ${t.year}';
    if (!name.startsWith('$title ')) return false;
    final episode = RegExp(r'^s(\d{1,3})e(\d{1,4})(?: |$)').firstMatch(name.substring(title.length + 1));
    return episode != null && int.parse(episode[1]!) == t.season && int.parse(episode[2]!) == t.episode;
  }

  Future<DownloadOffer?> _archive(DownloadTarget t, String id, {required bool linked}) async {
    final data = await _get(Uri.https('archive.org', '/metadata/$id'));
    final meta = data['metadata'];
    if (meta is! Map ||
        meta['identifier'] != id ||
        meta['mediatype'] != 'movies' ||
        meta['access-restricted-item'] == 'true' ||
        meta['access-restricted-item'] == true ||
        data['is_dark'] == true ||
        data['is_dark'] == 'true') {
      return null;
    }
    if (!linked && (!_archiveTitle(t, meta['title']) || _year(meta['year'] ?? meta['date']) != t.year)) {
      return null;
    }
    final license = Uri.tryParse('${meta['licenseurl']}');
    if (license == null ||
        !{'http', 'https'}.contains(license.scheme) ||
        license.host != 'creativecommons.org' ||
        !RegExp(
          r'^/(?:licenses/by(?:-nc)?(?:-sa|-nd)?|publicdomain/(?:zero|mark))/\d\.\d/?$',
        ).hasMatch(license.path)) {
      return null;
    }
    final files = (data['files'] as List).whereType<Map>().where((f) {
      final name = f['name'];
      return name is String &&
          name.length <= 230 &&
          !RegExp(r'[/\\\x00-\x1f]').hasMatch(name) &&
          f['private'] != true &&
          f['private'] != 'true' &&
          !RegExp(r'\b(trailer|teaser|excerpt|clip|sample|promo)\b').hasMatch(_words(name));
    });
    String url(String name) => Uri.https('archive.org', '/download/$id/$name').toString();
    final videos = <int, VideoChoice>{};
    final stems = <String>{};
    for (final f in files) {
      final name = f['name'] as String;
      final height = _positive(f['height']);
      final size = _positive(f['size']);
      if (!RegExp(r'\.(mp4|webm)$', caseSensitive: false).hasMatch(name) ||
          !_fullLength(t, f['length']) ||
          height == null ||
          size == null) {
        continue;
      }
      final stem = name.replaceFirst(RegExp(r'(?:\.ia)?\.[^.]+$'), '');
      if (t.series && !linked && !_archiveTitle(t, stem)) continue;
      stems.add(stem);
      videos[height] = VideoChoice('${height}p', url(name), bytes: size);
    }
    // Disallow multi-feature items where we can't identify the exact cut.
    if (videos.isEmpty || stems.length != 1) return null;
    final tracks = <String, CaptionChoice>{};
    for (final f in files) {
      final name = f['name'] as String;
      if (!name.startsWith('${stems.single}.')) continue;
      final sub = RegExp(
        r'^(?:([a-z]{2,3})\.)?(?:srt|vtt)$',
      ).firstMatch(name.substring(stems.single.length + 1).toLowerCase());
      if (sub == null) continue;
      final code = _codes[sub[1]] ?? sub[1] ?? 'und';
      tracks[code] = CaptionChoice(code, _labels[code] ?? (code == 'und' ? 'Субтитры' : code), url(name));
    }
    final heights = videos.keys.toList()..sort((a, b) => b.compareTo(a));
    return DownloadOffer(
      id,
      [for (final h in heights) videos[h]!],
      _sortedTracks(tracks.values.toList()),
      source: VideoSource.archive,
    );
  }
}
