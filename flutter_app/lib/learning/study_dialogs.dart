import 'package:flutter/material.dart';
import 'lesson.dart';

const _mint = Color(0xff82e6bc);
const _muted = Color(0xffb1b4c4);
const _red = Color(0xffff9b8a);

Future<bool> runQuiz(BuildContext context, Lesson lesson, {bool vocabulary = false}) async {
  final items = lesson.quiz(vocabulary: vocabulary);
  if (items.isEmpty) return false;
  return await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _Quiz(lesson: lesson, items: items),
      ) ??
      false;
}

class _Quiz extends StatefulWidget {
  final Lesson lesson;
  final List<Question> items;
  const _Quiz({required this.lesson, required this.items});
  @override
  State<_Quiz> createState() => _QuizState();
}

class _QuizState extends State<_Quiz> {
  int index = 0, correct = 0;
  String? answer;
  late List<Question> items = widget.items;
  final errors = <StudyWord>[];

  void respond(Question q, String choice) {
    if (answer != null) return;
    final ok = choice == q.term.answer;
    widget.lesson.record(q.term, ok);
    setState(() {
      answer = choice;
      if (ok) {
        correct++;
      } else {
        errors.add(q.term);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final done = index == items.length;
    final q = done ? null : items[index];
    final ok = q != null && answer == q.term.answer;
    final colors = Theme.of(context).colorScheme;
    return Dialog(
      backgroundColor: const Color(0xff191a21),
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 530),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 12, 22, 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.school_outlined, color: colors.primary, size: 20),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      widget.lesson.language.title,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                    ),
                  ),
                  Text(
                    done ? 'Итог' : '${index + 1} / ${items.length}',
                    style: const TextStyle(color: _muted),
                  ),
                  IconButton(
                    tooltip: 'Закрыть тест',
                    onPressed: () => Navigator.pop(context, done),
                    icon: const Icon(Icons.close, size: 20),
                  ),
                ],
              ),
              LinearProgressIndicator(
                value: (index + (answer == null ? 0 : 1)) / items.length,
                minHeight: 5,
                borderRadius: BorderRadius.circular(8),
                color: _mint,
                backgroundColor: Colors.white10,
              ),
              const SizedBox(height: 22),
              if (q == null) ...[
                Icon(
                  errors.isEmpty ? Icons.emoji_events_outlined : Icons.school_outlined,
                  size: 46,
                  color: _mint,
                ),
                const SizedBox(height: 10),
                Text(
                  'Верно $correct из ${items.length}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 29, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                Text(
                  errors.isEmpty
                      ? 'Все слова в словаре. Можно продолжать просмотр.'
                      : 'Повтори эти слова, пока помнишь сцену.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: _muted),
                ),
                for (final w in errors)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(w.word),
                    subtitle: Text(w.answer),
                    leading: const Icon(Icons.replay, color: _red),
                  ),
                const SizedBox(height: 18),
                if (errors.isNotEmpty)
                  FilledButton.icon(
                    icon: const Icon(Icons.refresh),
                    onPressed: () => setState(() {
                      items = questions(errors);
                      errors.clear();
                      index = 0;
                      correct = 0;
                      answer = null;
                    }),
                    label: const Text('Повторить ошибки'),
                  ),
                TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Завершить')),
              ] else ...[
                const Text('Как переводится слово?', style: TextStyle(color: _muted, fontSize: 14)),
                const SizedBox(height: 6),
                Text(
                  q.term.word,
                  style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800, height: 1.16),
                ),
                if (q.term.example.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 9),
                    child: Text(
                      '«${q.term.example}»',
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 16, color: Colors.white70),
                    ),
                  ),
                const SizedBox(height: 18),
                for (final (i, choice) in q.choices.indexed)
                  Builder(
                    builder: (context) {
                      final good = answer != null && choice == q.term.answer;
                      final bad = choice == answer && !good;
                      final color = good
                          ? _mint
                          : bad
                          ? _red
                          : Colors.white;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Material(
                          borderRadius: BorderRadius.circular(14),
                          color: color.withValues(alpha: (good || bad) ? .13 : .055),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: answer != null ? null : () => respond(q, choice),
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: 24,
                                    child: good || bad
                                        ? Icon(good ? Icons.check : Icons.close, size: 19, color: color)
                                        : Text('${i + 1}', style: const TextStyle(color: _muted)),
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      choice,
                                      style: TextStyle(
                                        color: color,
                                        fontSize: 16,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                if (answer != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    ok ? 'Верно!' : 'Правильный ответ — ${q.term.answer}',
                    style: TextStyle(color: ok ? _mint : _red, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () => setState(() {
                      index++;
                      answer = null;
                    }),
                    child: Text(index + 1 == items.length ? 'Показать результат' : 'Дальше'),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> showVocabulary(BuildContext context, Lesson lesson) async {
  await showDialog<void>(
    context: context,
    builder: (context) => Dialog(
      backgroundColor: const Color(0xff191a21),
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 600),
        child: ListenableBuilder(
          listenable: lesson,
          builder: (context, _) {
            final words = lesson.saved;
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Мои слова · ${words.length}',
                          style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700),
                        ),
                      ),
                      const CloseButton(),
                    ],
                  ),
                  Text(
                    '${lesson.language.title}   /   ${words.where((w) => lesson.missed(w.word)).length} на повторение',
                    style: const TextStyle(color: _muted),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: words.isEmpty
                        ? const Center(
                            child: Text(
                              'Нажми на слово в субтитрах, чтобы сохранить его здесь.',
                              textAlign: TextAlign.center,
                            ),
                          )
                        : ListView.builder(
                            itemCount: words.length,
                            itemBuilder: (context, i) {
                              final w = words[i];
                              return ListTile(
                                contentPadding: EdgeInsets.zero,
                                title: Text(
                                  w.word,
                                  style: TextStyle(
                                    color: lesson.missed(w.word) ? _red : Colors.white,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                subtitle: Text(w.meaning),
                                trailing: IconButton(
                                  onPressed: () => lesson.toggle(w),
                                  tooltip: 'Убрать из словаря',
                                  icon: const Icon(Icons.bookmark_rounded, color: _mint),
                                ),
                              );
                            },
                          ),
                  ),
                  if (words.isNotEmpty)
                    FilledButton.icon(
                      icon: const Icon(Icons.replay),
                      label: const Text('Повторить слова'),
                      onPressed: () => runQuiz(context, lesson, vocabulary: true),
                    ),
                  const SizedBox(height: 6),
                  const Text(
                    'Викисловарь · Kaikki.org · CC BY-SA 4.0',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: _muted),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    ),
  );
}
