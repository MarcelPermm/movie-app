import 'dart:convert';
import 'package:flutter/material.dart';
import '../theme.dart';
import 'hero_journal.dart';
import 'rpg_receiver.dart';
import 'rpg_station.dart';
import 'stage.dart';
import 'story_store.dart';

const _kind = Adventure.rpg;
const _titles = ['Эхо', 'Отложенный звонок', 'Для меня, когда вырасту'];
const _answers = [
  ['Оставлю линию закрытой', 'Позову район. Адрес не прозвучит'],
  ['Дать взрослому наушники', 'Открыть слушателям только бой часов'],
  ['Пусть ответит сам', 'Предложу записать новую передачу'],
];
const _consequences = [
  [
    '«Тогда слушай. Под окном часы, которые бьют тринадцать раз».',
    'Кондуктор ночного маршрута отвечает «С тринадцатым ударом я проезжаю старое депо».',
  ],
  [
    'Взрослый узнаёт свой голос. И даже помнит, как звали игрушку, которую он оставил в депо.',
    'Часовщица узнаёт бой часов. В шкафу рядом с ними она находит старую кассету.',
  ],
  [
    'Ты опускаешь громкость. Только стрелка приёмника выдаёт, что на том конце кто-то говорит.',
    'Взрослый записывает ответ для слушателей. Старая плёнка остаётся в архиве.',
  ],
];
const _items = [
  [('Циферблат', Icons.watch_later_outlined), ('Ночной маршрут', Icons.directions_bus_outlined)],
  [('Плюшевый кит', Icons.waves_rounded), ('Старая кассета', Icons.album_outlined)],
  [('Личное письмо', Icons.mark_email_read_outlined), ('Новая запись', Icons.mic_none_rounded)],
];

IconData _icon(RadioSource source) => switch (source) {
  RadioSource.task => Icons.task_alt_rounded,
  RadioSource.lesson => Icons.translate_rounded,
  RadioSource.note => Icons.sticky_note_2_outlined,
  RadioSource.list => Icons.checklist_rounded,
};

class RpgScreen extends StatefulWidget {
  const RpgScreen({super.key});
  @override
  State<RpgScreen> createState() => _RpgScreenState();
}

class _RpgScreenState extends State<RpgScreen> {
  final _owner = StoryStore.owner;
  late Map<String, dynamic> _snapshot;
  late RadioStation _real;
  RadioStation? _practice;
  RadioStation get _station => _practice ?? _real;
  bool get _demo => _practice != null;
  bool _writing = false;
  bool _demoPicking = false;
  RadioArchive? _archive;
  RadioSource? _filter;
  int _limit = 6;
  String? _notice;
  bool get _intro => !_demo && _archive == null && _real.count == 0 && _real.connected == null;

  @override
  void initState() {
    super.initState();
    _snapshot = StoryStore.read(_kind);
    _real = RadioStation.load(_snapshot);
    StoryStore.watch.addListener(_refresh);
  }

  @override
  void dispose() {
    StoryStore.watch.removeListener(_refresh);
    super.dispose();
  }

  bool _refresh() {
    if (_owner != StoryStore.owner) {
      if (mounted) setState(() => _archive = null);
      return true;
    }
    if (_writing) return false;
    final doc = StoryStore.read(_kind);
    if (jsonEncode(doc) == jsonEncode(_snapshot)) return false;
    setState(() {
      _snapshot = doc;
      _real = RadioStation.load(doc);
      _archive = null;
      _notice = 'Открыта новая версия эфира из профиля. Проверь журнал перед ответом.';
    });
    return true;
  }

  void _pick() {
    if (_owner != StoryStore.owner || _writing) return;
    if (_demo) {
      setState(() => _demoPicking = true);
      return;
    }
    setState(() {
      _archive = RadioArchive(_owner);
      _filter = null;
      _limit = 6;
      _notice = null;
    });
  }

  Future<void> _play(RadioStation next) async {
    if (_writing || _owner != StoryStore.owner || identical(_station, next)) return;
    if (_demo) {
      setState(() {
        _practice = next;
        _demoPicking = false;
      });
      return;
    }
    if (_refresh()) return;
    final fact = next.connected ?? _real.connected;
    if (fact != null && (next.connected != null || next.count > _real.count)) {
      final archive = RadioArchive(_owner);
      if (!archive.facts.any((f) => f.token == fact.token)) {
        setState(() {
          _archive = archive;
          _filter = null;
          _notice = 'Дело больше не отмечено как завершённое на устройстве. Выбери другой сигнал.';
        });
        return;
      }
    }
    setState(() => _writing = true);
    final doc = next.save();
    final ok = await StoryStore.save(_kind, doc, owner: _owner);
    if (!mounted) return;
    setState(() {
      _writing = false;
      if (ok) {
        _real = next;
        _snapshot = doc;
        _archive = null;
        _notice = null;
      } else {
        _notice = 'Запись не сохранилась. Попробуй снова.';
      }
    });
    _refresh();
  }

  void _rehearse() {
    if (_writing) return;
    setState(() {
      _practice = const RadioStation();
      _demoPicking = true;
      _archive = null;
      _notice = null;
    });
  }

  Future<void> _leavePractice() async {
    final finish =
        _station.finished ||
        await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                scrollable: true,
                title: const Text('Закончить репетицию?'),
                content: const Text('Пробные ответы исчезнут. Основной эфир сохранится.'),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Остаться')),
                  FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Закончить')),
                ],
              ),
            ) ==
            true;
    if (mounted && finish) setState(() => _practice = null);
  }

  void _inspect(RadioFact fact) {
    final value = _archive?.reveal(fact);
    if (value == null) return;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(fact.source.label),
        content: ListenableBuilder(
          listenable: StoryStore.watch,
          builder: (_, _) => Text(_owner == StoryStore.owner ? value : 'Аккаунт сменился'),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Закрыть'))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_owner != StoryStore.owner) {
      return const StoryPage(
        kind: _kind,
        title: 'Аккаунт сменился',
        children: [Text('Открой историю заново.')],
      );
    }
    final s = _station;
    final selecting =
        s.connected == null && !s.finished && !_intro && (_demo ? _demoPicking : _archive != null);
    final headline = _intro
        ? 'Эфир на нулевой частоте'
        : s.finished
        ? s.ending
        : selecting
        ? 'Подключи сигнал'
        : s.connected != null
        ? _titles[s.count]
        : 'Фрагмент восстановлен';
    return StoryPage(
      kind: _kind,
      step: (_demo, _intro, s.count, s.connected?.token, s.aligned, selecting),
      compact: !_intro,
      title: headline,
      eyebrow: _intro
          ? 'Комната за циферблатом'
          : '${_demo ? 'Репетиция' : 'Оператор Ноль'}  ·  ${s.finished ? 'Финал' : _titles[s.count]}',
      actions: [
        if (_demo)
          IconButton(
            tooltip: 'Закончить репетицию',
            onPressed: _leavePractice,
            icon: const Icon(Icons.stop_circle_outlined),
          ),
      ],
      children: [
        RadioReceiver(s),
        if (_writing) const LinearProgressIndicator(),
        if (_notice != null) Semantics(liveRegion: true, child: Text(_notice!)),
        if (_intro) ...[
          const Text('Сквозь помехи взрослый просит координаты. Ребёнок шепчет «Не называйте мой адрес».'),
          const Text('«Я держу сигнал девять лет. У нас три фрагмента. Какой провод подключишь первым?»'),
          StoryChoice(
            label: 'Подключить мои дела',
            detail:
                'Каждое завершённое дело открывает один фрагмент. Задачи, уроки и тетрадь проверяются на устройстве.',
            icon: Icons.cable_rounded,
            tint: _kind.tint,
            onTap: _pick,
          ),
          StoryChoice(
            label: 'Начать репетицию',
            detail: 'Три эфира без доступа к делам, сохранений и наград.',
            icon: Icons.headphones_rounded,
            tint: _kind.tint,
            onTap: _rehearse,
          ),
          const Text(
            'В профиль попадут только номера выбранных дел и сюжетные решения. Зачёт предварительный до синхронизации.',
          ),
        ] else if (selecting)
          ..._sources()
        else if (s.connected != null)
          ..._fragment()
        else
          ..._result(),
        if (s.count > 0) _journal(s),
        if (!_intro && !_demo && !s.finished)
          Text(
            'Зачёт предварительный до синхронизации. Для одного эпизода лучше использовать одно устройство.',
            style: TextStyle(color: AppColors.textDim, fontSize: 13),
          ),
      ],
    );
  }

  List<Widget> _sources() {
    final s = _station;
    if (_demo) {
      return [
        const Text('Выбери, кто поможет разобрать запись. Это репетиция, твои дела останутся в стороне.'),
        for (final source in [RadioSource.task, RadioSource.lesson, RadioSource.list])
          StoryChoice(
            label: source.person,
            detail: source.clue,
            tint: _kind.tint,
            icon: _icon(source),
            onTap: () => _play(s.connect(RadioFact(source, 'demo${s.count}'))),
          ),
      ];
    }
    final archive = _archive!;
    final available = archive.facts.where(s.available).toList();
    final displayed = available.where((f) => _filter == null || f.source == _filter).toList();
    return [
      if (available.isEmpty)
        const Text(
          'Пока нет свободных сигналов. Закончи урок или дело, открой выполненные задачи или тетрадь и обнови список.',
        )
      else ...[
        Text('Для эфира ${s.count + 1} выбери одно дело. Учитываем одну заметку за эпизод.'),
        Wrap(
          spacing: 6,
          children: [
            for (final type in RadioSource.values)
              if (available.any((f) => f.source == type))
                ChoiceChip(
                  label: Text(type.label),
                  selected: _filter == type,
                  onSelected: (selected) => setState(() {
                    _filter = selected ? type : null;
                    _limit = 6;
                  }),
                ),
          ],
        ),
        for (final fact in displayed.take(_limit))
          Row(
            children: [
              Expanded(
                child: StoryChoice(
                  label:
                      '${fact.source.label} №${archive.facts.indexOf(fact) + 1}${fact.caption.isEmpty ? '' : ' · ${fact.caption}'}',
                  detail: fact.source.person,
                  icon: _icon(fact.source),
                  tint: _kind.tint,
                  onTap: () => _play(s.connect(fact)),
                ),
              ),
              IconButton(
                tooltip: 'Показать на устройстве',
                onPressed: () => _inspect(fact),
                icon: const Icon(Icons.visibility_outlined),
              ),
            ],
          ),
        if (displayed.length > _limit)
          OutlinedButton(onPressed: () => setState(() => _limit += 8), child: const Text('Показать ещё')),
      ],
      if (archive.pending) const Text('Новые записи без постоянного номера ждут синхронизации.'),
      const Text(
        'Показаны завершённые уроки, закрытые списки, непустые заметки и выполненные задачи за 30 дней из памяти устройства.',
      ),
      OutlinedButton.icon(
        onPressed: _pick,
        icon: const Icon(Icons.refresh_rounded),
        label: const Text('Обновить список'),
      ),
      TextButton(onPressed: _rehearse, child: const Text('Начать репетицию')),
    ];
  }

  List<Widget> _fragment() {
    final s = _station;
    final source = s.connected!.source;
    final same = s.turns.where((t) => t.fact.source.person == source.person).length;
    final trusts = s.count > 0 && s.turns.last.path == RadioPath.trust;
    return [
      StoryPanel(
        tint: _kind.tint,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${source.person} · ${source.clue}', style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Text('«${source.line(same, english: s.connected!.id.startsWith('en/'))}»'),
          ],
        ),
      ),
      if (s.count == 0)
        const Text('Ребёнок шепчет «Если я скажу, где меня искать, все услышат?»')
      else if (s.count == 1) ...[
        Text(
          trusts
              ? 'Последний удар часов не прозвучал.'
              : 'Кондуктор умолкает. Этого маршрута нет уже девять лет.',
        ),
        if (s.needsAlignment) ...[
          const Text('Оператор Ноль просит сравнить даты на коробке и в журнале.'),
          TapePuzzle(onAligned: (a, b) => _play(s.align(a, b))),
        ] else
          const Text(
            'Слово «сейчас» совпало с тиканьем. Голос ребёнка записан девять лет назад. Взрослый говорит сегодня.',
          ),
      ] else ...[
        Text(
          trusts
              ? '«Плюшевый кит. Я его так и не забрал».'
              : '«Шкаф до сих пор на месте? Мы прятали там письма себе».',
        ),
        const Text('Лия разбирает последние слова. «Ребёнок спрашивает, кем он стал. Ответишь за него?»'),
      ],
      if (!s.needsAlignment)
        for (final path in RadioPath.values)
          StoryChoice(
            label: _answers[s.count][path.index],
            detail: '${path.label} +1',
            icon: path == RadioPath.trust ? Icons.headphones_rounded : Icons.cell_tower_rounded,
            tint: _kind.tint,
            onTap: _writing ? null : () => _play(s.answer(path)),
          ),
      if (!_demo)
        TextButton(
          onPressed: _writing
              ? null
              : () async {
                  await _play(s.disconnect());
                  if (mounted && _real.connected == null) _pick();
                },
          child: const Text('Выбрать другое дело'),
        ),
    ];
  }

  List<Widget> _result() {
    final s = _station;
    final turn = s.turns.last;
    final (item, icon) = _items[s.count - 1][turn.path.index];
    return [
      Text(_consequences[s.count - 1][turn.path.index]),
      if (!_demo)
        StoryPanel(
          tint: _kind.tint,
          child: Row(
            children: [
              Icon(icon, size: 32, color: AppTheme.spec.isDark ? _kind.tint : _kind.accent),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${turn.fact.source.label} · ${turn.path.label} +1',
                      style: TextStyle(color: AppColors.textDim, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 5),
                    Text(item, style: AppText.display(21, height: 1.2)),
                  ],
                ),
              ),
            ],
          ),
        ),
      if (s.count == 2) const Text('На задней стенке приёмника проступают слова «Для меня, когда вырасту».'),
      if (s.finished) ...[
        Text(
          s.trust == 3
              ? 'Наушники замолкают. Взрослый отвечает себе из прошлого «Я стал тем, кому можно доверить кассету».'
              : s.range == 3
              ? 'Город делит один передатчик. Слушатели сами записывают истории и присылают их во двор.'
              : turn.path == RadioPath.trust
              ? 'Сначала он читает письмо себе в наушниках. Потом для всего двора звучит новая запись.'
              : 'Сначала весь двор слышит новую запись. Потом взрослый открывает конверт с личным ответом.',
        ),
        if (_demo)
          const Text('Репетиция завершена. Ответы и предметы не сохранятся.')
        else
          StoryPanel(
            tint: _kind.tint,
            child: Column(
              children: [
                Icon(
                  s.trust == 3
                      ? Icons.headphones_rounded
                      : s.range == 3
                      ? Icons.radio_rounded
                      : Icons.tune_rounded,
                  size: 44,
                  color: AppTheme.spec.isDark ? _kind.tint : _kind.accent,
                ),
                const SizedBox(height: 8),
                Text(
                  'Награда за три дела',
                  style: TextStyle(color: AppColors.textDim, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                Text(s.prize, style: AppText.display(23, height: 1.2), textAlign: TextAlign.center),
              ],
            ),
          ),
        if (!_demo) HeroJournal(station: s),
        FilledButton(onPressed: _rehearse, child: const Text('Повторить без наград')),
        if (_demo) OutlinedButton(onPressed: _leavePractice, child: const Text('К основному эфиру')),
      ] else ...[
        FilledButton(onPressed: _pick, child: Text('Подключить эфир ${s.count + 1}')),
        if (_demo) const Text('Репетиция · без наград'),
      ],
    ];
  }

  Widget _journal(RadioStation s) => StoryPanel(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
    child: Material(
      type: MaterialType.transparency,
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: Text(_demo ? 'Расшифровка' : 'Журнал эфиров'),
        children: [
          for (final (i, t) in s.turns.indexed)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('${i + 1}. ${t.fact.source.person} · ${_titles[i]}'),
              subtitle: Text(
                '${_answers[i][t.path.index]}\n${_consequences[i][t.path.index]}'
                '${_demo ? '' : '\n${_items[i][t.path.index].$1} · ${t.path.label} +1'}',
              ),
            ),
        ],
      ),
    ),
  );
}
