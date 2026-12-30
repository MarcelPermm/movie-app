import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/config.dart';
import '../core/session.dart';
import '../offline/browser_download.dart';
import '../offline/catalog.dart';
import '../offline/library.dart';
import '../offline/player_media.dart';
import '../offline/site_download.dart';
import '../offline/video_site.dart';
import '../theme.dart';

part 'movie_download_sheet.dart';
part 'video_site_screen.dart';

Future<void> playSavedMovie(BuildContext context, SavedMovie item) =>
    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => _WatchOffline(item)));

class OfflineScreen extends StatefulWidget {
  final String? title, videoUrl, subtitleUrl;
  final MovieFiles? library;
  final bool embedded;
  final String? mediaType;
  const OfflineScreen({
    super.key,
    this.title,
    this.videoUrl,
    this.subtitleUrl,
    this.library,
    this.embedded = false,
    this.mediaType,
  });
  @override
  State<OfflineScreen> createState() => _OfflineScreenState();
}

class _OfflineScreenState extends State<OfflineScreen> {
  MovieFiles? files;
  List<SavedMovie>? items;
  bool failed = false;
  int? _checked;
  String _filter = 'all';
  final _verified = <SavedMovie, TripReadiness>{};
  int _revision = 0;
  @override
  void initState() {
    super.initState();
    MovieFiles.changes.addListener(_load);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load(initial: true);
    });
  }

  @override
  void dispose() {
    MovieFiles.changes.removeListener(_load);
    super.dispose();
  }

  Future<void> _load({bool initial = false}) async {
    final revision = ++_revision;
    _verified.clear();
    _checked = null;
    try {
      if (widget.library == null) {
        final user = context.read<Session>().userId;
        if (user == null) throw StateError('No account');
        files = await MovieFiles.forUser(user);
      } else {
        files = widget.library;
      }
      final movies = await files!.list();
      if (!mounted || revision != _revision) return;
      setState(() {
        items = movies;
        failed = false;
      });
      if (initial && widget.title != null) _add();
    } catch (_) {
      if (mounted && revision == _revision) setState(() => failed = true);
    }
  }

  Future<void> _add() async {
    final saved = await showModalBottomSheet<SavedMovie>(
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
    if (saved != null && mounted) {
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
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Не удалось удалить загрузку')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final type = widget.mediaType ?? _filter;
    final visible = items?.where((item) {
      if (type == 'all' || item.mediaKey == null) return true;
      return item.mediaKey!.startsWith('tv/') == (type == 'tv');
    }).toList();
    return Scaffold(
      backgroundColor: widget.embedded ? Colors.transparent : null,
      appBar: AppBar(
        automaticallyImplyLeading: !widget.embedded,
        centerTitle: false,
        title: widget.embedded
            ? Row(
                children: [
                  Icon(Icons.offline_pin_rounded, color: AppColors.gold, size: 20),
                  const SizedBox(width: 9),
                  Flexible(
                    child: Text(
                      'На устройстве${visible == null ? '' : ' · ${visible.length}'}',
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              )
            : Text(switch (type) {
                'movie' => 'Фильмы',
                'tv' => 'Сериалы',
                _ => 'Скачанное',
              }, style: AppText.display(22, height: 1.2)),
        actions: [
          if (widget.mediaType == null && !widget.embedded)
            PopupMenuButton<String>(
              tooltip: 'Фильтр загрузок',
              enabled: _checked == null,
              icon: Icon(Icons.filter_list_rounded, color: type == 'all' ? AppColors.text : AppColors.gold),
              onSelected: (value) => setState(() => _filter = value),
              itemBuilder: (_) => [
                for (final entry in const {'all': 'Все загрузки', 'movie': 'Фильмы', 'tv': 'Сериалы'}.entries)
                  CheckedPopupMenuItem(
                    value: entry.key,
                    checked: entry.key == type,
                    child: Text(entry.value),
                  ),
              ],
            ),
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
                : visible == null
                ? const CircularProgressIndicator()
                : visible.isEmpty
                ? SingleChildScrollView(
                    padding: const EdgeInsets.all(28),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.offline_pin_rounded, size: 62, color: AppColors.gold),
                        const SizedBox(height: 20),
                        Text(
                          type == 'tv' ? 'Сериалы без интернета' : 'Кино без интернета',
                          textAlign: TextAlign.center,
                          style: AppText.display(26),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          widget.embedded
                              ? 'Нажмите «Скачать» в карточке фильма или у нужной серии. Видео и субтитры останутся на этом устройстве.'
                              : 'Сохраните фильм или серию вместе с субтитрами. Видео останется на этом устройстве.',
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
                : _shelf(visible),
          ),
        ),
      ),
    );
  }

  Future<void> _check(List<SavedMovie> movies) async {
    if (_checked != null) return;
    final revision = _revision;
    setState(() => _checked = 0);
    for (final item in movies) {
      final status = await checkLocalMovie(item);
      if (!mounted || revision != _revision) return;
      setState(() {
        _verified[item] = status;
        _checked = _checked! + 1;
      });
    }
    if (mounted && revision == _revision) setState(() => _checked = null);
  }

  Widget _shelf(List<SavedMovie> visible) {
    final groups = <Object, List<SavedMovie>>{};
    for (final movie in visible) {
      final parts = movie.mediaKey?.split('/');
      final id = parts != null && parts.length == 4 && parts.first == 'tv'
          ? 'tv/${parts[1]}/${parts[2]}'
          : movie;
      (groups[id] ??= []).add(movie);
    }
    final shelves = groups.values.toList();
    int number(SavedMovie m) => int.tryParse(m.mediaKey?.split('/').last ?? '') ?? 0;
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 22),
      itemCount: shelves.length + 1,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (_, index) {
        if (index == 0) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              OutlinedButton.icon(
                onPressed: _checked == null ? () => _check(visible) : null,
                icon: const Icon(Icons.offline_pin_outlined),
                label: Text(_checked == null ? 'Проверить без сети' : 'Проверено · $_checked'),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                child: Text(
                  'Проверим видео и субтитры на устройстве. Чтобы проверить звук и изображение, запустите видео.',
                  style: TextStyle(fontSize: 12, color: AppColors.textDim),
                ),
              ),
            ],
          );
        }
        final list = shelves[index - 1];
        final many = list.length > 1;
        if (many) list.sort((a, b) => number(a).compareTo(number(b)));
        final first = list.first;
        return Material(
          color: AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(19),
          clipBehavior: Clip.antiAlias,
          child: many
              ? ExpansionTile(
                  leading: Icon(Icons.video_library_outlined, color: AppColors.gold),
                  title: Text(
                    first.title.split(' · Сезон ').first,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text('Сезон ${first.mediaKey!.split('/')[2]} · ${list.length} сер.'),
                  initiallyExpanded: true,
                  children: [for (final m in list) _item(m, short: true)],
                )
              : _item(first),
        );
      },
    );
  }

  Widget _item(SavedMovie m, {bool short = false}) {
    final state = _verified[m];
    return ListTile(
      contentPadding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      leading: Icon(Icons.play_circle_fill_rounded, size: 39, color: AppColors.gold),
      title: Text(
        short ? 'Серия ${m.mediaKey!.split('/').last}' : m.title,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text([m.size, if (m.captions) m.languages].join('  ·  ')),
          if (state != null)
            Text(
              state.label,
              style: TextStyle(
                fontSize: 13,
                color: switch (state) {
                  TripReadiness.ready => AppColors.green,
                  TripReadiness.noCaptions => AppColors.textDim,
                  _ => AppColors.red,
                },
              ),
            ),
        ],
      ),
      onTap: () => playSavedMovie(context, m),
      trailing: IconButton(
        tooltip: 'Удалить загрузку',
        onPressed: () => _delete(m),
        icon: const Icon(Icons.delete_outline_rounded),
      ),
    );
  }
}

class _AddMovie extends StatefulWidget {
  final DownloadTarget? target;
  final MovieFiles library;
  final String title;
  final String? url, track, mediaKey;
  final List<CaptionChoice> suggestions;
  final bool searching;
  final VoidCallback? back;
  const _AddMovie({
    this.target,
    required this.library,
    required this.title,
    this.url,
    this.track,
    this.mediaKey,
    this.suggestions = const [],
    this.searching = false,
    this.back,
  });
  @override
  State<_AddMovie> createState() => _AddMovieState();
}

class _AddMovieState extends State<_AddMovie> {
  late final title = TextEditingController(text: widget.title);
  late final link = TextEditingController(text: widget.url);
  late final track = TextEditingController(text: widget.track);
  late bool remote = widget.url != null;
  MovieTransfer? transfer;
  SiteDownload? lookup;
  final selected = <CaptionChoice>{};
  XFile? video, sub;
  int bytes = 0;
  int? total;
  String? message;
  bool get active => transfer != null;
  (VideoSite, Uri)? get siteLink => remote ? VideoSite.parse(link.text) : null;
  DownloadOffer? found;
  VideoChoice? choice;
  bool pickedLanguage = false;
  List<CaptionChoice> get suggestions => remote && found != null
      ? DownloadResults(subtitles: widget.suggestions).forOffer(found!)
      : widget.suggestions;

  @override
  void initState() {
    super.initState();
    _refreshLanguages();
  }

  @override
  void didUpdateWidget(_AddMovie oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!active && oldWidget.suggestions != widget.suggestions) _refreshLanguages();
  }

  void _refreshLanguages() {
    final wanted = selected.map((t) => t.language).toSet();
    if (!pickedLanguage && sub == null && track.text.trim().isEmpty) {
      wanted.add('en');
    }
    final options = suggestions;
    selected.clear();
    for (final lang in wanted) {
      final match = options.where((s) => s.language == lang).firstOrNull;
      if (match != null) selected.add(match);
    }
  }

  @override
  void dispose() {
    lookup?.cancel();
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
          pickedLanguage = true;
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
    if (active || lookup != null) return;
    final source = remote ? (choice is SiteVideo ? choice : choice?.url ?? link.text.trim()) : video;
    if (source == null || source == '') {
      setState(() => message = 'Укажите видео.');
      return;
    }
    final sitePage = siteLink;
    if (sitePage != null && choice == null) {
      final (site, page) = sitePage;
      final target = widget.target ?? DownloadTarget(0, title.text);
      final task = SiteDownload();
      if (task.available) {
        setState(() {
          lookup = task;
          message = null;
        });
        try {
          final result = await task.lookup(site, page, target);
          if (!mounted || task != lookup) return;
          setState(() {
            found = result;
            _refreshLanguages();
            if (result != null) {
              choice = result.videos.where((v) => v.title == '720p').firstOrNull ?? result.videos.first;
            } else {
              message = 'Сервис не предложил открытый MP4. Проверьте ссылку или выберите другую запись.';
            }
          });
        } on FormatException catch (e) {
          if (mounted && task == lookup) setState(() => message = e.message);
        } catch (_) {
          if (mounted && task == lookup) {
            setState(() => message = 'Не удалось проверить запись. Попробуйте ещё раз.');
          }
        } finally {
          if (mounted && task == lookup) setState(() => lookup = null);
        }
        return;
      }
      final offer = await _pickSite(context, site, target, page: page);
      if (!mounted || offer == null) return;
      setState(() {
        found = offer;
        _refreshLanguages();
        choice = offer.videos.first;
        message = null;
      });
      return;
    }
    final subtitles = selected.isEmpty
        ? sub ?? (!remote || track.text.trim().isEmpty ? null : track.text.trim())
        : null;
    final job = MovieTransfer();
    setState(() {
      transfer = job;
      message = null;
      bytes = 0;
      total = null;
    });
    final watch = Stopwatch()..start();
    try {
      final saved = await job.save(
        widget.library,
        title: title.text,
        video: source,
        source: sitePage == null ? VideoSource.commons : VideoSource.player,
        expectedMinutes: widget.target?.minutes,
        mediaKey: widget.mediaKey,
        subtitles: subtitles,
        tracks: selected.toList(),
        progress: (n, len) {
          if (!mounted || watch.elapsedMilliseconds < 160) return;
          watch.reset();
          setState(() {
            bytes = n;
            total = len;
          });
        },
      );
      if (mounted) Navigator.pop(context, saved);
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
      onChanged: c == link
          ? (_) => setState(() {
              lookup?.cancel();
              lookup = null;
              message = null;
              found = null;
              choice = null;
              _refreshLanguages();
            })
          : null,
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
                Row(
                  children: [
                    if (widget.back != null && !active)
                      IconButton(
                        onPressed: widget.back,
                        tooltip: 'К результатам',
                        icon: const Icon(Icons.arrow_back_rounded),
                      ),
                    Expanded(child: Text('Сохранить для поездки', style: AppText.display(23, height: 1.2))),
                  ],
                ),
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
                      lookup?.cancel();
                      lookup = null;
                      remote = s.first;
                      _refreshLanguages();
                      message = null;
                    }),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: title,
                    decoration: const InputDecoration(labelText: 'Название фильма или серии'),
                  ),
                  const SizedBox(height: 10),
                  if (remote) url(link, 'Ссылка на видео или файл') else choose(false),
                  if (remote && lookup != null) ...[
                    const SizedBox(height: 10),
                    const LinearProgressIndicator(),
                    const Text('Проверяем качество видео…'),
                  ],
                  if (remote && found != null)
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final option in found!.videos)
                          ChoiceChip(
                            label: Text(option.title),
                            selected: option == choice,
                            onSelected: (_) => setState(() => choice = option),
                          ),
                      ],
                    ),
                  const SizedBox(height: 14),
                  const Text('Субтитры · по желанию'),
                  if (widget.searching) const LinearProgressIndicator(),
                  if (suggestions.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      suggestions.any((s) => s.external)
                          ? 'Дорожки с облаком из OpenSubtitles. Таймкоды могут отличаться.'
                          : 'Текстовые дорожки из выбранного видео',
                      style: TextStyle(fontSize: 13, color: AppColors.textDim),
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        for (final s in suggestions)
                          FilterChip(
                            avatar: s.external ? const Icon(Icons.cloud_outlined, size: 16) : null,
                            label: Text(s.title),
                            selected: selected.contains(s),
                            onSelected: (yes) => setState(() {
                              pickedLanguage = true;
                              if (yes) {
                                selected.add(s);
                                sub = null;
                                track.clear();
                              } else {
                                selected.remove(s);
                              }
                              message = null;
                            }),
                          ),
                      ],
                    ),
                  ],
                  if (selected.isEmpty && sub == null && remote) ...[
                    const SizedBox(height: 8),
                    url(track, 'Ссылка на SRT или VTT'),
                  ],
                  const SizedBox(height: 6),
                  if (selected.isEmpty && sub == null) choose(true),
                  if (selected.isEmpty && sub != null)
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
                        ? 'Вставьте ссылку на VK Видео, RUTUBE, ОК Видео, Dailymotion или на файл MP4, WebM, M3U8. Сохраняйте только разрешённые для скачивания видео.'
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
                  onPressed: active
                      ? transfer!.cancel
                      : lookup != null
                      ? () {
                          lookup?.cancel();
                          setState(() => lookup = null);
                        }
                      : widget.searching &&
                            !pickedLanguage &&
                            selected.isEmpty &&
                            track.text.trim().isEmpty &&
                            (siteLink == null || choice != null)
                      ? null
                      : _save,
                  child: Text(
                    active
                        ? 'Отменить загрузку'
                        : lookup != null
                        ? 'Отменить проверку'
                        : siteLink != null && choice == null
                        ? 'Проверить в ${siteLink!.$1.title}'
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
  InAppWebViewController? player;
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

  Future<void> _captions() async {
    final local = host, controller = player;
    if (local == null || controller == null) return;
    var track = local.track;
    var delay = local.delay;
    final choices = widget.movie.availableTracks;
    final accepted = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: AppColors.sheet,
      constraints: const BoxConstraints(maxWidth: 500),
      builder: (sheet) => StatefulBuilder(
        builder: (context, update) => SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: SafeArea(
            top: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Субтитры', style: AppText.display(23)),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: [
                    for (var i = -1; i < choices.length; i++)
                      ChoiceChip(
                        label: Text(i < 0 ? 'Выкл.' : choices[i].label),
                        selected: track == i,
                        onSelected: (_) => update(() => track = i),
                      ),
                  ],
                ),
                if (track >= 0) ...[
                  const SizedBox(height: 16),
                  Text(
                    'Сдвиг · ${delay > 0 ? '+' : ''}${(delay / 1000).toStringAsFixed(1)} с',
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Минус покажет текст раньше, плюс — позже.',
                    style: TextStyle(color: AppColors.textDim),
                  ),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    children: [
                      for (final step in [-1000, -100, 0, 100, 1000])
                        TextButton(
                          onPressed: () => update(() {
                            delay = step == 0 ? 0 : (delay + step).clamp(-60000, 60000);
                          }),
                          child: Text(switch (step) {
                            -1000 => '−1',
                            -100 => '−0,1',
                            100 => '+0,1',
                            1000 => '+1',
                            _ => 'Сброс',
                          }),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                FilledButton(onPressed: () => Navigator.pop(sheet, true), child: const Text('Применить')),
              ],
            ),
          ),
        ),
      ),
    );
    if (!mounted || accepted != true) return;
    try {
      await local.setCaptions(track, delay);
      if (mounted) await controller.evaluateJavascript(source: local.applyCaptions);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Не удалось настроить субтитры')));
      }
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
      actions: [
        if (widget.movie.captions && host != null)
          IconButton(
            tooltip: 'Язык и сдвиг субтитров',
            onPressed: _captions,
            icon: const Icon(Icons.closed_caption_outlined),
          ),
        if (widget.movie.sourceFile != null)
          IconButton(
            tooltip: 'Источник и лицензия',
            icon: const Icon(Icons.info_outline_rounded),
            onPressed: () => _credits(context, widget.movie.source.credits(widget.movie.sourceFile!)),
          ),
      ],
    ),
    body: SafeArea(
      child: error != null
          ? Center(
              child: Text(error!, style: const TextStyle(color: Colors.white)),
            )
          : host == null
          ? const Center(child: CircularProgressIndicator())
          : InAppWebView(
              onWebViewCreated: (controller) => player = controller,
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
