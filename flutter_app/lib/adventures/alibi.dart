import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../theme.dart';
import 'alibi_round.dart';
import 'stage.dart';

enum _Phase {
  welcome,
  seating,
  plan,
  pass,
  question,
  bet,
  closed,
  open,
  reveal,
  result,
}

class AlibiScreen extends StatefulWidget {
  const AlibiScreen({super.key});
  @override
  State<AlibiScreen> createState() => _AlibiScreenState();
}

class _AlibiScreenState extends State<AlibiScreen> with WidgetsBindingObserver {
  static const kind = Adventure.alibi;
  _Phase phase = _Phase.welcome;
  AlibiRound game = AlibiRound();
  bool team = false, timed = false, flipped = false, surprise = false;
  bool unlocked = false, away = false, covered = false, asking = false;
  bool judged = false;
  int witness = 0, route = 0, cake = 0, q = 0, seconds = 90;
  int round = 0;
  int? selected;
  final stakes = <int>{};
  final used = <int>{};
  Timer? timer;

  bool get private => phase == _Phase.question || phase == _Phase.bet;
  String get who => witness == 2 ? 'следователи' : AlibiRound.roles[witness];
  bool get playing => phase != _Phase.welcome && phase != _Phase.result;
  bool get incident => seconds <= 45;
  bool get perspective => q == 1 || q == 2;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    timer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    away = state != AppLifecycleState.resumed;
    if (away && private && !covered) setState(() => covered = true);
  }

  void _begin() {
    setState(() {
      game = AlibiRound(
        garden: route == 1,
        cherry: cake == 1,
        reversed: flipped,
        round: round,
      );
      used.add(route * 2 + cake);
      seconds = 90;
      phase = _Phase.plan;
    });
    if (!timed) return;
    timer = Timer.periodic(const Duration(seconds: 1), (clock) {
      if (away || asking) return;
      setState(() => seconds--);
      if (seconds <= 0) clock.cancel();
    });
  }

  void _pass(int recipient) {
    witness = recipient;
    phase = _Phase.pass;
    selected = null;
    q = 0;
    stakes.clear();
  }

  void _closePlan() {
    timer?.cancel();
    setState(() {
      if (surprise) {
        game = AlibiRound(
          garden: game.garden,
          cherry: game.cherry,
          reversed: flipped,
          round: game.round,
          surprise: Random().nextInt(4),
        );
      }
      _pass(0);
    });
  }

  void _nextRoute({bool swap = false}) {
    final previous = route * 2 + cake;
    if (used.length == 4) used.clear();
    final next =
        ([0, 1, 2, 3]
              ..removeWhere((n) => n == previous || used.contains(n))
              ..shuffle())
            .first;
    setState(() {
      round++;
      game = AlibiRound(round: round);
      if (swap) flipped = !flipped;
      route = next ~/ 2;
      cake = next % 2;
      phase = _Phase.seating;
    });
  }

  Future<void> _abort({bool leave = false}) async {
    if (asking) return;
    setState(() => asking = true);
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        scrollable: true,
        title: Text(leave ? 'Выйти из партии?' : 'Начать заново?'),
        content: const Text('Показания и прогнозы этой партии будут удалены.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(leave ? 'Выйти' : 'Сначала'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (confirm != true) {
      setState(() => asking = false);
      return;
    }
    timer?.cancel();
    setState(() {
      _pass(0);
      round = 0;
      game = AlibiRound();
      used.clear();
      covered = asking = judged = surprise = unlocked = flipped = false;
      phase = _Phase.welcome;
    });
    if (leave && Navigator.canPop(context)) Navigator.pop(context);
  }

  void _record() {
    if (selected == null || covered || phase != _Phase.question) return;
    setState(() {
      game.answers[witness].add(selected!);
      selected = null;
      if (q < 5) {
        q++;
      } else {
        phase = team ? _Phase.closed : _Phase.bet;
      }
    });
  }

  void _seal() {
    setState(() {
      game.bets.addAll(stakes);
      stakes.clear();
      if (witness == 0 || (team && witness == 1)) {
        _pass(witness + 1);
      } else {
        q = 0;
        phase = _Phase.open;
      }
    });
  }

  Widget _note(String title, String text, {Color? tint}) => StoryPanel(
    tint: tint ?? kind.tint,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: AppText.display(17, height: 1.24)),
        const SizedBox(height: 7),
        Text(text, style: TextStyle(height: 1.43, color: AppColors.text)),
      ],
    ),
  );

  Widget _button(String label, VoidCallback? tap) => FilledButton(
    onPressed: tap,
    child: Text(label, textAlign: TextAlign.center),
  );

  Widget _choices(List<String> items, int active, ValueChanged<int> choose) =>
      Wrap(
        spacing: 8,
        runSpacing: 6,
        children: [
          for (final (i, title) in items.indexed)
            ChoiceChip(
              label: Text(title),
              selected: i == active,
              onSelected: (_) => setState(() => choose(i)),
            ),
        ],
      );

  String get _title => switch (phase) {
    _Phase.welcome => 'Торт на последнем трамвае',
    _Phase.seating => 'Рассадка',
    _Phase.plan => incident ? 'Новая улика' : 'Придумайте легенду',
    _Phase.pass =>
      witness == 2 ? 'Передайте следователям' : 'Передайте устройство $who',
    _Phase.question => game.question(witness, q),
    _Phase.bet => team ? 'На чём они разойдутся?' : 'Где вы можете разойтись?',
    _Phase.closed => 'Показания записаны',
    _Phase.open => 'Очная ставка',
    _Phase.reveal => game.topics[q],
    _Phase.result => game.ending,
  };

  @override
  Widget build(BuildContext context) {
    final shield = private && (covered || asking);
    return PopScope(
      canPop: !playing,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && playing) _abort(leave: true);
      },
      child: StoryPage(
        kind: kind,
        compact: playing,
        step: (phase, witness, q, shield, phase == _Phase.plan && incident),
        title: shield ? 'Показания скрыты' : _title,
        eyebrow: shield
            ? 'Закрытый раунд'
            : switch (phase) {
                _Phase.welcome => '2–8 игроков · 5–8 минут',
                _Phase.question => 'Свидетель $who · ${q + 1} из 6',
                _Phase.reveal => 'Очная ставка · ${q + 1} из 6',
                _Phase.result => 'Согласовано · ${game.score} из 6',
                _Phase.bet =>
                  team
                      ? 'Следователи · Две ставки'
                      : 'Свидетель $who · Тайный прогноз',
                _ => 'Партия ${round + 1} · Один экран',
              },
        actions: [
          if (playing)
            IconButton(
              icon: const Icon(Icons.restart_alt_rounded),
              tooltip: 'Начать заново',
              onPressed: _abort,
            ),
        ],
        children: shield
            ? [
                _note('Игра на паузе', 'Отвернитесь, если сейчас не ваш ход.'),
                if (!asking)
                  _button(
                    'Продолжить · $who',
                    () => setState(() => covered = false),
                  ),
              ]
            : switch (phase) {
                _Phase.welcome => _welcome(),
                _Phase.seating => _seating(),
                _Phase.plan => _plan(),
                _Phase.pass => _handover(),
                _Phase.question => _question(),
                _Phase.bet => _bets(),
                _Phase.closed => [
                  const Text(
                    'Ответы скрыты. Закройте показания и передайте устройство дальше.',
                  ),
                  _button('Закрыть показания', _seal),
                ],
                _Phase.open => [
                  _note(
                    'Марта · Диспетчерская',
                    '«Верните экран в центр стола. Посмотрим, вы точно ехали в одном трамвае?»',
                  ),
                  _button(
                    'Показать всем',
                    () => setState(() => phase = _Phase.reveal),
                  ),
                ],
                _Phase.reveal => _reveal(),
                _Phase.result => _result(),
              },
      ),
    );
  }

  List<Widget> _welcome() => [
    _note(
      'Марта · Диспетчер',
      '«На конечной нашли помятый торт с надписью „С днём рождения, Марта“. У меня и правда сегодня день рождения. Только кто-то дописал „Извини“».',
    ),
    const Text(
      'Двое свидетелей придумывают историю про помятый торт и по очереди отвечают на шесть вопросов. Остальные ищут расхождения.',
    ),
    _choices(
      ['Вдвоём', 'Со следователями'],
      team ? 1 : 0,
      (i) => team = i == 1,
    ),
    _choices(
      ['Без таймера', '90 секунд'],
      timed ? 1 : 0,
      (i) => timed = i == 1,
    ),
    _button('Рассадка', () => setState(() => phase = _Phase.seating)),
    const Text(
      'Показания останутся только в этой партии. Во время чужого хода отведите взгляд от экрана.',
    ),
  ];

  List<Widget> _seating() => [
    _Tram(flipped: flipped),
    Text(
      'Решите, кто А и кто Б. ${team ? 'Остальные становятся следователями.' : ''}',
    ),
    _choices(AlibiRound.routes, route, (i) => route = i),
    _choices(AlibiRound.cakes, cake, (i) => cake = i),
    if (unlocked)
      SwitchListTile.adaptive(
        contentPadding: EdgeInsets.zero,
        title: const Text('Сюрприз'),
        subtitle: const Text('После обсуждения появится улика о пассажире.'),
        value: surprise,
        onChanged: (v) => setState(() => surprise = v),
      ),
    _button(timed ? 'Начать · 90 секунд' : 'Начать обсуждение', _begin),
  ];

  Widget _evidence() => _note(
    'Билет · ${game.stop}',
    '${AlibiRound.routes[route]} · Посадка на остановке «${game.stop}».\n\n'
        'Чек · ${AlibiRound.cakes[cake]}. ${game.receipt}'
        '${incident ? '\n\n${game.incident} ${game.trace}' : ''}'
        '${game.surprise != null ? '\n\n${AlibiRound.surpriseClues[game.surprise!]}' : ''}',
  );

  List<Widget> _plan() => [
    if (timed) ...[
      Text(
        seconds == 0 ? 'Время вышло' : 'Осталось $seconds с',
        style: AppText.number(23),
      ),
      LinearProgressIndicator(value: seconds / 90),
    ],
    _evidence(),
    Text(
      incident
          ? 'Обновите рассказ. Кто видел след и кто дописал «Извини»?'
          : '${game.window ? 'Кто открыл окно?' : 'Кто подхватил коробку первым?'} Где стояла коробка? Ещё одна улика появится позже.',
    ),
    if (!surprise)
      _note(
        game.sleeping
            ? 'Кто проспал остановку?'
            : 'Кто попросил освободить проход?',
        game.passengers.join(' · '),
      ),
    if (team)
      const Text(
        'Следователи, слушайте внимательно. Вам предстоит угадать две спорные детали.',
      ),
    if (!incident)
      _button('Открыть происшествие', () => setState(() => seconds = 45))
    else
      _button('Мы договорились', _closePlan),
    _Tram(flipped: flipped),
  ];

  List<Widget> _handover() => [
    Icon(Icons.phonelink_lock_rounded, size: 68, color: AppColors.gold),
    _note(
      'Экран закрыт',
      witness == 2
          ? 'Свидетели, отвернитесь. Следователям нужно сделать две ставки.'
          : 'Смотрит только $who. Остальные отворачиваются. Не обсуждайте ответы до очной ставки.',
    ),
    if (team && witness > 0)
      const Text(
        'Следователи могут задать предыдущему свидетелю один устный вопрос о любой детали, кроме точного ответа с экрана.',
      ),
    _button(
      witness == 2 ? 'Мы следователи' : 'Я — $who',
      () => setState(() => phase = witness == 2 ? _Phase.bet : _Phase.question),
    ),
  ];

  List<Widget> _question() => [
    if (q == 2) ...[
      _Tram(flipped: flipped, focus: witness),
      Text(game.orientation(witness)),
    ],
    if (game.surprise != null && (q == 0 || q == 3))
      _note('Новая улика', AlibiRound.surpriseClues[game.surprise!]),
    for (final value in game.order[witness][q])
      StoryChoice(
        label: game.option(witness, q, value),
        detail: q == 2 ? game.translate(witness, q, value) : null,
        selected: selected == value,
        tint: kind.tint,
        onTap: () => setState(() => selected = value),
      ),
    if (q == 1 && selected != null)
      _note('Твоя версия', game.translate(witness, q, selected!)),
    _button('Записать', selected == null ? null : _record),
    ExpansionTile(title: const Text('Открытые улики'), children: [_evidence()]),
  ];

  List<Widget> _bets() => [
    Text(
      team
          ? 'Выберите две разные темы. За каждое угаданное расхождение вы получите очко.'
          : 'Выбери одну тему. Если показания разойдутся, получишь значок «Предвидел».',
    ),
    for (final (i, topic) in game.topics.indexed)
      StoryChoice(
        label: topic,
        selected: stakes.contains(i),
        tint: kind.tint,
        onTap: () => setState(() {
          if (stakes.remove(i)) return;
          if (!team) stakes.clear();
          if (stakes.length == 2) stakes.remove(stakes.first);
          stakes.add(i);
        }),
      ),
    _button(
      team ? 'Ставки сделаны' : 'Закрыть показания',
      stakes.length == (team ? 2 : 1) ? _seal : null,
    ),
    ExpansionTile(title: const Text('Открытые улики'), children: [_evidence()]),
  ];

  Widget _stamp() {
    final verdict = game.verdict(q);
    final color = switch (verdict) {
      Verdict.matched => AppColors.green,
      Verdict.conflict => AppColors.red,
      Verdict.split || Verdict.roleOnly => AppColors.gold,
    };
    final required = game.requiredValue(q);
    return StoryPanel(
      tint: color,
      child: Row(
        children: [
          Icon(
            verdict == Verdict.matched
                ? Icons.verified_rounded
                : verdict == Verdict.roleOnly
                ? Icons.people_outline_rounded
                : verdict == Verdict.split
                ? Icons.call_split_rounded
                : Icons.report_outlined,
            color: color,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(verdict.label, style: AppText.display(18, height: 1.23)),
                if (required != null)
                  Text('По улике · ${game.option(0, q, required)}'),
                if (verdict == Verdict.roleOnly)
                  const Text(
                    'Оба указали на пассажира, но назвали разных людей. Это расхождение уже учтено в вопросе 4. За роль вы получаете очко.',
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _reveal() => [
    for (final (i, role) in AlibiRound.roles.indexed)
      _note(
        '$role · ${game.option(i, q, game.answers[i][q])}',
        game.question(i, q),
      ),
    if (perspective && !judged)
      _button('Показать как в вагоне', () => setState(() => judged = true))
    else ...[
      if (perspective) ...[
        _Tram(flipped: flipped),
        for (final (i, role) in AlibiRound.roles.indexed)
          Text('$role · ${game.translate(i, q, game.answers[i][q])}'),
      ],
      _stamp(),
      _button(
        q == 5 ? 'К развязке' : 'Следующая пара',
        () => setState(() {
          judged = false;
          if (q == 5) {
            phase = _Phase.result;
            if (game.score == 6) unlocked = true;
          } else {
            q++;
          }
        }),
      ),
    ],
  ];

  List<Widget> _result() {
    final score = game.score;
    final firstMiss = List.generate(
      6,
      (i) => i,
    ).where(game.predicted).firstOrNull;
    return [
      if (score == 6)
        _note(
          'Марта открывает коробку',
          '${game.cherry ? 'На вишнёвом торте отчётливо виден след зонта.' : 'На лимонном торте сидит сахарный кот. Хвост врезался в крышку.'} '
              'Марта достаёт второй торт. «Я тоже забыла, что у меня сегодня день рождения».\n\nПервый кусок получает ${game.option(0, 5, game.answers[0][5])}.',
        )
      else if (score >= 4)
        _note(
          'Марта · «Сомнения остались. Торт, к счастью, тоже»',
          'Кондуктор просит показать без слов первый спорный эпизод «${game.topics[firstMiss!]}». ${firstMiss == 2 ? 'Поменяйтесь местами.' : ''}',
        )
      else
        _note(
          'Марта разворачивает две квитанции',
          '«Бухгалтерия просит объяснить, почему мне полагаются сразу два дня рождения».',
        ),
      if (team)
        _note(
          'Следователи · ${game.hits} из 2',
          '${game.bets.map((i) => '${game.topics[i]} · ${game.predicted(i) ? 'угадали' : 'мимо'}').join('\n')}\n\n'
              '${game.hits == 2
                  ? 'Из депо просят тех, кто раскрыл дело, найти ещё и пропавшие вилки.'
                  : score == 6
                  ? 'У них действительно железное алиби.'
                  : game.hits == 0
                  ? 'Сегодня свидетели оказались хитрее.'
                  : 'Один точный прогноз!'}',
        )
      else
        for (final (i, index) in game.bets.indexed)
          Text(
            '${AlibiRound.roles[i]} · ${game.topics[index]} · ${game.predicted(index) ? '★ Предвидел' : 'Прогноз не сбылся'}',
          ),
      for (final (i, role) in AlibiRound.roles.indexed)
        _note('Версия $role', game.version(i)),
      _button('Другой маршрут', _nextRoute),
      OutlinedButton(
        onPressed: () => _nextRoute(swap: true),
        child: const Text('Поменяться ролями'),
      ),
      if (team)
        const Text(
          'При смене ролей выберите новых свидетелей из числа следователей.',
        ),
    ];
  }
}

class _Tram extends StatelessWidget {
  const _Tram({required this.flipped, this.focus});
  final bool flipped;
  final int? focus;

  @override
  Widget build(BuildContext context) {
    Widget row(int i, IconData arrow) {
      final color = focus == i ? AppColors.gold : AppColors.text;
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(AlibiRound.roles[i], style: AppText.display(20, color: color)),
          Icon(arrow, color: color),
        ],
      );
    }

    Widget side(String label, IconData icon) => Expanded(
      child: Column(
        children: [
          Icon(icon, color: AppColors.textDim),
          const SizedBox(height: 6),
          Text(
            label,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
    return StoryPanel(
      tint: Adventure.alibi.tint,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
      child: Column(
        children: [
          Text('КАБИНА', style: kEyebrowStyle),
          const SizedBox(height: 8),
          Row(
            children: [
              side('Окна', Icons.window_outlined),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(25),
                  border: Border.all(color: AppColors.textDim, width: 1.5),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 19,
                    vertical: 10,
                  ),
                  child: Column(
                    children: [
                      row(flipped ? 0 : 1, Icons.arrow_downward_rounded),
                      const SizedBox(height: 10),
                      row(flipped ? 1 : 0, Icons.arrow_upward_rounded),
                    ],
                  ),
                ),
              ),
              side('Двери', Icons.door_sliding_outlined),
            ],
          ),
          const SizedBox(height: 8),
          Text('ЗАДНЕЕ СТЕКЛО', style: kEyebrowStyle),
        ],
      ),
    );
  }
}
