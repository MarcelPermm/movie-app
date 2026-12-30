import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme.dart';
import '../models.dart' show StudyLanguage;
import 'atlas_scene.dart';
import 'atlas_state.dart';
import 'lessons_engine.dart';
import 'lessons_speech.dart';
import 'library.dart';

part 'stories.dart';

Future<void> openAtlasLesson(BuildContext context, AtlasState state, List<AtlasWord> words, String title) =>
    _open(context, state, words, title, null);

Future<void> openAtlasStory(BuildContext context, AtlasState state, int n) =>
    _open(context, state, [], atlasTopics[n], n);

/// Replace the current activity on each transition. Jumping from a story into
/// a lesson and back never leaves a stack of abandoned dialogs or active voices.
Future<void> _open(
  BuildContext context,
  AtlasState state,
  List<AtlasWord> words,
  String title,
  int? story,
) async {
  while (context.mounted && state.active) {
    final n = story;
    if (n != null) state.saveBook(n, state.done(n) ? 0 : state.position(n));
    final next = await showDialog<int>(
      context: context,
      builder: (context) => ListenableBuilder(
        listenable: state,
        builder: (context, child) {
          if (!state.active) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (context.mounted && ModalRoute.of(context)?.isCurrent == true) Navigator.pop(context);
            });
            return const SizedBox.shrink();
          }
          return Dialog(
            insetPadding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 450 ? 10 : 24),
            backgroundColor: AppColors.sheet,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.large)),
            clipBehavior: Clip.antiAlias,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600, maxHeight: 820),
              child: n == null ? _Lesson(state, words, title) : _Reader(state, n),
            ),
          );
        },
      ),
    );
    if (next == null || !state.active || !context.mounted) return;
    title = atlasTopics[next];
    if (n == null) {
      story = next;
    } else {
      state.selectTopic(next);
      words = state.topicWords(next);
      story = null;
    }
  }
}

const _gap = SizedBox(height: 12);
TextStyle get _muted => TextStyle(fontSize: 14, height: 1.4, color: AppColors.textDim);
Duration _duration(BuildContext context, [int ms = 220]) =>
    Duration(milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : ms);

Widget _pane(BuildContext context, String heading, Object page, List<Widget> content) {
  return Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 8, 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                heading,
                style: AppText.display(22, height: 1.15),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            IconButton(
              onPressed: () => Navigator.pop(context),
              tooltip: 'Закрыть',
              icon: const Icon(Icons.close),
            ),
          ],
        ),
      ),
      Flexible(
        child: SingleChildScrollView(
          key: ValueKey(page),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 20),
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: _duration(context),
            curve: Curves.easeOutCubic,
            builder: (context, t, child) => Transform.translate(
              offset: Offset(0, (1 - t) * 12),
              child: Opacity(opacity: t, child: child),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: content),
          ),
        ),
      ),
    ],
  );
}

Widget _progress(BuildContext context, int n, int count) => TweenAnimationBuilder<double>(
  tween: Tween(begin: math.max(0, n - 1) / count, end: n / count),
  duration: _duration(context, 360),
  curve: Curves.easeOutCubic,
  builder: (_, v, _) => LinearProgressIndicator(
    value: v,
    minHeight: 5,
    borderRadius: BorderRadius.circular(6),
    color: AppColors.gold,
    backgroundColor: AppColors.border,
    semanticsLabel: 'Выполнено $n из $count',
  ),
);

class _Voice extends StatelessWidget {
  const _Voice(this.lang, this.text, {this.title = 'Прослушать'});
  final String lang, text, title;

  @override
  Widget build(BuildContext context) => IconButton(
    icon: Icon(Icons.volume_up_outlined, color: AppColors.gold),
    tooltip: title,
    onPressed: () async {
      final ok = await speakLine(StudyLanguage.values.byName(lang), text);
      if (ok || !context.mounted || ModalRoute.of(context)?.isCurrent != true) return;
      final language = lang == 'en' ? 'английского' : 'испанского';
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Озвучка недоступна'),
          content: Text(
            'Установи системный голос для $language языка и попробуй ещё раз. Можно продолжить без звука.',
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Продолжить'))],
        ),
      );
    },
  );
}

Widget _choice(String title, VoidCallback? action, {bool active = false, bool? valid, Key? key}) {
  final color = valid != null
      ? (valid ? AppColors.green : AppColors.red)
      : (active ? AppColors.gold : AppColors.text);
  final selected = active || valid != null;
  return OutlinedButton(
    key: key,
    onPressed: action,
    style: OutlinedButton.styleFrom(
      minimumSize: const Size(0, 54),
      padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 10),
      foregroundColor: color,
      disabledForegroundColor: color,
      side: BorderSide(color: selected ? color : AppColors.border),
      backgroundColor: selected ? color.withValues(alpha: .13) : AppColors.surfaceHigh,
      disabledBackgroundColor: selected ? color.withValues(alpha: .1) : AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.small)),
    ),
    child: Text(
      valid == true ? '$title ✓' : title,
      textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 15, height: 1.3),
    ),
  );
}

class _Feedback extends StatefulWidget {
  const _Feedback(this.hit, this.text, {this.title, super.key});
  final bool hit;
  final String text;
  final String? title;
  @override
  State<_Feedback> createState() => _FeedbackState();
}

class _FeedbackState extends State<_Feedback> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Scrollable.ensureVisible(context, duration: _duration(context), alignment: 0.55);
    });
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.hit ? AppColors.green : AppColors.red;
    return Semantics(
      liveRegion: true,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: color.withValues(alpha: .1),
          borderRadius: BorderRadius.circular(AppRadius.small),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.title ?? (widget.hit ? 'Верно!' : 'Ещё потренируем'),
              style: TextStyle(color: color, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(widget.text, style: const TextStyle(fontSize: 16, height: 1.4)),
          ],
        ),
      ),
    );
  }
}

enum _Mode {
  mix('Микс', 'Выбор, обратный перевод и письмо', Icons.shuffle_rounded),
  cards('Карточки', 'Вспомни перевод до переворота', Icons.layers_outlined),
  write('По памяти', 'Напиши выражение по переводу', Icons.edit_outlined),
  pairs('Найди пары', 'Соедини слова с переводами', Icons.grid_view_rounded);

  const _Mode(this.title, this.subtitle, this.icon);
  final String title, subtitle;
  final IconData icon;
}

class _Lesson extends StatefulWidget {
  const _Lesson(this.state, this.words, this.title);
  final AtlasState state;
  final List<AtlasWord> words;
  final String title;
  @override
  State<_Lesson> createState() => _LessonState();
}

class _LessonState extends State<_Lesson> {
  AtlasState get data => widget.state;
  final _input = TextEditingController();
  final _focus = FocusNode();
  _Mode? _mode;
  late List<AtlasWord> _batch;
  late List<AtlasWord> _remaining;
  final _wrong = <AtlasWord>[];
  int _step = 0;
  bool _show = false, _revealed = false, _hint = false;
  bool? _correct;
  String? _picked;
  AtlasQuestion? _q;
  AtlasPairs? _pairs;
  bool get _cards => _mode == _Mode.cards;
  bool get _writing => _mode == _Mode.write || (_mode == _Mode.mix && _step % 3 == 2);

  @override
  void initState() {
    super.initState();
    final dates = {for (final w in widget.words) w.id: data.dueDate(w.id)};
    final words = List.of(widget.words)..sort((a, b) => dates[a.id]!.compareTo(dates[b.id]!));
    _load(words);
  }

  @override
  void dispose() {
    _focus.dispose();
    _input.dispose();
    unawaited(stopSpeech());
    super.dispose();
  }

  void _load(List<AtlasWord> words) {
    _mode = null;
    _batch = words.take(12).toList();
    _remaining = words.skip(12).toList();
  }

  void _start(_Mode mode) {
    setState(() {
      _batch.shuffle();
      _step = 0;
      _mode = mode;
      _wrong.clear();
      _prepare();
    });
  }

  void _prepare() {
    unawaited(stopSpeech());
    _correct = null;
    _picked = null;
    _q = null;
    _pairs = null;
    _show = _revealed = _hint = false;
    _input.clear();
    if (_step >= _batch.length) return;
    if (_mode == _Mode.pairs) {
      _pairs = AtlasPairs(_batch.sublist(_step));
    } else {
      _q = AtlasQuestion(_batch[_step], data.words, direct: _cards || (!_writing && _step % 3 == 0));
    }
  }

  void _next() {
    setState(() {
      _step += _pairs?.pack.length ?? 1;
      _prepare();
    });
  }

  void _score(AtlasWord w, bool hit) {
    final current = data.byId(w.id);
    // A word removed or edited on another device is no longer the same task.
    if (current?.term == w.term && current?.meaning == w.meaning) data.mark(w.id, hit);
    if (!hit) _wrong.add(w);
  }

  void _grade(bool hit, {String? picked}) {
    if (_correct != null || _q == null) return;
    _focus.unfocus();
    _score(_q!.word, hit);
    if (_cards) {
      _next();
      return;
    }
    setState(() {
      _picked = picked;
      _correct = hit;
    });
  }

  void _submit() {
    if (_input.text.trim().isEmpty) {
      _focus.requestFocus();
      return;
    }
    _grade(_q!.accepts(_input.text));
  }

  @override
  Widget build(BuildContext context) {
    if (_mode == null) return _picker(context);
    if (_step >= _batch.length) return _result(context);
    if (_pairs != null) return _pairBoard(context, _pairs!);
    final q = _q!, word = q.word;
    final graded = _correct != null;
    final spelling =
        _correct == true && _writing && _input.text.trim().toLowerCase() != q.answer.toLowerCase();
    return _pane(
      context,
      _mode!.title,
      (_mode, _step),
      [
        Text('${widget.title} · ${_step + 1} из ${_batch.length}', style: _muted),
        _gap,
        _progress(context, _step + (graded ? 1 : 0), _batch.length),
        _gap,
        if (_cards)
          ..._flashcard(context, q)
        else ...[
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppColors.surfaceHigh,
              borderRadius: BorderRadius.circular(AppRadius.medium),
            ),
            child: Column(
              children: [
                Text(_writing ? 'Вспомни выражение' : 'Выбери перевод', style: _muted),
                _gap,
                Text(q.prompt, textAlign: TextAlign.center, style: AppText.display(26, height: 1.2)),
              ],
            ),
          ),
          _gap,
          if (_writing) ...[
            TextField(
              key: const ValueKey('atlasTyped'),
              controller: _input,
              focusNode: _focus,
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.done,
              readOnly: graded,
              onSubmitted: (_) {
                if (!graded) _submit();
              },
              maxLength: 100,
              decoration: InputDecoration(
                labelText: data.lang == 'en' ? 'Напиши по-английски' : 'Напиши по-испански',
                counterText: '',
              ),
            ),
            if (_hint)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Подсказка · ${q.answer.characters.take(math.min(2, q.answer.characters.length - 1))}…',
                  style: _muted,
                ),
              ),
            if (!graded) ...[
              _gap,
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                runSpacing: 6,
                children: [
                  TextButton(
                    onPressed: () {
                      setState(() => _hint = true);
                      _focus.requestFocus();
                    },
                    child: const Text('Подсказка'),
                  ),
                  FilledButton(onPressed: _submit, child: const Text('Проверить')),
                ],
              ),
            ],
          ] else
            for (final choice in q.options) ...[
              _choice(
                choice,
                graded ? null : () => _grade(choice == q.answer, picked: choice),
                valid: !graded
                    ? null
                    : choice == q.answer
                    ? true
                    : choice == _picked
                    ? false
                    : null,
              ),
              const SizedBox(height: 8),
            ],
          if (graded) ...[
            _Feedback(
              _correct!,
              '${word.term} — ${word.meaning}${spelling ? '\nСравни с вариантом из словаря.' : ''}',
            ),
            FilledButton(onPressed: _next, child: Text(_step + 1 == _batch.length ? 'Итоги' : 'Дальше')),
          ],
        ],
        Row(
          children: [
            if (q.direct || graded) _Voice(data.lang, word.term),
            const Spacer(),
            if (!graded) TextButton(onPressed: () => _grade(false), child: const Text('Не помню')),
          ],
        ),
      ],
    );
  }

  Widget _picker(BuildContext context) {
    if (_batch.isEmpty) {
      final dates = data.words.map((w) => data.dueDate(w.id)).where((date) => date.isNotEmpty).toList()
        ..sort();
      final next = dates.firstOrNull?.split('-').reversed.join('.');
      return _pane(context, 'Повторение', 'empty', [
        Text(
          next == null ? 'Пока нет слов для повторения' : 'Ближайший повтор · $next',
          style: AppText.display(22),
        ),
        _gap,
        Text(
          'После верного ответа слово вернётся через день, затем через 3, 7, 14, 30, 60 и 90 дней. Если ошибёшься, его можно повторить сегодня. Досрочная тренировка не сдвигает дату.',
          style: _muted,
        ),
        _gap,
        FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Понятно')),
      ]);
    }
    return _pane(context, 'Как тренироваться?', 'modes', [
      Text(
        '${widget.title} · ${_batch.length}${_remaining.isEmpty ? '' : ' из ${_batch.length + _remaining.length}'}',
        style: _muted,
      ),
      _gap,
      for (final mode in _Mode.values)
        if (mode != _Mode.pairs || _batch.length > 1) ...[
          Material(
            color: AppColors.surfaceHigh,
            borderRadius: BorderRadius.circular(AppRadius.small),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => _start(mode),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
                child: Row(
                  children: [
                    Icon(mode.icon, color: AppColors.gold),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(mode.title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                          Text(mode.subtitle, style: _muted),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right_rounded),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
        ],
      ExpansionTile(
        title: const Text('Какие слова в раунде'),
        tilePadding: EdgeInsets.zero,
        children: [for (final w in _batch) Padding(padding: const EdgeInsets.all(6), child: Text(w.term))],
      ),
    ]);
  }

  List<Widget> _flashcard(BuildContext context, AtlasQuestion q) => [
    Material(
      color: AppColors.goldWash(.10),
      borderRadius: BorderRadius.circular(AppRadius.medium),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => setState(() {
          _show = !_show;
          _revealed = true;
        }),
        child: Container(
          constraints: const BoxConstraints(minHeight: 208),
          padding: const EdgeInsets.all(18),
          child: TweenAnimationBuilder<double>(
            duration: _duration(context, 340),
            tween: Tween(begin: 0, end: _show ? 1.0 : 0.0),
            builder: (context, v, _) {
              final back = v >= .5;
              return Transform(
                alignment: Alignment.center,
                transform: Matrix4.identity()
                  ..setEntry(3, 2, .001)
                  ..rotateY((back ? v - 1 : v) * math.pi),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(back ? 'Перевод' : 'Вспомни значение', style: _muted),
                    _gap,
                    Text(
                      back ? q.answer : q.prompt,
                      textAlign: TextAlign.center,
                      style: AppText.display(28, height: 1.22),
                    ),
                    _gap,
                    Text(
                      back ? q.prompt : 'Нажми, чтобы перевернуть',
                      textAlign: TextAlign.center,
                      style: _muted,
                    ),
                    _gap,
                    Icon(Icons.flip_rounded, color: AppColors.gold),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    ),
    if (_revealed) ...[
      _gap,
      Wrap(
        alignment: WrapAlignment.spaceEvenly,
        spacing: 4,
        runSpacing: 6,
        children: [
          OutlinedButton(onPressed: () => _grade(false), child: const Text('Ещё раз')),
          FilledButton(onPressed: () => _grade(true), child: const Text('Вспомнил')),
        ],
      ),
    ],
  ];
  Widget _pairBoard(BuildContext context, AtlasPairs p) {
    Widget tile(int i, bool right) {
      final id = right ? p.order[i] : i, w = p.pack[id], matched = p.matched.contains(id);
      return _choice(
        right ? w.meaning : w.term,
        matched
            ? null
            : () => setState(() {
                if (!right) {
                  p.select(i);
                  return;
                }
                final result = p.answer(i);
                if (result != null) _score(result.$1, result.$2);
              }),
        active: !right && p.selected == i,
        valid: matched ? true : null,
        key: ValueKey('pair-$right-$i'),
      );
    }

    return _pane(
      context,
      'Найди пары',
      (_mode, _step),
      [
        Text('Соедини выражение слева с переводом справа.', style: _muted),
        _gap,
        _progress(context, _step + p.matched.length, _batch.length),
        _gap,
        for (var i = 0; i < p.pack.length; i++) ...[
          Row(
            children: [
              Expanded(child: tile(i, false)),
              const SizedBox(width: 8),
              Expanded(child: tile(i, true)),
            ],
          ),
          const SizedBox(height: 10),
        ],
        Semantics(liveRegion: true, child: Text(p.message, style: _muted)),
        if (p.done) FilledButton(onPressed: _next, child: const Text('Дальше')),
      ],
    );
  }

  Widget _result(BuildContext context) => _pane(context, 'Результат', 'result', [
    Icon(Icons.auto_awesome_rounded, color: AppColors.gold, size: 46),
    _gap,
    Text(
      '${_batch.length - _wrong.length} из ${_batch.length}',
      style: AppText.display(34),
      textAlign: TextAlign.center,
    ),
    _gap,
    Text(_cards ? 'По самооценке' : 'С первой попытки', textAlign: TextAlign.center, style: _muted),
    _gap,
    Text(
      'Сегодня в работе · ${data.todayCount} из ${data.goal} слов. ${_wrong.isEmpty ? 'Даты повторения сохранены в словаре.' : 'Трудные слова остались в очереди на сегодня.'}',
    ),
    _gap,
    if (_wrong.isNotEmpty) ...[
      FilledButton(
        onPressed: () {
          _batch = List.of(_wrong);
          _start(_mode == _Mode.pairs && _batch.length == 1 ? _Mode.cards : _mode!);
        },
        child: Text('Повторить трудные · ${_wrong.length}'),
      ),
      _gap,
    ],
    if (_remaining.isNotEmpty) ...[
      FilledButton(onPressed: () => setState(() => _load(_remaining)), child: const Text('Следующий набор')),
      _gap,
    ],
    if (_batch.first.n >= 0 && _batch.every((w) => w.n == _batch.first.n)) ...[
      OutlinedButton(
        onPressed: () => Navigator.pop(context, _batch.first.n),
        child: const Text('К рассказу по теме'),
      ),
      _gap,
    ],
    FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Готово')),
  ]);
}
