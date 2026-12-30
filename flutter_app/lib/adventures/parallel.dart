import 'package:flutter/material.dart';
import '../theme.dart';
import 'parallel_month.dart';
import 'parallel_photo.dart';
import 'stage.dart';
import 'story_store.dart';

const _kind = Adventure.parallel;
const _days = [1, 10, 16, 27, 30];
const _titles = [
  'Второй стул',
  'Заказ или поиски?',
  'Конверт из мастерской',
  'Чьё место в кадре?',
  'Общий снимок · 23:40',
];
const _gap = SizedBox(height: 10);

String _amount(int n, {bool signed = false}) {
  final s = n.abs().toString();
  final prefix = n < 0
      ? '−'
      : n > 0 && signed
      ? '+'
      : '';
  return prefix + s.replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]} ');
}

String _shortage(int n) => 'В игре не хватает ${_amount(n)} мон.';

class ParallelScreen extends StatefulWidget {
  const ParallelScreen({super.key});
  @override
  State<ParallelScreen> createState() => _ParallelScreenState();
}

class _ParallelScreenState extends State<ParallelScreen> {
  final _owner = StoryStore.owner;
  StoryMonth _month = StoryMonth.load(StoryStore.read(_kind));
  Life get _life => _month.life;
  int get _day => _life.day;
  MonthBudget? _custom;
  MonthBudget get _budget => _custom ?? const MonthBudget();
  int get _balance => _life.balance(_budget, _month.twist);
  Errand? _preview;
  bool _writing = false, _unsaved = false;

  Future<void> _play(StoryMonth month) async {
    if (_writing || StoryStore.owner != _owner) return;
    setState(() {
      _month = month;
      _preview = null;
      _writing = _custom == null && _owner != null;
    });
    if (!_writing) return;
    final ok = await StoryStore.save(_kind, month.save(), owner: _owner);
    if (mounted) {
      setState(() {
        _writing = false;
        _unsaved = !ok;
      });
    }
  }

  Future<void> _reset() async {
    final personal = _custom != null;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(personal ? 'Вернуть пример?' : 'Начать другой месяц?'),
        content: Text(
          personal
              ? 'Твои числа и решения с ними исчезнут. Вернётся месяц с игровыми суммами.'
              : 'Обе версии месяца заменятся новой историей с другим событием.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(personal ? 'Вернуть пример' : 'Начать заново'),
          ),
        ],
      ),
    );
    if (!mounted || confirm != true || _owner != StoryStore.owner) return;
    if (personal) {
      setState(() {
        _custom = null;
        _preview = null;
        _month = _sample!;
        _sample = null;
      });
    } else {
      _play(StoryMonth.fresh(excluding: _month.twist));
    }
  }

  StoryMonth? _sample;
  Future<void> _calculator() async {
    final value = await showDialog<MonthBudget>(
      context: context,
      builder: (_) => _Calculator(initial: _budget),
    );
    if (mounted && value != null && _owner == StoryStore.owner) {
      setState(() {
        _sample ??= _month;
        _custom = value;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (StoryStore.owner != _owner) {
      return const StoryPage(
        kind: _kind,
        title: 'Аккаунт сменился',
        children: [Text('Открой историю заново.')],
      );
    }
    final day = _day, comparing = _month.original != null;
    return StoryPage(
      kind: _kind,
      step: (day, comparing, _custom != null),
      compact: day != 1 || comparing,
      title: _titles[_days.indexOf(day)],
      eyebrow: '${comparing ? 'А если бы…' : 'День $day из 30'}  ·  ${_life.town?.label ?? 'Два конверта'}',
      actions: [
        if (day != 1 || comparing || _custom != null)
          IconButton(
            tooltip: _custom != null ? 'Вернуть пример' : 'Новый месяц',
            onPressed: _writing ? null : _reset,
            icon: const Icon(Icons.restart_alt_rounded),
          ),
      ],
      children: [
        _Timeline(_month),
        if (_custom != null) Text('Твои числа · до закрытия игры', style: kEyebrowStyle),
        if (_unsaved)
          OutlinedButton(
            onPressed: () => _play(_month),
            child: const Text('Не удалось сохранить. Повторить'),
          ),
        if (day != 1 && day != 30)
          _Ledger(rows: _life.ledger(_budget, _month.twist), title: _life.town!.promise),
        if (day == 1) ..._firstDay(),
        if (day == 10) ..._tenth(),
        if (day == 16) ..._twist(),
        if (day == 27) ..._print(),
        if (day == 30) ..._ending(),
        if (_custom != null && day != 30) TextButton(onPressed: _reset, child: const Text('Вернуть пример')),
      ],
    );
  }

  List<Widget> _firstDay() {
    final previous = _month.replay?.town;
    return [
      if (previous == null)
        const StoryPanel(
          child: Text(
            'На фото пустой стул. Лера пишет «Помнишь, на него садился тот, кто опоздал? Открываем выставку в двух городах. Тридцатого в 23:40 общий снимок. Оставлять тебе место?»',
          ),
        )
      else
        Text('Изменим только город. Событие и решения останутся прежними, если хватит монет.'),
      Text(
        'После обязательных расходов',
        style: TextStyle(color: AppColors.textDim, fontWeight: FontWeight.w600),
      ),
      for (final town in Town.values)
        if (town != previous)
          StoryChoice(
            label: town == Town.home ? 'Остаться дома' : 'Переехать в Валенсию',
            detail: '${_amount(_budget.start(town))} мон. · ${town.promise}',
            tint: _kind.tint,
            icon: town == Town.home ? Icons.key_rounded : Icons.flight_takeoff_rounded,
            onTap: () => _play(_month.chooseTown(town, _budget)),
          ),
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          TextButton(
            onPressed: () => showDialog<void>(
              context: context,
              builder: (ctx) => Dialog(
                insetPadding: const EdgeInsets.all(12),
                child: SizedBox(
                  width: 420,
                  child: SingleChildScrollView(
                    child: Column(
                      children: [
                        _Comparison(title: 'Бюджет на 30 дней', budget: _budget),
                        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Готово')),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            child: const Text('Из чего складывается'),
          ),
          if (previous == null)
            TextButton.icon(
              onPressed: _calculator,
              icon: const Icon(Icons.tune_rounded),
              label: const Text('Мои числа'),
            ),
        ],
      ),
    ];
  }

  List<Widget> _tenth() {
    final previous = _month.replay?.errand;
    final replacement = previous == Errand.film && _balance < 120;
    return [
      Text(
        replacement
            ? 'В прошлый раз ты выбрал плёнку. На неё уже не хватает монет. Чем займёшь вечер?'
            : _life.town == Town.home
            ? 'На ключе остался след краски. Такой же зелёной краской покрыта дверь мастерской во дворе.'
            : 'Лусия показывает тот же стул в семейном альбоме. «¿Vienes a la foto? Придёшь на общий снимок?»',
      ),
      for (final e in Errand.values)
        if (e != previous || replacement) ...[
          StoryChoice(
            label: e.label,
            icon: [
              Icons.camera_alt_outlined,
              Icons.local_movies_outlined,
              Icons.directions_walk_rounded,
            ][e.index],
            tint: _kind.tint,
            detail: e.delta < 0 && _balance + e.delta < 0
                ? _shortage(-(_balance + e.delta))
                : '${_amount(e.delta, signed: true)} мон.  ·  ${e == Errand.shoot ? 'Опоздаешь' : 'Успеешь к снимку'}',
            onTap: e.delta < 0 && _balance + e.delta < 0 ? null : () => setState(() => _preview = e),
            selected: e == _preview,
          ),
          if (e == _preview)
            StoryPanel(
              tint: _kind.tint,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(e.preview),
                  _gap,
                  Text(
                    '${_amount(_balance)} → ${_amount(_balance + e.delta)} мон.',
                    style: AppText.number(20),
                  ),
                  _gap,
                  FilledButton(
                    onPressed: () => _play(_month.chooseErrand(e, _budget)),
                    child: const Text('Подтвердить выбор'),
                  ),
                ],
              ),
            ),
        ],
    ];
  }

  String get _reveal {
    final plot = _life.town == Town.home
        ? 'Мастер узнаёт свою работу. «Стул никто не терял! Фото было парным. По половине на семью».'
        : 'Лусия находит второй отпечаток. «Видишь? Две семьи, два города. Каждой отправили половину снимка».';
    return '${_life.late ? 'Во время съёмки приходит голосовое сообщение. ' : ''}$plot';
  }

  List<Widget> _twist() => [
    Text(_reveal),
    StoryPanel(
      tint: _kind.tint,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('16-е число  ·  ${_amount(_month.twist.delta, signed: true)} мон.', style: kEyebrowStyle),
          _gap,
          Text(_month.twist.label, style: AppText.display(22, height: 1.15)),
          _gap,
          Text('«${_month.twist.note}»'),
          _gap,
          Text('После события останется ${_amount(_balance + _month.twist.delta)} мон.'),
        ],
      ),
    ),
    FilledButton(onPressed: () => _play(_month.open()), child: const Text('К открытию выставки')),
  ];

  List<Widget> _print() {
    final previous = _month.replay?.card;
    final cost = Postcard.portrait.cost;
    final replacement = previous == Postcard.portrait && _balance < cost;
    return [
      if (replacement)
        const Text('Повторить печать с прежнего снимка не получится. Выбери надпись для рисунка.'),
      if (previous != Postcard.portrait || replacement)
        StoryChoice(
          label: 'Напечатать двойной портрет',
          icon: Icons.panorama_outlined,
          tint: _kind.tint,
          detail: _balance < cost
              ? _shortage(cost - _balance)
              : '−160 мон. · Останется ${_amount(_balance - cost)}\n${_life.late
                    ? 'В кадре останется пустой стул.'
                    : _life.errand == Errand.walk
                    ? 'Только стул и твои руки. Без лица свидетеля.'
                    : 'Вторая половина снимка с тобой.'}',
          onTap: _balance < cost ? null : () => _play(_month.send(Postcard.portrait, _budget)),
        ),
      Text('Рисунок от руки · бесплатно', style: AppText.display(19, height: 1.2)),
      for (final c in [Postcard.invite, Postcard.exchange])
        if (c != previous)
          StoryChoice(
            label: c.label,
            icon: c == Postcard.invite ? Icons.mail_outline : Icons.markunread_mailbox_outlined,
            tint: _kind.tint,
            detail: c == Postcard.invite
                ? 'Оставить приглашение на следующий вечер.'
                : 'Начать обмен открытками между городами.',
            onTap: () => _play(_month.send(c, _budget)),
          ),
    ];
  }

  List<Widget> _ending() {
    final original = _month.original;
    final city = _life.town!;
    final delta = _balance - (original?.balance(_budget, _month.twist) ?? _balance);
    final quote = switch ((city, _life.late)) {
      (Town.home, false) => 'Мастер пододвигает второй стул. «Ты так же щуришься, как на старой плёнке».',
      (Town.home, true) => 'Лера кладёт на стул афишу. «Место держали. Снимок заберёшь утром».',
      (Town.valencia, false) => 'Лусия поднимает два отпечатка. «Mira. Теперь мы на одном снимке».',
      (Town.valencia, true) => 'На спинке стула лента заказчика и записка от Лусии. «Mañana. Завтра».',
    };
    return [
      ParallelPhoto(month: _month),
      Text('${_month.twist == PlotTwist.keys ? 'Из дальней комнаты слышны голоса. ' : ''}$quote'),
      if (_life.card == Postcard.invite) const Text('Лера зовёт всех завтра. Второй стул уже стоит у окна.'),
      if (_life.card == Postcard.exchange)
        const Text('В обоих городах подписывают первые ответные открытки.'),
      if (original != null)
        _Comparison(title: 'Разница  ${_amount(delta, signed: true)} мон.', budget: _budget, month: _month),
      if (original != null)
        _Ledger(
          title: 'Первая жизнь · ${original.town!.label}',
          rows: original.ledger(_budget, _month.twist),
        ),
      _Ledger(
        title: original == null ? 'Итог месяца · ${city.label}' : 'Вторая жизнь · ${city.label}',
        rows: _life.ledger(_budget, _month.twist),
      ),
      if (original == null)
        Text(
          '${_life.late ? '23:50 · Стул пуст' : '23:40 · Ты в кадре'}\n'
          '${city == Town.home ? 'Лере' : 'Лусии'} · ${_life.errand!.keepsake} · ${_month.twist.mark}',
        ),
      Text('А если бы…', style: AppText.display(23)),
      Text('Измени одно решение. Первый снимок останется у тебя.'),
      FilledButton(
        onPressed: () => _play(_month.rewind(1).chooseTown(city.other, _budget)),
        child: Text(city == Town.home ? 'Уехать в Валенсию' : 'Остаться дома'),
      ),
      if (original != null) ...[
        OutlinedButton(onPressed: () => _play(_month.rewind(10)), child: const Text('Сменить занятие 10-го')),
        OutlinedButton(
          onPressed: () => _play(_month.rewind(27)),
          child: const Text('Изменить открытку 27-го'),
        ),
      ],
      TextButton(onPressed: _reset, child: Text(_custom == null ? 'Ещё один месяц' : 'Вернуть пример')),
    ];
  }
}

class _Timeline extends StatelessWidget {
  const _Timeline(this.month);
  final StoryMonth month;
  @override
  Widget build(BuildContext context) {
    final first = month.original, now = month.life;
    final changed = {
      if (first != null && first.town != now.town && now.town != null) 1,
      if (first != null && first.errand != now.errand && now.errand != null) 10,
      if (first != null && first.card != now.card && now.card != null) 27,
    };
    return Semantics(
      label: 'День ${now.day} из 30${changed.isEmpty ? '' : '. Изменены дни ${changed.join(', ')}'}',
      excludeSemantics: true,
      child: Row(
        children: [
          for (final d in _days) ...[
            if (d != 1) Expanded(child: Divider(color: d <= now.day ? AppColors.gold : AppColors.border)),
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadius.small),
                color: d == now.day ? AppColors.gold : AppColors.surface,
                border: Border.all(
                  color: changed.contains(d) ? AppColors.blue : AppColors.border,
                  width: changed.contains(d) ? 2 : 1,
                ),
              ),
              child: SizedBox(
                width: 38,
                height: 36,
                child: Center(
                  child: Text(
                    d.toString().padLeft(2, '0'),
                    style: AppText.number(
                      15,
                      color: d == now.day
                          ? AppColors.onGold
                          : d < now.day
                          ? AppColors.text
                          : AppColors.textDim,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Ledger extends StatelessWidget {
  const _Ledger({required this.title, required this.rows});
  final String title;
  final List<(String, int)> rows;
  @override
  Widget build(BuildContext context) {
    final value = rows.fold<int>(0, (sum, r) => sum + r.$2);
    return StoryPanel(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: Material(
              type: MaterialType.transparency,
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text('${_amount(value)} мон.', style: AppText.number(22)),
                subtitle: Text(title),
                children: [
                  for (final r in rows)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Expanded(child: Text(r.$1)),
                          const SizedBox(width: 6),
                          Text(_amount(r.$2, signed: true)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (value < 0)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(_shortage(-value), style: TextStyle(color: AppColors.red)),
            ),
        ],
      ),
    );
  }
}

class _Comparison extends StatelessWidget {
  const _Comparison({required this.title, required this.budget, this.month});
  final String title;
  final MonthBudget budget;
  final StoryMonth? month;
  @override
  Widget build(BuildContext context) {
    final m = month;

    final left = m?.original, right = m?.life;
    final home = budget.ledger(Town.home), away = budget.ledger(Town.valencia);
    String time(Life l) => l.late ? '23:50' : '23:40';
    String who(Life l) => l.town == Town.home ? 'Лере' : 'Лусии';
    final rows = <(String, String, String)>[
      if (m == null) ...[
        ('Монеты', 'Дома', 'Валенсия'),
        for (int i = 0; i < home.length; i++)
          (home[i].$1, _amount(home[i].$2, signed: i > 0), _amount(away[i].$2, signed: i > 0)),
        ('Остаток', _amount(budget.start(Town.home)), _amount(budget.start(Town.valencia))),
      ] else ...[
        ('Жизнь', 'Первая', 'Вторая'),
        ('Город', left!.town!.label, right!.town!.label),
        ('Приход', time(left), time(right)),
        ('Для кого', who(left), who(right)),
        ('На память', left.errand!.keepsake, right.errand!.keepsake),
        ('Открытка', left.card!.label, right.card!.label),
        ('Остаток', _amount(left.balance(budget, m.twist)), _amount(right.balance(budget, m.twist))),
      ],
    ];
    return StoryPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: AppText.display(20, height: 1.2)),
          _gap,
          for (final row in rows) _CompareLine(row),
          if (m == null)
            Text(
              'Все суммы в игровых монетах. В обоих городах ты начинаешь с одинаковым запасом.',
              style: TextStyle(color: AppColors.textDim, fontSize: 13),
            ),
        ],
      ),
    );
  }
}

class _CompareLine extends StatelessWidget {
  const _CompareLine(this.row);
  final (String, String, String) row;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (ctx, box) {
      final bold = ['Остаток', 'Монеты', 'Жизнь'].contains(row.$1);
      final stack = box.maxWidth < 300 * MediaQuery.textScalerOf(ctx).scale(1);
      return Container(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: AppColors.border)),
        ),
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: DefaultTextStyle.merge(
          style: TextStyle(fontSize: 13, height: 1.3, fontWeight: bold ? FontWeight.w800 : FontWeight.w500),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (stack)
                Text(
                  row.$1,
                  style: TextStyle(color: AppColors.text, fontWeight: FontWeight.w600),
                ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!stack) Expanded(child: Text(row.$1)),
                  Expanded(child: Text(row.$2, textAlign: stack ? TextAlign.left : TextAlign.right)),
                  const SizedBox(width: 10),
                  Expanded(child: Text(row.$3, textAlign: TextAlign.right)),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _Calculator extends StatefulWidget {
  const _Calculator({required this.initial});
  final MonthBudget initial;
  @override
  State<_Calculator> createState() => _CalculatorState();
}

class _CalculatorState extends State<_Calculator> {
  final _form = GlobalKey<FormState>();
  late final _values = [
    _amount(widget.initial.reserve),
    for (final city in Town.values)
      for (final row in widget.initial.ledger(city).skip(1)) _amount(row.$2.abs()),
  ];

  Widget _field(int i, String name) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      initialValue: _values[i],
      keyboardType: TextInputType.number,
      textInputAction: i == 8 ? TextInputAction.done : TextInputAction.next,
      decoration: InputDecoration(labelText: name, errorMaxLines: 3),
      enableSuggestions: false,
      autocorrect: false,
      enableIMEPersonalizedLearning: false,
      onChanged: (s) => _values[i] = s,
      validator: (s) => MonthBudget.parse(s ?? '') == null ? 'Целое число от 0 до 99 999 999' : null,
    ),
  );

  void _apply() {
    if (!_form.currentState!.validate()) return;
    int n(int i) => MonthBudget.parse(_values[i])!;
    CityCosts costs(int i) => (income: n(i), rent: n(i + 1), daily: n(i + 2), move: n(i + 3));
    Navigator.pop(context, MonthBudget(reserve: n(0), home: costs(1), valencia: costs(5)));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    insetPadding: const EdgeInsets.all(12),
    scrollable: true,
    title: const Text('Мои числа'),
    content: SizedBox(
      width: 420,
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Числа и этот вариант истории исчезнут при закрытии игры. Доступа к твоему бюджету нет.',
            ),
            _gap,
            _field(0, 'Стартовый запас'),
            for (final city in Town.values) ...[
              Text(city.label, style: AppText.display(18)),
              _gap,
              for (final (index, row) in widget.initial.ledger(city).skip(1).indexed)
                _field(city.index * 4 + index + 1, row.$1),
            ],
          ],
        ),
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Отмена')),
      FilledButton(onPressed: _apply, child: const Text('Применить')),
    ],
  );
}
