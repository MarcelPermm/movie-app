import 'dart:convert';

import 'package:http/http.dart' as http;

part 'additional_sources.dart';

/// A catalogue ID alone is ambiguous: movies and shows share a number space.
class DownloadTarget {
  final int id;
  final String title;
  final String? originalTitle, imdbId;
  final int? season, episode, minutes, year;
  const DownloadTarget(
    this.id,
    this.title, {
    this.season,
    this.episode,
    this.minutes,
    this.year,
    this.originalTitle,
    this.imdbId,
  }) : assert((season == null) == (episode == null));

  bool get series => season != null;
  String get key => series ? 'tv/$id/$season/$episode' : 'movie/$id';
  String get name => series ? '$title · Сезон $season · Серия $episode' : title;
}

class CaptionChoice {
  final String language, title, url;
  final List<String> alternatives;
  final bool external;
  const CaptionChoice(
    this.language,
    this.title,
    this.url, {
    this.alternatives = const [],
    this.external = false,
  });
}

class VideoChoice {
  final String title, url;
  final int? bytes;
  const VideoChoice(this.title, this.url, {this.bytes});
}

enum VideoSource {
  player('Из плеера'),
  commons('Wikimedia Commons'),
  studio('Blender Studio'),
  archive('Internet Archive');

  const VideoSource(this.label);
  final String label;
  Uri credits(String file) => switch (this) {
    player => throw StateError('Player URLs are not stored'),
    commons => Uri.https('commons.wikimedia.org', '/wiki/File:$file'),
    studio => Uri.https('video.blender.org', '/videos/watch/$file'),
    archive => Uri.https('archive.org', '/details/$file'),
  };
}

class DownloadOffer {
  final String file;
  final List<VideoChoice> videos;
  final List<CaptionChoice> tracks;
  final VideoSource source;
  const DownloadOffer(this.file, this.videos, this.tracks, {this.source = VideoSource.commons});
  Uri get credits => source.credits(file);
}

class DownloadResults {
  final List<DownloadOffer> offers;
  final List<CaptionChoice> subtitles;
  final List<String> unavailable;
  const DownloadResults({this.offers = const [], this.subtitles = const [], this.unavailable = const []});

  List<CaptionChoice> forOffer(DownloadOffer offer) {
    final native = offer.tracks.map((t) => t.language).toSet();
    return _sortedTracks([...offer.tracks, ...subtitles.where((t) => !native.contains(t.language))]);
  }
}

const _preferred = ['ru', 'en', 'es'];
const _labels = {
  'ru': 'Русские',
  'en': 'Английские',
  'es': 'Испанские',
  'de': 'Немецкие',
  'fr': 'Французские',
  'it': 'Итальянские',
  'uk': 'Украинские',
  'pt': 'Португальские',
  'ja': 'Японские',
  'zh': 'Китайские',
  'ko': 'Корейские',
};
const commonsAgent = 'MonkeyApp/1.0 (https://github.com/MarcelPermm/movie-app)';

List<CaptionChoice> _sortedTracks(List<CaptionChoice> tracks) {
  int rank(String key) => _preferred.contains(key) ? _preferred.indexOf(key) : 3;
  return tracks..sort((a, b) {
    final diff = rank(a.language).compareTo(rank(b.language));
    return diff == 0 ? a.language.compareTo(b.language) : diff;
  });
}

/// Only query public catalogues after "Скачать". No user ID, tokens, cookies,
/// library contents or playback URLs are included in metadata requests.
class DownloadCatalog {
  DownloadCatalog({http.Client? client}) : _client = client ?? http.Client();
  final http.Client _client;
  void close() => _client.close();

  Future<Map> _get(Uri url) async {
    final request = http.Request('GET', url)
      ..followRedirects = false
      ..headers.addAll({'User-Agent': commonsAgent, 'Accept': 'application/json'});
    final response = await _client.send(request);
    if (response.statusCode != 200) {
      await response.stream.listen((_) {}).cancel();
      throw const FormatException();
    }
    final bytes = <int>[];
    await for (final part in response.stream) {
      if (bytes.length + part.length > 1500000) throw const FormatException();
      bytes.addAll(part);
    }
    final json = jsonDecode(utf8.decode(bytes));
    if (json is! Map || json.containsKey('error')) throw const FormatException();
    return json;
  }

  Future<DownloadOffer?> find(DownloadTarget target) async {
    final result = await search(target);
    if (result.offers.isEmpty && result.unavailable.isNotEmpty) throw const FormatException();
    return result.offers.firstOrNull;
  }

  /// When the player already has the file, don't wait for unrelated catalogues.
  Future<DownloadResults> captionsFor(DownloadTarget target) async {
    final known = _imdb(target.imdbId);
    final id = known ?? (await _ids(target).timeout(const Duration(seconds: 10))).imdb;
    if (id == null) return const DownloadResults();
    final tracks = await _subtitles(target, id).timeout(const Duration(seconds: 10));
    return DownloadResults(subtitles: tracks);
  }

  Future<DownloadResults> search(DownloadTarget target) async {
    if (target.id <= 0 || (target.series && ((target.season ?? 0) < 1 || (target.episode ?? 0) < 1))) {
      return const DownloadResults();
    }
    final failed = <String>{};
    Future<T?> check<T>(String name, Future<T?> Function() lookup) async {
      try {
        return await lookup().timeout(const Duration(seconds: 10));
      } on Exception {
        failed.add(name);
      } on TypeError {
        failed.add(name);
      }
      return null;
    }

    final ids = check('Wikidata', () => _ids(target));
    final matches = <Future<DownloadOffer?>>[];
    if (!target.series && target.originalTitle != null && target.year != null && target.minutes != null) {
      matches.add(check(VideoSource.studio.label, () => _studio(target)));
    }
    final archiveSearch = check(VideoSource.archive.label, () => _archiveSearch(target));
    final knownImdb = _imdb(target.imdbId);
    Future<List<CaptionChoice>?> captions(String id) => check('OpenSubtitles', () => _subtitles(target, id));
    var tracks = knownImdb == null ? null : captions(knownImdb);
    final linked = await ids;
    if (linked != null) {
      if (linked.imdb != null) tracks ??= captions(linked.imdb!);
      if (linked.names.isNotEmpty) {
        matches.add(check(VideoSource.commons.label, () => _commons(target, linked.names)));
      }
    }
    final archives = {...?linked?.archives, ...?await archiveSearch};
    for (final id in archives.take(3)) {
      matches.add(
        check(
          VideoSource.archive.label,
          () => _archive(target, id, linked: linked?.archives.contains(id) ?? false),
        ),
      );
    }
    final offers = (await Future.wait(matches)).whereType<DownloadOffer>().toList();
    int rank(DownloadOffer o) => (o.tracks.any((t) => t.language == 'ru') ? 1000 : 0) + o.tracks.length;
    offers.sort((a, b) => rank(b).compareTo(rank(a)));
    final seen = <VideoSource>{};
    final subtitles = await tracks;
    return DownloadResults(
      offers: offers.where((o) => seen.add(o.source)).toList(),
      subtitles: subtitles ?? const [],
      unavailable: failed.toList(),
    );
  }

  Future<({Set<String> names, Set<String> archives, String? imdb})> _ids(DownloadTarget target) async {
    final filter = target.series
        ? '''
?show wdt:P4983 "${target.id}".
OPTIONAL { ?show wdt:P345 ?imdb. }
OPTIONAL {
?season p:P179 [ps:P179 ?show; pq:P1545 "${target.season}"].
?item p:P4908 [ps:P4908 ?season; pq:P1545 "${target.episode}"].'''
        : '?item wdt:P4947 "${target.id}". OPTIONAL { ?item wdt:P345 ?imdb. } OPTIONAL {';
    final query =
        'SELECT DISTINCT ?file ?archive ?imdb WHERE { $filter { ?item wdt:P10 ?file. } UNION { ?item wdt:P724 ?archive. } } } LIMIT 8';
    final matches = await _get(
      Uri.https('query.wikidata.org', '/sparql', {'format': 'json', 'query': query}),
    ).timeout(const Duration(seconds: 13));
    final names = <String>{};
    final archives = <String>{};
    String? imdb;
    for (final row in matches['results']['bindings'] as List) {
      imdb ??= _imdb(row['imdb']?['value']);
      final archive = row['archive']?['value'];
      if (_archiveId(archive)) archives.add(archive);
      if (row['file']?['value'] is! String) continue;
      final link = Uri.tryParse(row['file']['value'] as String);
      if (link == null ||
          link.host != 'commons.wikimedia.org' ||
          !link.path.startsWith('/wiki/Special:FilePath/')) {
        continue;
      }
      final name = link.pathSegments.last.replaceAll('_', ' ');
      if (name.length > 240 ||
          name.contains('|') ||
          !RegExp(r'\.(?:webm|ogv|mp4|ogg)$', caseSensitive: false).hasMatch(name)) {
        continue;
      }
      if (RegExp(r'\b(trailer|teaser|clip|excerpt|трейлер|отрывок)\b', caseSensitive: false).hasMatch(name)) {
        continue;
      }
      names.add('File:$name');
    }
    return (names: names, archives: archives, imdb: imdb);
  }

  Future<DownloadOffer?> _commons(DownloadTarget target, Set<String> names) async {
    final response = await _get(
      Uri.https('commons.wikimedia.org', '/w/api.php', {
        'action': 'query',
        'prop': 'videoinfo',
        'format': 'json',
        'formatversion': '2',
        'viprop': 'url|size|derivatives|timedtext|mime',
        'titles': names.join('|'),
      }),
    ).timeout(const Duration(seconds: 13));
    final offers = <DownloadOffer>[];
    for (final page in response['query']['pages'] as List) {
      if (page['videoinfo'] is! List || (page['videoinfo'] as List).isEmpty) continue;
      final info = page['videoinfo'][0] as Map;
      final duration = (info['duration'] as num?)?.toDouble() ?? 0;
      final expected = (target.minutes ?? 0) * 60;
      // P10 can refer to a short clip, a trailer or a different cut.
      if (duration <= 0 || (expected > 0 && (duration - expected).abs() > expected * 0.18 + 35)) continue;
      if (expected == 0 && duration < 300) continue;
      final variants = <int, VideoChoice>{};
      for (final item in (info['derivatives'] as List? ?? const [])) {
        final type = item['type']?.toString().split(';').first;
        final src = _media(item['src']);
        final quality = RegExp(r'^(\d+)p\.').firstMatch(item['transcodekey']?.toString() ?? '')?[1];
        if (src == null || quality == null || !{'video/webm', 'video/mp4'}.contains(type)) continue;
        final bandwidth = item['bandwidth'];
        variants[int.parse(quality)] = VideoChoice(
          '${quality}p',
          src,
          bytes: bandwidth is num && bandwidth > 0 ? (bandwidth * duration / 8).round() : null,
        );
      }
      final original = _media(info['url']);
      final h = info['height'];
      if (original != null && h is int && h > 0 && {'video/webm', 'video/mp4'}.contains(info['mime'])) {
        variants.putIfAbsent(h, () => VideoChoice('Оригинал · ${h}p', original, bytes: info['size'] as int?));
      }
      if (variants.isEmpty) continue;
      final keys = variants.keys.toList()..sort((a, b) => b.compareTo(a));
      final tracks = <String, CaptionChoice>{};
      for (final row in (info['timedtext'] as List? ?? const [])) {
        final code = row['srclang'];
        if (code is! String || !RegExp(r'^[a-zA-Z]{2,3}(-[a-zA-Z0-9]{2,8})*$').hasMatch(code)) continue;
        if (row['kind'] != 'subtitles' && row['kind'] != 'captions') continue;
        final uri = Uri.tryParse(row['src']?.toString() ?? '');
        if (uri == null ||
            uri.scheme != 'https' ||
            uri.host != 'commons.wikimedia.org' ||
            uri.userInfo.isNotEmpty ||
            uri.port != 443 ||
            uri.path != '/w/api.php' ||
            uri.queryParameters['action'] != 'timedtext' ||
            uri.queryParameters['lang'] != code ||
            uri.queryParameters['trackformat'] != 'vtt' ||
            uri.queryParameters['title']?.replaceAll('_', ' ') != page['title']) {
          continue;
        }
        final base = code.split('-').first;
        final name = _labels[base];
        final label = name == null
            ? row['label']?.toString() ?? code
            : code == base
            ? name
            : '$name · $code';
        tracks[code] = CaptionChoice(code, label, uri.toString());
      }
      offers.add(
        DownloadOffer((page['title'] as String).substring(5), [
          for (final q in keys) variants[q]!,
        ], _sortedTracks(tracks.values.toList())),
      );
    }
    offers.sort((a, b) => b.tracks.length.compareTo(a.tracks.length));
    return offers.firstOrNull;
  }

  static String? _media(dynamic value) {
    if (value is! String) return null;
    final u = Uri.tryParse(value);
    if (u == null ||
        u.scheme != 'https' ||
        u.host != 'upload.wikimedia.org' ||
        u.port != 443 ||
        u.userInfo.isNotEmpty ||
        !u.path.startsWith('/wikipedia/commons/') ||
        !RegExp(r'\.(mp4|webm)$', caseSensitive: false).hasMatch(u.path)) {
      return null;
    }
    return u.replace(query: '').toString().split('?').first;
  }
}
