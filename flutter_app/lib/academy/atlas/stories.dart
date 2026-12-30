part of 'atlas_lessons.dart';

/// Match whole words only. A phrase such as "pedir la cuenta" must win over
/// shorter words nested within it, without changing punctuation or spacing.
List<({int start, int end, AtlasWord word})> atlasHighlights(String line, List<AtlasWord> words) {
  final spans = <({int start, int end, AtlasWord word})>[];
  final letter = RegExp(r'\p{L}', unicode: true);
  String fold(String value) => value.toLowerCase().replaceAll('’', "'").replaceAll('‘', "'");
  final text = fold(line);
  final sorted = List.of(words)..sort((a, b) => b.term.length.compareTo(a.term.length));
  for (final word in sorted) {
    final term = fold(word.term);
    if (term.isEmpty) continue;
    for (var start = text.indexOf(term); start >= 0; start = text.indexOf(term, start + term.length)) {
      final end = start + term.length;
      if (start > 0 && letter.hasMatch(text[start - 1])) continue;
      if (end < text.length && letter.hasMatch(text[end])) continue;
      if (spans.any((s) => start < s.end && end > s.start)) continue;
      spans.add((start: start, end: end, word: word));
    }
  }
  return spans..sort((a, b) => a.start.compareTo(b.start));
}

class _Reader extends StatefulWidget {
  const _Reader(this.data, this.topic);
  final AtlasState data;
  final int topic;
  @override
  State<_Reader> createState() => _ReaderState();
}

class _ReaderState extends State<_Reader> {
  AtlasState get data => widget.data;
  late final story = atlasStory(data.lang, widget.topic);
  late final bank = data.topicWords(widget.topic, allLevels: true);
  late final order = List.generate(story.answers.length, (i) => i)..shuffle();
  late int pos = data.position(widget.topic).clamp(0, story.lines.length);
  bool translate = false, full = false;
  int? picked;
  ({int row, int start, AtlasWord word})? active;
  final details = GlobalKey();

  @override
  void dispose() {
    unawaited(stopSpeech());
    super.dispose();
  }

  void _move(int next) {
    unawaited(stopSpeech());
    setState(() {
      pos = next;
      active = null;
      picked = null;
      translate = full = false;
    });
    data.saveBook(widget.topic, pos);
  }

  void _toggle(int row, int start, AtlasWord word) {
    final value = (row: row, start: start, word: word);
    setState(() => active = active == value ? null : value);
    if (active != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final card = details.currentContext;
        if (mounted && card != null) {
          Scrollable.ensureVisible(card, alignment: .67, duration: _duration(context));
        }
      });
    }
  }

  Widget _line(int row) {
    final text = story.lines[row].$1;
    final spans = <InlineSpan>[];
    var offset = 0;
    const style = TextStyle(fontSize: 21, height: 1.55, fontWeight: FontWeight.w500);
    for (final s in atlasHighlights(text, bank)) {
      final selected = active?.row == row && active?.start == s.start;
      if (s.start > offset) spans.add(TextSpan(text: text.substring(offset, s.start)));
      final label = text.substring(s.start, s.end);
      spans.add(
        WidgetSpan(
          alignment: PlaceholderAlignment.baseline,
          baseline: TextBaseline.alphabetic,
          child: Semantics(
            selected: selected,
            child: TextButton(
              key: ValueKey('phrase-$row-${s.start}'),
              onPressed: () => _toggle(row, s.start, s.word),
              style: TextButton.styleFrom(
                minimumSize: const Size(42, 45),
                padding: const EdgeInsets.symmetric(horizontal: 2),
                foregroundColor: AppColors.gold,
                backgroundColor: selected ? AppColors.goldWash(.15) : null,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
              ),
              child: Text(
                label,
                style: style.copyWith(
                  decoration: TextDecoration.underline,
                  decorationColor: AppColors.gold,
                  decorationStyle: selected ? TextDecorationStyle.solid : TextDecorationStyle.dotted,
                ),
              ),
            ),
          ),
        ),
      );
      offset = s.end;
    }
    if (offset < text.length) spans.add(TextSpan(text: text.substring(offset)));
    return Text.rich(TextSpan(children: spans), style: style);
  }

  Widget _card(AtlasWord word) {
    final pinned = data.isPinned(word.id);
    return Container(
      key: details,
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.fromLTRB(12, 8, 2, 8),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(AppRadius.small),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(word.term, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                Text(word.meaning, style: _muted),
              ],
            ),
          ),
          _Voice(data.lang, word.term, title: 'Произношение слова'),
          IconButton(
            tooltip: pinned ? 'Снять закладку' : 'В словарь',
            onPressed: () => data.pin(word.id),
            icon: Icon(pinned ? Icons.bookmark : Icons.bookmark_border, color: AppColors.gold),
          ),
        ],
      ),
    );
  }

  List<Widget> _quiz() {
    final done = picked == 0;
    return [
      Text(story.q, style: AppText.display(22, height: 1.24)),
      _gap,
      for (final i in order) ...[
        _choice(
          story.answers[i],
          done
              ? null
              : () {
                  setState(() => picked = i);
                  if (i == 0) data.saveBook(widget.topic, pos, done: true);
                },
          valid: picked == i ? i == 0 : null,
        ),
        const SizedBox(height: 8),
      ],
      if (picked != null)
        _Feedback(
          done,
          done ? story.why : 'Можно перечитать рассказ или выбрать другой ответ.',
          key: ValueKey(picked),
          title: done ? 'Верно!' : 'Подумай ещё',
        ),
      if (done) ...[
        FilledButton(
          onPressed: () => Navigator.pop(context, widget.topic),
          child: const Text('Учить слова темы'),
        ),
        _gap,
        OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Готово')),
        _gap,
      ],
      TextButton(onPressed: () => _move(0), child: const Text('Перечитать сначала')),
    ];
  }

  List<Widget> _passage() {
    final end = pos == story.lines.length - 1 || full;
    return [
      for (var i = full ? 0 : pos; i < (full ? story.lines.length : pos + 1); i++) ...[
        _line(i),
        if (active?.row == i) _card(active!.word),
        if (translate) ...[
          const SizedBox(height: 6),
          Text(story.lines[i].$2, style: _muted.copyWith(fontSize: 16)),
        ],
        _gap,
      ],
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          _Voice(data.lang, full ? story.lines.map((line) => line.$1).join(' ') : story.lines[pos].$1),
          TextButton(
            onPressed: () => setState(() => translate = !translate),
            child: Text(translate ? 'Скрыть перевод' : 'Перевод'),
          ),
          TextButton(
            onPressed: () {
              unawaited(stopSpeech());
              setState(() {
                full = !full;
                active = null;
              });
            },
            child: Text(full ? 'По фразам' : 'Весь текст'),
          ),
        ],
      ),
      Text('Нажми на подчёркнутую фразу, чтобы увидеть перевод и добавить её в словарь.', style: _muted),
      _gap,
      Row(
        children: [
          if (pos > 0 && !full)
            IconButton(
              onPressed: () => _move(pos - 1),
              tooltip: 'Предыдущая фраза',
              icon: const Icon(Icons.arrow_back),
            ),
          Expanded(
            child: FilledButton(
              onPressed: () => _move(end ? story.lines.length : pos + 1),
              child: Text(
                end ? 'Вопрос по тексту' : 'Дальше · ${pos + 1} / ${story.lines.length}',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ],
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final quiz = pos == story.lines.length;
    return _pane(
      context,
      story.ru,
      (pos, full),
      [
        if (!quiz || MediaQuery.sizeOf(context).height > 730) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.medium),
            child: AspectRatio(aspectRatio: 2, child: AtlasScene(widget.topic, animate: pos == 0 && !full)),
          ),
          _gap,
        ],
        Text('${story.title} · ${story.level}', style: _muted),
        _gap,
        _progress(context, quiz || full ? story.lines.length : pos + 1, story.lines.length),
        _gap,
        if (quiz) ..._quiz() else ..._passage(),
      ],
    );
  }
}
