import 'dart:async';

import 'package:flutter/material.dart';

import '../theme.dart';
import 'stage.dart';
import 'story_store.dart';
import 'twin_game.dart';

enum _Stage { home, setup, prediction, choose, result, pass }

extension on Plan {
  IconData get icon => switch (this) {
    Plan.lesson => Icons.school_outlined,
    Plan.movie => Icons.movie_outlined,
    Plan.game => Icons.sports_esports_outlined,
    Plan.book => Icons.menu_book_rounded,
    Plan.other => Icons.more_horiz_rounded,
  };
}

class TwinScreen extends StatefulWidget {
  const TwinScreen({super.key, this.clock = DateTime.now});
  final DateTime Function() clock;
  @override
  State<TwinScreen> createState() => _TwinScreenState();
}

class _TwinScreenState extends State<TwinScreen> with WidgetsBindingObserver {
  final owner = StoryStore.owner;
  late TwinGame game;
  late bool remember;
  late _Stage stage;
  bool saved = true;
  int revision = 0;
  Timer? timer;
  DateTime get now => widget.clock();
  Color get tint => Adventure.twin.tint;
  Color get ink => AppTheme.spec.isDark ? tint : Adventure.twin.accent;
  List<Plan> seed = [];

  @override
  void initState() {
    super.initState();
    final doc = StoryStore.read(Adventure.twin);
    remember = doc['memory'] == true;
    game = TwinGame.restore(doc, now);
    stage = game.expired
        ? _Stage.pass
        : game.active == null
        ? _Stage.home
        : _Stage.prediction;
    if (game.expired) unawaited(save());
    observeDeadline();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (game.active == null) return;
    check();
    if (state != AppLifecycleState.resumed && game.active != null) unawaited(save());
  }

  void observeDeadline() {
    timer?.cancel();
    if (game.active != null) timer = Timer.periodic(const Duration(seconds: 1), (_) => check());
  }

  void check() {
    if (game.checkTime(now)) show(_Stage.pass, write: true);
  }

  Future<void> save() async {
    if (!remember) return;
    final id = ++revision;
    final ok = await StoryStore.save(Adventure.twin, game.snapshot(), owner: owner);
    if (mounted && id == revision && saved != ok) setState(() => saved = ok);
  }

  void show(_Stage next, {bool write = false}) {
    setState(() => stage = next);
    if (write) unawaited(save());
    observeDeadline();
  }

  void begin({bool demo = false}) {
    if (game.active != null) return;
    if (stage == _Stage.setup) game.memories = List.of(seed);
    game.begin(now, demo: demo);
    show(_Stage.prediction, write: true);
  }

  void choose(Plan? choice) {
    if (game.active == null) return;
    game.finish(choice, now);
    show(game.expired || choice == null ? _Stage.pass : _Stage.result, write: true);
  }

  Future<void> forget() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: const Text('Забыть мои данные?'),
        content: const Text(
          'Двойник удалит свои догадки, примеры и результаты в этом профиле. Сохранение выключится.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Забыть')),
        ],
      ),
    );
    if (!mounted || ok != true) return;
    revision++;
    if (remember) {
      final cleared = await StoryStore.clear(Adventure.twin, owner: owner);
      if (!mounted) return;
      if (!cleared || StoryStore.read(Adventure.twin).isNotEmpty) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Удалить данные не удалось. Повтори попытку.')));
        return;
      }
    }
    remember = false;
    saved = true;
    seed = [];
    game = TwinGame();
    show(_Stage.home);
  }

  @override
  Widget build(BuildContext context) {
    final trial = game.active;
    final first = game.history.isEmpty && game.memories.isEmpty;
    final title = switch (stage) {
      _Stage.home => 'Кто кого знает?',
      _Stage.setup => 'Вспомни свои вечера',
      _Stage.prediction => 'Прогноз готов',
      _Stage.choose => 'Чем займёшься?',
      _Stage.result => 'Твой выбор — ${game.history.first.actual!.title.toLowerCase()}',
      _Stage.pass => 'Без зачёта',
    };
    final eyebrow = switch (stage) {
      _Stage.home => 'Эксперимент  ·  15 минут',
      _Stage.setup => 'Настройка по желанию',
      _Stage.prediction || _Stage.choose =>
        trial!.open
            ? 'Открытая проба'
            : trial.eligible
            ? 'Дуэль'
            : 'Тренировка',
      _Stage.result => 'По твоим словам',
      _Stage.pass => game.expired ? 'Время вышло' : 'Пропуск',
    };
    return StoryPage(
      kind: Adventure.twin,
      step: stage,
      eyebrow: eyebrow,
      title: title,
      compact: stage != _Stage.home,
      children: [
        if (!saved)
          StoryChoice(
            label: 'Не удалось сохранить',
            detail: 'Повторить запись на этом устройстве',
            onTap: save,
            icon: Icons.refresh_rounded,
          ),
        if (stage == _Stage.home) ...[
          Text(
            'Что ты выберешь в Monkey в ближайшие 15 минут? Я загадаю один вариант. Проверить можно сразу.',
            style: AppText.display(19, height: 1.35),
          ),
          if (first) ...[
            FilledButton.icon(
              onPressed: () => begin(demo: true),
              icon: const Icon(Icons.bolt_rounded),
              label: const Text('Сыграть без истории'),
            ),
            OutlinedButton(
              onPressed: () {
                seed = [];
                show(_Stage.setup);
              },
              child: const Text('Настроить двойника'),
            ),
          ] else ...[
            board(),
            startButton(),
            history(),
          ],
          const Text(
            'Ты сам отмечаешь свой выбор. Двойник использует только ответы в этой игре. Другие разделы он не читает.',
          ),
          TextButton(onPressed: () => Navigator.maybePop(context), child: const Text('Позже')),
        ],
        if (stage == _Stage.setup) ...[
          const Text(
            'Как обычно проходят такие вечера? Выбери до трёх занятий, начиная с самого недавнего. Повторы допустимы. Это подсказки, очков за них нет.',
          ),
          StoryPanel(
            tint: tint,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (int i = 0; i < 3; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 32,
                          child: Text('0${i + 1}', style: AppText.number(16, color: ink)),
                        ),
                        Icon(
                          i < seed.length ? seed[i].icon : Icons.radio_button_unchecked_rounded,
                          color: i < seed.length ? ink : AppColors.textDim,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            i < seed.length ? seed[i].title : 'Пропустить',
                            style: TextStyle(color: i < seed.length ? AppColors.text : AppColors.textDim),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (seed.isNotEmpty)
                  TextButton(
                    onPressed: () => setState(() => seed.removeLast()),
                    child: const Text('Убрать последнее'),
                  ),
              ],
            ),
          ),
          if (seed.length < 3)
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final option in Plan.values)
                  ActionChip(
                    avatar: Icon(option.icon, size: 18),
                    label: Text(option.title),
                    onPressed: () => setState(() => seed.add(option)),
                  ),
              ],
            ),
          if (seed.isEmpty) TextButton(onPressed: begin, child: const Text('Не помню')),
          startButton(),
          TextButton(onPressed: () => show(_Stage.home), child: const Text('Назад')),
        ],
        if (stage == _Stage.prediction) ...[
          sealed(trial!),
          if (trial.open)
            Text(trial.guess.reason)
          else
            const Text('Прогноз уже записан. Если открыть его до выбора, попытка останется пробной.'),
          FilledButton.icon(
            onPressed: () {
              if (game.checkTime(now)) {
                show(_Stage.pass, write: true);
              } else {
                show(_Stage.choose);
              }
            },
            icon: const Icon(Icons.touch_app_outlined),
            label: Text(trial.open ? 'Проверить сейчас' : 'Сначала я сделаю выбор'),
          ),
          if (!trial.open)
            OutlinedButton(
              onPressed: () {
                game.reveal(now);
                show(game.expired ? _Stage.pass : _Stage.prediction, write: true);
              },
              child: const Text('Показать догадку сейчас'),
            ),
          TextButton(onPressed: () => choose(null), child: const Text('Прекратить проверку')),
        ],
        if (stage == _Stage.choose) ...[
          Text('Отметь одно дело до ${twinTime(trial!.deadline)}. Выбор завершит попытку.'),
          for (final option in Plan.values)
            StoryChoice(label: option.title, icon: option.icon, tint: tint, onTap: () => choose(option)),
          OutlinedButton(onPressed: () => choose(null), child: const Text('Сегодня пас')),
        ],
        if (stage == _Stage.pass) ...[
          const Text('Сегодня ничего не выбрано. Счёт и история привычек без изменений.'),
          FilledButton(onPressed: begin, child: const Text('Новая проба')),
          TextButton(onPressed: () => show(_Stage.home), child: const Text('Закрыть')),
        ],
        if (stage == _Stage.result) ...result(game.history.first),
        if (remember ||
            game.history.isNotEmpty ||
            trial != null ||
            stage == _Stage.setup ||
            stage == _Stage.home)
          memory(),
      ],
    );
  }

  Widget startButton() => FilledButton.icon(
    onPressed: begin,
    icon: const Icon(Icons.lock_outline_rounded),
    label: Text(game.canDuel(now) ? 'Начать дуэль' : 'Начать попытку'),
  );

  Widget memory() => StoryPanel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!remember && owner != null)
          Material(
            type: MaterialType.transparency,
            child: CheckboxListTile(
              value: false,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: const Text('Запомнить мои попытки на этом устройстве'),
              onChanged: (_) {
                setState(() => remember = true);
                unawaited(save());
              },
            ),
          )
        else if (remember)
          Row(
            children: [
              Icon(Icons.phone_android_rounded, color: ink),
              const SizedBox(width: 8),
              const Expanded(child: Text('Память включена на этом устройстве')),
            ],
          ),
        Text(
          remember
              ? 'Храню примеры, текущую попытку и до 14 последних результатов. В облако они не попадают.'
              : 'Сейчас игра идёт в памяти. При выходе из режима ответы исчезнут.',
          style: TextStyle(color: AppColors.textDim, fontSize: 13, height: 1.4),
        ),
        if (remember || game.history.isNotEmpty || game.active != null)
          TextButton(onPressed: forget, child: const Text('Забыть мои данные')),
      ],
    ),
  );

  Widget sealed(TwinRound trial) => StoryPanel(
    tint: tint,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${twinTime(trial.start)}  →  ${twinTime(trial.deadline)}',
          style: AppText.number(25),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 16),
        cards(trial, hidden: !trial.open),
        const SizedBox(height: 12),
        Text(
          trial.open ? 'Выбор открыт · Без очков' : 'Выбор закрыт · 15 минут',
          textAlign: TextAlign.center,
          style: TextStyle(color: ink, fontWeight: FontWeight.w700),
        ),
      ],
    ),
  );

  Widget cards(TwinRound trial, {bool hidden = false}) {
    Widget card(String title, Plan? plan, Color color) {
      final hit = plan != null && plan == trial.actual;
      return DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadius.small),
          border: Border.all(color: hit ? color : Colors.transparent, width: 2),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color.alphaBlend(color.withValues(alpha: .32), const Color(0xff18182c)),
              const Color(0xff231e45),
            ],
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 13),
            ),
            const SizedBox(height: 10),
            Stack(
              alignment: Alignment.center,
              children: [
                CustomPaint(size: const Size.square(72), painter: _Seal(color, hidden)),
                Icon(
                  hidden ? Icons.lock_outline_rounded : plan?.icon ?? Icons.remove_rounded,
                  size: 32,
                  color: Colors.white,
                ),
              ],
            ),
            const SizedBox(height: 9),
            Text(
              hidden ? '?' : plan?.title ?? 'Пока нет',
              style: AppText.display(18, color: Colors.white, height: 1.22),
              textAlign: TextAlign.center,
            ),
            if (trial.actual != null)
              SizedBox(
                height: 22,
                child: hit ? Icon(Icons.check_circle_rounded, color: color, size: 20) : null,
              ),
            const SizedBox(height: 14),
          ],
        ),
      );
    }

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: card('Двойник', trial.guess.twin, const Color(0xffebbbff))),
          const SizedBox(width: 8),
          Expanded(child: card('Повтор', trial.guess.repeat, const Color(0xff98ede6))),
        ],
      ),
    );
  }

  List<Widget> result(TwinRound trial) => [
    cards(trial),
    Text(trial.result, style: AppText.display(20, height: 1.3)),
    if (trial.open)
      const Text('Догадка была открыта до выбора. Оставим это пробой. В обучение она не войдёт.'),
    StoryPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Как ты решил?', style: AppText.display(18)),
          const SizedBox(height: 8),
          Text(
            'Зафиксировано в ${twinTime(trial.start)}. ${trial.guess.reason}',
            style: const TextStyle(height: 1.4),
          ),
          if (game.observations.isNotEmpty) ...[
            const Divider(height: 24),
            Text('Для следующего прогноза', style: kEyebrowStyle),
            const SizedBox(height: 8),
            Wrap(
              spacing: 5,
              runSpacing: 5,
              children: [
                for (final plan in game.observations)
                  Tooltip(
                    message: plan.title,
                    child: CircleAvatar(
                      radius: 16,
                      backgroundColor: AppColors.surfaceHigh,
                      foregroundColor: ink,
                      child: Icon(plan.icon, size: 19),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              game.observations.map((p) => p.title).join('  ·  '),
              style: TextStyle(color: AppColors.textDim, fontSize: 13),
            ),
          ],
        ],
      ),
    ),
    board(),
    startButton(),
    OutlinedButton(onPressed: () => show(_Stage.home), child: const Text('Закончить')),
    TextButton(
      onPressed: () {
        if (stage != _Stage.result) return;
        game.undo();
        show(_Stage.home, write: true);
      },
      child: const Text('Это не моё действие'),
    ),
    history(),
  ];

  Widget board() {
    final count = game.observations.length;
    final duels = game.duels.length;
    return StoryPanel(
      tint: tint,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (count < 3) ...[
            Text('Тренировка  ·  $count из 3', style: AppText.display(18, height: 1.25)),
            const SizedBox(height: 10),
            LinearProgressIndicator(
              value: count / 3,
              minHeight: 6,
              color: ink,
              backgroundColor: AppColors.border,
              borderRadius: BorderRadius.circular(5),
            ),
            const SizedBox(height: 10),
            const Text('Сделай три выбора вслепую. Потом проверим, обойдёт ли двойник простой повтор.'),
          ] else ...[
            Text(
              duels == 7 ? 'Семь вечеров' : 'Дуэли  ·  $duels из 7',
              style: AppText.display(19, height: 1.25),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Двойник',
                    style: TextStyle(color: ink, fontWeight: FontWeight.w600),
                  ),
                ),
                Text('${game.twinScore} – ${game.repeatScore}', style: AppText.number(25)),
                const Expanded(
                  child: Text(
                    'Повтор',
                    textAlign: TextAlign.end,
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text('Разных прогнозов — ${game.differences}. Очко получает только тот, кто угадал в одиночку.'),
            if (duels == 7 && game.differences < 4)
              const Text('Пока нет основания считать мою догадку лучше.'),
            const SizedBox(height: 8),
            Text(
              game.canDuel(now)
                  ? 'Готов сыграть в закрытую. Одна зачётная дуэль в день.'
                  : 'Сегодня дуэль уже была. Можно продолжить тренировку.',
              style: TextStyle(color: ink),
            ),
          ],
        ],
      ),
    );
  }

  Widget history() => StoryPanel(
    padding: const EdgeInsets.symmetric(horizontal: 12),
    child: Material(
      type: MaterialType.transparency,
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: Text('Журнал · ${game.history.length}'),
        children: [
          for (final round in game.history)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                '${round.start.day}.${round.start.month.toString().padLeft(2, '0')}  ·  ${twinTime(round.start)}  ·  ${round.actual!.title}',
              ),
              subtitle: Text(
                '${round.duel
                    ? "Дуэль"
                    : round.open
                    ? "Проба"
                    : "Тренировка"} · Двойник — ${round.guess.twin.title}. Повтор — ${round.guess.repeat?.title ?? "нет"}. ${round.result}',
              ),
            ),
        ],
      ),
    ),
  );
}

class _Seal extends CustomPainter {
  const _Seal(this.tint, this.hidden);
  final Color tint;
  final bool hidden;
  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    canvas.drawCircle(center, 24, Paint()..color = tint.withValues(alpha: .16));
    final stroke = Paint()
      ..color = tint
      ..strokeWidth = 1.4
      ..style = PaintingStyle.stroke;
    canvas.drawCircle(center, 27, stroke);
    for (int i = 0; i < 32; i++) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: 33),
        i * .19635,
        hidden ? .055 : .115,
        false,
        stroke,
      );
    }
  }

  @override
  bool shouldRepaint(_Seal oldDelegate) => oldDelegate.hidden != hidden || oldDelegate.tint != tint;
}
