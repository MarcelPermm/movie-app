import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:http/http.dart' as http;

import '../learning/captions.dart';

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

class SavedMovie {
  final Directory folder;
  final String title, mime;
  final int bytes;
  final bool captions;
  const SavedMovie(this.folder, this.title, this.mime, this.bytes, this.captions);
  File get video => File('${folder.path}/media');
  File get subs => File('${folder.path}/subtitles.vtt');
  String get size => bytes >= 1073741824
      ? '${(bytes / 1073741824).toStringAsFixed(2)} ГБ'
      : '${(bytes / 1048576).toStringAsFixed(1)} МБ';
}

class MovieFiles {
  final Directory root;
  MovieFiles(this.root);
  Future<List<SavedMovie>> list() async {
    final items = <SavedMovie>[];
    if (!await root.exists()) return items;
    await for (final dir in root.list(followLinks: false)) {
      if (dir is! Directory || dir.path.endsWith('.partial')) continue;
      try {
        final info = jsonDecode(await File('${dir.path}/info.json').readAsString());
        final item = SavedMovie(dir, info['title'], info['mime'], info['bytes'], info['captions']);
        if (await item.video.length() == item.bytes && (!item.captions || await item.subs.exists())) {
          items.add(item);
        }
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
  MovieTransfer({http.Client? client}) : _client = client ?? http.Client();
  bool stopped = false;
  void cancel() {
    stopped = true;
    _client.close();
  }

  void _check() {
    if (stopped) throw const FormatException('Загрузка отменена');
  }

  Future<(int?, Stream<List<int>>)> _open(Object input) async {
    _check();
    if (input is XFile) return (await input.length(), input.openRead());
    var uri = fileLink(input as String);
    for (int redirect = 0; redirect <= 4; redirect++) {
      final req = http.Request('GET', uri)..followRedirects = false;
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
      if (!{301, 302, 303, 307, 308}.contains(res.statusCode) || next == null) {
        throw FormatException('Сайт не отдал файл (HTTP ${res.statusCode}).');
      }
      uri = fileLink(uri.resolve(next).toString());
    }
    throw const FormatException('Слишком много переадресаций.');
  }

  Future<SavedMovie> save(
    MovieFiles files, {
    required String title,
    required Object video,
    Object? subtitles,
    void Function(int bytes, int? total)? progress,
  }) async {
    final token = '${DateTime.now().microsecondsSinceEpoch}-${_id()}';
    final partial = Directory('${files.root.path}/$token.partial');
    try {
      if (title.trim().isEmpty) throw const FormatException('Укажите название.');
      await partial.create(recursive: true);
      if (subtitles != null) {
        final (_, data) = await _open(subtitles);
        final bytes = BytesBuilder(copy: false);
        await for (final chunk in data) {
          _check();
          if (bytes.length + chunk.length > 2000000) throw const FormatException('Субтитры больше 2 МБ.');
          bytes.add(chunk);
        }
        String text;
        try {
          text = utf8.decode(bytes.takeBytes());
        } on FormatException {
          throw const FormatException('Выберите субтитры в кодировке UTF-8.');
        }
        await File('${partial.path}/subtitles.vtt').writeAsString(asVtt(text), flush: true);
      }
      final (length, stream) = await _open(video);
      final output = await File('${partial.path}/media').open(mode: FileMode.write);
      int bytes = 0;
      String? mime;
      final prefix = <int>[];
      try {
        await for (final chunk in stream) {
          _check();
          if (mime == null) {
            prefix.addAll(chunk.take(12 - prefix.length));
            if (prefix.length >= 12) {
              if (ascii.decode(prefix.sublist(4, 8), allowInvalid: true) == 'ftyp') {
                mime = 'video/mp4';
              } else if (prefix[0] == 26 && prefix[1] == 69 && prefix[2] == 223 && prefix[3] == 163) {
                mime = 'video/webm';
              } else {
                throw const FormatException('Не удалось распознать MP4 или WebM. Проверьте ссылку на файл.');
              }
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
      await File('${partial.path}/info.json').writeAsString(
        jsonEncode({'title': title.trim(), 'mime': mime, 'bytes': bytes, 'captions': subtitles != null}),
        flush: true,
      );
      _check();
      final ready = await partial.rename('${files.root.path}/$token');
      return SavedMovie(ready, title.trim(), mime, bytes, subtitles != null);
    } finally {
      _client.close();
      if (await partial.exists()) await partial.delete(recursive: true);
    }
  }
}

/// WebView needs byte ranges for seeking. Each viewer has its own temporary
/// loopback URL. No filesystem path or remote page is accepted by this server.
class OfflineHost {
  final HttpServer _server;
  final String _prefix;
  final SavedMovie item;
  OfflineHost._(this._server, this._prefix, this.item);
  String get url => 'http://127.0.0.1:${_server.port}/$_prefix/';
  static Future<OfflineHost> start(SavedMovie movie) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final host = OfflineHost._(server, _id(), movie);
    server.listen(host._serve);
    return host;
  }

  Future<void> close() async {
    await _server.close(force: true);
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
        res.write(
          '''<!doctype html><html lang="ru"><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<style>body{margin:0;background:#000;color:white;font:16px system-ui}video{width:100%;height:100vh;display:block}p{position:absolute;inset:32% 8% auto;text-align:center;line-height:1.5}::cue{background:#000b;color:white}</style>
<video id="movie" controls playsinline preload="metadata">
${item.captions ? '<track kind="subtitles" src="captions" label="Субтитры" default>' : ''}</video>
<p hidden id="error">Устройство не поддерживает этот формат видео. Попробуйте MP4 с видео H.264 и звуком AAC.</p>
<script>const v=document.getElementById('movie');v.onerror=()=>document.getElementById('error').hidden=false;v.src='video';</script></html>''',
        );
        return;
      }
      if (resource == 'captions' && item.captions) {
        res.headers.contentType = ContentType('text', 'vtt', charset: 'utf-8');
        await res.addStream(item.subs.openRead());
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
