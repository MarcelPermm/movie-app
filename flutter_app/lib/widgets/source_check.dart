import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../core/config.dart';
import '../core/playback_status.dart';
import '../core/player_page.dart';
import '../offline/player_media.dart';
import '../theme.dart';
import 'player_video.dart';

/// Only fetch the headers of a sample page. Never follow an arbitrary redirect,
/// pass an account id or disclose the current movie to an unselected provider.
Future<String> checkPlayerSource(String key, http.Client client) async {
  try {
    var uri = Uri.parse(Config.embedUrl(key, 'movie', 603));
    for (int hop = 0; hop < 2; hop++) {
      final request = http.Request('GET', uri)..followRedirects = false;
      request.headers['Referer'] = !kIsWeb && defaultTargetPlatform == TargetPlatform.android
          ? '${Uri.parse(androidPlayerBase).origin}/'
          : 'http://127.0.0.1/';
      final res = await client.send(request).timeout(const Duration(seconds: 7));
      await res.stream.listen((_) {}).cancel();
      if (res.statusCode >= 200 && res.statusCode < 300) return 'Страница доступна';
      if (res.statusCode == 403) return 'Сайт отклонил проверку · 403';
      if (const {301, 302, 303, 307, 308}.contains(res.statusCode) && res.headers['location'] != null) {
        final next = uri.resolve(res.headers['location']!);
        if (next.scheme != 'https' ||
            next.userInfo.isNotEmpty ||
            next.port != 443 ||
            !(next.host == uri.host || key == 'videasy' && next.host == 'player.videasy.to')) {
          return 'Переход на другой адрес';
        }
        uri = next;
        continue;
      }
      return 'HTTP ${res.statusCode}';
    }
    return 'Цепочка переадресаций';
  } on TimeoutException {
    return 'Долгий ответ сайта';
  } on http.ClientException catch (e) {
    if (RegExp('certificate|handshake|ssl|tls', caseSensitive: false).hasMatch(e.message)) {
      return 'Ошибка сертификата · TLS';
    }
    if (RegExp(
      'host lookup|no such host|could not resolve|name or service not known',
      caseSensitive: false,
    ).hasMatch(e.message)) {
      return 'Адрес не найден · DNS';
    }
    return 'Нет связи с сайтом';
  } catch (e) {
    if (RegExp('certificate|handshake|ssl|tls', caseSensitive: false).hasMatch(e.toString())) {
      return 'Ошибка сертификата · TLS';
    }
    return 'Не удалось проверить';
  }
}

enum DownloadStatus {
  candidate('Найден поток, доступ не проверен'),
  menu('Есть кнопка в плеере'),
  offered('Плеер предложил файл'),
  saved('Сохранено на устройстве');

  final String label;
  const DownloadStatus(this.label);
}

class SourceCheck extends StatefulWidget {
  final Map<String, PlaybackStatus> playback;
  final Map<String, DownloadStatus> downloads;
  final String Function(String) embed;
  final void Function(String, PlaybackStatus) onResult;
  final void Function(String, DownloadStatus) onDownload;
  const SourceCheck({
    super.key,
    required this.embed,
    required this.onResult,
    required this.onDownload,
    this.playback = const {},
    this.downloads = const {},
  });
  @override
  State<SourceCheck> createState() => _SourceCheckState();
}

class _SourceCheckState extends State<SourceCheck> {
  final clients = <String, http.Client>{};
  final results = <String, String>{};
  final queue = <String>[];
  final skipped = <String>{};
  final _media = PlayerMedia();
  Timer? _limit;
  String? _testing;
  int _attempt = 0;
  late final playback = Map.of(widget.playback);
  late final downloads = Map.of(widget.downloads);

  void _advance() {
    _limit?.cancel();
    _media.clear();
    setState(() {
      _attempt++;
      _testing = queue.isEmpty ? null : queue.removeAt(0);
    });
    if (_testing != null) _limit = Timer(const Duration(seconds: 19), () => _finish(null));
  }

  void _finish(PlaybackStatus? status) {
    final key = _testing;
    if (!mounted || key == null) return;
    if (status == null) {
      skipped.add(key);
    } else {
      skipped.remove(key);
      playback[key] = status;
      widget.onResult(key, status);
    }
    _advance();
  }

  void _toggle() {
    if (_testing != null) {
      queue.clear();
    } else {
      queue.addAll(Config.watchSources.keys.where((k) => playback[k] != PlaybackStatus.playing));
    }
    _advance();
  }

  Widget _preview(String key, int attempt) => Column(
    children: [
      SizedBox(
        height: 145,
        width: double.infinity,
        child: PlayerVideo(
          key: ValueKey(attempt),
          embedUrl: widget.embed(key),
          diagnostic: true,
          onBlocked: () {},
          onMediaRequest: (uri) {
            if (!mounted || attempt != _attempt || downloads[key] != null) return;
            _media.observe(uri);
            if (_media.value != null) {
              setState(() => downloads[key] = DownloadStatus.candidate);
              widget.onDownload(key, DownloadStatus.candidate);
            }
          },
          onDownloadMenu: (_) {
            if (mounted && attempt == _attempt && (downloads[key]?.index ?? -1) < DownloadStatus.menu.index) {
              setState(() => downloads[key] = DownloadStatus.menu);
              widget.onDownload(key, DownloadStatus.menu);
            }
          },
          onStatus: (status) {
            if (attempt == _attempt && status != PlaybackStatus.paused) _finish(status);
          },
        ),
      ),
      Row(
        children: [
          Expanded(child: Text('Проверяем ${Config.watchSources[key]}')),
          TextButton(onPressed: () => _finish(null), child: const Text('Пропустить')),
        ],
      ),
    ],
  );

  String _result(String key) {
    if (_testing == key) return 'Ждём начала видео…';
    final status = playback[key];
    if (status == PlaybackStatus.playing) return 'Видео воспроизводилось';
    if (skipped.contains(key)) return 'Запуск не подтверждён · попробуйте вручную';
    return status?.problem ?? results[key] ?? 'Проверяем страницу…';
  }

  @override
  void initState() {
    super.initState();
    for (final key in Config.watchSources.keys) {
      final status = widget.playback[key];
      if (status == PlaybackStatus.playing) {
        results[key] = 'Видео воспроизводилось';
      } else if (status?.problem != null) {
        results[key] = status!.problem!;
      } else {
        run(key);
      }
    }
  }

  Future<void> run(String key) async {
    final client = clients[key] = http.Client();
    final status = await checkPlayerSource(key, client);
    clients.remove(key)?.close();
    if (mounted) setState(() => results[key] = status);
  }

  @override
  void dispose() {
    _limit?.cancel();
    _media.dispose();
    for (final c in clients.values) {
      c.close();
    }
    clients.clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Dialog(
    insetPadding: const EdgeInsets.all(14),
    backgroundColor: AppColors.sheet,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 440),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text('Источники видео', style: AppText.display(22, height: 1.2))),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  tooltip: 'Закрыть',
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            Text(
              'Сначала проверяем связь. Проверка запуска откроет этот фильм или серию на остальных серверах по очереди без звука. Она расходует трафик.',
              style: TextStyle(color: AppColors.textDim),
            ),
            if (Config.watchSources.keys.any((k) => playback[k] != PlaybackStatus.playing))
              TextButton.icon(
                onPressed: _toggle,
                icon: Icon(_testing == null ? Icons.play_circle_outline : Icons.stop_circle_outlined),
                label: Text(_testing == null ? 'Проверить запуск на всех' : 'Остановить проверку'),
              ),
            if (_testing case final key?) _preview(key, _attempt),
            for (final entry in Config.watchSources.entries)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(entry.value),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _result(entry.key),
                      style: TextStyle(
                        color: playback[entry.key] == PlaybackStatus.playing
                            ? AppColors.green
                            : AppColors.textDim,
                      ),
                    ),
                    Text(
                      '↓  ${downloads[entry.key]?.label ?? (playback[entry.key] == PlaybackStatus.playing ? 'Файл не обнаружен' : 'Скачивание не проверено')}',
                      style: TextStyle(
                        fontSize: 12,
                        color: downloads.containsKey(entry.key) ? AppColors.gold : AppColors.textDim,
                      ),
                    ),
                  ],
                ),
                trailing: const Icon(Icons.play_circle_outline),
                onTap: () => Navigator.pop(context, entry.key),
              ),
          ],
        ),
      ),
    ),
  );
}
