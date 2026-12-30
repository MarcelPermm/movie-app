import 'dart:async';
import 'package:flutter/material.dart';

import '../academy/dialogue.dart';
import '../academy/tutor.dart';
import '../theme.dart';
import 'call_story.dart';
import 'stage.dart';
import 'voice.dart';

/// This dialog owns both the draft and the optional connection. Only the
/// explicitly selected intent, never a model answer, is returned to the story.
class CallPractice extends StatefulWidget {
  const CallPractice({super.key, required this.story, required this.transport});
  final CallStory story;
  final TutorTransport transport;

  @override
  State<CallPractice> createState() => _CallPracticeState();
}

class _CallPracticeState extends State<CallPractice> {
  CallStory get story => widget.story;
  final input = TextEditingController();
  final _draftKey = GlobalKey();
  double _keyboard = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    if (bottom > _keyboard) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final target = _draftKey.currentContext;
        if (target != null && mounted && _keyboard > 0) {
          Scrollable.ensureVisible(target, alignment: .52);
        }
      });
    }
    _keyboard = bottom;
  }

  late Say intent = story.choices.first;
  TutorGateway? gateway;
  FeedbackTurn? feedback;
  String? error;
  int request = 0;
  bool busy = false, compare = false, silent = false;

  void disconnect() {
    request++;
    gateway?.close();
    gateway = null;
  }

  @override
  void dispose() {
    disconnect();
    input.dispose();
    super.dispose();
  }

  Future<void> read(String text) async {
    final ok = await speakLine(story.language, text);
    if (mounted) setState(() => silent = !ok);
  }

  void reset() {
    request++;
    gateway?.cancel();
    setState(() {
      error = null;
      feedback = null;
      busy = false;
      compare = false;
    });
  }

  Future<void> check() async {
    final phrase = input.text.trim();
    if (phrase.isEmpty || busy) return;
    FocusScope.of(context).unfocus();
    final service = gateway ?? await chooseTutorService(context, transport: widget.transport, singlePhrase: true);
    if (service == null) return;
    if (!mounted) {
      service.close();
      return;
    }
    setState(() => gateway = service);
    final scene = 'Учебный звонок в планетарий. Собеседник — ${story.speaker}';
    final opening = story.line.inLanguage(story.language);
    final agreed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        insetPadding: const EdgeInsets.all(12),
        title: Text('Отправить в ${service.service.title}?'),
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Сервис получит фразу, язык, уровень и учебную ситуацию. Убери личные данные. Продолжить можно и без ИИ.',
            ),
            const SizedBox(height: 12),
            Text('${story.language.title} · ${story.level.code}'),
            Text('$scene.\n«$opening»'),
            Text('Смысл ответа — ${intent.line.ru}'),
            const Divider(height: 24),
            Text(
              phrase,
              style: TextStyle(color: AppColors.text, fontWeight: FontWeight.w700),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Остаться без ИИ')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Отправить фразу')),
        ],
      ),
    );
    if (!mounted || agreed != true) return;
    final id = ++request;
    setState(() {
      error = null;
      feedback = null;
      compare = true;
      busy = true;
    });
    try {
      final result = await service.checkPhrase(
        language: story.language,
        level: story.level,
        scene: scene,
        goal: intent.line.ru,
        opening: opening,
        text: phrase,
      );
      if (!mounted || id != request) return;
      if (result.hasFeedback) {
        feedback = result;
      } else {
        error = 'Разбор не получен. Сравни с примером.';
      }
    } on TutorFailure catch (e) {
      if (mounted && id == request) error = e.message;
    } finally {
      if (mounted && id == request) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final example = intent.line.inLanguage(story.language);
    final result = feedback;
    final ready = input.text.trim().isNotEmpty;
    return PopScope<Say>(
      onPopInvokedWithResult: (popped, _) {
        if (popped) {
          disconnect();
          unawaited(stopSpeech());
        }
      },
      child: Dialog(
        insetAnimationDuration: Duration.zero,
        insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 510),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(child: Text('Скажу по-своему', style: AppText.display(20, height: 1.25))),
                    IconButton(
                      tooltip: 'Закрыть',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                Text('${story.speaker} · ${story.line.inLanguage(story.language)}'),
                const SizedBox(height: 14),
                Text('Смысл ответа', style: kEyebrowStyle),
                const SizedBox(height: 6),
                PopupMenuButton<Say>(
                  enabled: !busy,
                  tooltip: 'Выбрать смысл ответа',
                  initialValue: intent,
                  onSelected: (value) {
                    intent = value;
                    reset();
                  },
                  itemBuilder: (_) => [
                    for (final option in story.choices) PopupMenuItem(value: option, child: Text(option.line.ru)),
                  ],
                  child: StoryPanel(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        Expanded(child: Text(intent.line.ru)),
                        const Icon(Icons.expand_more_rounded),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                KeyedSubtree(
                  key: _draftKey,
                  child: TextField(
                    key: const Key('call-input'),
                    controller: input,
                    minLines: 1,
                    maxLines: 4,
                    maxLength: 350,
                    readOnly: busy,
                    enableSuggestions: false,
                    autocorrect: false,
                    textInputAction: TextInputAction.done,
                    decoration: InputDecoration(hintText: '${story.language.title} · ${story.level.code}'),
                    onChanged: (_) => setState(() {
                      compare = false;
                      feedback = null;
                      error = null;
                    }),
                  ),
                ),
                Text(
                  'Можно надиктовать ответ через микрофон клавиатуры. Обработка речи зависит от её настроек.',
                  style: TextStyle(color: AppColors.textDim, fontSize: 13),
                ),
                const SizedBox(height: 10),
                if (busy) ...[
                  const LinearProgressIndicator(),
                  TextButton(onPressed: reset, child: const Text('Отменить запрос')),
                ] else ...[
                  if (!compare)
                    FilledButton(
                      onPressed: ready
                          ? () {
                              FocusScope.of(context).unfocus();
                              setState(() => compare = true);
                            }
                          : null,
                      child: const Text('Сравнить с примером'),
                    ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.auto_awesome_outlined),
                    label: const Text('Проверить фразу с ИИ'),
                    onPressed: ready ? check : null,
                  ),
                  if (gateway != null)
                    TextButton(
                      onPressed: () {
                        gateway?.close();
                        setState(() => gateway = null);
                      },
                      child: Text('Отключить ${gateway!.service.title}'),
                    ),
                ],
                if (error != null) Text(error!, style: TextStyle(color: AppColors.red)),
                if (result != null)
                  StoryPanel(
                    tint: Adventure.call.tint,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Разбор ИИ', style: AppText.display(17)),
                        const SizedBox(height: 8),
                        if (result.correction.isNotEmpty)
                          Text(result.correction, style: const TextStyle(fontWeight: FontWeight.bold)),
                        Text(result.note),
                        TextButton.icon(
                          icon: const Icon(Icons.volume_up_outlined),
                          label: Text(result.correction.isEmpty ? 'Прослушать фразу' : 'Прослушать исправление'),
                          onPressed: () => read(result.correction.isEmpty ? result.text : result.correction),
                        ),
                        const Text('ИИ может ошибаться. Время и маршрут сверяй с планом.'),
                      ],
                    ),
                  ),
                if (compare) ...[
                  const SizedBox(height: 16),
                  Text('Пример ответа', style: kEyebrowStyle),
                  const SizedBox(height: 6),
                  Text(example, style: const TextStyle(fontWeight: FontWeight.w700, height: 1.4)),
                  if (silent) const Text('Голос недоступен. Продолжай по тексту.'),
                  TextButton.icon(
                    onPressed: () => read(example),
                    icon: const Icon(Icons.volume_up_outlined),
                    label: const Text('Произнести пример'),
                  ),
                  if (!busy) ...[
                    Text(
                      'Если смысл совпадает, продолжи с этой репликой. Другие формулировки тоже возможны.',
                      style: TextStyle(color: AppColors.textDim),
                    ),
                    const SizedBox(height: 10),
                    FilledButton(
                      onPressed: () => Navigator.pop(context, intent),
                      child: const Text('Подтвердить смысл'),
                    ),
                    TextButton(
                      onPressed: () {
                        input.clear();
                        reset();
                      },
                      child: const Text('Ещё попытка'),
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
