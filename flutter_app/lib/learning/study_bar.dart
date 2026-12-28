import 'dart:async';
import 'dart:math' as math;
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;

import '../academy/speech.dart';
import '../core/config.dart';
import 'captions.dart';
import 'lesson.dart';
import 'study_dialogs.dart';
import 'video_captions.dart';

class StudyBar extends StatefulWidget {
  final int user;
  final StudyLanguage language;
  final ValueChanged<bool> onHold;
  final VoidCallback onClose;
  final String episode;
  final String source;
  final String? title;
  final int? movieId, season, episodeNumber;
  const StudyBar({
    super.key,
    required this.user,
    required this.language,
    required this.episode,
    required this.source,
    required this.onHold,
    required this.onClose,
    this.title,
    this.movieId,
    this.season,
    this.episodeNumber,
  });
  @override
  State<StudyBar> createState() => StudyBarState();
}

class StudyBarState extends State<StudyBar> {
  late final Lesson lesson = Lesson(widget.user);
  final _clock = Stopwatch();
  Timer? _timer;
  SubtitleFile? _file;
  VideoCaption? _video;
  int _offset = 0;
  String _line = '', _manual = '', _selected = '';
  bool _holding = false, _busy = false, _auto = true;
  String? _error;
  bool get _synced => _video != null && _auto;
  int get _ms => math.max(0, (_synced ? _video!.ms : _clock.elapsedMilliseconds) + _offset);
  String _time(int ms) =>
      '${(ms ~/ 60000).toString().padLeft(2, '0')}:${(ms ~/ 1000 % 60).toString().padLeft(2, '0')}';

  @override
  void initState() {
    super.initState();
    lesson.currentScene = (line) {
      if (line.isEmpty || _manual.isNotEmpty || widget.title?.trim().isNotEmpty != true) return null;
      final provider = widget.source.split(':').first;
      return WordScene(
        title: widget.title!,
        seekSource: _synced && _video?.seekable == true && Config.watchSources.containsKey(provider)
            ? provider
            : null,
        movieId: widget.movieId,
        season: widget.season,
        episode: widget.episodeNumber,
        ms: _file == null && _video == null
            ? null
            : _holding
            ? _heldMs
            : _ms,
        savedAt: DateTime.now().millisecondsSinceEpoch,
        quote: line,
      );
    };
    _start();
  }

  void _start() {
    lesson.select(widget.language).then((_) {
      if (mounted) setState(() => lesson.observe(_line));
    });
  }

  @override
  void didUpdateWidget(StudyBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.language != oldWidget.language || widget.episode != oldWidget.episode) {
      _file = null;
      _manual = '';
      _error = null;
      _line = '';
      _selected = '';
      _video = null;
      _timer?.cancel();
      _offset = 0;
      _clock.stop();
      _clock.reset();
      _auto = true;

      _holding = false;
      if (widget.language != oldWidget.language) {
        _start();
      } else {
        lesson.resetEpisode();
      }
    } else if (widget.source != oldWidget.source) {
      _holding = false;
      _resumeClock = false;
      _video = null;
      _clock.stop();
      _clock.reset();
      _offset = 0;
      _auto = true;
      _line = '';
      _selected = '';
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _clock.stop();
    lesson.dispose();
    super.dispose();
  }

  void receive(VideoCaption? value) {
    if (!mounted) return;
    final changed = (_video == null) != (value == null);
    if (_video != null && value == null && _auto && _file != null) {
      _offset = _ms;
      _clock.reset();
      _clock.stop();
      _auto = false;
    }
    _video = value;
    if (_synced) _clock.stop();
    _renderLine(force: changed);
    if (value?.ended == true && !lesson.finished && !_busy) finish();
  }

  void _renderLine({bool force = false}) {
    if (!mounted || _holding) return;
    final text = _file?.at(_ms) ?? (_manual.isNotEmpty ? _manual : _video?.line ?? '');
    if (text != _line || force) {
      setState(() {
        if (text != _line) _selected = '';
        _line = text;
        if (text.isNotEmpty) lesson.observe(text);
      });
    }
  }

  int _heldMs = 0;
  void _hold(bool value) {
    if (value == _holding) return;
    if (value) _heldMs = _ms;
    _holding = value;
    if (_file != null && !_synced) {
      if (value) {
        _resumeClock = _clock.isRunning;
        _clock.stop();
      } else if (_resumeClock) {
        _clock.start();
      }
    }
    widget.onHold(value);
    if (!value) _renderLine(force: true);
  }

  bool _resumeClock = false;
  void _look(String token) {
    final word = lesson.term(token, _line);
    if (word != null) {
      lesson.focus(word);
    }
    setState(() => _selected = token);
  }

  Future<void> _translate(String token) => _dialog(() async {
    _look(token);
    final item = lesson.term(token, _line);
    if (item == null) {
      await _ownTranslation();
      return;
    }
    final saved = lesson.isSaved(token);
    final save = await showModalBottomSheet<bool>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: Text(token, style: Theme.of(sheet).textTheme.headlineSmall)),
                  IconButton(
                    tooltip: 'Прослушать',
                    icon: const Icon(Icons.volume_up_rounded),
                    onPressed: () async {
                      final ok = await speakLine(widget.language, token);
                      if (!ok && sheet.mounted) {
                        ScaffoldMessenger.of(
                          sheet,
                        ).showSnackBar(const SnackBar(content: Text('Голос недоступен')));
                      }
                    },
                  ),
                  const CloseButton(),
                ],
              ),
              const SizedBox(height: 8),
              Text(item.meaning, style: Theme.of(sheet).textTheme.titleMedium),
              const SizedBox(height: 8),
              Text(item.example),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: () => Navigator.pop(sheet, !saved),
                icon: Icon(saved ? Icons.bookmark_rounded : Icons.bookmark_add_outlined),
                label: Text(saved ? 'В словаре · продолжить' : 'Сохранить слово'),
              ),
            ],
          ),
        ),
      ),
    );
    if (save == true && mounted && !lesson.isSaved(token)) setState(() => lesson.toggle(item));
  });

  Future<void> _dialog(Future<void> Function() run) async {
    if (_busy) return;
    _busy = true;

    _hold(true);
    try {
      await run();
    } finally {
      if (mounted) {
        _busy = false;
        _hold(false);
      }
    }
  }

  Future<void> finish({bool manual = false}) async {
    if (_busy || (!manual && lesson.finished)) return;
    if (lesson.count == 0) {
      if (manual) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Сначала выбери слова в субтитрах.')));
      }
      return;
    }
    lesson.finished = true;
    await _dialog(() async {
      await runQuiz(context, lesson);
    });
  }

  Future<void> _import() async {
    try {
      final file = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(
            label: 'Субтитры',
            extensions: ['srt', 'vtt'],
            uniformTypeIdentifiers: ['public.plain-text'],
          ),
        ],
      );
      if (file == null || !mounted) return;
      if (await file.length() > 2000000) throw const FormatException('Максимальный размер файла — 2 МБ.');
      final parsed = SubtitleFile.parse(await file.readAsString());
      if (!mounted) return;
      setState(() {
        _error = null;
        _file = parsed;
        _manual = '';
        _selected = '';
        _auto = true;
        _offset = 0;
        _clock.stop();
        _clock.reset();
        _resumeClock = false;
      });
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(milliseconds: 200), (_) {
        if (_holding || _file == null || !mounted) return;
        if (!_synced && _clock.isRunning && _ms >= _file!.lines.last.until) {
          _clock.stop();
          finish();
        }
        _renderLine(force: true);
      });
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = e is FormatException && e.source == null
              ? e.message
              : 'Не удалось прочитать файл. Выбери SRT или VTT в UTF-8.',
        );
      }
    }
  }

  Future<void> _enter({bool time = false}) async {
    final controller = TextEditingController(text: time ? _time(_ms) : _manual);
    String? error;
    final value = await showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, change) {
          void submit() {
            final text = controller.text.trim();
            if (time && !RegExp(r'^\d{1,4}:[0-5]\d$').hasMatch(text)) {
              change(() => error = 'Укажи минуты и секунды, например 12:30');
              return;
            }
            if (!time && !wordPattern.hasMatch(text)) {
              change(() => error = 'Введи фразу на изучаемом языке');
              return;
            }
            Navigator.pop(context, text);
          }

          return AlertDialog(
            title: Text(time ? 'Время субтитров' : 'Своя фраза'),
            content: SingleChildScrollView(
              child: TextField(
                controller: controller,
                maxLength: time ? 7 : 250,
                maxLines: time ? 1 : 3,
                autofocus: true,
                decoration: InputDecoration(
                  errorText: error,
                  hintText: time
                      ? '00:00'
                      : widget.language == StudyLanguage.en
                      ? 'I remember this place.'
                      : 'Recuerdo este lugar.',
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context), child: const Text('Отмена')),
              FilledButton(onPressed: submit, child: Text(time ? 'Применить' : 'Разобрать')),
            ],
          );
        },
      ),
    );
    if (value == null || !mounted) return;
    setState(() {
      _error = null;
      if (time) {
        final parts = value.split(':').map(int.parse).toList();
        _offset =
            (parts.first * 60 + parts.last) * 1000 - (_synced ? _video!.ms : _clock.elapsedMilliseconds);
      } else {
        _timer?.cancel();
        _file = null;
        _clock.stop();
        _resumeClock = false;
        _manual = cleanCaption(value);
      }
    });
  }

  Future<void> _ownTranslation() async {
    final token = _selected;
    var meaning = '';
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(token),
        content: TextField(
          autofocus: true,
          maxLength: 80,
          onChanged: (s) => meaning = s.trim(),
          decoration: const InputDecoration(labelText: 'Твой перевод на русский'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Отмена')),
          FilledButton(
            onPressed: () {
              if (meaning.isNotEmpty) Navigator.pop(context, meaning);
            },
            child: const Text('В словарь'),
          ),
        ],
      ),
    );
    if (result != null && mounted) {
      lesson.translate(StudyWord(normalized(token), result, _line));
    }
  }

  void _action(String value) {
    switch (value) {
      case 'file':
        _dialog(_import);
      case 'text':
        _dialog(() => _enter());
      case 'time':
        _dialog(() => _enter(time: true));
      case 'auto':
        setState(() {
          _timer?.cancel();
          _manual = '';
          _error = null;
          _file = null;
          _clock.stop();
          _auto = true;
          _offset = 0;
        });
        _renderLine(force: true);
      case 'clock':
        setState(() {
          final current = _ms;
          _auto = !_auto;
          _offset = _auto ? 0 : current;
          _clock.stop();
          _clock.reset();
        });
        _renderLine(force: true);
    }
  }

  Widget _tools(bool wide) {
    return Row(
      children: [
        if (wide) ...[
          const Icon(Icons.translate, size: 18, color: Color(0xff99e6ca)),
          const SizedBox(width: 8),
          Text(widget.language.title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          const SizedBox(width: 14),
        ],
        PopupMenuButton<String>(
          tooltip: 'Подключить субтитры',
          onSelected: _action,
          itemBuilder: (_) => [
            const PopupMenuItem(value: 'auto', child: Text('Субтитры плеера')),
            const PopupMenuItem(value: 'file', child: Text('Открыть SRT или VTT…')),
            const PopupMenuItem(value: 'text', child: Text('Ввести фразу…')),
            if (_file != null) ...[
              const PopupMenuItem(value: 'time', child: Text('Указать время…')),
              if (_video != null)
                PopupMenuItem(
                  value: 'clock',
                  child: Text(_auto ? 'Ручная синхронизация' : 'По времени видео'),
                ),
            ],
          ],
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.subtitles_outlined, size: 20, color: Colors.white70),
                if (wide)
                  Text(
                    _file != null
                        ? '  Файл'
                        : _manual.isNotEmpty
                        ? '  Фраза'
                        : '  Субтитры',
                    style: const TextStyle(fontSize: 13, color: Colors.white70),
                  ),
                const Icon(Icons.expand_more, size: 16, color: Colors.white70),
              ],
            ),
          ),
        ),
        if (_file != null) ...[
          if (!_synced)
            IconButton(
              tooltip: _clock.isRunning ? 'Остановить субтитры' : 'Запустить субтитры',
              onPressed: () => setState(() {
                if (_clock.isRunning) {
                  _clock.stop();
                } else {
                  _clock.start();
                }
              }),
              icon: Icon(_clock.isRunning ? Icons.pause_rounded : Icons.play_arrow_rounded),
            ),
          if (wide)
            IconButton(
              tooltip: 'На секунду назад',
              onPressed: () => setState(() => _offset -= 1000),
              icon: const Icon(Icons.remove, size: 16),
            ),
          TextButton(onPressed: () => _action('time'), child: Text(_time(_ms))),
          if (wide)
            IconButton(
              tooltip: 'На секунду вперёд',
              onPressed: () => setState(() => _offset += 1000),
              icon: const Icon(Icons.add, size: 16),
            ),
        ],
        const Spacer(),
        IconButton(
          tooltip: 'Мои слова',
          onPressed: () => _dialog(() => showVocabulary(context, lesson)),
          icon: const Icon(Icons.bookmarks_outlined, size: 20),
        ),
        if (wide)
          TextButton.icon(
            onPressed: () => finish(manual: true),
            icon: const Icon(Icons.school_outlined, size: 18),
            label: Text('Тест · ${lesson.count}'),
          )
        else
          IconButton(
            tooltip: 'Тест по словам',
            onPressed: () => finish(manual: true),
            icon: const Icon(Icons.school_outlined, size: 20),
          ),
        IconButton(
          tooltip: 'Скрыть обучение',
          onPressed: widget.onClose,
          icon: const Icon(Icons.close_rounded, size: 19),
        ),
      ],
    );
  }

  Widget _phrase() {
    if (lesson.loading) {
      return const Center(
        child: SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }
    if (lesson.failed) {
      return TextButton(onPressed: () => setState(_start), child: const Text('Повторить загрузку словаря'));
    }
    if (_line.isEmpty || _error != null) {
      final hint =
          _error ??
          (_file != null
              ? (_synced || _clock.isRunning
                    ? 'Ждём следующую реплику…'
                    : 'Запусти таймер субтитров вместе с видео.')
              : kIsWeb
              ? 'Открой SRT или VTT для этой серии.'
              : 'Включи ${widget.language.captions} субтитры в плеере или открой SRT / VTT.');
      return Center(
        child: SingleChildScrollView(
          child: Text(
            hint,
            style: const TextStyle(color: Colors.white70, fontSize: 14),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    return MouseRegion(
      onExit: (_) {
        if (!_busy) _hold(false);
      },
      child: Center(
        child: SingleChildScrollView(
          key: ValueKey(_line),
          child: Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final token in subtitleTokens(_line))
                if (wordPattern.hasMatch(token))
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    onEnter: (_) {
                      if (_busy) return;

                      _hold(true);
                      _look(token);
                    },
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapUp: (details) {
                        if (details.kind == PointerDeviceKind.mouse) {
                          _look(token);
                          final item = lesson.term(token, _line);
                          if (item != null && !lesson.isSaved(token)) setState(() => lesson.toggle(item));
                        } else {
                          _translate(token);
                        }
                      },
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: _selected == token ? const Color(0xff98e7c6) : Colors.transparent,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
                          child: Text(
                            token,
                            style: TextStyle(
                              fontSize: 20,
                              height: 1.18,
                              fontWeight: FontWeight.w600,
                              color: _selected == token
                                  ? const Color(0xff0e3026)
                                  : lesson.isSaved(token)
                                  ? const Color(0xff98e7c6)
                                  : Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                  )
                else
                  Text(token, style: const TextStyle(fontSize: 20)),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final selected = lesson.term(_selected, _line);
    return Material(
      color: const Color(0xff16171e),
      child: LayoutBuilder(
        builder: (context, box) {
          final wide = box.maxWidth >= 850 && MediaQuery.textScalerOf(context).scale(14) <= 17;
          final short = box.maxHeight < 115;
          return Padding(
            padding: EdgeInsets.symmetric(horizontal: wide ? 22 : 6),
            child: Column(
              children: [
                if (!short)
                  SizedBox(
                    height: 42,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: SizedBox(
                        width: math.max(_file != null ? 360 : 300, box.maxWidth - (wide ? 44 : 12)),
                        height: 44,
                        child: _tools(wide),
                      ),
                    ),
                  ),
                Expanded(child: _phrase()),
                SizedBox(
                  height: short ? 28 : 40,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (_selected.isEmpty)
                        Flexible(
                          child: Text(
                            _file != null && !_synced
                                ? 'Ручная синхронизация · нажми на время для настройки'
                                : _manual.isNotEmpty
                                ? 'Своя фраза · нажми на слово, чтобы сохранить'
                                : (defaultTargetPlatform == TargetPlatform.android ||
                                      defaultTargetPlatform == TargetPlatform.iOS)
                                ? 'Коснись слова, чтобы узнать перевод'
                                : 'Наведи для перевода · нажми для сохранения',
                            style: const TextStyle(color: Color(0xffafb2c0), fontSize: 12),
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        )
                      else ...[
                        Flexible(
                          child: Tooltip(
                            message: selected?.meaning ?? 'Нет перевода',
                            child: Text(
                              '$_selected  ·  ${selected?.meaning ?? "Нет в словаре"}',
                              textAlign: TextAlign.center,
                              maxLines: short ? 1 : 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15,
                                height: 1.15,
                                color: Color(0xff98e7c6),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                        if (selected == null)
                          IconButton(
                            tooltip: 'Добавить свой перевод',
                            icon: const Icon(Icons.edit_outlined, size: 18),
                            onPressed: () => _dialog(_ownTranslation),
                          )
                        else
                          IconButton(
                            tooltip: lesson.isSaved(_selected) ? 'Убрать из словаря' : 'Сохранить слово',
                            onPressed: () => setState(() => lesson.toggle(selected)),
                            icon: Icon(
                              lesson.isSaved(_selected)
                                  ? Icons.bookmark_rounded
                                  : Icons.bookmark_outline_rounded,
                              color: const Color(0xff98e7c6),
                              size: 19,
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
