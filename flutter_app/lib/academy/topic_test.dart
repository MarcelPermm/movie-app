part of 'academy_screen.dart';

class _TopicTest extends StatefulWidget {
  const _TopicTest({required this.a, required this.chapter});
  final Academy a;
  final int chapter;
  @override
  State<_TopicTest> createState() => _TopicTestState();
}

class _TopicTestState extends State<_TopicTest> {
  Academy get a => widget.a;
  int get chapter => widget.chapter;
  late final words = topicDeck(chapter, a.level);
  late final scores = a.testResults(chapter);
  late int index = words.indexWhere((word) => !scores.containsKey(word.id));
  List<String>? choices;
  String? selected;
  bool busy = false;
  final scroll = ScrollController();
  final input = TextEditingController();
  bool writing = false, checkpoint = false;
  int get approach => ((scores.length - (selected == null ? 0 : 1)) ~/ 10 + 1).clamp(1, 10);
  int get inBlock => (scores.length - (approach - 1) * 10).clamp(0, 10);

  void checkWritten() {
    final value = normalAnswer(input.text);
    if (value.isEmpty || index < 0) return;
    final current = words[index];
    respond(value == normalAnswer(current.word(a.language)) ? current.ru : '');
  }

  @override
  void dispose() {
    unawaited(stopSpeech());
    scroll.dispose();
    input.dispose();
    super.dispose();
  }

  Future<void> respond(String answer) async {
    if (selected != null || busy) return;
    final word = words[index];
    final right = answer == word.ru;
    setState(() {
      busy = true;
      scores[word.id] = right;
      selected = answer;
    });
    await a.testWord(chapter, word, right);
    if (mounted) setState(() => busy = false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && scroll.hasClients) scroll.jumpTo(scroll.position.maxScrollExtent);
    });
  }

  void next() {
    unawaited(stopSpeech());
    if (scroll.hasClients) scroll.jumpTo(0);
    if (selected != null && scores.length % 10 == 0 && scores.length < 100 && !checkpoint) {
      setState(() => checkpoint = true);
      return;
    }
    setState(() {
      checkpoint = false;
      input.clear();
      index = words.indexWhere((w) => !scores.containsKey(w.id));
      choices = null;
      selected = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final word = index < 0 ? null : words[index];
    final known = scores.values.where((s) => s).length;
    final checked = selected != null;
    final right = word != null && selected == word.ru;
    final step = approach;
    final block = words.skip((step - 1) * 10).take(10);
    final wrong = block.where((w) => scores[w.id] == false).map((w) => 'topic/${w.id}').toSet();
    final missed = a.deck.where((e) => wrong.contains(e.id)).toList();
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(title: Text(chapterTitles[chapter], style: AppText.display(21, height: 1.3))),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: ListView(
              controller: scroll,
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 26),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Подход $step из 10  ·  $inBlock/10',
                        style: AppText.display(18, height: 1.3),
                      ),
                    ),
                    Icon(Icons.check_rounded, color: AppColors.green, size: 20),
                    Text(' $known'),
                  ],
                ),
                const SizedBox(height: 12),
                LinearProgressIndicator(
                  value: inBlock / 10,
                  color: AppColors.gold,
                  backgroundColor: AppColors.surfaceHigh,
                  minHeight: 6,
                  borderRadius: BorderRadius.circular(5),
                ),
                _gutter,
                if (checkpoint) ...[
                  MonkeyBuddy(size: 86, happy: true, accessory: a.accessory),
                  _gutter,
                  Text(
                    'Готово ${scores.length} из 100',
                    textAlign: TextAlign.center,
                    style: AppText.display(24),
                  ),
                  _gutter,
                  Text(
                    'За этот подход верно ${10 - wrong.length} из 10. Можно сделать перерыв, ответы сохранены.',
                    style: _sub(16),
                  ),
                  _gutter,
                  FilledButton(onPressed: next, child: const Text('Ещё 10 слов')),
                  if (missed.isNotEmpty)
                    OutlinedButton(
                      onPressed: () => _practice(context, a, missed),
                      child: Text('Повторить ошибки · ${math.min(5, missed.length)}'),
                    ),
                  TextButton(onPressed: () => Navigator.pop(context), child: const Text('На сегодня хватит')),
                ] else if (word == null) ...[
                  MonkeyBuddy(size: 90, happy: true, accessory: a.accessory),
                  Text(
                    '$known из 100 подтверждено',
                    textAlign: TextAlign.center,
                    style: AppText.display(25, height: 1.3),
                  ),
                  _gutter,
                  Text(
                    known == 100
                        ? 'Все переводы верны.'
                        : 'На повторение попало ${100 - known} слов. Они доступны в словаре.',
                    style: _sub(16),
                  ),
                  _gutter,
                  if (missed.isNotEmpty)
                    OutlinedButton(
                      onPressed: () => _practice(context, a, missed),
                      child: const Text('Повторить ошибки последнего подхода'),
                    ),
                  FilledButton(onPressed: () => Navigator.pop(context), child: const Text('К курсу')),
                  TextButton(
                    onPressed: busy
                        ? null
                        : () async {
                            setState(() => busy = true);
                            await a.restartTest(chapter);
                            if (!mounted) return;
                            busy = false;
                            scores.clear();
                            next();
                          },
                    child: const Text('Пройти заново'),
                  ),
                ] else ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: ChapterArt(
                            chapter: chapter,
                            spanish: a.language == StudyLanguage.es,
                            animate: false,
                          ),
                        ),
                        const Positioned.fill(child: ColoredBox(color: Color(0x99140f2c))),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 15, 16, 20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      '${a.language.title}  ·  ${word.level.code}',
                                      style: const TextStyle(color: _amber, fontWeight: FontWeight.w600),
                                    ),
                                  ),
                                  if (!writing || checked)
                                    IconButton(
                                      onPressed: () async {
                                        if (!await speakLine(a.language, word.word(a.language)) &&
                                            context.mounted) {
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            const SnackBar(content: Text('Голос для этого языка недоступен')),
                                          );
                                        }
                                      },
                                      tooltip: 'Послушать слово',
                                      icon: const Icon(Icons.volume_up_outlined, color: Colors.white),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Text(
                                writing ? word.ru : word.word(a.language),
                                style: AppText.display(30, height: 1.24, color: Colors.white),
                              ),
                              const SizedBox(height: 8),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  _gutter,
                  if (!checked && a.level != SkillLevel.basic && choices == null)
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final mode in [false, true])
                          ChoiceChip(
                            label: Text(mode ? 'Вписать слово' : 'Выбрать перевод'),
                            selected: mode == writing,
                            onSelected: (_) => setState(() {
                              input.clear();
                              writing = mode;
                            }),
                          ),
                      ],
                    ),
                  if (writing && !checked) ...[
                    _gutter,
                    TextField(
                      controller: input,
                      autofocus: true,
                      autocorrect: false,
                      enableSuggestions: false,
                      decoration: InputDecoration(
                        labelText: a.language == StudyLanguage.en ? 'По-английски' : 'По-испански',
                      ),
                      onSubmitted: (_) => checkWritten(),
                    ),
                    _gutter,
                    FilledButton(onPressed: checkWritten, child: const Text('Проверить')),
                    TextButton(onPressed: () => respond(''), child: const Text('Не помню')),
                  ] else if (choices == null && !checked) ...[
                    Text('Вспомните перевод', style: AppText.display(20, height: 1.3)),
                    const SizedBox(height: 8),
                    Text(
                      'Нажмите «Знаю», чтобы выбрать перевод из четырёх. Незнакомые слова и ошибки попадут в словарь.',
                      style: _sub(15),
                    ),
                    _gutter,
                    FilledButton(
                      onPressed: () => setState(() => choices = translations(words, word)),
                      child: const Text('Знаю'),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton(onPressed: () => respond(''), child: const Text('Пока не знаю')),
                    _gutter,
                    Text(
                      'Можно выйти и продолжить с этого места.',
                      textAlign: TextAlign.center,
                      style: _sub(13),
                    ),
                  ],
                  if (choices != null) ...[
                    if (!checked) Text('Выберите перевод', style: AppText.display(19, height: 1.3)),
                    const SizedBox(height: 10),
                    for (final option in choices!)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: OutlinedButton(
                          onPressed: checked ? null : () => respond(option),
                          style: OutlinedButton.styleFrom(
                            alignment: Alignment.centerLeft,
                            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                            foregroundColor: AppColors.text,
                            disabledForegroundColor: option == word.ru
                                ? AppColors.green
                                : option == selected
                                ? AppColors.red
                                : AppColors.textDim,
                          ),
                          child: Row(
                            children: [
                              Expanded(child: Text(option, style: const TextStyle(fontSize: 16))),
                              if (checked && (option == word.ru || option == selected))
                                Icon(option == word.ru ? Icons.check_rounded : Icons.close_rounded),
                            ],
                          ),
                        ),
                      ),
                    if (!checked) TextButton(onPressed: () => respond(''), child: const Text('Не помню')),
                  ],
                  if (checked) ...[
                    _panel(
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            right ? 'Верно!' : 'На повторение',
                            style: AppText.display(
                              18,
                              color: right ? AppColors.green : AppColors.gold,
                              height: 1.3,
                            ),
                          ),
                          const SizedBox(height: 6),
                          if (writing && !right && input.text.trim().isNotEmpty)
                            Text('Твой ответ — ${input.text.trim()}', style: _sub()),
                          Text('${word.word(a.language)} — ${word.ru}', style: const TextStyle(fontSize: 17)),
                        ],
                      ),
                      pad: 16,
                    ),
                    _gutter,
                    FilledButton(
                      onPressed: busy ? null : next,
                      child: Text(
                        scores.length == 100
                            ? 'Результат'
                            : scores.length % 10 == 0
                            ? 'Итог подхода'
                            : 'Дальше',
                      ),
                    ),
                  ],
                ],
                if (a.failed)
                  TextButton(
                    onPressed: () {
                      a.retry();
                      setState(() {});
                    },
                    child: const Text('Не удалось сохранить. Повторить'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
