part of 'play.dart';

class _PlayExercise extends StatefulWidget {
  final List<Line> lines;
  final AcademyTurn turn;
  final StudyLanguage language;
  final int accessory;
  final String caption;
  final bool typing;
  final int combo;
  final bool motion;
  final bool wide;
  final ValueChanged<Set<int>> onAnswer;
  final VoidCallback? onAdvance;
  final String nextText;
  final bool saveError;

  const _PlayExercise({
    super.key,
    required this.lines,
    required this.turn,
    required this.language,
    required this.accessory,
    required this.caption,
    required this.typing,
    required this.combo,
    required this.motion,
    required this.wide,
    required this.onAnswer,
    required this.onAdvance,
    required this.nextText,
    required this.saveError,
  });

  @override
  State<_PlayExercise> createState() => _PlayExerciseState();
}

class _PlayExerciseState extends State<_PlayExercise> {
  AcademyTurn get turn => widget.turn;
  Line get line => widget.lines[turn.row];
  Exercise get kind => turn.kind;
  final _input = TextEditingController();
  late bool _typing = widget.typing;
  final _tiles = <int>[];
  final _matched = <int>{};
  final _errors = <int>{};
  int? _left;
  int? _right;
  String? _choice;
  bool _checked = false;
  bool _reading = false;
  bool _speaking = false;
  bool _unavailable = false;
  final _feedbackKey = GlobalKey();
  Timer? _timer;
  int? _seconds;

  @override
  void initState() {
    super.initState();
    if (kind == Exercise.blitz) {
      _seconds = 15;
      _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
        setState(() => _seconds = _seconds! - 1);
        if (_seconds == 0) timer.cancel();
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _input.dispose();
    super.dispose();
  }

  String get _puzzle => _tiles.map((i) => turn.choices[i]).join(' ');
  bool get _canSubmit => switch (kind) {
    Exercise.puzzle => _tiles.length == turn.choices.length,
    Exercise.gap when _typing => _input.text.trim().isNotEmpty,
    Exercise.pairs => _matched.length == turn.pairs.length,
    _ => _choice != null,
  };

  void _submit() {
    if (_checked || !_canSubmit) return;
    final answer = switch (kind) {
      Exercise.puzzle => _puzzle,
      Exercise.gap when _typing => _input.text,
      _ => _choice ?? '',
    };
    _timer?.cancel();
    FocusScope.of(context).unfocus();
    setState(() {
      _checked = true;
      if (kind != Exercise.pairs && !turn.accepts(answer)) _errors.add(turn.row);
    });
    widget.onAnswer(Set.of(_errors));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _feedbackKey.currentContext;
      if (target == null) return;
      Scrollable.ensureVisible(
        target,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        duration: Duration(milliseconds: widget.motion ? 180 : 0),
      );
    });
  }

  Future<void> _speak(String text) async {
    if (_speaking) return;
    setState(() => _speaking = true);
    final ok = await speakLine(widget.language, text);
    if (!mounted) return;
    setState(() {
      _speaking = false;
      _unavailable = !ok;
      if (!ok) _reading = true;
    });
  }

  String get _title => switch (kind) {
    Exercise.dialogue => 'Продолжи разговор',
    Exercise.translation => 'Выбери перевод',
    Exercise.puzzle => 'Собери фразу',
    Exercise.gap => 'Заполни пропуск',
    Exercise.pairs => 'Найди пары',
    Exercise.blitz => 'Верный перевод?',
    Exercise.listening => 'Что прозвучало?',
    Exercise.meaning => 'Что это значит?',
  };

  String get _hint => switch (kind) {
    Exercise.dialogue => 'Выбери реплику, которая подходит по смыслу.',
    Exercise.translation =>
      'Переведи фразу на ${widget.language == StudyLanguage.en ? "английский" : "испанский"}.',
    Exercise.puzzle => 'Нажимай на слова по порядку. Нажми ещё раз, чтобы вернуть слово.',
    Exercise.gap =>
      _typing ? 'Впиши пропущенное слово или выражение.' : 'Выбери подходящее слово или выражение.',
    Exercise.pairs => 'Соедини слово и его значение. Можно начать с любой стороны.',
    Exercise.blitz => 'Сравни слово и перевод. Если время выйдет, продолжишь без штрафа.',
    Exercise.listening => 'Послушай реплику и выбери её перевод.',
    Exercise.meaning => 'Подбери значение выделенного выражения по контексту.',
  };

  @override
  Widget build(BuildContext context) {
    final wide = widget.wide;
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${widget.caption}  ·  ${widget.language.title}'.toUpperCase(),
          style: kEyebrowStyle.copyWith(color: AppColors.gold),
        ),
        const SizedBox(height: 9),
        Text(_title, style: AppText.display(wide ? 34 : 26, height: 1.12)),
        const SizedBox(height: 7),
        Text(_hint, style: TextStyle(color: AppColors.textDim, fontSize: 14, height: 1.4)),
        SizedBox(height: wide ? 24 : 16),
        _prompt(),
      ],
    );
    final work = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (kind == Exercise.pairs)
          _pairs()
        else if (kind == Exercise.puzzle)
          _puzzleBoard()
        else if (kind == Exercise.gap)
          _gap()
        else
          _choices(),
        SizedBox(height: wide ? 22 : 14),
        Column(
          key: _feedbackKey,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_checked) ...[_feedback(), const SizedBox(height: 12)],
            if (widget.saveError)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  'Не удалось сохранить результат. Попробуй ещё раз.',
                  style: TextStyle(color: AppColors.red),
                ),
              ),
            if (_checked || kind != Exercise.pairs)
              FilledButton(
                key: const ValueKey('academy-submit'),
                onPressed: _checked
                    ? widget.onAdvance
                    : _canSubmit
                    ? _submit
                    : null,
                child: Text(
                  _checked ? widget.nextText : 'Проверить',
                  style: TextStyle(fontFamily: AppTheme.spec.bodyFont, fontWeight: FontWeight.w700),
                ),
              ),
          ],
        ),
      ],
    );
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: widget.motion ? 12 : 0, end: 0),
      duration: Duration(milliseconds: widget.motion ? 220 : 0),
      curve: Curves.easeOut,
      builder: (_, offset, child) => Transform.translate(offset: Offset(0, offset), child: child),
      child: wide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 10, child: heading),
                const SizedBox(width: 36),
                Expanded(flex: 11, child: work),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [heading, const SizedBox(height: 16), work],
            ),
    );
  }

  Widget _prompt() {
    final chapter = turn.row ~/ lessonsPerChapter;
    final dialogue = kind == Exercise.dialogue;
    final speakText = dialogue ? line.cue : line.text;
    final highlighted = AppText.display(widget.wide ? 24 : 21, height: 1.25);
    final muted = TextStyle(color: AppColors.textDim, fontSize: 14, height: 1.4);
    return PlannerPanel(
      accent: AppColors.blue,
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (dialogue ||
              kind == Exercise.puzzle ||
              (widget.wide && ![Exercise.pairs, Exercise.blitz].contains(kind)))
            SizedBox(
              height: widget.wide ? 170 : 106,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ChapterArt(
                    chapter: chapter,
                    spanish: widget.language == StudyLanguage.es,
                    animate: widget.motion,
                  ),
                  Positioned(
                    bottom: 10,
                    left: 14,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                        child: Text(
                          chapterScenes[chapter],
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Padding(
            padding: EdgeInsets.all(widget.wide ? 20 : 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (dialogue || kind == Exercise.listening || kind == Exercise.pairs) ...[
                  Row(
                    children: [
                      MonkeyBuddy(
                        size: widget.wide ? 68 : 52,
                        happy: _checked && _errors.isEmpty,
                        accessory: widget.accessory,
                      ),
                      const SizedBox(width: 12),
                      if (dialogue) ...[
                        Expanded(child: Text(line.cue, style: highlighted)),
                        IconButton(
                          tooltip: 'Послушать вопрос',
                          onPressed: _speaking ? null : () => _speak(speakText),
                          icon: Icon(Icons.volume_up_outlined, color: AppColors.blue),
                        ),
                      ] else if (kind == Exercise.pairs)
                        Expanded(
                          child: Text('Пары  ${_matched.length} / ${turn.pairs.length}', style: highlighted),
                        )
                      else
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: _speaking ? null : () => _speak(speakText),
                            icon: const Icon(Icons.volume_up_rounded),
                            label: Text(_speaking ? 'Слушаем…' : 'Послушать'),
                          ),
                        ),
                    ],
                  ),
                  if (kind == Exercise.listening && !_reading && !_checked)
                    TextButton(
                      onPressed: () => setState(() => _reading = true),
                      child: const Text('Показать текст'),
                    ),
                  if (_unavailable)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text(
                        !kIsWeb && defaultTargetPlatform == TargetPlatform.windows
                            ? 'Пока можно прочитать реплику. Для озвучивания проверь, установлен ли в Windows ${widget.language == StudyLanguage.es ? "испанский" : "английский"} голос.'
                            : 'Озвучивание недоступно. Можно прочитать реплику.',
                        style: muted,
                      ),
                    ),
                  if (kind == Exercise.listening && (_reading || _checked)) ...[
                    const SizedBox(height: 10),
                    Text(line.text, style: highlighted),
                  ],
                  if (dialogue) ...[
                    const SizedBox(height: 12),
                    const Divider(),
                    const SizedBox(height: 12),
                    Text('Твоя реплика', style: muted),
                    Text(
                      line.ru,
                      style: TextStyle(color: AppColors.text, fontSize: 17, fontWeight: FontWeight.w500),
                    ),
                  ],
                ] else if (kind == Exercise.blitz) ...[
                  Text(line.word, style: highlighted),
                  const SizedBox(height: 6),
                  Text(turn.blitzMeaning, style: highlighted.copyWith(color: AppColors.blue)),
                  if (!_checked) ...[
                    const SizedBox(height: 10),
                    if (_seconds == null || _seconds == 0)
                      Text('Без таймера', style: muted)
                    else
                      Row(
                        children: [
                          Icon(Icons.timer_outlined, color: AppColors.gold, size: 19),
                          const SizedBox(width: 6),
                          Text('$_seconds с', style: AppText.number(16, color: AppColors.gold)),
                          const SizedBox(width: 6),
                          Expanded(
                            child: TextButton(
                              onPressed: () {
                                _timer?.cancel();
                                setState(() => _seconds = null);
                              },
                              child: const Text('Без таймера'),
                            ),
                          ),
                        ],
                      ),
                  ],
                ] else if (kind == Exercise.meaning) ...[
                  Text(line.word, style: highlighted.copyWith(color: AppColors.gold)),
                  const SizedBox(height: 7),
                  Text(line.text, style: muted),
                ] else ...[
                  if (kind == Exercise.gap) ...[
                    Text(gapText(line), style: highlighted),
                    const SizedBox(height: 10),
                  ],
                  Text(line.ru, style: kind == Exercise.gap ? muted : highlighted),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _choices() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, answer) in turn.choices.indexed) ...[
        if (i > 0) const SizedBox(height: 10),
        _option(
          key: ValueKey('choice-$i'),
          text: answer,
          leading: '${i + 1}',
          selected: _choice == answer,
          correct: _checked && turn.accepts(answer),
          wrong: _checked && _choice == answer && !turn.accepts(answer),
          onTap: () => setState(() => _choice = answer),
        ),
      ],
    ],
  );

  Widget _option({
    required Key key,
    required String text,
    required VoidCallback? onTap,
    String? leading,
    bool selected = false,
    bool correct = false,
    bool wrong = false,
  }) {
    final color = correct
        ? AppColors.green
        : wrong
        ? AppColors.red
        : AppColors.gold;
    final active = correct || selected || wrong;
    final radius = BorderRadius.circular(AppRadius.small);
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        animationDuration: Duration(milliseconds: widget.motion ? 140 : 0),
        color: active ? color.withValues(alpha: .13) : AppColors.surface,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: active ? color : AppColors.border, width: active ? 1.5 : 1),
          borderRadius: radius,
        ),
        child: InkWell(
          key: key,
          onTap: _checked ? null : onTap,
          borderRadius: radius,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              child: Row(
                children: [
                  if (leading != null) ...[
                    Container(
                      alignment: Alignment.center,
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: active ? color : AppColors.surfaceHigh,
                        shape: BoxShape.circle,
                      ),
                      child: correct || wrong
                          ? Icon(
                              correct ? Icons.check_rounded : Icons.close_rounded,
                              size: 18,
                              color: AppTheme.spec.isDark ? AppColors.bg : Colors.white,
                            )
                          : FittedBox(
                              child: Text(
                                leading,
                                style: AppText.number(
                                  14,
                                  color: active ? AppColors.onGold : AppColors.textDim,
                                ),
                              ),
                            ),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: Text(
                      text,
                      textAlign: leading == null ? TextAlign.center : TextAlign.left,
                      style: TextStyle(
                        fontSize: 16,
                        color: AppColors.text,
                        fontWeight: FontWeight.w500,
                        height: 1.35,
                      ),
                    ),
                  ),
                  if (leading == null && (correct || wrong))
                    Icon(correct ? Icons.check_rounded : Icons.close_rounded, color: color, size: 16),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _gap() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_typing) ...[
          TextField(
            controller: _input,
            readOnly: _checked,
            autocorrect: false,
            enableSuggestions: false,
            decoration: const InputDecoration(hintText: 'Твой ответ'),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _submit(),
          ),
          if (!_checked && widget.language == StudyLanguage.es)
            Wrap(
              children: [
                for (final character in 'áéíóúñü'.split(''))
                  TextButton(
                    style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(40, 42)),
                    onPressed: () {
                      final text = _input.text;
                      final sel = _input.selection;
                      final start = sel.isValid ? sel.start : text.length;
                      setState(
                        () => _input.value = TextEditingValue(
                          text: text.replaceRange(start, sel.isValid ? sel.end : start, character),
                          selection: TextSelection.collapsed(offset: start + 1),
                        ),
                      );
                    },
                    child: Text(character, style: const TextStyle(fontSize: 17)),
                  ),
              ],
            ),
        ] else
          _choices(),
        if (!_checked)
          TextButton.icon(
            onPressed: () => setState(() => _typing = !_typing),
            icon: Icon(_typing ? Icons.list_alt_rounded : Icons.keyboard_alt_outlined, size: 18),
            label: Text(_typing ? 'Выбрать из списка' : 'Ввести с клавиатуры'),
          ),
      ],
    );
  }

  Widget _puzzleBoard() {
    Widget word(int i, bool placed) {
      final used = !placed && _tiles.contains(i);
      return OutlinedButton(
        key: ValueKey('${placed ? 'placed' : 'tile'}-$i'),
        onPressed: _checked || used
            ? null
            : () => setState(() {
                if (placed) {
                  _tiles.remove(i);
                } else {
                  _tiles.add(i);
                }
              }),
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.small)),
          backgroundColor: placed ? AppColors.goldWash(.13) : AppColors.surface,
          side: BorderSide(color: placed ? AppColors.gold : AppColors.border),
          disabledForegroundColor: placed ? AppColors.text : AppColors.textDim.withValues(alpha: .35),
          foregroundColor: AppColors.text,
        ),
        child: Text(turn.choices[i], style: TextStyle(fontFamily: AppTheme.spec.bodyFont, fontSize: 16)),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          constraints: const BoxConstraints(minHeight: 82),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadius.small),
            border: Border.all(color: AppColors.border),
          ),
          child: _tiles.isEmpty
              ? Center(
                  child: Text('Твоя фраза', style: TextStyle(color: AppColors.textDim)),
                )
              : Wrap(spacing: 6, runSpacing: 4, children: [for (final i in _tiles) word(i, true)]),
        ),
        const SizedBox(height: 12),
        if (!_checked)
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [for (var i = 0; i < turn.choices.length; i++) word(i, false)],
          ),
      ],
    );
  }

  void _match(int row, bool left) {
    setState(() {
      if (_left != null && _right != null) {
        _left = _right = null;
      }
      if (left) {
        _left = _left == row ? null : row;
      } else {
        _right = _right == row ? null : row;
      }
      if (_left == null || _right == null) return;
      if (_left == _right) {
        _matched.add(row);
        _left = _right = null;
      } else {
        _errors.add(_left!);
      }
    });
    if (_canSubmit) _submit();
  }

  Widget _pairs() {
    final mismatch = _left != null && _right != null;
    Widget cell(int value, bool left) {
      final selected = (left ? _left : _right) == value;
      final paired = _matched.contains(value);
      return _option(
        key: ValueKey('${left ? "word" : "meaning"}-$value'),
        text: left ? widget.lines[value].word : widget.lines[value].meaning,
        onTap: paired ? null : () => _match(value, left),
        selected: selected,
        wrong: selected && mismatch,
        correct: paired,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, value) in turn.pairs.indexed) ...[
          if (i > 0) const SizedBox(height: 10),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: cell(value, true)),
                const SizedBox(width: 10),
                Expanded(child: cell(turn.rightColumn[i], false)),
              ],
            ),
          ),
        ],
        if (mismatch)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              'Эти слова не совпадают. Попробуй другую пару.',
              style: TextStyle(color: AppColors.red),
            ),
          ),
      ],
    );
  }

  Widget _feedback() {
    final ok = _errors.isEmpty;
    final color = ok ? AppColors.green : AppColors.red;
    final title = switch (kind) {
      Exercise.pairs when !ok => 'Все пары собраны',
      _ when !ok => 'Разберём ответ',
      Exercise.blitz when (_seconds ?? 0) > 0 => 'Верно за ${max(1, 15 - _seconds!)} с!',
      _ when widget.combo >= 2 => 'Верно · ${widget.combo} подряд!',
      _ => 'Верно!',
    };
    final rows = kind == Exercise.pairs ? turn.pairs : [turn.row];
    final said = !ok && kind == Exercise.dialogue
        ? widget.lines.where((l) => l.text == _choice).firstOrNull?.ru
        : null;
    return Semantics(
      liveRegion: true,
      child: PlannerPanel(
        accent: color,
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(ok ? Icons.check_circle_outline : Icons.lightbulb_outline, color: color),
                const SizedBox(width: 8),
                Expanded(child: Text(title, style: AppText.display(19, height: 1.2))),
              ],
            ),
            if (said != null) ...[
              const SizedBox(height: 8),
              Text('Твой ответ означает «$said»', style: TextStyle(color: AppColors.textDim)),
              const SizedBox(height: 10),
              const Text('Подходящая реплика', style: TextStyle(fontWeight: FontWeight.w600)),
            ],
            if (kind != Exercise.pairs) ...[
              const SizedBox(height: 8),
              Text(
                line.text,
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16, color: AppColors.text),
              ),
              Text(line.ru, style: TextStyle(fontSize: 14, color: AppColors.textDim)),
            ],
            for (final row in rows) ...[
              const SizedBox(height: 6),
              Text(
                '${widget.lines[row].word} — ${widget.lines[row].meaning}',
                style: TextStyle(color: AppColors.text, fontWeight: FontWeight.w600),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
