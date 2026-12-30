import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import '../theme.dart';
import 'art.dart';
import 'course.dart';
import 'models.dart';
import 'speech.dart';
import 'tutor.dart';

part 'dialogue_connect.dart';

Future<TutorGateway?> chooseTutorService(
  BuildContext context, {
  required TutorTransport transport,
  bool singlePhrase = false,
}) => showDialog<TutorGateway>(
  context: context,
  builder: (_) => _Connect(transport: transport, singlePhrase: singlePhrase),
);

class DialogueScreen extends StatefulWidget {
  const DialogueScreen({
    super.key,
    required this.language,
    required this.level,
    required this.chapter,
    required this.accessory,
    this.practiceWords = const [],
    this.transport = http.Client.new,
  });
  final StudyLanguage language;
  final SkillLevel level;
  final int chapter, accessory;
  final List<String> practiceWords;
  final TutorTransport transport;

  @override
  State<DialogueScreen> createState() => _DialogueScreenState();
}

class _DialogueScreenState extends State<DialogueScreen> {
  late int chapter = widget.chapter;
  late final courseLines = course(widget.language, widget.level);
  final turns = <FeedbackTurn>[];
  final input = TextEditingController();
  final focus = FocusNode();
  final scroll = ScrollController();
  TutorGateway? connection;
  bool sending = false;
  int requestId = 0;
  String? error;
  String? pending;
  bool get online => connection != null;
  double _keyboardHeight = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final height = MediaQuery.viewInsetsOf(context).bottom;
    if (height > _keyboardHeight && focus.hasFocus) toEnd();
    _keyboardHeight = height;
  }

  Line line(int index) => courseLines[chapter * lessonsPerChapter + index];
  bool get complete => !online && turns.length >= lessonsPerChapter;
  bool get spanish => widget.language == StudyLanguage.es;

  @override
  void dispose() {
    connection?.close();
    focus.dispose();
    input.dispose();
    scroll.dispose();
    unawaited(stopSpeech());
    super.dispose();
  }

  void end({bool disconnect = false}) {
    unawaited(stopSpeech());
    if (disconnect) connection?.close();
    setState(() {
      if (disconnect) connection = null;
      turns.clear();
      input.clear();
      error = null;
      pending = null;
      sending = false;
    });
    if (scroll.hasClients) scroll.jumpTo(0);
  }

  Future<void> newConversation() async {
    if (turns.isNotEmpty || input.text.trim().isNotEmpty) {
      final reset = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Начать новый разговор?'),
          content: Text('Текущая переписка очистится.${online ? ' ИИ останется подключён.' : ''}'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Отмена')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Начать')),
          ],
        ),
      );
      if (!mounted || reset != true) return;
    }
    end();
  }

  Future<void> connect() async {
    final result = await chooseTutorService(context, transport: widget.transport);
    if (result == null) return;
    if (!mounted) {
      result.close();
      return;
    }
    connection?.close();
    setState(() {
      connection = result;
      error = null;
    });
    focus.requestFocus();
  }

  void toEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !scroll.hasClients) return;
      final target = scroll.position.maxScrollExtent;
      if (MediaQuery.disableAnimationsOf(context)) {
        scroll.jumpTo(target);
      } else {
        scroll.animateTo(target, duration: const Duration(milliseconds: 250), curve: Curves.easeOutCubic);
      }
    });
  }

  FeedbackTurn compare(String text) {
    final example = line(turns.length);
    String normal(String s) => s
        .toLowerCase()
        .replaceAll('’', "'")
        .replaceAll(RegExp(r'[.,¿?¡!]+'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final same = normal(text) == normal(example.text);
    final more = turns.length + 1 < lessonsPerChapter;
    return FeedbackTurn(
      text,
      same ? '' : example.text,
      same
          ? 'Совпало с примером курса.'
          : '${example.word} — ${example.meaning}. Другие варианты ответа тоже возможны.',
      more ? line(turns.length + 1).cue : '',
    );
  }

  Future<void> send() async {
    final text = input.text.trim();
    if (sending || complete || text.isEmpty) return;
    final active = connection;
    final id = ++requestId;
    setState(() {
      sending = true;
      error = null;
      pending = text;
    });
    toEnd();
    try {
      final result = active == null
          ? compare(text)
          : await active.answer(
              language: widget.language,
              level: widget.level,
              chapter: chapter,
              opening: line(0).cue,
              history: turns,
              practiceWords: widget.practiceWords,
              text: text,
            );
      if (!mounted || id != requestId) return;
      setState(() {
        turns.add(result);
        input.clear();
      });
    } on TutorFailure catch (e) {
      if (mounted && id == requestId) setState(() => error = e.message);
    } finally {
      if (mounted && id == requestId) {
        setState(() {
          sending = false;
          pending = null;
        });
        if (!complete) focus.requestFocus();
        toEnd();
      }
    }
  }

  Future<void> listen(String text) async {
    final ok = await speakLine(widget.language, text);
    if (!ok && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Голос для этого языка недоступен')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 540;
    final short = MediaQuery.sizeOf(context).height - _keyboardHeight < 285;
    final pad = compact ? 14.0 : 24.0;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: short
          ? null
          : AppBar(
              title: Text('Диалоги', style: AppText.display(22, height: 1.2)),
              actions: [
                if (turns.isNotEmpty || online)
                  TextButton.icon(
                    icon: const Icon(Icons.restart_alt_rounded, size: 20),
                    label: Text(sending ? 'Остановить' : 'Новый разговор'),
                    onPressed: sending
                        ? () {
                            requestId++;
                            connection?.cancel();
                            setState(() {
                              pending = null;
                              sending = false;
                              error = null;
                            });
                          }
                        : newConversation,
                  ),
                const SizedBox(width: 8),
              ],
            ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    controller: scroll,
                    padding: EdgeInsets.fromLTRB(pad, 12, pad, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (turns.isEmpty && !sending) ...[
                          _scene(),
                          const SizedBox(height: 14),
                          _mode(),
                          const SizedBox(height: 18),
                        ] else
                          Padding(
                            padding: const EdgeInsets.only(bottom: 18),
                            child: Text(
                              '${chapterTitles[chapter]}   ·   ${widget.language.title} ${widget.level.code}   ·   ${connection?.service.title ?? "Без сети"}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: AppColors.textDim),
                            ),
                          ),
                        if (widget.practiceWords.isNotEmpty) ...[
                          Text('Слова из кино', style: AppText.display(17)),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [for (final word in widget.practiceWords) Chip(label: Text(word))],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            online
                                ? 'Попробуй использовать эти слова. ИИ получит только список слов и сообщения диалога.'
                                : kIsWeb
                                ? 'Составь свои ответы с этими словами. Для разговора с ИИ открой приложение на ПК или телефоне.'
                                : 'Подключи ИИ для беседы с этими словами. Без сети можно сверяться с примерами курса.',
                            style: TextStyle(color: AppColors.textDim, height: 1.4),
                          ),
                          const SizedBox(height: 18),
                        ],
                        _question(turns.length > 20 ? turns[turns.length - 21].reply : line(0).cue),
                        for (final turn in turns.skip(turns.length > 20 ? turns.length - 20 : 0)) ...[
                          _mine(turn.text),
                          _note(turn),
                          if (turn.reply.isNotEmpty) _question(turn.reply),
                        ],
                        if (pending != null) ...[
                          _mine(pending!),
                          const LinearProgressIndicator(),
                          const SizedBox(height: 12),
                          const Text('Собираю разбор…', semanticsLabel: 'Ожидание ответа модели'),
                        ] else if (!online && !complete)
                          Padding(
                            padding: const EdgeInsets.only(left: 6, top: 8),
                            child: Text(
                              '${turns.length + 1} из 5   ·   ${line(turns.length).ru}',
                              style: TextStyle(fontSize: 15, height: 1.4, color: AppColors.textDim),
                            ),
                          ),
                        if (complete)
                          Column(
                            children: [
                              const SizedBox(height: 14),
                              Text('Все пять реплик готовы', style: AppText.display(21, height: 1.2)),
                              const SizedBox(height: 14),
                              FilledButton(
                                onPressed: () {
                                  end();
                                  setState(() => chapter = (chapter + 1) % chapterTitles.length);
                                },
                                child: const Text('Следующая тема'),
                              ),
                            ],
                          ),
                        if (error != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(error!, style: TextStyle(color: AppColors.red)),
                                Wrap(
                                  children: [
                                    TextButton(onPressed: send, child: const Text('Повторить')),
                                    if (online)
                                      TextButton(onPressed: connect, child: const Text('Сменить сервис')),
                                  ],
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                if (!complete)
                  Container(
                    padding: EdgeInsets.fromLTRB(pad, short ? 3 : 12, pad, short ? 3 : 14),
                    decoration: BoxDecoration(
                      border: Border(top: BorderSide(color: AppColors.border)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: TextField(
                                key: const Key('dialogue-input'),
                                controller: input,
                                focusNode: focus,
                                readOnly: sending,
                                minLines: 1,
                                maxLines: short ? 1 : 3,
                                maxLength: 650,
                                enableSuggestions: false,
                                autocorrect: false,
                                textInputAction: TextInputAction.send,
                                onSubmitted: (_) => send(),
                                decoration: InputDecoration(
                                  hintText: spanish ? 'Ответ по-испански' : 'Ответ по-английски',
                                  counterText: '',
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            ValueListenableBuilder(
                              valueListenable: input,
                              builder: (_, value, child) => IconButton.filled(
                                icon: const Icon(Icons.arrow_upward_rounded),
                                tooltip: online ? 'Отправить' : 'Сверить с примером',
                                onPressed: sending || value.text.trim().isEmpty ? null : send,
                              ),
                            ),
                          ],
                        ),
                        if (!short) const SizedBox(height: 7),
                        if (!short)
                          Text(
                            online
                                ? 'ИИ  ·  ${connection!.service.title}  ·  Возможны ошибки'
                                : 'Без сети  ·  Сравнение с примером курса',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: AppColors.textDim, fontSize: 13),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _scene() => ClipRRect(
    borderRadius: BorderRadius.circular(22),
    child: Stack(
      children: [
        Positioned.fill(
          child: ChapterArt(chapter: chapter, spanish: spanish),
        ),
        const Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xeb161028), Color(0xa1161028), Color(0x10161028)],
                stops: [0, .48, 1],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${widget.language.title}   /   ${widget.level.code}',
                style: const TextStyle(color: Color(0xffffcd7d), fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 10),
              Text(chapterScenes[chapter], style: AppText.display(26, color: Colors.white, height: 1.22)),
              const SizedBox(height: 6),
              DropdownButtonHideUnderline(
                child: DropdownButton<int>(
                  value: chapter,
                  dropdownColor: const Color(0xff241931),
                  borderRadius: BorderRadius.circular(14),
                  style: Theme.of(context).textTheme.bodyLarge!.copyWith(color: Colors.white, fontSize: 16),
                  icon: const Icon(Icons.expand_more_rounded, color: Colors.white),
                  onChanged: (i) {
                    if (i != null) {
                      unawaited(stopSpeech());
                      setState(() {
                        chapter = i;
                        error = null;
                      });
                    }
                  },
                  items: [
                    for (int i = 0; i < chapterTitles.length; i++)
                      DropdownMenuItem(value: i, child: Text(chapterTitles[i])),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _mode() => DecoratedBox(
    decoration: cardDecoration(),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(online ? 'Цель разговора' : 'Разговорная практика', style: AppText.display(20, height: 1.3)),
          const SizedBox(height: 6),
          Text(
            online
                ? '${dialogueGoals[chapter]} Отвечайте своими словами, разбор будет на русском.'
                : 'Переведите пять реплик и сравните с примерами курса. С ИИ можно ответить своими словами и получить разбор ошибок.',
            style: TextStyle(color: AppColors.textDim, height: 1.4),
          ),
          if (!kIsWeb) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilledButton.icon(
                  onPressed: connect,
                  icon: const Icon(Icons.auto_awesome_outlined, size: 18),
                  label: Text(online ? 'Сменить сервис' : 'Подключить ИИ'),
                ),
                if (online)
                  TextButton(onPressed: () => end(disconnect: true), child: const Text('Отключить ИИ')),
              ],
            ),
          ],
        ],
      ),
    ),
  );

  Widget _question(String text) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      MonkeyBuddy(size: 48, accessory: widget.accessory, happy: turns.isNotEmpty),
      const SizedBox(width: 10),
      Expanded(
        child: Container(
          decoration: BoxDecoration(
            color: AppColors.surfaceHigh,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(4),
              topRight: Radius.circular(18),
              bottomRight: Radius.circular(18),
              bottomLeft: Radius.circular(18),
            ),
          ),
          padding: const EdgeInsets.fromLTRB(16, 8, 6, 8),
          child: Row(
            children: [
              Expanded(
                child: SelectableText(
                  text,
                  style: TextStyle(color: AppColors.text, fontSize: 18, height: 1.4),
                ),
              ),
              IconButton(
                onPressed: () => listen(text),
                tooltip: 'Послушать',
                icon: const Icon(Icons.volume_up_outlined, size: 21),
              ),
            ],
          ),
        ),
      ),
    ],
  );

  Widget _mine(String text) => Align(
    alignment: Alignment.centerRight,
    child: Container(
      margin: const EdgeInsets.fromLTRB(44, 14, 0, 10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.goldWash(.15),
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(18),
          topRight: Radius.circular(4),
          bottomRight: Radius.circular(18),
          bottomLeft: Radius.circular(18),
        ),
      ),
      child: SelectableText(text, style: TextStyle(color: AppColors.text, fontSize: 17, height: 1.38)),
    ),
  );

  Widget _note(FeedbackTurn turn) {
    if (!turn.hasFeedback) {
      return Padding(
        padding: const EdgeInsets.only(left: 14, top: 4, bottom: 18),
        child: Text(
          'Эту фразу не удалось проверить. Можно продолжить разговор.',
          style: TextStyle(color: AppColors.textDim, height: 1.4),
        ),
      );
    }
    final fixed = turn.correction.isNotEmpty;
    return Container(
      margin: const EdgeInsets.only(bottom: 18, top: 4),
      decoration: BoxDecoration(
        border: Border(left: BorderSide(color: fixed ? AppColors.gold : AppColors.green, width: 3)),
      ),
      padding: const EdgeInsets.only(left: 14, top: 4, bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            fixed
                ? (online ? 'Как сказать лучше' : 'Пример из курса')
                : (online ? 'Без исправлений' : 'Точное совпадение'),
            style: TextStyle(color: fixed ? AppColors.gold : AppColors.green, fontWeight: FontWeight.w600),
          ),
          if (fixed)
            Row(
              children: [
                Expanded(
                  child: SelectableText(turn.correction, style: const TextStyle(fontSize: 17, height: 1.4)),
                ),
                IconButton(
                  onPressed: () => listen(turn.correction),
                  tooltip: 'Послушать пример',
                  icon: const Icon(Icons.volume_up_outlined),
                ),
              ],
            ),
          const SizedBox(height: 4),
          SelectableText(turn.note, style: TextStyle(color: AppColors.textDim, height: 1.45, fontSize: 15)),
        ],
      ),
    );
  }
}
