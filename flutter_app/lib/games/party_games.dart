import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme.dart';
import 'games_common.dart';
import 'party_art.dart';
import 'party_rounds.dart';

class WhoAmIScreen extends StatefulWidget {
  final int initialPlayers;
  const WhoAmIScreen({super.key, this.initialPlayers = 4})
    : assert(initialPlayers >= 2 && initialPlayers <= 12);
  @override
  State<WhoAmIScreen> createState() => _Identity();
}

class SpyScreen extends StatefulWidget {
  const SpyScreen({super.key});
  @override
  State<SpyScreen> createState() => _Spy();
}

Widget _text(String value, {double size = 15, bool title = false, Color? color}) => Text(
  value,
  textAlign: TextAlign.center,
  style: TextStyle(
    color: color ?? (title ? AppColors.text : AppColors.textDim),
    fontSize: size,
    fontWeight: title ? FontWeight.w700 : FontWeight.w500,
    height: 1.25,
  ),
);
Widget _title(String value) => _text(value, size: 26, title: true);
Widget _cta(String label, VoidCallback? action, {bool subtle = false}) => SizedBox(
  width: double.infinity,
  child: subtle
      ? OutlinedButton(
          onPressed: action,
          child: Text(label, textAlign: TextAlign.center),
        )
      : FilledButton(
          onPressed: action,
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.gold,
            foregroundColor: AppColors.onGold,
            minimumSize: const Size(0, 50),
          ),
          child: Text(label, textAlign: TextAlign.center),
        ),
);
Widget _stack(List<Widget> children) => Column(
  mainAxisSize: MainAxisSize.min,
  children: [
    for (final (i, w) in children.indexed) ...[if (i > 0) const SizedBox(height: 14), w],
  ],
);

Widget _badge(int player) => Container(
  width: 80,
  height: 80,
  alignment: Alignment.center,
  decoration: BoxDecoration(
    shape: BoxShape.circle,
    gradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color.lerp(playerColors[player % 4], Colors.white, .43)!, playerColors[player % 4]],
    ),
    border: Border.all(color: Colors.white38, width: 2),
  ),
  child: _text('${player + 1}', size: 34, title: true, color: const Color(0xff12172e)),
);

/// Страницы заменяются целиком. На передаче телефона старые карточки
/// немедленно удаляются и не остаются в анимации или дереве семантики.
abstract class _PartyState<T extends StatefulWidget> extends State<T> with WidgetsBindingObserver {
  bool get spy;
  bool get configuring;
  void begin();
  void settings();
  void cover();
  Widget page();
  Object get screen;
  int count = 4;
  late int seconds = spy ? 300 : 60;
  late String pack = spy ? spyPlaces.keys.first : 'Все темы';
  int get minimum => spy ? 3 : 2;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) cover();
  }

  Widget options(Map<Object, String> values, Object selected, ValueChanged<Object> changed) => Wrap(
    alignment: WrapAlignment.center,
    spacing: 7,
    runSpacing: 2,
    children: [
      for (final e in values.entries)
        ChoiceChip(
          selected: selected == e.key,
          showCheckmark: false,
          selectedColor: AppColors.gold,
          label: _text(
            e.value,
            size: 14,
            title: true,
            color: selected == e.key ? AppColors.onGold : AppColors.text,
          ),
          onSelected: (_) => changed(e.key),
        ),
    ],
  );

  Widget setup() {
    final packs = spy ? spyPlaces.keys : ['Всё сразу', ...identityPacks.keys];
    return _stack([
      PartyArt(spy: spy),
      _text(
        spy
            ? 'Все узнают одно место, кроме шпиона. Задавайте вопросы по кругу и найдите его. Если поймаете, у него один шанс угадать место.'
            : 'По очереди угадывайте, кто вы. Сосед покажет остальным вашу карточку. Задавайте вопросы, на которые можно ответить «да» или «нет».',
      ),
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconButton.filledTonal(
            style: IconButton.styleFrom(
              backgroundColor: AppColors.surfaceHigh,
              foregroundColor: AppColors.text,
            ),
            tooltip: 'Меньше игроков',
            onPressed: count > minimum ? () => setState(() => count--) : null,
            icon: const Icon(Icons.remove),
          ),
          Flexible(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: _text('Игроков · $count', size: 20, title: true),
            ),
          ),
          IconButton.filledTonal(
            style: IconButton.styleFrom(
              backgroundColor: AppColors.surfaceHigh,
              foregroundColor: AppColors.text,
            ),
            tooltip: 'Больше игроков',
            onPressed: count < 12 ? () => setState(() => count++) : null,
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      _text('Сядьте по кругу и запомните свои номера от 1 до $count', size: 13),
      options({for (final p in packs) p: p}, pack, (v) => setState(() => pack = v as String)),
      options(
        spy ? {180: '3 мин', 300: '5 мин', 480: '8 мин'} : {60: '1 мин', 90: '1,5 мин', 120: '2 мин'},
        seconds,
        (v) => setState(() => seconds = v as int),
      ),
      if (spy)
        ExpansionTile(
          title: const Text('Возможные места'),
          children: [Padding(padding: const EdgeInsets.all(8), child: _text(spyPlaces[pack]!.join('  ·  ')))],
        ),
      _cta(spy ? 'Раздать роли' : 'Начать круг', begin),
      _text(
        spy ? 'При равенстве голосов шпион ускользает.' : 'Можно заменить любую карточку своим словом.',
        size: 13,
      ),
    ]);
  }

  Widget handoff(int player, String message, String label, VoidCallback open) => _stack([
    Icon(Icons.lock_outline_rounded, color: AppColors.gold, size: 32),
    _badge(player),
    _title('Игрок ${player + 1}'),
    _text(message),
    _cta(label, open),
  ]);

  Widget card(String word, String caption, IconData icon) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(26),
      border: Border.all(color: Colors.white30),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: spy
            ? const [Color(0xff135864), Color(0xff13233f)]
            : const [Color(0xff85466f), Color(0xff352957)],
      ),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 18),
      child: SizedBox(
        width: double.infinity,
        child: _stack([
          Icon(icon, color: const Color(0xffffdd8e), size: 40),
          _text(word, size: 30, color: Colors.white, title: true),
          _text(caption, color: Colors.white70),
        ]),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => GameScaffold(
    title: spy ? 'Шпион' : 'Кто я?',
    body: LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        key: ValueKey(screen),
        primary: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.maxHeight),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 540),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 10, 18, 22),
                child: TweenAnimationBuilder<double>(
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 280),
                  tween: Tween(begin: 0, end: 1),
                  curve: Curves.easeOutCubic,
                  builder: (_, v, child) => IgnorePointer(
                    ignoring: v < 1,
                    child: Transform.translate(offset: Offset(0, (1 - v) * 18), child: child),
                  ),
                  child: configuring ? setup() : page(),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _TimerDial extends StatefulWidget {
  final int seconds;
  final VoidCallback finished;
  const _TimerDial(this.seconds, this.finished);
  @override
  State<_TimerDial> createState() => _TimerDialState();
}

class _TimerDialState extends State<_TimerDial> {
  late int left = widget.seconds;
  late Timer clock;
  @override
  void initState() {
    super.initState();
    clock = Timer.periodic(const Duration(seconds: 1), (timer) {
      final remain = widget.seconds - timer.tick;
      if (remain <= 0) {
        timer.cancel();
        HapticFeedback.heavyImpact();
        widget.finished();
      } else {
        setState(() => left = remain);
      }
    });
  }

  @override
  void dispose() {
    clock.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 132,
    child: Stack(
      fit: StackFit.expand,
      children: [
        TweenAnimationBuilder<double>(
          tween: Tween(end: left / widget.seconds),
          duration: const Duration(milliseconds: 330),
          builder: (_, v, _) => CircularProgressIndicator(
            value: v,
            color: left < 11 ? AppColors.red : AppColors.gold,
            strokeWidth: 7,
            strokeCap: StrokeCap.round,
            backgroundColor: AppColors.border,
          ),
        ),
        Center(child: _text(formatSeconds(left), title: true, size: 31)),
      ],
    ),
  );
}

enum _WhoStep { setup, pass, peek, write, ready, ask, answer, results }

class _Identity extends _PartyState<WhoAmIScreen> {
  @override
  void initState() {
    super.initState();
    count = widget.initialPlayers;
  }

  @override
  bool get spy => false;
  _WhoStep step = _WhoStep.setup;
  @override
  Object get screen => step;
  @override
  bool get configuring => step == _WhoStep.setup;
  late IdentityRound round;
  final input = TextEditingController();
  bool expired = false;
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  void go(_WhoStep next) {
    if (step == _WhoStep.write) {
      FocusManager.instance.primaryFocus?.unfocus();
      input.clear();
    }
    setState(() => step = next);
  }

  @override
  void settings() => go(_WhoStep.setup);
  @override
  void begin() {
    round = IdentityRound(count, pack);
    round.draw();
    go(_WhoStep.pass);
  }

  @override
  void cover() {
    if (step == _WhoStep.peek || step == _WhoStep.write) go(_WhoStep.pass);
  }

  void finish(bool yes) {
    round.finish(yes);
    if (round.complete) {
      go(_WhoStep.results);
    } else {
      round.draw();
      go(_WhoStep.pass);
    }
  }

  @override
  Widget page() {
    final player = 'Игрок ${round.guesser + 1}';
    return switch (step) {
      _WhoStep.setup => setup(),
      _WhoStep.pass => handoff(
        round.host,
        '$player отворачивается. Остальные могут посмотреть карточку вместе с вами.',
        'Открыть карточку',
        () => go(_WhoStep.peek),
      ),
      _WhoStep.peek => _stack([
        _text('Ход ${round.guesser + 1} из $count · угадывает игрок ${round.guesser + 1}', title: true),
        card(
          round.answer!,
          'Запомните ответ. Покажите всем, кроме угадывающего.',
          Icons.theater_comedy_outlined,
        ),
        _cta('Спрятать слово', () => go(_WhoStep.ready)),
        _cta('Другое слово', () => setState(round.draw), subtle: true),
        _cta('Загадать своё', () => go(_WhoStep.write), subtle: true),
      ]),
      _WhoStep.write => _stack([
        _title('Ваше слово'),
        _text('Только для этой карточки. Убедитесь, что угадывающий не видит экран.'),
        TextField(
          controller: input,
          autofocus: true,
          maxLength: 42,
          autocorrect: false,
          enableSuggestions: false,
          enableIMEPersonalizedLearning: false,
          decoration: const InputDecoration(labelText: 'Кого или что загадать?'),
          onChanged: (_) => setState(() {}),
        ),
        _cta(
          'Использовать',
          input.text.trim().isEmpty
              ? null
              : () {
                  round.answer = input.text.trim();
                  go(_WhoStep.peek);
                },
        ),
        _cta('Назад', () => go(_WhoStep.peek), subtle: true),
      ]),
      _WhoStep.ready => handoff(
        round.guesser,
        'Слово скрыто. Задавайте вопросы. Остальные отвечают только «да» или «нет».',
        'Запустить таймер',
        () {
          expired = false;
          go(_WhoStep.ask);
        },
      ),
      _WhoStep.ask => _stack([
        _title('$player · Кто я?'),
        _TimerDial(seconds, () {
          expired = true;
          go(_WhoStep.answer);
        }),
        _text('Я живой? Меня можно встретить дома? Я помещусь в рюкзак?'),
        _cta('Угадано!', () => finish(true)),
        _cta('Сдаюсь, показать ответ', () => go(_WhoStep.answer), subtle: true),
      ]),
      _WhoStep.answer => _stack([
        card(round.answer!, expired ? 'Время вышло' : 'Таков ответ', Icons.visibility_outlined),
        if (expired) _cta('Успели угадать', () => finish(true)),
        _cta('Не угадали', () => finish(false), subtle: expired),
      ]),
      _WhoStep.results => _stack([
        const PartyArt(spy: false),
        _title('Угадано ${round.results.where((v) => v).length} из $count'),
        for (final (i, ok) in round.results.indexed)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                ok ? Icons.check_circle_rounded : Icons.remove_circle_outline,
                color: ok ? AppColors.green : AppColors.textDim,
              ),
              const SizedBox(width: 10),
              _text('Игрок ${i + 1}', title: true),
            ],
          ),
        _cta('Ещё круг', begin),
        _cta('Настроить игру', settings, subtle: true),
      ]),
    };
  }
}

enum _SpyStep { setup, pass, role, ready, discussion, votePass, vote, challenge, guess, result }

class _Spy extends _PartyState<SpyScreen> {
  @override
  bool get spy => true;
  _SpyStep step = _SpyStep.setup;
  @override
  Object get screen => step;
  @override
  bool get configuring => step == _SpyStep.setup;
  late SpyRound round;
  int actor = 0, question = 0, first = 0;
  int? suspect;
  String? previous, choice;
  void go(_SpyStep next) => setState(() => step = next);
  @override
  void settings() => go(_SpyStep.setup);
  @override
  void begin() {
    round = SpyRound(count, pack, previous: previous);
    previous = round.place;
    first = Random().nextInt(count);
    actor = question = 0;
    choice = null;
    suspect = null;
    go(_SpyStep.pass);
  }

  @override
  void cover() {
    if (step == _SpyStep.role) go(_SpyStep.pass);
    if (step == _SpyStep.vote) {
      suspect = null;
      go(_SpyStep.votePass);
    }
    if (step == _SpyStep.guess) {
      choice = null;
      go(_SpyStep.challenge);
    }
  }

  void vote() {
    if (suspect == null || !round.cast(suspect!)) return;
    suspect = null;
    go(
      !round.voteDone
          ? _SpyStep.votePass
          : round.outcome == SpyOutcome.lastChance
          ? _SpyStep.challenge
          : _SpyStep.result,
    );
  }

  Widget summary() {
    final caught = round.outcome == SpyOutcome.caught;
    final reason = switch (round.outcome) {
      SpyOutcome.tied => 'У нескольких игроков одинаково много голосов.',
      SpyOutcome.wrongSuspect => 'Больше всего голосов получил мирный игрок.',
      SpyOutcome.guessed => 'Шпион угадал место и спасся.',
      _ => 'Ответ шпиона «$choice» оказался неверным.',
    };
    return _stack([
      _title(caught ? 'Победили мирные' : 'Победил шпион'),
      card(
        round.place,
        'Шпион — игрок ${round.spy + 1}',
        caught ? Icons.verified_outlined : Icons.visibility_off_outlined,
      ),
      _text(reason),
      for (final (i, v) in round.totals.indexed)
        Row(
          children: [
            _text('№ ${i + 1}', title: true),
            const SizedBox(width: 14),
            Expanded(
              child: LinearProgressIndicator(
                value: v / count,
                minHeight: 8,
                borderRadius: BorderRadius.circular(6),
                color: i == round.spy ? AppColors.red : AppColors.blue,
                backgroundColor: AppColors.border,
              ),
            ),
            const SizedBox(width: 14),
            _text('$v', title: true),
          ],
        ),
      _cta('Новый раунд', begin),
      _cta('Настроить игру', settings, subtle: true),
    ]);
  }

  @override
  Widget page() {
    final undercover = actor == round.spy;
    return switch (step) {
      _SpyStep.setup => setup(),
      _SpyStep.pass => handoff(
        actor,
        'Остальные отворачиваются. Посмотрите роль втайне от соседей.',
        'Открыть роль',
        () => go(_SpyStep.role),
      ),
      _SpyStep.role => _stack([
        _text('Игрок ${actor + 1} · секретная карточка', title: true),
        card(
          undercover ? 'Вы шпион' : round.place,
          undercover
              ? 'Узнайте место по ответам остальных. Отвечайте уверенно и не выдавайте себя.'
              : 'Вы мирный игрок. ${round.moods[actor]}. Не называйте место вслух.',
          undercover ? Icons.visibility_off_outlined : Icons.place_outlined,
        ),
        _cta('Скрыть роль', () {
          actor++;
          go(actor < count ? _SpyStep.pass : _SpyStep.ready);
        }),
      ]),
      _SpyStep.ready => _stack([
        const PartyArt(spy: true),
        _title('Роли розданы'),
        _text(
          'Игрок ${first + 1} задаёт первый вопрос соседу. Кто ответил, спрашивает следующего по кругу. После обсуждения каждый тайно выбирает подозреваемого.',
        ),
        _cta('Начать обсуждение', () => go(_SpyStep.discussion)),
      ]),
      _SpyStep.discussion => _stack([
        _TimerDial(seconds, () => go(_SpyStep.votePass)),
        _text('Идея для вопроса', size: 13),
        _title(round.questions[question]),
        _cta(
          'Другой вопрос',
          () => setState(() => question = (question + 1) % round.questions.length),
          subtle: true,
        ),
        _cta('Перейти к голосованию', () => go(_SpyStep.votePass)),
        ExpansionTile(
          title: const Text('Возможные места'),
          children: [Padding(padding: const EdgeInsets.all(8), child: _text(round.places.join('  ·  ')))],
        ),
      ]),
      _SpyStep.votePass => handoff(
        round.voter,
        'Тайное голосование. Никому не показывайте свой выбор.',
        'Открыть бюллетень',
        () => go(_SpyStep.vote),
      ),
      _SpyStep.vote => _stack([
        _title('Кто шпион?'),
        _text('Голосует игрок ${round.voter + 1}'),
        options(
          {
            for (int i = 0; i < count; i++)
              if (i != round.voter) i: 'Игрок ${i + 1}',
          },
          suspect ?? -1,
          (v) => setState(() => suspect = v as int),
        ),
        _cta('Подтвердить голос', suspect == null ? null : vote),
      ]),
      _SpyStep.challenge => handoff(
        round.spy,
        'Вас вычислили! Остался один шанс на победу. Передайте экран шпиону, остальные молчат.',
        'Попробовать угадать',
        () => go(_SpyStep.guess),
      ),
      _SpyStep.guess => _stack([
        _title('Где мы были?'),
        options(
          {for (final p in round.places) p: p},
          choice ?? '',
          (v) => setState(() => choice = v as String),
        ),
        _cta(
          'Ответить',
          choice == null
              ? null
              : () {
                  round.guess(choice!);
                  go(_SpyStep.result);
                },
        ),
      ]),
      _SpyStep.result => summary(),
    };
  }
}
