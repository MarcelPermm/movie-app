import 'dart:async';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../academy/models.dart';
import '../academy/tutor.dart';
import '../theme.dart';
import 'call_art.dart';
import 'call_practice.dart';
import 'call_story.dart';
import 'stage.dart';
import 'story_store.dart';
import 'voice.dart';

class CallScreen extends StatefulWidget {
  const CallScreen({super.key, this.transport = http.Client.new});
  final TutorTransport transport;

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> with WidgetsBindingObserver {
  final owner = StoryStore.owner;
  CallStory story = CallStory.restore(StoryStore.read(Adventure.call));
  bool audio = false, silent = false, meaning = false, parts = false, all = false, listening = false;
  int step = 0, playback = 0;
  CallPhase get phase => story.phase;
  String get spoken => story.line.inLanguage(story.language);
  Color get tint => Adventure.call.tint;
  Color get ink => AppTheme.spec.isDark ? tint : Adventure.call.accent;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    stop();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) stop();
  }

  void stop() {
    playback++;
    unawaited(stopSpeech());
  }

  Future<void> speak(String text) async {
    stop();
    final current = playback;
    final ok = await speakLine(story.language, text);
    if (!mounted || current != playback) return;
    setState(() {
      silent = !ok;
      if (!ok) {
        audio = false;
        listening = false;
      }
    });
  }

  void advance(VoidCallback move, {bool speakNext = false}) {
    stop();
    setState(() {
      step++;
      all = false;
      parts = false;
      move();
      // Autoplay is scoped to one conversation. New calls and the optional
      // role at the counter need their own explicit choice of audio.
      if (phase == CallPhase.ringing || phase == CallPhase.ending || phase == CallPhase.done) {
        audio = false;
        listening = false;
        silent = false;
      }
    });
    if (audio && speakNext) unawaited(speak(spoken));
    unawaited(save(step));
  }

  Future<void> save(int revision) async {
    if (owner == null) return;
    final success = await StoryStore.save(Adventure.call, story.snapshot(), owner: owner);
    if (!success && mounted && revision == step) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Не удалось сохранить звонок. Пока можно продолжить здесь.')),
      );
    }
  }

  void go(CallPhase target, {bool play = false}) {
    advance(() => story.phase = target, speakNext: play);
  }

  void answer(Say say) {
    if (!story.choices.contains(say)) return;
    advance(
      () => story.say(say),
      speakNext: ![Say.alone, Say.stay, Say.meet, Say.next, Say.blue, Say.fix].contains(say),
    );
  }

  Future<void> practice() async {
    stop();
    final intent = await showDialog<Say>(
      context: context,
      builder: (_) => CallPractice(story: story, transport: widget.transport),
    );
    if (mounted && intent != null) answer(intent);
  }

  Future<void> restart() async {
    stop();
    final agreed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: const Text('Начать звонок заново?'),
        content: const Text('Откроется первый звонок Лины. Текущий план и открытые вопросы сбросятся.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Начать заново')),
        ],
      ),
    );
    if (!mounted || agreed != true) return;
    advance(() {
      story = CallStory()..language = story.language;
      audio = false;
      listening = false;
      meaning = false;
      silent = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final waiting = phase == CallPhase.waiting;
    final ring = phase == CallPhase.ringing;
    final end = phase == CallPhase.ending;
    final desk = phase == CallPhase.done;
    final plan = phase == CallPhase.plan;
    final title = switch (phase) {
      CallPhase.waiting => 'Небо под крышей',
      CallPhase.plan => 'План на вечер',
      CallPhase.review => 'Всё верно?',
      CallPhase.ringing => 'Сэм звонит тебе',
      CallPhase.ending => 'Открытка из планетария',
      CallPhase.done => 'Первая смена удалась',
      CallPhase.clarify => 'Снова на связи с Линой',
      _ =>
        story.desk
            ? 'Ты за стойкой'
            : story.withSam
            ? 'Друг уже в пути'
            : 'Дождь над куполом',
    };
    final eyebrow = waiting
        ? 'Учебный звонок  ·  Обсерватория'
        : '${story.status}  ·  ${story.language.name.toUpperCase()} ${story.level.code}';
    return StoryPage(
      kind: Adventure.call,
      step: step,
      title: title,
      eyebrow: eyebrow,
      compact: !waiting,
      actions: [
        if (!waiting)
          IconButton(
            tooltip: 'Начать заново',
            onPressed: restart,
            icon: const Icon(Icons.restart_alt_rounded),
          ),
      ],
      children: [
        if (waiting) ...[
          StoryPanel(
            tint: tint,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Увидеть звёзды вместе и успеть на автобус', style: AppText.display(19, height: 1.25)),
                const SizedBox(height: 12),
                fact(Icons.confirmation_num_outlined, 'Два билета к телескопу'),
                fact(Icons.person_outline_rounded, 'Сэм придёт к 19:20'),
                fact(Icons.directions_bus_outlined, 'Последний автобус в 21:15'),
              ],
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final language in StudyLanguage.values)
                ChoiceChip(
                  label: Text('${language.title} · ${language == StudyLanguage.es ? "A1–A2" : "B1"}'),
                  selected: story.language == language,
                  onSelected: (_) {
                    stop();
                    setState(() {
                      story.language = language;
                      silent = false;
                    });
                  },
                ),
            ],
          ),
        ],
        if (waiting || ring) ...[
          FilledButton.icon(
            onPressed: () {
              audio = true;
              go(waiting ? CallPhase.lina : CallPhase.sam, play: true);
            },
            icon: const Icon(Icons.call_rounded),
            label: const Text('Ответить с озвучкой'),
          ),
          OutlinedButton.icon(
            onPressed: () {
              audio = false;
              listening = false;
              go(waiting ? CallPhase.lina : CallPhase.sam);
            },
            icon: const Icon(Icons.chat_bubble_outline_rounded),
            label: const Text('Прочитать'),
          ),
          TextButton(
            onPressed: () => Navigator.maybePop(context),
            child: Text(waiting ? 'Отложить' : 'Оставить на потом'),
          ),
          if (waiting)
            Text(
              'Симуляция без таймера. Можно отвечать кнопками, печатать или диктовать клавиатуре. ИИ подключается по желанию.',
              style: TextStyle(color: AppColors.textDim, height: 1.42),
            ),
        ] else if (end) ...[
          CallPostcard(story.booking!),
          Text(story.booking!.caption, style: const TextStyle(fontSize: 16, height: 1.5)),
          FilledButton.icon(
            onPressed: () => go(CallPhase.plan),
            icon: const Icon(Icons.replay_rounded),
            label: const Text('Изменить последнее решение'),
          ),
        ] else if (desk) ...[
          const CallPostcard(Booking.stars),
          const Text(
            'Ты предложил сеанс после 19:30 и объяснил, как найти вход. Посетитель уже у синей двери.',
          ),
          FilledButton(onPressed: () => go(CallPhase.desk), child: const Text('Ещё одна смена')),
          OutlinedButton(
            onPressed: () => go(story.booking == null ? CallPhase.waiting : CallPhase.ending),
            child: const Text('Вернуться к звонку'),
          ),
        ] else ...[
          if (plan) ...[
            const Text('Сэм придёт к 19:20. Нажми на любой пункт, чтобы спросить Лину или повторить ответ.'),
            itinerary(),
          ] else
            voiceCard(),
          if (story.choices.isNotEmpty) ...[
            if (phase == CallPhase.lina)
              FilledButton.icon(
                onPressed: () => go(CallPhase.plan),
                icon: const Icon(Icons.route_outlined),
                label: const Text('Собрать план'),
              ),
            if (story.withSam || story.desk)
              Text(
                story.desk ? 'Предложи время и объясни, где вход.' : 'Передай Сэму ваш план.',
                style: TextStyle(color: AppColors.textDim),
              ),
            Row(
              children: [
                Expanded(
                  child: Text(
                    plan ? 'Выбери билеты' : 'Твоя реплика',
                    style: AppText.display(19, height: 1.25),
                  ),
                ),
                IconButton(
                  tooltip: meaning ? 'Скрыть перевод' : 'Показать перевод',
                  onPressed: () => setState(() => meaning = !meaning),
                  icon: Icon(Icons.translate_rounded, color: meaning ? ink : null),
                ),
              ],
            ),
            OutlinedButton.icon(
              onPressed: practice,
              icon: const Icon(Icons.keyboard_voice_outlined),
              label: const Text('Скажу по-своему'),
            ),
            for (final option in story.choices.take(
              phase == CallPhase.lina && !all ? 3 : story.choices.length,
            ))
              choice(option),
            if (phase == CallPhase.lina && !all) ...[
              if (story.asked.contains(Say.times)) choice(Say.repeat),
              TextButton(
                onPressed: () => setState(() => all = true),
                child: const Text('Все вопросы и повторы'),
              ),
            ],
            if (plan) TextButton(onPressed: () => go(CallPhase.lina), child: const Text('Ещё вопрос Лине')),
          ],
          if (phase == CallPhase.review) ...[
            Text(
              bookings.entries.firstWhere((item) => item.value == story.booking).key.line.ru,
              style: AppText.display(18, height: 1.25),
            ),
            FilledButton(onPressed: () => advance(story.confirm), child: const Text('Подтвердить')),
            OutlinedButton(onPressed: () => go(CallPhase.plan), child: const Text('Изменить')),
            TextButton(onPressed: () => go(CallPhase.lina), child: const Text('Ещё вопрос')),
          ],
          if (phase == CallPhase.wrongDoor ||
              phase == CallPhase.wrongTime ||
              (phase == CallPhase.sam && story.booking == Booking.stars)) ...[
            OutlinedButton.icon(
              onPressed: () => go(CallPhase.clarify, play: true),
              icon: const Icon(Icons.phone_forwarded_outlined),
              label: const Text('Уточнить у Лины'),
            ),
            if (phase != CallPhase.sam)
              FilledButton(
                onPressed: () => go(CallPhase.sam, play: true),
                child: const Text('Попробовать ещё'),
              ),
          ],
          if (phase == CallPhase.clarify)
            FilledButton(onPressed: () => go(CallPhase.sam, play: true), child: const Text('Ответить Сэму')),
        ],
        if (waiting || end)
          StoryChoice(
            label: 'За стойкой планетария',
            detail: 'Поменяйтесь ролями. Помоги посетителю выбрать сеанс.',
            icon: Icons.support_agent_rounded,
            tint: tint,
            onTap: () => go(CallPhase.desk),
          ),
      ],
    );
  }

  Widget fact(IconData icon, String caption) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Icon(icon, color: ink, size: 19),
        const SizedBox(width: 9),
        Expanded(child: Text(caption)),
      ],
    ),
  );

  Widget choice(Say option) => StoryChoice(
    label: option.line.inLanguage(story.language),
    detail: meaning
        ? option.line.ru
        : option == Say.repeat
        ? 'Переспросить'
        : null,
    icon: story.asked.contains(option) ? Icons.replay_rounded : null,
    tint: tint,
    onTap: () => answer(option),
  );

  Widget itinerary() {
    bool known(Say q) => story.asked.contains(q);
    final points = [
      (Say.times, 'Начало', '19:15\n19:50', Icons.schedule_rounded),
      (Say.finish, 'Выход', '20:55\n21:05', Icons.exit_to_app_rounded),
      (Say.walk, 'Пешком', '12 мин', Icons.directions_walk_rounded),
      (
        Say.catchBus,
        'Автобус',
        known(Say.catchBus) ? '21:07 ✓\n21:17 ×' : '21:15',
        Icons.directions_bus_outlined,
      ),
    ];
    return StoryPanel(
      tint: tint,
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(6),
            child: Text('Билет на двоих  ·  Автобус в 21:15', style: kEyebrowStyle),
          ),
          const SizedBox(height: 6),
          LayoutBuilder(
            builder: (_, bounds) {
              final wide = bounds.maxWidth >= MediaQuery.textScalerOf(context).scale(400);
              final width = (bounds.maxWidth - (wide ? 18 : 6)) / (wide ? 4 : 2);
              return Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final (question, title, time, icon) in points)
                    SizedBox(
                      width: width,
                      child: Material(
                        color: AppColors.sheet,
                        borderRadius: BorderRadius.circular(AppRadius.small),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () => advance(() => story.ask(question), speakNext: true),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
                            child: Column(
                              children: [
                                Icon(icon, color: ink),
                                const SizedBox(height: 5),
                                Text(
                                  title,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(fontSize: 12, color: AppColors.textDim),
                                ),
                                const SizedBox(height: 4),
                                Container(
                                  alignment: Alignment.center,
                                  constraints: BoxConstraints(
                                    minHeight: MediaQuery.textScalerOf(context).scale(18) * 2.5,
                                  ),
                                  child: Text(
                                    known(question) || question == Say.catchBus ? time : '?',
                                    textAlign: TextAlign.center,
                                    style: AppText.number(18).copyWith(height: 1.2),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 6),
          TextButton.icon(
            onPressed: () => advance(() => story.ask(Say.entrance), speakNext: true),
            icon: const Icon(Icons.door_front_door_outlined),
            label: Text(known(Say.entrance) ? 'Вход у синей двери рядом с часами' : 'Где встречаемся?'),
          ),
          if (known(Say.walk)) fact(Icons.directions_walk_rounded, 'Выход через главный холл'),
          if (known(Say.finish))
            fact(
              Icons.forum_outlined,
              'Второй сеанс закончится в 20:55. Если остаться на обсуждение, выйдете в 21:05.',
            ),
        ],
      ),
    );
  }

  Widget voiceCard() => StoryPanel(
    tint: tint,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            CircleAvatar(
              backgroundColor: tint,
              foregroundColor: Adventure.call.accent,
              child: Icon(
                story.withSam
                    ? Icons.face_rounded
                    : story.desk
                    ? Icons.person_outline_rounded
                    : Icons.support_agent_rounded,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(story.speaker, style: AppText.display(17, height: 1.25))),
            CallWave(color: ink),
          ],
        ),
        const SizedBox(height: 12),
        if (!listening)
          Text(spoken, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, height: 1.45)),
        if (meaning) ...[
          const SizedBox(height: 8),
          Text(story.line.ru, style: TextStyle(color: AppColors.textDim, height: 1.4)),
        ],
        if (silent) ...[
          const SizedBox(height: 8),
          Text(
            'Голос недоступен. Читай дальше по тексту.',
            style: TextStyle(color: AppColors.textDim, fontSize: 13),
          ),
        ],
        const SizedBox(height: 6),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 2,
          children: [
            IconButton(
              tooltip: 'Прослушать',
              onPressed: () => speak(spoken),
              icon: const Icon(Icons.play_circle_outline_rounded),
            ),
            IconButton(tooltip: 'Остановить', onPressed: stop, icon: const Icon(Icons.stop_circle_outlined)),
            TextButton.icon(
              label: Text(audio ? 'Отключить озвучку' : 'Включить озвучку'),
              onPressed: () {
                stop();
                setState(() {
                  audio = !audio;
                  listening = false;
                });
                if (audio) unawaited(speak(spoken));
              },
              icon: Icon(audio ? Icons.volume_off_outlined : Icons.volume_up_rounded),
            ),
            TextButton(
              onPressed: () => setState(() => meaning = !meaning),
              child: Text(meaning ? 'Скрыть перевод' : 'Перевод'),
            ),
            TextButton(
              onPressed: () => setState(() => parts = !parts),
              child: Text(parts ? 'Целиком' : 'По частям'),
            ),
            if (audio)
              TextButton(
                onPressed: () => setState(() => listening = !listening),
                child: Text(listening ? 'Показать текст' : 'На слух'),
              ),
          ],
        ),
        if (parts)
          for (final (i, chunk) in spoken.split(RegExp(r'(?<=[.!?,])\s+')).indexed)
            TextButton.icon(
              onPressed: () => speak(chunk),
              icon: const Icon(Icons.volume_up_outlined),
              label: Text(listening ? 'Часть ${i + 1}' : chunk),
            ),
      ],
    ),
  );
}
