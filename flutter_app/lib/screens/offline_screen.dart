import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../core/session.dart';
import '../offline/library.dart';
import '../theme.dart';

class OfflineScreen extends StatefulWidget {
  final String? title, videoUrl, subtitleUrl;
  final MovieFiles? library;
  const OfflineScreen({super.key, this.title, this.videoUrl, this.subtitleUrl, this.library});
  @override
  State<OfflineScreen> createState() => _OfflineScreenState();
}

class _OfflineScreenState extends State<OfflineScreen> {
  MovieFiles? files;
  List<SavedMovie>? items;
  bool failed = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load(initial: true);
    });
  }

  Future<void> _load({bool initial = false}) async {
    try {
      if (widget.library == null) {
        final user = context.read<Session>().userId;
        if (user == null) throw StateError('No account');
        files = MovieFiles(Directory('${(await getApplicationSupportDirectory()).path}/offline-$user'));
      } else {
        files = widget.library;
      }
      final movies = await files!.list();
      if (!mounted) return;
      setState(() {
        items = movies;
        failed = false;
      });
      if (initial && widget.title != null) _add();
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  Future<void> _add() async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: AppColors.sheet,
      builder: (_) => _AddMovie(
        library: files!,
        title: widget.title ?? '',
        url: widget.videoUrl,
        track: widget.subtitleUrl,
      ),
    );
    if (mounted) await _load();
    if (saved == true && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Видео доступно без интернета')));
    }
  }

  Future<void> _delete(SavedMovie movie) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Удалить загрузку?'),
        content: Text('Освободится ${movie.size}. Исходный файл останется на месте.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Отмена')),
          TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('Удалить')),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    try {
      await files!.remove(movie);
      if (mounted) await _load();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Не удалось удалить загрузку')));
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Загрузки'),
      actions: [
        IconButton(
          tooltip: 'Добавить видео',
          onPressed: files == null ? null : _add,
          icon: const Icon(Icons.add_rounded),
        ),
      ],
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 740),
          child: failed
              ? TextButton(onPressed: _load, child: const Text('Хранилище недоступно. Повторить'))
              : items == null
              ? const CircularProgressIndicator()
              : items!.isEmpty
              ? SingleChildScrollView(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.offline_pin_rounded, size: 62, color: AppColors.gold),
                      const SizedBox(height: 20),
                      Text('Кино без интернета', textAlign: TextAlign.center, style: AppText.display(26)),
                      const SizedBox(height: 10),
                      Text(
                        'Сохраните фильм или серию вместе с субтитрами. Видео останется на этом устройстве.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 16, height: 1.45, color: AppColors.textDim),
                      ),
                      const SizedBox(height: 24),
                      FilledButton.icon(
                        onPressed: _add,
                        icon: const Icon(Icons.download_rounded),
                        label: const Text('Добавить видео'),
                      ),
                    ],
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: items!.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (_, i) {
                    final m = items![i];
                    return Material(
                      color: AppColors.surfaceHigh,
                      borderRadius: BorderRadius.circular(19),
                      clipBehavior: Clip.antiAlias,
                      child: ListTile(
                        contentPadding: const EdgeInsets.fromLTRB(15, 9, 5, 9),
                        leading: Icon(Icons.play_circle_fill_rounded, size: 42, color: AppColors.gold),
                        title: Text(m.title, maxLines: 2, overflow: TextOverflow.ellipsis),
                        subtitle: Text([m.size, if (m.captions) 'Субтитры'].join('  ·  ')),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(builder: (_) => _WatchOffline(m)),
                        ),
                        trailing: IconButton(
                          tooltip: 'Удалить загрузку',
                          onPressed: () => _delete(m),
                          icon: const Icon(Icons.delete_outline_rounded),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ),
    ),
  );
}

class _AddMovie extends StatefulWidget {
  final MovieFiles library;
  final String title;
  final String? url, track;
  const _AddMovie({required this.library, required this.title, this.url, this.track});
  @override
  State<_AddMovie> createState() => _AddMovieState();
}

class _AddMovieState extends State<_AddMovie> {
  late final title = TextEditingController(text: widget.title);
  late final link = TextEditingController(text: widget.url);
  late final track = TextEditingController(text: widget.track);
  late bool remote = widget.url != null;
  MovieTransfer? transfer;
  XFile? video, sub;
  int bytes = 0;
  int? total;
  String? message;
  bool get active => transfer != null;

  @override
  void dispose() {
    transfer?.cancel();
    for (final c in [title, link, track]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pick(bool captions) async {
    try {
      const media = XTypeGroup(
        label: 'Видео',
        extensions: ['mp4', 'm4v', 'webm'],
        mimeTypes: ['video/mp4', 'video/webm', 'video/x-m4v'],
      );
      const text = XTypeGroup(
        label: 'Субтитры',
        extensions: ['srt', 'vtt'],
        mimeTypes: ['text/*', 'application/x-subrip', 'application/octet-stream'],
      );
      final file = await openFile(acceptedTypeGroups: [captions ? text : media]);
      if (!mounted || file == null || active) return;
      setState(() {
        message = null;
        if (captions) {
          sub = file;
        } else {
          video = file;
          if (title.text.trim().isEmpty) title.text = file.name.replaceFirst(RegExp(r'\.[^.]+$'), '');
        }
      });
    } catch (_) {
      if (mounted) setState(() => message = 'Не удалось открыть файл. Проверьте доступ и свободное место.');
    }
  }

  Future<void> _save() async {
    if (active) return;
    final source = remote ? link.text.trim() : video;
    if (source == null || source == '') {
      setState(() => message = 'Укажите видео.');
      return;
    }
    final subtitles = sub ?? (track.text.trim().isEmpty ? null : track.text.trim());
    final job = MovieTransfer();
    setState(() {
      transfer = job;
      message = null;
      bytes = 0;
      total = null;
    });
    final watch = Stopwatch()..start();
    try {
      await job.save(
        widget.library,
        title: title.text,
        video: source,
        subtitles: subtitles,
        progress: (n, len) {
          if (!mounted || watch.elapsedMilliseconds < 160) return;
          watch.reset();
          setState(() {
            bytes = n;
            total = len;
          });
        },
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          transfer = null;
          message = job.stopped
              ? 'Загрузка отменена'
              : e is FormatException
              ? e.message
              : e is FileSystemException
              ? 'Проверьте свободное место и доступ к файлу.'
              : 'Не удалось сохранить видео. Проверьте ссылку и сеть.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget choose(bool captions) {
      final chosen = captions ? sub : video;
      return OutlinedButton.icon(
        onPressed: () => _pick(captions),
        icon: Icon(captions ? Icons.closed_caption_outlined : Icons.movie_outlined),
        label: Text(
          chosen?.name ?? (captions ? 'Выбрать SRT или VTT' : 'Выбрать MP4 или WebM'),
          overflow: TextOverflow.ellipsis,
        ),
      );
    }

    Widget url(TextEditingController c, String label) => TextField(
      controller: c,
      keyboardType: TextInputType.url,
      autocorrect: false,
      enableSuggestions: false,
      decoration: InputDecoration(labelText: label, hintText: 'https://…'),
    );
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 22 + MediaQuery.viewInsetsOf(context).bottom),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Сохранить для поездки', style: AppText.display(23, height: 1.2)),
                const SizedBox(height: 14),
                if (!active) ...[
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: false, label: Text('Файл')),
                      ButtonSegment(value: true, label: Text('По ссылке')),
                    ],
                    showSelectedIcon: false,
                    selected: {remote},
                    onSelectionChanged: (s) => setState(() {
                      remote = s.first;
                      message = null;
                    }),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: title,
                    decoration: const InputDecoration(labelText: 'Название фильма или серии'),
                  ),
                  const SizedBox(height: 10),
                  if (remote) url(link, 'Прямая ссылка на MP4 или WebM') else choose(false),
                  const SizedBox(height: 14),
                  const Text('Субтитры · по желанию'),
                  if (sub == null && remote) ...[
                    const SizedBox(height: 8),
                    url(track, 'Ссылка на SRT или VTT'),
                  ],
                  const SizedBox(height: 6),
                  if (sub == null)
                    choose(true)
                  else
                    Row(
                      children: [
                        Expanded(child: choose(true)),
                        IconButton(
                          onPressed: () => setState(() {
                            sub = null;
                            track.clear();
                          }),
                          tooltip: 'Убрать субтитры',
                          icon: const Icon(Icons.clear),
                        ),
                      ],
                    ),
                  const SizedBox(height: 8),
                  Text(
                    remote
                        ? 'Сохраняйте только разрешённые для скачивания файлы. Ссылка на страницу плеера или защищённый поток не подойдёт.'
                        : 'Видео и субтитры скопируются в приложение. Удаление приложения удалит и загрузки.',
                    style: TextStyle(fontSize: 13, color: AppColors.textDim, height: 1.35),
                  ),
                ] else ...[
                  Text(title.text, maxLines: 2, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 16),
                  LinearProgressIndicator(
                    value: total != null && total! > 0 ? (bytes / total!).clamp(0, 1).toDouble() : null,
                  ),
                  const SizedBox(height: 10),
                  Text('${(bytes / 1048576).toStringAsFixed(1)} МБ · оставьте окно открытым'),
                ],
                if (message != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(message!, style: TextStyle(color: AppColors.gold)),
                  ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: active ? transfer!.cancel : _save,
                  child: Text(
                    active
                        ? 'Отменить загрузку'
                        : remote
                        ? 'Скачать'
                        : 'Сохранить',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _WatchOffline extends StatefulWidget {
  final SavedMovie movie;
  const _WatchOffline(this.movie);
  @override
  State<_WatchOffline> createState() => _WatchOfflineState();
}

class _WatchOfflineState extends State<_WatchOffline> {
  OfflineHost? host;
  String? error;
  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      final h = await OfflineHost.start(widget.movie);
      if (!mounted) {
        await h.close();
        return;
      }
      setState(() => host = h);
    } catch (_) {
      if (mounted) setState(() => error = 'Не удалось открыть видео на устройстве');
    }
  }

  @override
  void dispose() {
    host?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(
      backgroundColor: Colors.black,
      foregroundColor: Colors.white,
      title: Text(widget.movie.title),
    ),
    body: SafeArea(
      child: error != null
          ? Center(
              child: Text(error!, style: const TextStyle(color: Colors.white)),
            )
          : host == null
          ? const Center(child: CircularProgressIndicator())
          : InAppWebView(
              initialUrlRequest: URLRequest(url: WebUri(host!.url)),
              initialSettings: InAppWebViewSettings(
                mediaPlaybackRequiresUserGesture: false,
                allowsInlineMediaPlayback: true,
                useShouldOverrideUrlLoading: true,
                allowFileAccess: false,
                allowContentAccess: false,
              ),
              shouldOverrideUrlLoading: (_, a) async => a.request.url.toString().startsWith(host!.url)
                  ? NavigationActionPolicy.ALLOW
                  : NavigationActionPolicy.CANCEL,
              onReceivedError: (_, r, _) {
                if (mounted && r.isForMainFrame == true) {
                  setState(() => error = 'Не удалось прочитать загрузку');
                }
              },
            ),
    ),
  );
}
