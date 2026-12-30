import 'dart:math';

import 'package:flutter/material.dart';

import '../theme.dart';
import 'mystery_case.dart';
import 'stage.dart';
import 'story_store.dart';

enum _View { board, archive, calls, challenge }

class MysteryScreen extends StatefulWidget {
  const MysteryScreen({super.key});
  @override
  State<MysteryScreen> createState() => _MysteryScreenState();
}

class _MysteryScreenState extends State<MysteryScreen> {
  static const kind = Adventure.mystery;
  final owner = StoryStore.owner;
  late MysteryCase game = MysteryCase.fromJson(StoryStore.read(kind));
  _View view = _View.board;
  Evidence? document;
  String folder = 'Кино';
  int? contact;
  String? reply, feedback;
  Evidence? hidden;
  bool? challenged;
  int revision = 0;
  bool saveError = false;

  void _commit(VoidCallback edit) {
    if (owner != StoryStore.owner) return;
    setState(edit);
    if (owner == null) return;
    final current = ++revision;
    StoryStore.save(kind, game.toJson(), owner: owner).then((ok) {
      final failed = !ok;
      if (mounted && current == revision && saveError != failed) {
        setState(() => saveError = failed);
      }
    });
  }

  Future<void> _restart() async {
    final reset = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        scrollable: true,
        title: const Text('Начать дело заново?'),
        content: const Text(
          'Доска и звонки очистятся. Открытые финалы и лучший результат останутся.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('С начала'),
          ),
        ],
      ),
    );
    if (reset == true && mounted) {
      _commit(() {
        game = game.restart();
        _navigate(_View.board);
        feedback = null;
        folder = 'Кино';
      });
    }
  }

  void _navigate(_View target, {int? who, Evidence? doc}) {
    view = target;
    contact = who;
    reply = null;
    document = doc;
    if (doc != null) {
      folder = doc.folder;
      game.seen.add(doc);
    }
  }

  void _go(_View target, {int? who, Evidence? doc}) {
    void change() => _navigate(target, who: who, doc: doc);
    if (doc != null) {
      _commit(change);
    } else {
      setState(change);
    }
  }

  Widget _panel(String title, String text, {Color? tint}) => StoryPanel(
    tint: tint,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: AppText.display(17, height: 1.28)),
        const SizedBox(height: 8),
        Text(text, style: TextStyle(color: AppColors.text, height: 1.48)),
      ],
    ),
  );

  Widget _action(String title, VoidCallback onTap) => FilledButton(
    onPressed: onTap,
    child: Text(title, textAlign: TextAlign.center),
  );

  String get _title {
    if (!game.started) return 'Девятый ряд';
    if (view == _View.challenge) return 'Адвокат Веры';
    if (view == _View.archive) return document?.title ?? 'Архив недели';
    if (view == _View.calls) {
      return contact == null ? 'Контакты' : _contacts[contact!].$1;
    }
    if (game.ending != null) return game.ending!.title;
    if (game.confirmed) return 'Чьё это обещание?';
    return game.active?.rule.question ?? 'Где сейчас Ника?';
  }

  @override
  Widget build(BuildContext context) {
    if (owner != StoryStore.owner) {
      return const StoryPage(
        kind: kind,
        title: 'Аккаунт сменился',
        children: [Text('Открой историю заново.')],
      );
    }
    final investigating = game.started && !game.confirmed;
    final nested = view != _View.board;
    return PopScope(
      canPop: !nested,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || !nested) return;
        if (document != null || contact != null) {
          _go(view);
        } else {
          _go(_View.board);
        }
      },
      child: StoryPage(
        kind: kind,
        step: (
          game.started,
          game.solved,
          game.confirmed,
          game.ending,
          view,
          document,
          contact,
        ),
        eyebrow: !game.started
            ? 'Дело 01 · «Орбита»'
            : game.confirmed
            ? 'Дело 01 · ${game.ending == null ? '19:31' : 'Эпилог'}'
            : view == _View.board && game.active != null
            ? 'Дело 01 · Вопрос ${game.solved + 1} из 3'
            : 'Дело 01 · Вымышленный профиль',
        title: _title,
        compact: investigating || nested,
        actions: [
          if (investigating)
            IconButton(
              tooltip: nested ? 'К доске' : 'Архив недели',
              icon: Icon(
                nested ? Icons.dashboard_outlined : Icons.folder_open_rounded,
              ),
              onPressed: () => _go(nested ? _View.board : _View.archive),
            ),
          if (game.started)
            IconButton(
              tooltip: 'С начала',
              onPressed: _restart,
              icon: const Icon(Icons.restart_alt_rounded),
            ),
        ],
        children: [
          if (saveError)
            const Text(
              'Не удалось сохранить прогресс. Повторим при следующем действии.',
            ),
          if (!game.started)
            ..._intro()
          else
            ...switch (view) {
              _View.board =>
                game.ending != null
                    ? _ending(game.ending!)
                    : game.confirmed
                    ? _editor()
                    : _board(),
              _View.archive => _archive(),
              _View.calls => _phone(),
              _View.challenge => _challenge(),
            },
        ],
      ),
    );
  }

  List<Widget> _intro() => [
    _panel(
      '19 июня  ·  19:18',
      'Ты ведёшь прямой эфир из «Орбиты». До последнего показа 42 минуты. Ника не вышла на сцену. Вдруг в наушниках оживает её голос.',
    ),
    _panel(
      'В эфире  /  00:11',
      'Ника. «Я здесь. Девятый ряд, двенадцатое место. Свет пока не давайте».\n\n'
          '[Удар сиденья, скрип и два щелчка.]\n\n'
          'Мужской голос. «Стой! У меня пуговица в кадре». [Смех. Обрыв.]',
      tint: kind.tint,
    ),
    const Text(
      'Вера, администратор. «Она в зале. Дай мне двадцать минут. Ничего не объявляй».',
    ),
    const Text(
      'Лёша, билетёр. «Я прямо в девятом ряду. Тебе надо это увидеть».',
    ),
    _action(
      'Посмотреть фото из зала',
      () => _commit(() => game.started = true),
    ),
    if (game.endings.isNotEmpty)
      Text(
        'Лучший результат · ${game.best} из 3. Финалов открыто · ${game.endings.length} из 3.',
      ),
  ];

  List<Widget> _board() {
    final row = game.active;
    return [
      if (game.solved == 0) const _CinemaRow(),
      for (final r in game.rows.where((r) => r.solved))
        StoryPanel(
          tint: AppColors.green,
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Icon(Icons.verified_outlined, color: AppColors.green),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '${r.rule == Deduction.address ? 'Адрес для проверки' : 'Доказано'} · ${r.rule.options[r.rule.answer]}\n'
                  '${r.proof.map((e) => e.id).join(' + ')}${r.precise ? '   ★ Точная улика' : ''}',
                ),
              ),
            ],
          ),
        ),
      if (row != null) ...[
        const Text(
          'Выбери версию и приложи документы из рабочего архива Ники.',
        ),
        for (final (i, label) in row.rule.options.indexed)
          StoryChoice(
            label: label,
            selected: row.choice == i,
            tint: kind.tint,
            onTap: () => _commit(() {
              row.choice = i;
              feedback = null;
            }),
          ),
        Text('К делу · ${row.proof.length}', style: AppText.display(18)),
        if (game.seen.isNotEmpty)
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final e in game.seen)
                FilterChip(
                  label: Text('${e.id} · ${e.title}'),
                  selected: row.proof.contains(e),
                  onSelected: (_) => _toggle(row, e),
                ),
            ],
          ),
        StoryChoice(
          label: 'Открыть архив',
          icon: Icons.folder_copy_outlined,
          detail:
              'Прочитано ${game.seen.length} из ${Evidence.values.length} · Кино, задачи, бюджет и тетрадь',
          onTap: () => _go(_View.archive),
        ),
        if (feedback != null)
          _panel('Проверь цепочку', feedback!, tint: kind.tint),
        Text(
          '★ Точная улика — верная версия с первой попытки, без подсказок и лишних документов.',
          style: TextStyle(color: AppColors.textDim, height: 1.4),
        ),
        FilledButton(
          onPressed: row.choice == null || row.proof.isEmpty
              ? null
              : () => _commit(() => feedback = row.check()),
          child: const Text('Проверить'),
        ),
        TextButton(
          onPressed: () => _commit(() {
            row.assisted = true;
            feedback = row.mistakes >= 4
                ? row.rule.proof.map((e) => '${e.id} · ${e.title}').join(' + ')
                : row.mistakes >= 2
                ? row.rule.proof.map((e) => e.folder).toSet().join(' и ')
                : row.rule.hint;
          }),
          child: Text(
            row.mistakes >= 4
                ? 'Показать цепочку'
                : row.mistakes >= 2
                ? 'Назвать нужные разделы'
                : 'Подсказка без звезды',
          ),
        ),
      ] else ...[
        if (game.requested) ...[
          const Text(
            'Пётр оставил записку. Адрес совпал, но только Ника сможет подтвердить, что с ней всё хорошо.',
          ),
          _action('К ответу Ники', () => _commit(game.answer)),
        ] else
          _action('Позвонить Петру', () => _go(_View.calls, who: 3)),
      ],
      StoryChoice(
        label: 'Игровые звонки',
        detail: game.requested
            ? (row == null
                  ? 'Пётр передал записку. Ника на связи.'
                  : 'Пётр передал записку. Заверши выводы на доске.')
            : game.interviewed
            ? 'Пётр попросит назвать зал и время показа.'
            : 'Билетёр, сквер, вокзал и Дом речников',
        icon: Icons.phone_outlined,
        onTap: () => _go(_View.calls),
      ),
    ];
  }

  void _toggle(CaseRow row, Evidence doc) => _commit(() {
    if (!row.proof.remove(doc)) row.proof.add(doc);
    feedback = null;
  });

  List<Widget> _archive() {
    final doc = document;
    final row = game.active;
    final attached = row?.proof.contains(doc) ?? false;
    return [
      if (doc == null) ...[
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final tab in Evidence.values.map((e) => e.folder).toSet())
              ChoiceChip(
                label: Text(tab),
                selected: folder == tab,
                onSelected: (_) => setState(() => folder = tab),
              ),
          ],
        ),
        for (final e in Evidence.values.where((e) => e.folder == folder))
          StoryChoice(
            label: '${e.id} · ${e.title}',
            detail: e.date,
            selected: row?.proof.contains(e) ?? false,
            tint: kind.tint,
            icon: game.seen.contains(e)
                ? Icons.drafts_outlined
                : Icons.mark_email_unread_outlined,
            onTap: () => _go(_View.archive, doc: e),
          ),
        if (folder == 'Тетрадь')
          StoryChoice(
            label: 'Контакты площадок',
            icon: Icons.call_outlined,
            onTap: () => _go(_View.calls),
          ),
      ] else ...[
        _panel('${doc.id}  /  ${doc.date}', doc.text, tint: kind.tint),
        if (doc == Evidence.log && game.seen.contains(Evidence.take))
          _panel('Р-17 · Совпадение номера и даты', Evidence.take.text),
        if (doc == Evidence.log && !game.seen.contains(Evidence.take))
          StoryChoice(
            label: 'Открыть дубль Р-17',
            onTap: () => _go(_View.archive, doc: Evidence.take),
          ),
        if (row != null) ...[
          Text(row.rule.question),
          _action(
            attached ? 'Убрать из дела' : 'К делу',
            () => _toggle(row, doc),
          ),
        ],
        OutlinedButton(
          onPressed: () => _go(_View.archive),
          child: Text('В архив · $folder'),
        ),
      ],
      OutlinedButton(
        onPressed: () => _go(_View.board),
        child: const Text('К доске'),
      ),
    ];
  }

  static const _contacts = [
    (
      'Лёша · билетёр',
      '«Поискать Нику за экраном? Там даже кошка не пролезет, но я попробую».',
    ),
    (
      'Глеб · сквер',
      '«Слышал меня про пуговицу? С пальто отлетела на репетиции».',
    ),
    (
      'Вокзал · справочная',
      '«По отменённому заказу мы не узнаем, куда поехал пассажир».',
    ),
    (
      'Дом речников · Пётр',
      '«Сегодня у нас кино. Помогу, если назовёте зал и время. Людей к телефону не зову наугад».',
    ),
  ];
  static const _prompts = [
    [
      (
        'Ты был у пульта?',
        '«Вчера наклеил бумажку „не трогать“. Мне даже дверь пришлось держать Глебу».',
        Evidence.shift,
      ),
      (
        'Кто вывез кресло?',
        '«Двое грузчиков. Ника стояла над ними с отвёрткой и не разрешала смазывать петлю».',
        Evidence.chair,
      ),
    ],
    [
      (
        'Ты включил дубль?',
        '«Я был у фонтана. Ребята снимали весь урок. В конце я уронил микрофон в газон».',
        Evidence.square,
      ),
      (
        'Папа Ники тоже в фильме?',
        '«Его рук там двенадцать минут. Лица ни разу нет. Кто-то же всё это время держал камеру».',
        Evidence.copies,
      ),
    ],
  ];

  List<Widget> _phone() {
    final i = contact;
    return [
      if (i == null)
        for (final (index, person) in _contacts.indexed)
          StoryChoice(
            label: person.$1,
            icon: Icons.call_outlined,
            detail: 'Игровой разговор',
            onTap: () => _go(_View.calls, who: index),
          )
      else ...[
        _panel('Игровой разговор', _contacts[i].$2, tint: kind.tint),
        if (i < 2)
          for (final (prompt, answer, doc) in _prompts[i]) ...[
            StoryChoice(
              label: prompt,
              onTap: () => _commit(() {
                game.interviewed = true;
                reply = answer;
              }),
            ),
            if (reply == answer) ...[
              Text(answer),
              OutlinedButton(
                onPressed: () => _go(_View.archive, doc: doc),
                child: Text('Открыть · ${doc.id}'),
              ),
            ],
          ]
        else if (i == 2)
          StoryChoice(
            label: 'Сравнить с билетами',
            onTap: () => _commit(() {
              game.interviewed = true;
              _navigate(_View.archive, doc: Evidence.tickets);
            }),
          )
        else if (game.requested)
          _panel(
            'Проверка запрошена',
            '«Оставил записку у двери. Попросил Нику самой тебе ответить».',
          )
        else ...[
          for (final option in [
            'Большой, 20:00',
            'Малый, 19:35',
            'Малый, 19:18',
          ])
            StoryChoice(
              label: option,
              onTap: () => _commit(() {
                game.interviewed = true;
                game.requested = option == 'Малый, 19:35';
                if (!game.requested) {
                  game.seen.add(Evidence.tickets);
                  reply =
                      'Пётр не нашёл такого сеанса. Сверься с билетами и попробуй снова.';
                }
              }),
            ),
          if (reply != null) _panel(reply!, Evidence.tickets.text),
        ],
        OutlinedButton(
          onPressed: () => _go(_View.calls),
          child: const Text('К контактам'),
        ),
      ],
      _action('К доске', () => _go(_View.board)),
    ];
  }

  List<Widget> _editor() => [
    _panel(
      'Ответ Ники · Номер с вахты',
      '«Видишь Петра и надпись „Малый зал“? Всё хорошо. Я в Доме речников. Папа давно ничего не видит, но вслух говорит об этом только со мной. Я обещала ему первый показ. Вера должна была прочесть вступление. Какой ещё мой голос?»\n\n'
          '[Два щелчка.] «Слышал? Папа нашёл своё место».',
      tint: kind.tint,
    ),
    _panel(
      'Подтверждено Никой',
      'До малого показа 4 минуты. До большого 29 минут. Обе копии готовы.',
      tint: AppColors.green,
    ),
    for (final e in [Evidence.letter, Evidence.copies])
      _panel('${e.id} · ${e.title}', e.text),
    Text('Твоё решение в эфире', style: AppText.display(21, height: 1.25)),
    for (final cut in Cut.values)
      StoryChoice(
        label: cut.choice,
        detail: cut.consequence,
        icon: game.endings.contains(cut)
            ? Icons.visibility_outlined
            : Icons.mic_none_rounded,
        onTap: () => _commit(() => game.finish(cut)),
      ),
  ];

  List<Widget> _ending(Cut cut) => [
    Text(cut.text, style: const TextStyle(height: 1.5)),
    _panel(
      'Последний кадр · Малый зал',
      'На экране руки старика заправляют плёнку.\n\n'
          'Ника. «Сейчас ты нащупываешь начало плёнки, а потом…»\n'
          'Отец. «А потом ты хватаешь меня за рукав».\n'
          'Ника. «Пап, меня в кадре нет».\n'
          'Отец. «Я знаю. Кабинку мы снимали с твоей табуретки».',
      tint: kind.tint,
    ),
    _panel(
      'Точная улика  ·  ${game.score} из 3',
      'Рекорд · ${game.best} из 3. Открыто финалов · ${game.endings.length} из 3.\n${game.endings.map((e) => e.title).join(' · ')}',
    ),
    _action('Другой монтаж', () => _commit(() => game.ending = null)),
    StoryChoice(
      label: 'Сыграть за адвоката',
      detail: 'Что изменится, если потерять одну улику?',
      onTap: () => setState(() {
        hidden = Random().nextBool() ? Evidence.log : Evidence.square;
        challenged = null;
        view = _View.challenge;
      }),
    ),
    OutlinedButton(onPressed: _restart, child: const Text('С начала')),
  ];

  List<Widget> _challenge() => [
    _panel(
      'Пропала улика ${hidden!.id} · ${hidden!.title}',
      'Какие выводы теперь остались без доказательств?',
    ),
    if (challenged != true) ...[
      for (final (i, label) in [
        'Оба вывода о пуске. Неизвестны и источник звука, и оператор',
        'Только личность оператора. Источник звука по-прежнему известен',
        'Только адрес доставки кресла',
      ].indexed)
        StoryChoice(
          label: label,
          onTap: () => setState(
            () => challenged = i == (hidden == Evidence.log ? 0 : 1),
          ),
        ),
      if (challenged == false)
        const Text('Попробуй ещё раз. Сверь журнал пуска и алиби Глеба.'),
    ] else
      _panel(
        'Вера · Личное сообщение',
        '«А я ведь правда держала палец на кнопке целую минуту».',
        tint: AppColors.green,
      ),
    OutlinedButton(
      onPressed: () => _go(_View.board),
      child: const Text('К финалу'),
    ),
  ];
}

class _CinemaRow extends StatelessWidget {
  const _CinemaRow();

  @override
  Widget build(BuildContext context) {
    final ink = AppColors.gold;
    return StoryPanel(
      tint: Adventure.mystery.tint,
      child: Column(
        children: [
          Text('ЛЁША   /   РЯД 09   /   19:18', style: kEyebrowStyle),
          const SizedBox(height: 14),
          ExcludeSemantics(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.small),
                    child: const AspectRatio(
                      aspectRatio: 330 / 96,
                      child: CustomPaint(painter: _CinemaPhoto()),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      for (int i = 10; i <= 14; i++)
                        Expanded(
                          child: Text(
                            '$i',
                            textAlign: TextAlign.center,
                            style: AppText.number(
                              15,
                              color: i == 12 ? ink : AppColors.text,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Между креслами 11 и 13 четыре крепления. Кресла 12 нет.',
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

/// The ninth row as seen in the usher's message.
class _CinemaPhoto extends CustomPainter {
  const _CinemaPhoto();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 330, size.height / 96);
    final paint = Paint();
    const bounds = Rect.fromLTWH(0, 0, 330, 96);
    canvas.drawRect(
      bounds,
      paint
        ..shader = const RadialGradient(
          radius: .84,
          colors: [Color(0xff74543e), Color(0xff2c242d), Color(0xff140f20)],
        ).createShader(bounds),
    );
    paint.shader = null;
    for (double y = 4; y < 96; y += 13) {
      canvas.drawLine(
        Offset(0, y),
        Offset(330, y),
        paint..color = const Color(0x550e0913),
      );
    }
    void block(
      double x,
      double y,
      double w,
      double h,
      double radius,
      int color,
    ) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, y, w, h),
          Radius.circular(radius),
        ),
        paint..color = Color(color),
      );
    }

    for (double center = 33; center < 330; center += 66) {
      canvas.save();
      canvas.translate(center, 0);
      if (center == 165) {
        for (final x in [-16.0, 16.0]) {
          for (final y in [36.0, 65.0]) {
            canvas.drawCircle(
              Offset(x, y + 1),
              6,
              paint..color = const Color(0xaa1e1522),
            );
            canvas.drawCircle(
              Offset(x, y),
              5,
              paint..color = const Color(0xffffcd80),
            );
            canvas.drawCircle(
              Offset(x, y),
              3,
              paint..color = const Color(0xff1d1422),
            );
          }
        }
      } else {
        block(-29, 27, 58, 60, 10, 0x990f0915);
        block(-25, 10, 50, 53, 12, 0xffff9681);
        block(-25, 12, 50, 53, 12, 0xff842d44);
        block(-21, 15, 42, 36, 9, 0xffb64451);
        block(-17, 17, 34, 3, 1.5, 0xffd05d59);
        for (final x in [-20.0, 14.0]) {
          block(x, 51, 6, 30, 2, 0xff191322);
          block(x + 1, 53, 2, 25, 1, 0xff61404a);
        }
        block(-24, 46, 48, 22, 7, 0xff5f233c);
        block(-23, 45, 46, 16, 7, 0xffec745f);
        block(-23, 47, 46, 15, 6, 0xffc84246);
        for (final x in [-28.0, 21.0]) {
          block(x, 34, 7, 30, 3, 0xff3f1e2e);
          block(x, 33, 7, 23, 3, 0xffb87549);
          block(x + 1, 33, 5, 3, 1.5, 0xffffcc81);
        }
      }
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CinemaPhoto oldDelegate) => false;
}
