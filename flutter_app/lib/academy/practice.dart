part of 'academy_screen.dart';

Widget _sceneLink(BuildContext context, StudyWord word) {
  final scene = word.scene;
  if (kIsWeb ||
      !PlayerScreen.isSupported ||
      scene == null ||
      (scene.movieId ?? 0) <= 0 ||
      scene.ms == null ||
      scene.ms! < 1000 ||
      scene.ms! > 86400000 ||
      !Config.watchSources.containsKey(scene.seekSource)) {
    return const SizedBox.shrink();
  }
  return TextButton.icon(
    icon: const Icon(Icons.play_circle_outline_rounded, size: 18),
    label: const Text('К сцене'),
    onPressed: () => Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PlayerScreen(
          title: scene.title,
          tmdbId: scene.movieId!,
          mediaType: scene.episode == null ? 'movie' : 'tv',
          source: scene.seekSource,
          season: scene.season ?? 1,
          episode: scene.episode ?? 1,
          startAt: Duration(milliseconds: scene.ms!),
        ),
      ),
    ),
  );
}

enum _Shelf {
  all('Все'),
  due('На сегодня'),
  movie('Из плеера'),
  errors('Мои ошибки');

  const _Shelf(this.title);
  final String title;
  bool accepts(Recall item, int today) => switch (this) {
    all => true,
    due => item.due <= today,
    movie => item.film,
    errors => item.missed,
  };
  String get hint => switch (this) {
    all => 'Пройди урок или сохрани слово в субтитрах плеера. Оно появится здесь.',
    due => 'На сегодня всё. Следующая тренировка появится, когда придёт время повторить слова.',
    movie =>
      'Включи обучение в плеере, выбери язык субтитров и сохрани слово. В этом списке видны слова выбранного языка.',
    errors => 'Пока нет слов с ошибками. Можно потренироваться во вкладке «Все».',
  };
}

class _Words extends StatefulWidget {
  final Academy a;
  final _Shelf filter;
  final ValueChanged<_Shelf> onSelect;
  const _Words({required this.a, required this.filter, required this.onSelect});
  @override
  State<_Words> createState() => _WordsState();
}

class _WordsState extends State<_Words> {
  int limit = 30;
  String query = '';
  @override
  void dispose() {
    unawaited(stopSpeech());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.a;
    final deck = a.deck;
    final today = a.today;
    final items = deck
        .where(
          (e) =>
              widget.filter.accepts(e, today) &&
              '${e.term.word} ${e.term.meaning}'.toLowerCase().contains(query),
        )
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 14,
          runSpacing: 12,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('${a.language.title} · ${a.level.code}', style: AppText.display(23, height: 1.2)),
            if (items.isNotEmpty)
              FilledButton.icon(
                onPressed: () => _practice(context, a, items),
                icon: const Icon(Icons.play_arrow_rounded),
                label: Text('Тренировка · ${math.min(5, items.length)}'),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'Слова курса и субтитров возвращаются через 1, 3, 7, 14 и 30 дней. Ошибки можно разобрать сразу.',
          style: _sub(),
        ),
        _gutter,
        if (deck.isNotEmpty) ...[
          TextField(
            onChanged: (text) => setState(() {
              limit = 30;
              query = text.trim().toLowerCase();
            }),
            decoration: const InputDecoration(
              hintText: 'Найти слово или перевод',
              prefixIcon: Icon(Icons.search_rounded),
            ),
          ),
          const SizedBox(height: 12),
        ],
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final s in _Shelf.values)
              ChoiceChip(
                selectedColor: AppColors.goldWash(.16),
                checkmarkColor: AppColors.gold,
                side: BorderSide(color: widget.filter == s ? AppColors.gold : AppColors.border),
                label: Text('${s.title} · ${deck.where((e) => s.accepts(e, today)).length}'),
                selected: widget.filter == s,
                onSelected: (_) {
                  limit = 30;
                  widget.onSelect(s);
                },
              ),
          ],
        ),
        _gutter,
        if (items.isEmpty)
          _panel(
            Column(
              children: [
                MonkeyBuddy(size: 82, accessory: a.accessory),
                _gutter,
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 402),
                  child: Text(
                    query.isEmpty ? widget.filter.hint : 'Ничего не найдено. Проверь написание.',
                    style: _sub(16),
                    textAlign: TextAlign.center,
                  ),
                ),
                _gutter,
                if (query.isEmpty && widget.filter == _Shelf.all)
                  FilledButton(
                    onPressed: () => _launch(context, a, a.position),
                    child: const Text('Начать урок'),
                  )
                else if (widget.filter != _Shelf.all)
                  OutlinedButton(
                    onPressed: () => widget.onSelect(_Shelf.all),
                    child: const Text('Все слова'),
                  ),
              ],
            ),
            pad: 26,
          )
        else
          _panel(
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (index, e) in items.take(limit).indexed) ...[
                  if (index > 0) const Divider(height: 1),
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                    leading: Icon(
                      e.film ? Icons.movie_outlined : Icons.school_outlined,
                      color: e.missed ? AppColors.red : AppColors.gold,
                    ),
                    title: Text(e.term.word, style: AppText.display(18, height: 1.3)),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(e.term.meaning, style: TextStyle(color: AppColors.text, fontSize: 15)),
                        if (e.term.example.isNotEmpty) Text(e.term.example, style: _sub()),
                        if (e.film) _sceneLink(context, e.term),
                        const SizedBox(height: 4),
                        Text(
                          '${e.origin} · ${e.missed
                              ? 'Разобрать ошибку'
                              : e.due <= today
                              ? 'Пора повторить'
                              : 'Через ${e.due - today} дн.'}',
                          style: _sub(12).copyWith(color: e.missed ? AppColors.red : AppColors.textDim),
                        ),
                      ],
                    ),
                    trailing: IconButton(
                      tooltip: 'Прослушать',
                      icon: const Icon(Icons.volume_up_outlined),
                      onPressed: () async {
                        final ok = await speakLine(a.language, e.term.word);
                        if (!ok && context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('На устройстве нет подходящего голоса для этого языка.'),
                            ),
                          );
                        }
                      },
                    ),
                    onTap: () => _practice(context, a, [e]),
                  ),
                ],
                if (limit < items.length)
                  TextButton(onPressed: () => setState(() => limit += 30), child: const Text('Показать ещё')),
              ],
            ),
            pad: 10,
          ),
      ],
    );
  }
}

Future<void> _practice(BuildContext context, Academy a, List<Recall> list) async {
  final items = [...list]..shuffle();
  // Shuffle within priority groups so a long list also gets practice.
  int rank(Recall item) => item.missed
      ? 0
      : item.due <= a.today
      ? 1
      : 2;
  items.sort((x, y) => rank(x).compareTo(rank(y)));
  unawaited(stopSpeech());
  if (context.mounted) {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => _Practice(a: a, items: items.take(5).toList()),
      ),
    );
  }
}

class _Practice extends StatefulWidget {
  final Academy a;
  final List<Recall> items;
  const _Practice({required this.a, required this.items});
  @override
  State<_Practice> createState() => _PracticeState();
}

class _PracticeState extends State<_Practice> {
  int index = 0, xp = 0, correct = 0;
  bool? response;
  String? selected;
  bool saving = false;
  bool typing = false;
  final input = TextEditingController();
  final _errors = <Recall>[];
  late final _choices = questions(widget.items.map((i) => i.term));
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> answer(String value) async {
    if (response != null || saving || value.trim().isEmpty) return;
    final e = widget.items[index];
    final right = typing ? normalAnswer(value) == normalAnswer(e.term.word) : e.term.answer == value;
    setState(() {
      response = right;
      selected = value;
      if (right) {
        correct++;
      } else {
        _errors.add(e);
      }
      saving = true;
    });
    final points = await widget.a.recall(e, right);
    if (mounted) {
      setState(() {
        xp += points;
        saving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final done = index == widget.items.length;
    final item = done ? null : widget.items[index];
    final word = item?.term;
    final a = widget.a;
    return Scaffold(
      appBar: AppBar(title: Text('Повторение · ${a.language.title}', style: AppText.display(18))),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 660),
            child: ListView(
              padding: const EdgeInsets.all(18),
              children: [
                LinearProgressIndicator(
                  value: (index + (response == null ? 0 : 1)) / widget.items.length,
                  color: AppColors.gold,
                  backgroundColor: AppColors.surfaceHigh,
                ),
                const SizedBox(height: 24),
                if (word == null || item == null) ...[
                  MonkeyBuddy(size: 108, happy: true, accessory: a.accessory),
                  _gutter,
                  Text(
                    '$correct из ${widget.items.length} верно  ·  +$xp XP',
                    style: AppText.display(23, height: 1.3),
                    textAlign: TextAlign.center,
                  ),
                  if (_errors.isNotEmpty) ...[
                    _gutter,
                    Text('Повтори ещё раз', style: AppText.display(18)),
                    for (final e in _errors)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(e.term.word),
                        subtitle: Text(e.term.meaning),
                      ),
                  ],
                  _gutter,
                  if (widget.items.any((e) => e.film)) ...[
                    FilledButton.icon(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => DialogueScreen(
                            chapter: chapterTitles.length - 1,
                            accessory: a.accessory,
                            level: a.level,
                            language: a.language,
                            practiceWords: widget.items.where((e) => e.film).map((e) => e.term.word).toList(),
                          ),
                        ),
                      ),
                      icon: const Icon(Icons.forum_outlined),
                      label: const Text('Диалог с этими словами'),
                    ),
                    const SizedBox(height: 8),
                  ],
                  FilledButton(onPressed: () => Navigator.pop(context), child: const Text('К словарю')),
                ] else ...[
                  Text('${index + 1} из ${widget.items.length}   ·   ${item.origin}', style: _sub()),
                  _gutter,
                  if (!item.film || a.level != SkillLevel.basic)
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final b in [false, true])
                          ChoiceChip(
                            selectedColor: AppColors.goldWash(.16),
                            checkmarkColor: AppColors.gold,
                            side: BorderSide(color: typing == b ? AppColors.gold : AppColors.border),
                            selected: typing == b,
                            label: Text(b ? 'Вписать слово' : 'Выбрать перевод'),
                            onSelected: response != null
                                ? null
                                : (_) => setState(() {
                                    typing = b;
                                    input.clear();
                                  }),
                          ),
                      ],
                    ),
                  _gutter,
                  Text(
                    typing
                        ? (item.lesson == null
                              ? word.meaning
                              : gapText(course(a.language, a.level)[item.lesson!]))
                        : word.word,
                    style: AppText.display(28, height: 1.3),
                  ),
                  _gutter,
                  if (typing) ...[
                    if (item.lesson != null) Text(word.meaning, style: _sub(17)),
                    _gutter,
                    TextField(
                      controller: input,
                      enabled: response == null,
                      autocorrect: false,
                      enableSuggestions: false,
                      decoration: const InputDecoration(hintText: 'Пропущенное слово или выражение'),
                      onSubmitted: answer,
                    ),
                    _gutter,
                    if (response == null)
                      FilledButton(onPressed: () => answer(input.text), child: const Text('Проверить')),
                  ] else ...[
                    for (final choice in _choices[index].choices)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: OutlinedButton(
                          onPressed: () => answer(choice),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: response != null && choice == word.answer
                                ? AppColors.green
                                : selected == choice
                                ? AppColors.red
                                : AppColors.text,
                            padding: const EdgeInsets.all(16),
                          ),
                          child: Text(choice, textAlign: TextAlign.center),
                        ),
                      ),
                  ],
                  if (response != null) ...[
                    _gutter,
                    _panel(
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            response! ? 'Верно!' : 'Запомни перевод',
                            style: AppText.display(18, color: response! ? AppColors.green : AppColors.red),
                          ),
                          const SizedBox(height: 8),
                          Text('${word.word} — ${word.meaning}'),
                          if (word.example.isNotEmpty) Text(word.example, style: _sub()),
                          if (item.film) _sceneLink(context, word),
                        ],
                      ),
                    ),
                    _gutter,
                    FilledButton(
                      onPressed: saving
                          ? null
                          : () => setState(() {
                              index++;
                              response = null;
                              selected = null;
                              input.clear();
                              if (index < widget.items.length &&
                                  widget.items[index].film &&
                                  a.level == SkillLevel.basic) {
                                typing = false;
                              }
                            }),
                      child: Text(index + 1 == widget.items.length ? 'Результат' : 'Дальше'),
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
