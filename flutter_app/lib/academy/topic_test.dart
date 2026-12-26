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

  @override
  void dispose() {
    unawaited(stopSpeech());
    scroll.dispose();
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
    setState(() {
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
                        'Тест слов  ·  ${scores.length} из 100',
                        style: AppText.display(18, height: 1.3),
                      ),
                    ),
                    Icon(Icons.check_rounded, color: AppColors.green, size: 20),
                    Text(' $known'),
                  ],
                ),
                const SizedBox(height: 12),
                LinearProgressIndicator(
                  value: scores.length / 100,
                  color: AppColors.gold,
                  backgroundColor: AppColors.surfaceHigh,
                  minHeight: 6,
                  borderRadius: BorderRadius.circular(5),
                ),
                _gutter,
                if (word == null) ...[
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
                                word.word(a.language),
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
                  if (choices == null && !checked) ...[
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
                          Text('${word.word(a.language)} — ${word.ru}', style: const TextStyle(fontSize: 17)),
                        ],
                      ),
                      pad: 16,
                    ),
                    _gutter,
                    FilledButton(
                      onPressed: busy ? null : next,
                      child: Text(scores.length == 100 ? 'Результат' : 'Дальше'),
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
