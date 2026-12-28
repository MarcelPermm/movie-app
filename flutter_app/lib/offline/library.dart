import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../learning/captions.dart';
import 'browser_download.dart';
import 'catalog.dart';
import 'site_download.dart';

part 'hls_vod.dart';

String asVtt(String text) {
  String number(int n, int length) => n.toString().padLeft(length, '0');
  String time(int ms) =>
      '${number(ms ~/ 3600000, 2)}:${number(ms ~/ 60000 % 60, 2)}:${number(ms ~/ 1000 % 60, 2)}.${number(ms % 1000, 3)}';
  const escape = HtmlEscape(HtmlEscapeMode.element);
  final cues = SubtitleFile.parse(
    text,
  ).lines.map((c) => '${time(c.from)} --> ${time(c.until)}\n${escape.convert(c.text)}\n\n').join();
  return 'WEBVTT\n\n$cues';
}

String _id() => base64Url.encode(List.generate(18, (_) => Random.secure().nextInt(256)));

class SavedTrack {
  final String language, label;
  const SavedTrack(this.language, this.label);
}

class SavedMovie {
  final Directory folder;
  final String title, mime;
  final int bytes;
  final bool captions;
  final String? mediaKey, sourceFile;
  final VideoSource source;
  final List<SavedTrack> tracks;
  const SavedMovie(
    this.folder,
    this.title,
    this.mime,
    this.bytes,
    this.captions, {
    this.mediaKey,
    this.sourceFile,
    this.source = VideoSource.commons,
    this.tracks = const [],
  });
  File get video => File('${folder.path}/media');
  File get subs => trackFile(0);
  File trackFile(int index) => File('${folder.path}/${_captionFile(index)}');
  List<SavedTrack> get availableTracks => tracks.isNotEmpty
      ? tracks
      : captions
      ? const [SavedTrack('und', 'Субтитры')]
      : const [];
  String get languages =>
      tracks.isEmpty ? 'Субтитры' : tracks.map((t) => t.language.toUpperCase()).join(' · ');
  String get size => bytes >= 1073741824
      ? '${(bytes / 1073741824).toStringAsFixed(2)} ГБ'
      : '${(bytes / 1048576).toStringAsFixed(1)} МБ';
}

/// Checks exact lengths, container signatures, seek support and local caption
/// files. No Internet access. Codec support still depends on the device.
enum TripReadiness {
  ready('Готово к поездке'),
  noCaptions('Видео готово · без субтитров'),
  badCaptions('Проверьте субтитры'),
  badVideo('Видео не читается');

  const TripReadiness(this.label);
  final String label;
}

Future<TripReadiness> checkLocalMovie(SavedMovie movie) async {
  OfflineHost? host;
  HttpClient? client;
  try {
    if (movie.bytes < 32 || await movie.video.length() != movie.bytes) return TripReadiness.badVideo;
    final local = await OfflineHost.start(movie);
    host = local;
    final http = HttpClient()
      ..connectionTimeout = const Duration(seconds: 3)
      ..findProxy = (_) => 'DIRECT';
    client = http;
    Future<List<int>> range(int start, int end) async {
      final request = await http.getUrl(Uri.parse('${local.url}video'));
      request.followRedirects = false;
      request.headers.set(HttpHeaders.rangeHeader, 'bytes=$start-$end');
      final response = await request.close();
      if (response.statusCode != 206 || response.contentLength != end - start + 1) {
        throw const FormatException();
      }
      return response.expand((part) => part).toList();
    }

    final header = await range(0, 11).timeout(const Duration(seconds: 4));
    if (header.length != 12 || _videoType(header) != movie.mime) return TripReadiness.badVideo;
    final tail = await range(movie.bytes - 16, movie.bytes - 1).timeout(const Duration(seconds: 4));
    if (tail.length != 16) return TripReadiness.badVideo;
    if (!movie.captions) return TripReadiness.noCaptions;
    try {
      for (var i = 0; i < movie.availableTracks.length; i++) {
        final file = movie.trackFile(i);
        if (await file.length() > 5000000 || SubtitleFile.parse(await file.readAsString()).lines.isEmpty) {
          return TripReadiness.badCaptions;
        }
      }
    } catch (_) {
      return TripReadiness.badCaptions;
    }
    return TripReadiness.ready;
  } catch (_) {
    return TripReadiness.badVideo;
  } finally {
    client?.close(force: true);
    await host?.close();
  }
}

String _captionFile(int i) => i == 0 ? 'subtitles.vtt' : 'subtitles-$i.vtt';

class MovieFiles {
  // The profile and the lazy cinema tab may already both be mounted.
  static final changes = ValueNotifier<int>(0);
  final Directory root;
  MovieFiles(this.root);
  static Future<MovieFiles> forUser(int user) async =>
      MovieFiles(Directory('${(await getApplicationSupportDirectory()).path}/offline-$user'));
  Future<List<SavedMovie>> list() async {
    final items = <SavedMovie>[];
    if (!await root.exists()) return items;
    await for (final dir in root.list(followLinks: false)) {
      if (dir is! Directory || dir.path.endsWith('.partial')) continue;
      try {
        final info = jsonDecode(await File('${dir.path}/info.json').readAsString());
        final item = SavedMovie(
          dir,
          info['title'],
          info['mime'],
          info['bytes'],
          info['captions'],
          mediaKey: info['mediaKey'],
          sourceFile: info['sourceFile'],
          source:
              VideoSource.values.where((s) => s.name == info['source']).firstOrNull ?? VideoSource.commons,
          tracks: [
            for (final t in (info['tracks'] as List? ?? const [])) SavedTrack(t['language'], t['label']),
          ],
        );
        if (await item.video.length() != item.bytes) continue;
        if (item.captions && !await item.subs.exists()) continue;
        items.add(item);
      } catch (_) {
        continue;
      }
    }
    items.sort((a, b) => b.folder.path.compareTo(a.folder.path));
    return items;
  }

  Future<void> remove(SavedMovie item) async {
    if (item.folder.parent.path != root.path || await FileSystemEntity.isLink(item.folder.path)) {
      throw StateError('Unexpected folder');
    }
    await item.folder.delete(recursive: true);
    changes.value++;
  }
}

Uri fileLink(String text) {
  final uri = Uri.tryParse(text.trim());
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      uri.hasFragment) {
    throw const FormatException('Нужна прямая HTTPS-ссылка на файл.');
  }
  return uri;
}

/// User-selected files and explicit HTTPS file links only. No cookies,
/// playlists, automatic redirects or page credentials are stored.
class MovieTransfer {
  final http.Client _client;
  final SiteDownload _site;
  MovieTransfer({http.Client? client, SiteDownload? site})
    : _client = client ?? http.Client(),
      _site = site ?? SiteDownload();
  bool stopped = false;
  BrowserVideo? _receiving;
  void cancel() {
    stopped = true;
    _receiving?.cancel();
    _site.cancel();
    _client.close();
  }

  void _check() {
    if (stopped) throw const FormatException('Загрузка отменена');
  }

  Future<(int?, Stream<List<int>>)> _open(
    Object input, {
    bool externalTrack = false,
    bool directOnly = false,
  }) async {
    _check();
    if (input is XFile) return (await input.length(), input.openRead());
    var uri = fileLink(input as String);
    final origin = uri.host;
    for (int redirect = 0; redirect <= 4; redirect++) {
      final archive = origin == 'archive.org' && uri.host.endsWith('.archive.org');
      final controlled = {
        'archive.org',
        'video.blender.org',
        'upload.wikimedia.org',
        'commons.wikimedia.org',
      }.contains(origin);
      if (externalTrack && !RegExp(r'^subs\d*\.strem\.io$').hasMatch(uri.host) ||
          (controlled || externalTrack) && (uri.port != 443 || (origin != uri.host && !archive))) {
        throw const FormatException('Источник перенаправил загрузку на посторонний сайт.');
      }
      final req = http.Request('GET', uri)..followRedirects = false;
      if (controlled || externalTrack) {
        req.headers['User-Agent'] = commonsAgent;
      }
      final res = await _client.send(req).timeout(const Duration(seconds: 30));
      if (res.statusCode == 200) {
        if ((res.headers['content-type'] ?? '').toLowerCase().contains('text/html')) {
          await res.stream.listen((_) {}).cancel();
          throw const FormatException('Это страница плеера. Для загрузки нужна ссылка на сам файл.');
        }
        return (res.contentLength, res.stream.timeout(const Duration(seconds: 40)));
      }
      await res.stream.listen((_) {}).cancel();
      final next = res.headers['location'];
      if (directOnly || !{301, 302, 303, 307, 308}.contains(res.statusCode) || next == null) {
        throw FormatException('Сайт не отдал файл (HTTP ${res.statusCode}).');
      }
      uri = fileLink(uri.resolve(next).toString());
    }
    throw const FormatException('Слишком много переадресаций.');
  }

  Future<String> _caption(Object input, {bool external = false, bool directOnly = false}) async {
    final (length, data) = await _open(input, externalTrack: external, directOnly: directOnly);
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in data) {
      _check();
      if (bytes.length + chunk.length > 2000000) throw const FormatException('Субтитры больше 2 МБ.');
      bytes.add(chunk);
    }
    if (length != null && bytes.length != length) {
      throw const FormatException('Субтитры загрузились не полностью.');
    }
    String text;
    try {
      text = utf8.decode(bytes.takeBytes());
    } on FormatException {
      throw const FormatException('Выберите субтитры в кодировке UTF-8.');
    }
    return asVtt(text);
  }

  /// Fetch and normalize one text track without writing the movie library.
  Future<String> subtitleVtt(CaptionChoice choice) async {
    try {
      return await _track(choice);
    } finally {
      _client.close();
    }
  }

  Future<String> _track(CaptionChoice choice, {bool fromPlayer = false}) async {
    if (!choice.external) return _caption(choice.url, directOnly: fromPlayer);
    for (final url in [choice.url, ...choice.alternatives]) {
      try {
        return await _caption(url, external: true).timeout(const Duration(seconds: 12));
      } on Exception {
        _check();
      }
    }
    throw FormatException('${choice.title} субтитры недоступны. Выберите другой язык или снимите отметку.');
  }

  Future<SavedMovie> save(
    MovieFiles files, {
    required String title,
    required Object video,
    Object? subtitles,
    int? expectedMinutes,
    String? mediaKey,
    String? sourceFile,
    VideoSource source = VideoSource.commons,
    List<CaptionChoice> tracks = const [],
    void Function(int bytes, int? total)? progress,
  }) async {
    final token = '${DateTime.now().microsecondsSinceEpoch}-${_id()}';
    final partial = Directory('${files.root.path}/$token.partial');
    try {
      if (title.trim().isEmpty) throw const FormatException('Укажите название.');
      await partial.create(recursive: true);
      if (tracks.length > 4 || tracks.isNotEmpty && subtitles != null) {
        throw const FormatException('Выберите до четырёх дорожек.');
      }
      final captions = subtitles != null || tracks.isNotEmpty;
      for (var index = 0; index < (subtitles != null ? 1 : tracks.length); index++) {
        final vtt = subtitles != null
            ? await _caption(subtitles)
            : await _track(tracks[index], fromPlayer: source == VideoSource.player);
        await File('${partial.path}/${_captionFile(index)}').writeAsString(vtt, flush: true);
      }
      int bytes = 0;
      String? mime;
      if (video is BrowserVideo) {
        _check();
        _receiving = video;
        final output = File('${partial.path}/media');
        await video.receive(output.absolute.path.replaceAll('/', Platform.pathSeparator), progress);
        _check();
        bytes = await output.length();
        if (bytes < 32 || video.bytes != null && bytes != video.bytes) {
          throw const FormatException('Видео загрузилось не полностью.');
        }
        mime = _videoType(await output.openRead(0, 12).expand((chunk) => chunk).toList());
      } else if (video is SiteVideo) {
        if (video.playlist case final uri?) {
          final lines = await _playlist(uri);
          if (lines.last != '#EXT-X-ENDLIST' ||
              lines.any((line) => line.startsWith('#EXT-X-MAP:')) ||
              !lines.any((line) => line.startsWith('#EXTINF:')) ||
              lines
                  .where((line) => !line.startsWith('#'))
                  .any((line) => !video.site.mediaHost(uri.resolve(line)))) {
            throw const FormatException(
              'Нужна открытая запись с видео и звуком. Попробуйте другое качество.',
            );
          }
        }
        bytes = await _site.download(video, partial, progress);
        mime = 'video/mp4';
      } else {
        final playlist = video is String && fileLink(video).path.toLowerCase().endsWith('.m3u8');
        final (int? length, Stream<List<int>> stream) = playlist
            ? (null, _hlsVideo(fileLink(video), expectedMinutes: expectedMinutes))
            : await _open(video, directOnly: source == VideoSource.player);
        final output = await File('${partial.path}/media').open(mode: FileMode.write);
        final prefix = <int>[];
        try {
          await for (final chunk in stream) {
            _check();
            if (mime == null) {
              prefix.addAll(chunk.take(12 - prefix.length));
              if (prefix.length >= 12) {
                mime = _videoType(prefix);
              }
            }
            await output.writeFrom(chunk);
            bytes += chunk.length;
            progress?.call(bytes, length);
          }
          await output.flush();
        } finally {
          await output.close();
        }
        _check();
        if (mime == null || bytes < 32 || (length != null && length != bytes)) {
          throw const FormatException('Видео загрузилось не полностью.');
        }
      }
      _check();
      await File('${partial.path}/info.json').writeAsString(
        jsonEncode({
          'title': title.trim(),
          'mime': mime,
          'bytes': bytes,
          'captions': captions,
          'mediaKey': ?mediaKey,
          'sourceFile': ?sourceFile,
          if (sourceFile != null) 'source': source.name,
          if (tracks.isNotEmpty)
            'tracks': [
              for (final t in tracks) {'language': t.language, 'label': t.title},
            ],
        }),
        flush: true,
      );
      _check();
      final ready = await partial.rename('${files.root.path}/$token');
      MovieFiles.changes.value++;
      return SavedMovie(
        ready,
        title.trim(),
        mime,
        bytes,
        captions,
        mediaKey: mediaKey,
        sourceFile: sourceFile,
        source: source,
        tracks: [for (final t in tracks) SavedTrack(t.language, t.title)],
      );
    } finally {
      _receiving = null;
      _client.close();
      if (await partial.exists()) await partial.delete(recursive: true);
    }
  }
}

String _videoType(List<int> prefix) {
  if (ascii.decode(prefix.sublist(4, 8), allowInvalid: true) == 'ftyp') return 'video/mp4';
  if (prefix[0] == 26 && prefix[1] == 69 && prefix[2] == 223 && prefix[3] == 163) return 'video/webm';
  throw const FormatException('Не удалось распознать MP4 или WebM. Проверьте ссылку на файл.');
}

/// WebView needs byte ranges for seeking. Each viewer has its own temporary
/// loopback URL. No filesystem path or remote page is accepted by this server.
class OfflineHost {
  final HttpServer _server;
  final String _prefix;
  final SavedMovie item;
  int _track = 0;
  int _delay = 0;
  int get track => _track;
  int get delay => _delay;
  File get _settings => File('${item.folder.path}/caption-settings.json');
  String get applyCaptions => 'window.setCaptions($_track, $_delay)';

  bool _valid(int index, int ms) => index >= -1 && index < item.availableTracks.length && ms.abs() <= 60000;

  Future<void> setCaptions(int index, int ms) async {
    if (!_valid(index, ms)) throw ArgumentError('Invalid caption selection');
    _track = index;
    _delay = ms;
    await _settings.writeAsString(jsonEncode([index, ms]), flush: true);
  }

  OfflineHost._(this._server, this._prefix, this.item);
  String get url => 'http://127.0.0.1:${_server.port}/$_prefix/';
  static Future<OfflineHost> start(SavedMovie movie) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final host = OfflineHost._(server, _id(), movie);
    if (movie.captions) {
      try {
        final saved = jsonDecode(await host._settings.readAsString());
        if (saved case [int index, int ms] when host._valid(index, ms)) {
          host._track = index;
          host._delay = ms;
        }
      } on FileSystemException {
        // The first play has no preferences yet.
      } on FormatException {
        // An interrupted settings write must not prevent offline playback.
      }
    }
    server.listen(host._serve);
    return host;
  }

  Future<void> close() async {
    await _server.close(force: true);
  }

  String get _trackTags {
    if (!item.captions) return '';
    const escape = HtmlEscape(HtmlEscapeMode.attribute);
    final tracks = item.availableTracks;
    return tracks.indexed
        .map((entry) {
          final (i, t) = entry;
          final src = i == 0 ? 'captions' : 'captions-$i';
          return '<track kind="subtitles" src="$src" srclang="${escape.convert(t.language)}" label="${escape.convert(t.label)}"${i == _track ? ' default' : ''}>';
        })
        .join('\n');
  }

  Future<void> _serve(HttpRequest req) async {
    final res = req.response;
    try {
      res.headers.set('Cache-Control', 'private, no-store');
      res.headers.set('X-Content-Type-Options', 'nosniff');
      final path = req.uri.path;
      if (!['HEAD', 'GET'].contains(req.method) ||
          req.headers.value('host') != '127.0.0.1:${_server.port}' ||
          !path.startsWith('/$_prefix/')) {
        res.statusCode = 404;
        return;
      }
      final resource = path.substring(_prefix.length + 2);
      if (resource.isEmpty) {
        res.headers.contentType = ContentType.html;
        res.headers.set(
          'Content-Security-Policy',
          "default-src 'none'; media-src 'self'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; frame-ancestors 'none'",
        );
        res.write('''<!doctype html><html lang="ru"><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<style>body{margin:0;background:#000;color:white;font:16px system-ui}video{width:100%;height:100vh;display:block}p{position:absolute;inset:32% 8% auto;text-align:center;line-height:1.5}::cue{background:#000b;color:white}</style>
<video id="movie" controls playsinline autoplay preload="auto">
$_trackTags</video>
<p hidden id="error">Устройство не поддерживает этот формат видео. Попробуйте MP4 с видео H.264 и звуком AAC.</p>
<script>
const v=document.getElementById('movie');
v.onerror=()=>document.getElementById('error').hidden=false;
const original=new WeakMap();
let delay=0;
function sync(track) {
  if(!track.cues) return;
  for(const cue of Array.from(track.cues)){
    if(!delay && !original.has(cue)) continue;
    if(!original.has(cue)) original.set(cue,[cue.startTime,cue.endTime]);
    const [start,end]=original.get(cue);
    const from=Math.max(0,start+delay), to=Math.max(0,end+delay);
    if(cue.startTime!==from) cue.startTime=from;
    if(cue.endTime!==to) cue.endTime=to;
  }
}
for(const el of v.querySelectorAll('track')) el.onload=()=>sync(el.track);
window.setCaptions=(index,ms)=>{
  delay=ms/1000;
  Array.from(v.textTracks).forEach((track,i)=>{
    track.mode=i===index?'showing':'disabled';
    if(i===index) sync(track);
  });
};
v.addEventListener('loadedmetadata',()=>{ $applyCaptions; },{once:true});
v.src='video';
</script></html>''');
        return;
      }
      final captionIndex = resource == 'captions'
          ? 0
          : int.tryParse(RegExp(r'^captions-(\d+)$').firstMatch(resource)?[1] ?? '');
      if (captionIndex != null && captionIndex < max(1, item.tracks.length) && item.captions) {
        res.headers.contentType = ContentType('text', 'vtt', charset: 'utf-8');
        await res.addStream(item.trackFile(captionIndex).openRead());
        return;
      }
      if (resource != 'video') {
        res.statusCode = 404;
        return;
      }
      final bytes = item.bytes;
      res.headers.set('Accept-Ranges', 'bytes');
      res.headers.set('Content-Type', item.mime);
      int start = 0, end = bytes - 1;
      final range = req.headers.value('range');
      if (range != null) {
        final match = RegExp(r'^bytes=(\d*)-(\d*)$').firstMatch(range);
        if (match != null) {
          final a = match[1]!, b = match[2]!;
          if (a.isEmpty) {
            start = max(0, bytes - (int.tryParse(b) ?? 0));
          } else {
            start = int.tryParse(a) ?? bytes;
            if (b.isNotEmpty) end = min(end, int.tryParse(b) ?? -1);
          }
        }
        if (match == null || start > end || start >= bytes) {
          res.statusCode = 416;
          res.headers.set('Content-Range', 'bytes */$bytes');
          return;
        }
        res.statusCode = 206;
        res.headers.set('Content-Range', 'bytes $start-$end/$bytes');
      }
      res.contentLength = end - start + 1;
      if (req.method != 'HEAD') await res.addStream(item.video.openRead(start, end + 1));
    } catch (_) {
      // Seeking cancels an in-flight response when the browser starts a new one.
    } finally {
      try {
        await res.close();
      } catch (_) {}
    }
  }
}
