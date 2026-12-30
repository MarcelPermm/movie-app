part of 'atlas_panel.dart';

class _Dictionary extends StatefulWidget {
  const _Dictionary({
    required this.state,
    required this.onClassic,
    required this.onBackup,
  });
  final AtlasState state;
  final VoidCallback? onClassic;
  final VoidCallback onBackup;
  @override
  State<_Dictionary> createState() => _DictionaryState();
}

class _DictionaryState extends State<_Dictionary> {
  final search = TextEditingController();
  String group = 'all';
  int limit = 24;
  AtlasState get s => widget.state;
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  void filter(String g) {
    setState(() {
      group = g;
      limit = 24;
      search.clear();
    });
  }

  Future<void> add({bool many = false}) async {
    final id = await _edit(
      context,
      s,
      many: many,
      group: many ? s.sets[group] : null,
      initial: many ? '' : search.text,
    );
    if (id != null && mounted) filter(many ? id : 'saved');
  }

  @override
  Widget build(BuildContext context) {
    final groups = {
      'all': 'Все слова',
      'saved': 'С закладкой',
      'mine': 'Добавлены мной',
      'due': 'На повторение',
      'known': 'Уже знакомы',
      for (final row in s.sets.entries) row.key: 'Набор · ${row.value}',
    };
    final selected = groups.containsKey(group) ? group : 'all';
    final members = s.members(selected);
    final name = s.sets[selected];
    final q = atlasNormalize(search.text);
    final list = s.words.where((w) {
      final match = switch (selected) {
        'all' => true,
        'saved' => s.isPinned(w.id),
        'mine' => w.n == -1,
        'due' => s.due(w.id),
        'known' => s.known(w.id),
        _ => members.contains(w.id),
      };
      return match &&
          (q.isEmpty ||
              atlasNormalize(
                '${w.term} ${w.meaning} ${w.n < 0 ? '' : atlasTopics[w.n]}',
              ).contains(q));
    }).toList();
    return _stack([
      _heading(
        'Мой словарь',
        FilledButton.icon(
          onPressed: add,
          icon: const Icon(Icons.add),
          label: const Text('Добавить'),
        ),
      ),
      if (widget.onClassic != null)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: widget.onClassic,
            icon: const Icon(Icons.subtitles_outlined),
            label: const Text('Слова из уроков и плеера'),
          ),
        ),
      _thin,
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 10,
        runSpacing: 8,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: TextField(
              controller: search,
              maxLength: 100,
              onChanged: (t) => setState(() => limit = 24),
              decoration: InputDecoration(
                hintText: 'Слово, перевод или тема',
                counterText: '',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: q.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Очистить',
                        onPressed: () => filter(selected),
                        icon: const Icon(Icons.close_rounded),
                      ),
              ),
            ),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: DropdownButton<String>(
              value: selected,
              isExpanded: true,
              items: [
                for (final g in groups.entries)
                  DropdownMenuItem(
                    value: g.key,
                    child: Text(g.value, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (v) => filter(v!),
            ),
          ),
        ],
      ),
      _thin,
      Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.medium),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TextButton.icon(
                onPressed: () => add(many: true),
                icon: const Icon(Icons.layers_outlined),
                label: Text(
                  name == null ? 'Создать набор из списка' : 'Пополнить набор',
                ),
              ),
              if (name != null)
                IconButton(
                  tooltip: 'Удалить набор',
                  onPressed: () async {
                    final ok = await _ask(
                      context,
                      'Удалить набор?',
                      '«$name» исчезнет из фильтра. Слова и прогресс останутся в словаре.',
                      'Удалить набор',
                    );
                    if (mounted && ok) {
                      s.deleteSet(selected);
                      filter('all');
                    }
                  },
                  icon: const Icon(Icons.delete_outline),
                ),
              IconButton(
                tooltip: 'Копия курса',
                onPressed: widget.onBackup,
                icon: const Icon(Icons.sync_alt_rounded),
              ),
            ],
          ),
        ),
      ),
      _thin,
      Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        spacing: 8,
        children: [
          Text('Найдено · ${list.length}', style: _dim()),
          if (list.isNotEmpty)
            TextButton.icon(
              onPressed: () =>
                  openAtlasLesson(context, s, list, name ?? 'Моя выборка'),
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text('Учить выборку'),
            ),
        ],
      ),
      if (list.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 20),
          child: Text(
            q.isNotEmpty
                ? 'Совпадений нет. Можно добавить своё слово.'
                : selected == 'due'
                ? 'На сегодня всё повторено.'
                : 'Пока пусто. Добавь слово или сохрани его из рассказа.',
            style: _dim(15),
          ),
        ),
      LayoutBuilder(
        builder: (ctx, b) {
          final width = b.maxWidth >= 760 ? (b.maxWidth - 24) / 2 : b.maxWidth;
          return Wrap(
            spacing: 24,
            children: [
              for (final w in list.take(limit))
                SizedBox(
                  width: width,
                  child: _WordRow(state: s, word: w),
                ),
            ],
          );
        },
      ),
      if (list.length > limit)
        TextButton(
          onPressed: () => setState(() => limit += 24),
          child: const Text('Показать ещё'),
        ),
    ]);
  }
}

class _WordRow extends StatelessWidget {
  const _WordRow({required this.state, required this.word});
  final AtlasState state;
  final AtlasWord word;
  @override
  Widget build(BuildContext context) {
    final saved = state.isPinned(word.id),
        date = _when(state, state.dueDate(word.id));
    final title = word.n < 0
        ? 'Моё слово'
        : '${atlasTopics[word.n]} · ${atlasLevels[word.l]}';
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: () => _wordInfo(context, state, word),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: _stack([
                  Text(word.term, style: _label(17)),
                  Text(word.meaning, style: _dim(14)),
                  const SizedBox(height: 3),
                  Text(
                    date.isEmpty ? title : '$title · Повторить $date',
                    style: _dim(12),
                  ),
                ]),
              ),
            ),
          ),
          IconButton(
            tooltip: saved ? 'Снять закладку' : 'Добавить в закладки',
            onPressed: () => state.pin(word.id),
            icon: Icon(
              saved ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
              color: saved ? AppColors.gold : AppColors.textDim,
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> _wordInfo(BuildContext context, AtlasState s, AtlasWord w) async {
  final action = await showDialog<String>(
    context: context,
    builder: (ctx) => ListenableBuilder(
      listenable: s,
      builder: (ctx, _) {
        final v = s.byId(w.id);
        if (v == null) {
          return const AlertDialog(content: Text('Слово больше недоступно'));
        }
        final due = _when(s, s.dueDate(w.id));
        return SimpleDialog(
          title: Text(v.term),
          contentPadding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          children: [
            Text(v.meaning, style: _label(17)),
            if (due.isNotEmpty) ...[
              _thin,
              Text('Повторить $due', style: _dim()),
            ],
            _gap,
            OutlinedButton.icon(
              onPressed: () async {
                final ok = await speakLine(
                  s.lang == 'es' ? StudyLanguage.es : StudyLanguage.en,
                  v.term,
                );
                if (!ok && ctx.mounted) {
                  await showDialog<void>(
                    context: ctx,
                    builder: (p) => AlertDialog(
                      content: const Text(
                        'Голос для этого языка недоступен. Проверь настройки синтеза речи на устройстве.',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(p),
                          child: const Text('Закрыть'),
                        ),
                      ],
                    ),
                  );
                }
              },
              icon: const Icon(Icons.volume_up_outlined),
              label: const Text('Прослушать'),
            ),
            _thin,
            FilledButton.icon(
              onPressed: () => Navigator.pop(ctx, 'study'),
              icon: const Icon(Icons.play_arrow),
              label: const Text('Потренировать'),
            ),
            TextButton(
              onPressed: () => s.pin(w.id),
              child: Text(s.isPinned(w.id) ? 'Снять закладку' : 'В закладки'),
            ),
            if (v.n >= 0)
              TextButton(
                onPressed: () => Navigator.pop(ctx, 'story'),
                child: const Text('Рассказ по теме'),
              )
            else ...[
              TextButton(
                onPressed: () => Navigator.pop(ctx, 'edit'),
                child: const Text('Изменить'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, 'delete'),
                child: const Text('Удалить слово'),
              ),
            ],
          ],
        );
      },
    ),
  );
  unawaited(stopSpeech());
  if (!context.mounted || !s.active) return;
  final item = s.byId(w.id);
  if (item == null) return;
  switch (action) {
    case 'study':
      await openAtlasLesson(context, s, [item], 'Слово');
    case 'story':
      await openAtlasStory(context, s, item.n);
    case 'edit':
      await _edit(context, s, word: item);
    case 'delete':
      if (await _ask(
        context,
        'Удалить слово?',
        'Слово «${item.term}» и его прогресс исчезнут из словаря и всех наборов.',
        'Удалить',
      )) {
        s.deleteWord(w.id);
      }
  }
}

Future<String?> _edit(
  BuildContext context,
  AtlasState s, {
  AtlasWord? word,
  String? group,
  String initial = '',
  bool many = false,
}) async {
  String title = word?.term ?? group ?? initial,
      value = word?.meaning ?? '',
      error = '';
  bool sample = false;
  return showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (context, set) {
        void submit() {
          try {
            if (!s.active) {
              throw const FormatException('Сначала войди в свой профиль.');
            }
            final id = many
                ? s.importSet(title, value)
                : s.saveWord(title, value, id: word?.id);
            Navigator.pop(ctx, id);
          } on FormatException catch (e) {
            set(() => error = e.message);
          }
        }

        final language = s.lang == 'en' ? 'Английский' : 'Испанский';
        return AlertDialog(
          insetPadding: const EdgeInsets.all(12),
          contentPadding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
          title: Text(
            many
                ? (group == null ? 'Набор из списка' : 'Пополнить набор')
                : word == null
                ? 'Новое слово'
                : 'Изменить слово',
          ),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: _stack([
                TextFormField(
                  key: ValueKey(('title', sample)),
                  initialValue: title,
                  autofocus: !many,
                  maxLength: many ? 42 : 80,
                  onChanged: (v) => title = v,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: many ? 'Название набора' : language,
                    counterText: '',
                    hintText: many ? 'В аэропорту' : null,
                  ),
                ),
                _gap,
                TextFormField(
                  key: ValueKey(('value', sample)),
                  initialValue: value,
                  maxLength: many ? 24000 : 150,
                  minLines: many ? 4 : 1,
                  maxLines: many ? 7 : 1,
                  keyboardType: many
                      ? TextInputType.multiline
                      : TextInputType.text,
                  onFieldSubmitted: many ? null : (v) => submit(),
                  onChanged: (v) => value = v,
                  decoration: InputDecoration(
                    labelText: many
                        ? '$language → Русский'
                        : 'Перевод на русский',
                    alignLabelWithHint: true,
                    counterText: '',
                    hintText: many
                        ? s.lang == 'en'
                              ? 'a train — поезд\na seat — место'
                              : 'un tren — поезд\nun asiento — место'
                        : null,
                  ),
                ),
                if (many && !sample && group == null)
                  TextButton.icon(
                    onPressed: () => set(() {
                      if (value.trim().isNotEmpty) {
                        error =
                            'Чтобы вставить пример, очисти поле со словами.';
                        return;
                      }
                      if (title.trim().isEmpty) title = 'После серии';
                      value = _example[s.lang]!;
                      sample = true;
                      error = '';
                    }),
                    icon: const Icon(Icons.movie_outlined),
                    label: const Text('Пример · 12 фраз о сериалах'),
                  ),
                _thin,
                Text(
                  many
                      ? 'Вставь до 100 строк «слово — перевод». Подойдут также табуляция и знак равенства. Набор с тем же названием дополнится новыми словами.'
                      : 'Слово попадёт в закладки и очередь повторения.',
                  style: _dim(),
                ),
                if (error.isNotEmpty) ...[
                  _thin,
                  Text(error, style: TextStyle(color: AppColors.red)),
                ],
              ]),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: submit,
              child: Text(many ? 'Сохранить набор' : 'Сохранить'),
            ),
          ],
        );
      },
    ),
  );
}

const _example = {
  "en":
      "Which episode are you on? — На какой ты серии?\nI’m one episode behind. — Я отстаю на одну серию.\nDon’t spoil the ending. — Не рассказывай, чем всё закончится.\nI didn’t see that coming. — Такого я не ожидал.\nLet’s turn on the subtitles. — Давай включим субтитры.\nCan you rewind a bit? — Можешь отмотать немного назад?\nI missed the last line. — Я прослушал последнюю реплику.\nThat sounds familiar. — Звучит знакомо.\nI’m starting to like her. — Она начинает мне нравиться.\nWhat happens next? — Что будет дальше?\nLet’s watch one more. — Давай посмотрим ещё одну.\nI can’t wait for the next season. — Не могу дождаться следующего сезона.",
  "es":
      "¿Qué vemos hoy? — Что посмотрим сегодня?\nMe gusta esta serie. — Мне нравится этот сериал.\nEs el primer episodio. — Это первая серия.\n¿Quién es él? — Кто он?\n¿Dónde está ella? — Где она?\nNo entiendo. — Я не понимаю.\nHablan muy rápido. — Они говорят очень быстро.\n¿Hay subtítulos? — Есть субтитры?\nEs muy divertido. — Это очень забавно.\nNo me gusta el final. — Мне не нравится концовка.\n¿Vemos otro episodio? — Посмотрим ещё одну серию?\nMañana seguimos. — Завтра продолжим.",
};
