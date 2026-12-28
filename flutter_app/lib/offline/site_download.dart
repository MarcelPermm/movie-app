import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import 'catalog.dart';
import 'video_site.dart';

/// The command line only ever receives the canonical public page. Temporary
/// media URLs are never sent between accounts or stored with the movie.
class SiteVideo extends VideoChoice {
  final VideoSite site;
  final String format;
  final Uri? playlist;

  const SiteVideo._(super.title, super.url, this.site, this.format, this.playlist, {super.bytes});
}

extension SiteFormats on VideoSite {
  String get extractor => switch (this) {
    VideoSite.vk => 'vk',
    VideoSite.rutube => 'rutube',
    VideoSite.ok => 'odnoklassniki',
    VideoSite.daily => 'dailymotion',
  };

  DownloadOffer? formats(Uri page, DownloadTarget target, Map data) {
    if (video(page) != page ||
        data['extractor']?.toString().toLowerCase() != extractor ||
        data['_type'] != null && data['_type'] != 'video' ||
        data['is_live'] == true ||
        data['has_drm'] == true ||
        !const {null, 'public'}.contains(data['availability']) ||
        !const {null, 'not_live', 'was_live'}.contains(data['live_status'])) {
      return null;
    }
    final id = this == VideoSite.vk
        ? page.path.substring('/video'.length)
        : page.pathSegments.lastWhere((s) => s.isNotEmpty);
    if (data['id']?.toString() != id || data['formats'] is! List) return null;
    final seconds = data['duration'];
    if (seconds is! num || !seconds.isFinite || seconds <= 0) return null;
    final expected = (target.minutes ?? 0) * 60;
    if (expected > 0 && (seconds - expected).abs() > 40 + expected * .05) {
      throw const FormatException('Длительность отличается от карточки. Проверьте фильм или серию.');
    }
    final choices = <int, SiteVideo>{};
    for (final f in (data['formats'] as List).whereType<Map>()) {
      final code = f['format_id'];
      // OK returns named MP4 profiles without dimensions and separate HLS renditions.
      const okHeight = {
        'mobile': 144,
        'lowest': 240,
        'low': 360,
        'sd': 480,
        'hd': 720,
        'full': 1080,
        'quad': 1440,
        'ultra': 2160,
      };
      final height = f['height'] ?? (this == VideoSite.ok ? okHeight[code] : null);
      if (height is! int ||
          height < 90 ||
          height > 4320 ||
          code is! String ||
          !RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]{0,80}$').hasMatch(code) ||
          f['ext'] != 'mp4' ||
          f['acodec'] == 'none' ||
          f['vcodec'] == 'none' ||
          !const {null, false}.contains(f['has_drm']) ||
          f['url'] is! String) {
        continue;
      }
      final uri = Uri.tryParse(f['url']);
      if (uri == null || !mediaHost(uri) || uri.hasFragment) continue;
      final hls = f['protocol'] == 'm3u8_native';
      if (!hls && f['protocol'] != 'https') continue;
      if (hls && (f['has_drm'] != false || !uri.path.toLowerCase().endsWith('.m3u8'))) continue;
      final old = choices[height];
      if (old != null && (old.playlist == null || (hls && !owns(uri)))) continue;
      final size = f['filesize'];
      choices[height] = SiteVideo._(
        '${height}p',
        page.toString(),
        this,
        code,
        hls ? uri : null,
        bytes: size is int && size > 0 ? size : null,
      );
    }
    if (choices.isEmpty) return null;
    final keys = choices.keys.toList()..sort((a, b) => b.compareTo(a));
    final tracks = <CaptionChoice>[];
    final subtitles = data['subtitles'];
    if (subtitles is Map) {
      const names = {'en': 'Английские', 'ru': 'Русские', 'es': 'Испанские'};
      for (final entry in subtitles.entries) {
        final code = entry.key.toString().toLowerCase().split(RegExp('[-_]')).first;
        final label = names[code];
        if (label == null || entry.value is! List || tracks.any((t) => t.language == code)) continue;
        for (final file in (entry.value as List).whereType<Map>()) {
          if (!const {'srt', 'vtt'}.contains(file['ext']) || file['url'] is! String) continue;
          final url = Uri.tryParse(file['url']);
          if (url == null || !mediaHost(url) || url.hasFragment) continue;
          tracks.add(CaptionChoice(code, label, url.toString()));
          break;
        }
      }
    }
    return DownloadOffer('', [for (final k in keys) choices[k]!], tracks, source: VideoSource.player);
  }
}

/// Isolated app helpers. No shell, user configs, plugins, login, browser
/// cookies or arbitrary extraction sites. Files are staged in the app's own
/// partial directory and only promoted by MovieTransfer after verification.
class SiteDownload {
  final Directory tools;
  SiteDownload({Directory? tools})
    : tools = tools ?? Directory('${File(Platform.resolvedExecutable).parent.path}/movie-tools');
  bool get available => Platform.isAndroid || Platform.isWindows && File(_binary('yt-dlp')).existsSync();
  String _binary(String name) => '${tools.absolute.path}/$name.exe';
  static const _androidTools = MethodChannel('monkey/offline/tools');

  Future<Process> _start(String name, List<String> args, String? working) async {
    if (!Platform.isAndroid) {
      return Process.start(_binary(name), args, workingDirectory: working, runInShell: false);
    }
    final mux = name == 'ffmpeg';
    const failed = FormatException(
      'Не удалось подготовить загрузчик. Проверьте свободное место на телефоне.',
    );
    try {
      final paths = await _androidTools.invokeMapMethod<String, String>('prepare', mux);
      if (_cancelled) throw const FormatException('Загрузка отменена');
      if (paths == null) throw failed;
      final bin = paths['bin']!, python = paths['python']!, ffmpeg = paths['ffmpeg']!;
      // Only the signed APK's native library directory can supply executables.
      // Run without a shell and share output, timeouts and cancellation with Windows.
      return await Process.start(
        mux ? '$bin/libffmpeg.so' : '$bin/libpython.so',
        [
          if (!mux) ...['-B', '-u', paths['archive']!],
          ...args,
        ],
        workingDirectory: working ?? paths['cache'],
        environment: {
          'HOME': paths['cache']!,
          'TMPDIR': paths['cache']!,
          'LD_LIBRARY_PATH': '$python/lib:$ffmpeg/lib',
          'PYTHONHOME': python,
          'PYTHONUTF8': '1',
          'SSL_CERT_FILE': '$python/etc/tls/cert.pem',
        },
        runInShell: false,
      );
    } on PlatformException {
      throw failed;
    } on ProcessException {
      throw failed;
    }
  }

  Process? _active;
  bool _cancelled = false;

  void cancel() {
    _cancelled = true;
    _active?.kill();
  }

  List<String> _common(VideoSite site) => [
    '--ignore-config',
    '--no-plugin-dirs',
    '--no-cache-dir',
    '--no-playlist',
    '--no-remote-components',
    '--no-js-runtimes',
    '--no-warnings',
    '--no-colors',
    '--encoding',
    'utf-8',
    '--socket-timeout',
    '12',
    '--retries',
    '1',
    '--extractor-retries',
    '1',
    '--use-extractors',
    site.extractor,
  ];

  Future<void> _run(
    String name,
    List<String> args,
    void Function(String) onLine, {
    String? working,
    Duration limit = const Duration(seconds: 40),
  }) async {
    if (_cancelled) throw const FormatException('Загрузка отменена');
    final p = await _start(name, args, working);
    _active = p;
    if (_cancelled) p.kill();
    var expired = false;
    final timer = Timer(limit, () {
      expired = true;
      p.kill();
    });
    var access = false, full = false;
    try {
      final codec = const Utf8Decoder(allowMalformed: true);
      final err = p.stderr.transform(codec).transform(const LineSplitter()).forEach((s) {
        if (s.contains('No space left on device') || s.contains('ENOSPC')) full = true;
        if (RegExp(
          'private|login required|sign in|403|401|restricted|copyright|DRM|unavailable|blocked',
          caseSensitive: false,
        ).hasMatch(s)) {
          access = true;
        }
      });
      final out = p.stdout.transform(codec).transform(const LineSplitter()).forEach(onLine);
      final exit = await p.exitCode;
      await Future.wait([out, err]);
      if (_cancelled) throw const FormatException('Загрузка отменена');
      if (expired) throw const FormatException('Сервис отвечает слишком долго. Попробуйте ещё раз.');
      if (exit != 0) {
        if (full) throw const FormatException('Недостаточно места для сохранения видео.');
        if (access) throw const FormatException('Запись недоступна для открытой загрузки. Выберите другую.');
        throw FormatException(
          name == 'ffmpeg'
              ? 'Не удалось собрать MP4. Попробуйте другое качество.'
              : 'Сервис не отдал видео. Проверьте ссылку или выберите другую запись.',
        );
      }
    } finally {
      timer.cancel();
      _active = null;
    }
  }

  Future<DownloadOffer?> lookup(VideoSite site, Uri page, DownloadTarget target) async {
    if (!available || site.video(page) != page) return null;
    Map? data;
    await _run('yt-dlp', [..._common(site), '--dump-single-json', '--', page.toString()], (s) {
      if (s.length > 12000000 || !s.startsWith('{')) return;
      try {
        final json = jsonDecode(s);
        if (json is Map) data = json;
      } on FormatException {
        /* Ignore a non-JSON diagnostic. */
      }
    });
    if (data == null) return null;
    return site.formats(page, target, data!);
  }

  Future<int> download(SiteVideo video, Directory folder, void Function(int, int?)? progress) async {
    if (!available || video.site.video(Uri.parse(video.url))?.toString() != video.url) {
      throw const FormatException('Откройте источник и проверьте запись ещё раз.');
    }
    final segmented = video.playlist != null;
    if (segmented && !Platform.isAndroid && !File(_binary('ffmpeg')).existsSync()) {
      throw const FormatException('Для сохранения фрагментов в MP4 нужен FFmpeg.');
    }
    final location = folder.absolute.path;
    final input = File('$location/source.bin');
    final result = File('$location/media');
    await _run(
      'yt-dlp',
      [
        ..._common(video.site),
        '--downloader',
        'native',
        '--fixup',
        'never',
        '--no-mtime',
        '--no-overwrites',
        '--abort-on-unavailable-fragments',
        '--fragment-retries',
        '3',
        '--concurrent-fragments',
        '4',
        '--hls-use-mpegts',
        '--newline',
        '--progress',
        '--progress-template',
        'download:bytes %(progress.downloaded_bytes)s %(progress.total_bytes)s %(progress.total_bytes_estimate)s',
        '--format',
        '${video.format}[protocol=${segmented ? "m3u8_native" : "https"}][ext=mp4]',
        '--output',
        'source.bin',
        '--',
        video.url,
      ],
      (line) {
        if (!line.startsWith('bytes ')) return;
        final values = line.split(' ');
        if (values.length != 4) return;
        final n = int.tryParse(values[1]);
        final total = int.tryParse(values[2]) ?? int.tryParse(values[3]);
        if (n != null && n >= 0) progress?.call(n, total != null && total > 0 ? total : null);
      },
      working: location,
      limit: const Duration(hours: 5),
    );
    if (!await input.exists() || await input.length() < 32) {
      throw const FormatException('Сервис не отдал видео.');
    }
    if (segmented) {
      await _run(
        'ffmpeg',
        [
          '-nostdin',
          '-v',
          'error',
          '-n',
          '-protocol_whitelist',
          'file',
          '-f',
          'mpegts',
          '-i',
          'source.bin',
          '-map',
          '0:v:0',
          '-map',
          '0:a:0?',
          '-c',
          'copy',
          '-movflags',
          '+faststart',
          '-f',
          'mp4',
          'media',
        ],
        (_) {},
        working: location,
        limit: const Duration(minutes: 15),
      );
      await input.delete();
    } else {
      await input.rename(result.path);
    }
    final prefix = await result.openRead(0, 12).expand((v) => v).toList();
    if (prefix.length != 12 ||
        ascii.decode(prefix.sublist(4, 8), allowInvalid: true) != 'ftyp' ||
        await result.length() < 32) {
      throw const FormatException('Вместо MP4 пришёл другой файл. Выберите другую запись.');
    }
    return result.length();
  }
}
