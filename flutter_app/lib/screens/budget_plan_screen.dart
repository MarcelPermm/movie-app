import 'package:flutter/material.dart';

import '../data/budget_analysis.dart';
import '../data/budget_history.dart';
import '../data/budget_limits.dart';
import '../data/budget_plan.dart';
import '../data/budget_repository.dart';
import '../theme.dart';
import '../widgets/common.dart' show formatMoney, monthNames;
import '../widgets/planner.dart';
import 'budget_chat_screen.dart';

String planTitle(DateTime m) => 'План на ${monthNames[m.month - 1].toLowerCase()} ${m.year}';

class BudgetPlanScreen extends StatefulWidget {
  final BudgetRepository repository;
  final List<SpendMonth>? history;
  final int? income, savings;
  const BudgetPlanScreen({super.key, required this.repository, this.history, this.income, this.savings});
  @override
  State<BudgetPlanScreen> createState() => _BudgetPlanScreenState();
}

class _BudgetPlanScreenState extends State<BudgetPlanScreen> {
  late final repo = widget.repository;
  late final user = repo.session.userId;
  late final now = DateTime.now();
  late final target = nextBudgetMonth(now);
  late final income = TextEditingController(text: widget.income?.toString() ?? '');
  late final savings = TextEditingController(text: widget.savings?.toString() ?? '');
  final selected = <int>{};
  final scroll = ScrollController();
  BudgetPlan? plan;
  PlanDraft? draft;
  bool busy = true, saving = false, showAll = false, editing = true, tried = false;
  String? error;
  int generation = 0;

  @override
  void initState() {
    super.initState();
    repo.session.addListener(_session);
    _load();
  }

  void _session() {
    if (mounted && user != repo.session.userId) {
      final route = ModalRoute.of(context);
      if (route != null && route.isActive) {
        Navigator.of(context).popUntil((r) => r == route || r.isFirst);
        if (route.isCurrent) Navigator.of(context).maybePop();
      }
    }
  }

  @override
  void dispose() {
    repo.session.removeListener(_session);
    scroll.dispose();
    income.dispose();
    savings.dispose();
    super.dispose();
  }

  Future<void> _load({bool cached = false}) async {
    final id = ++generation;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final src = BudgetHistory(repo, through: DateTime(now.year, now.month), today: now);
      final periods = widget.history ?? (cached ? src.cached() : null);
      final (months, travel) = await (
        periods == null ? src.refresh() : Future.value(periods),
        upcomingTrips(repo, target, cachedOnly: cached),
      ).wait;
      if (!mounted || id != generation || repo.session.userId != user) return;
      if (months.isEmpty) throw StateError('Period changed');
      setState(() {
        plan = BudgetPlan.create(
          catalog: repo.categories,
          history: months,
          month: target,
          trips: travel.rubles,
          travelOffline: travel.offline,
          limits: MonthlyLimits.read(user, target),
        );
        busy = false;
      });
    } on Object {
      if (mounted && id == generation) {
        setState(() {
          error = 'Не удалось собрать историю. Попробуйте ещё раз.';
          busy = false;
        });
      }
    }
  }

  int? _amount(TextEditingController c) {
    final value = c.text.replaceAll(RegExp(r'\s+'), '');
    if (value.isEmpty) return 0;
    if (!RegExp(r'^\d{1,9}$').hasMatch(value)) return null;
    return int.tryParse(value);
  }

  void _start() {
    final net = _amount(income);
    final goal = _amount(savings);
    setState(() => tried = true);
    if (plan == null || net == null || net <= 0 || goal == null || goal > net) return;
    FocusScope.of(context).unfocus();
    setState(() {
      draft = plan!.propose(
        income: net,
        savings: goal,
        edited: draft?.edited ?? {},
        factors: draft?.factors ?? {},
      );
      selected.clear();
      editing = false;
    });
    if (scroll.hasClients) scroll.jumpTo(0);
  }

  void _change(PlanDraft d) {
    if (!mounted) return;
    setState(() {
      selected.removeWhere((id) => draft!.caps[id] != d.caps[id]);
      draft = d;
    });
  }

  Future<void> _chat() async {
    final d = await Navigator.of(
      context,
    ).push<PlanDraft>(MaterialPageRoute(builder: (_) => BudgetChatScreen.planning(plan: draft!)));
    if (mounted && d != null) _change(d);
  }

  Future<void> _edit(PlanCategory row) async {
    final d = draft!;
    final amount = await showDialog<int>(
      context: context,
      builder: (_) =>
          _EditCap(name: row.name, amount: d.caps[row.id]!, hasEdit: d.edited.containsKey(row.id)),
    );
    if (!mounted || amount == null) return;
    final edits = {...d.edited};
    if (amount < 0) {
      edits.remove(row.id);
    } else {
      edits[row.id] = amount;
    }
    _change(d.plan.propose(income: d.income, savings: d.savings, edited: edits, factors: d.factors));
  }

  Future<void> _save() async {
    final d = draft!;
    final uid = user;
    final total = d.committed(selected);
    if (saving ||
        uid == null ||
        uid != repo.session.userId ||
        selected.isEmpty ||
        total + d.savings > d.income) {
      return;
    }
    final changes = d.changes(selected);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(planTitle(target)),
        scrollable: true,
        content: SizedBox(
          width: 440,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Применить отмеченные лимиты к этому месяцу на всех устройствах аккаунта?'),
              const SizedBox(height: 12),
              for (final c in d.plan.categories.where((c) => selected.contains(c.id)))
                _pair(c.name, formatMoney(d.caps[c.id]!)),
              const Divider(),
              _pair('Лимиты и поездки', formatMoney(total)),
              _pair('Накопления', formatMoney(d.savings)),
              _pair('Не распределено', formatMoney(d.income - d.savings - total)),
              const SizedBox(height: 10),
              _note(
                'Остальные категории сохранят свои лимиты. Доход, цель и переписка в план не записываются.',
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Назад')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Подтвердить лимиты')),
        ],
      ),
    );
    if (ok != true || !mounted || uid != repo.session.userId) return;
    setState(() => saving = true);
    try {
      if (target != nextBudgetMonth(DateTime.now())) throw StateError('Date changed');
      await repo.confirmLimits(user: uid, target: target, changes: changes);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${planTitle(target)} сохранён')));
      Navigator.pop(context);
    } on Object {
      if (mounted) {
        setState(() => saving = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Не удалось сохранить. Откройте план заново.')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = plan;
    return PopScope(
      canPop: !saving,
      child: Scaffold(
        backgroundColor: AppColors.bg,
        appBar: AppBar(title: Text(planTitle(target), style: AppText.display(20, height: 1.2))),
        body: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: editing ? 650 : 1130),
              child: LayoutBuilder(
                builder: (context, box) {
                  final wide = box.maxWidth >= 875;
                  final padding = EdgeInsets.fromLTRB(wide ? 24 : 14, 12, wide ? 24 : 14, 30);
                  if (editing || p == null) {
                    return ListView(controller: scroll, padding: padding, children: [_inputs()]);
                  }
                  final d = draft!;
                  final overview = _overview(d);
                  final rows = _rows(d);
                  if (wide) {
                    return Padding(
                      padding: padding,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 9, child: SingleChildScrollView(child: overview)),
                          const SizedBox(width: 18),
                          Expanded(
                            flex: 13,
                            child: SingleChildScrollView(controller: scroll, child: rows),
                          ),
                        ],
                      ),
                    );
                  }
                  return SingleChildScrollView(
                    controller: scroll,
                    padding: padding,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [overview, const SizedBox(height: 14), rows],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
        bottomNavigationBar: editing || p == null ? null : _footer(draft!),
      ),
    );
  }

  Widget _note(String text, {Color? color}) =>
      Text(text, style: TextStyle(color: color ?? AppColors.textDim, height: 1.4, fontSize: 13));
  Widget _pair(String label, String value, {Color? color}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      spacing: 10,
      children: [
        Text(label),
        Text(
          value,
          style: TextStyle(color: color ?? AppColors.text, fontWeight: FontWeight.w600),
        ),
      ],
    ),
  );
  Widget _amountField(TextEditingController c, String label, String? error) => TextField(
    controller: c,
    keyboardType: TextInputType.number,
    maxLength: 12,
    onChanged: (_) => setState(() {}),
    decoration: InputDecoration(labelText: label, suffixText: '₽', errorText: error, counterText: ''),
  );

  Widget _inputs() {
    final net = _amount(income), goal = _amount(savings), p = plan;
    final validIncome = net != null && net > 0;
    final validGoal = goal != null && goal <= (net ?? 0);
    final available = (net ?? 0) - (goal ?? 0) - (p?.trips ?? 0);
    return PlannerPanel(
      accent: AppColors.gold,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Сколько распределим?', style: AppText.display(26, height: 1.2)),
          const SizedBox(height: 10),
          _note(
            'Укажите все ожидаемые поступления после налогов в целых рублях. Можно заранее выделить сумму на накопления.',
          ),
          const SizedBox(height: 22),
          _amountField(
            income,
            'Доход на руки',
            tried && !validIncome ? 'Введите доход в целых рублях' : null,
          ),
          const SizedBox(height: 16),
          _amountField(
            savings,
            'Хочу отложить',
            tried && !validGoal ? 'Укажите сумму в пределах дохода' : null,
          ),
          const SizedBox(height: 18),
          if (busy) ...[
            const LinearProgressIndicator(minHeight: 3),
            const SizedBox(height: 10),
            _note('Сверяем расходы за три месяца и планы поездок…'),
            TextButton(
              onPressed: () => _load(cached: true),
              child: const Text('Использовать сохранённые данные'),
            ),
          ],
          if (error != null) ...[
            _note(error!, color: AppColors.red),
            TextButton(onPressed: () => _load(), child: const Text('Повторить')),
          ],
          if (p != null && !busy) ...[
            _pair('Запланированные поездки', formatMoney(p.trips)),
            _pair(
              'На остальные расходы',
              validIncome && validGoal ? formatMoney(available) : '—',
              color: available < 0 ? AppColors.red : AppColors.green,
            ),
            const Divider(height: 28),
            _sources(p),
            const SizedBox(height: 18),
            if (p.categories.isEmpty)
              _note('Сначала создайте категории в бюджете или обновите их при подключении к сети.'),
            FilledButton.icon(
              onPressed: p.categories.isEmpty ? null : _start,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.gold,
                foregroundColor: AppColors.onGold,
              ),
              icon: const Icon(Icons.tune_rounded, size: 19),
              label: const Text('Рассчитать лимиты'),
            ),
            const SizedBox(height: 8),
            _note('Расчёт выполняется на устройстве. Отправку сводки в ИИ можно разрешить отдельно.'),
          ],
        ],
      ),
    );
  }

  Widget _sources(BudgetPlan p) {
    final a = BudgetAnalysis(p.history);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'История расходов  ·  ${p.samples} из 3 мес.',
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 4),
        _note(a.period),
        _note(
          p.samples == 0
              ? 'Нет подходящих записей. За основу взяты действующие лимиты.'
              : 'Учитываются месяцы с записями по вашим категориям. Текущий месяц может быть неполным. Прошлые поездки исключены.',
        ),
        if (a.coverage.isNotEmpty) _note(a.coverage),
        if (p.travelOffline)
          _note(
            'Поездки не удалось обновить. Проверьте их план перед подтверждением.',
            color: AppColors.gold,
          ),
      ],
    );
  }

  Widget _overview(PlanDraft d) {
    final free = _afterConfirmation(d);
    final limits = d.committed(selected) - d.plan.trips;
    return PlannerPanel(
      accent: free < 0 ? AppColors.red : AppColors.green,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _note('После подтверждения'),
          Text(
            free < 0 ? 'Не хватает' : 'Свободно',
            style: TextStyle(color: free < 0 ? AppColors.red : AppColors.green),
          ),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                formatMoney(free.abs()),
                style: AppText.number(36, color: free < 0 ? AppColors.red : AppColors.green),
              ),
            ),
          ),
          const SizedBox(height: 14),
          if (free >= 0) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: SizedBox(
                height: 9,
                child: Row(
                  children: [
                    for (final part in [
                      (d.savings, AppColors.blue),
                      (d.plan.trips, AppColors.textDim),
                      (limits, AppColors.gold),
                      (free, AppColors.green),
                    ])
                      if (part.$1 > 0)
                        Expanded(
                          flex: part.$1,
                          child: ColoredBox(color: part.$2, child: const SizedBox.expand()),
                        ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],
          _pair('Доход', formatMoney(d.income)),
          _pair('Накопления', formatMoney(d.savings), color: AppColors.blue),
          _pair('Поездки', formatMoney(d.plan.trips), color: AppColors.textDim),
          _pair('Лимиты с учётом выбора', formatMoney(limits), color: AppColors.gold),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('Сравнить'),
            children: [
              _pair('Если ничего не менять', formatMoney(d.income - d.savings - d.plan.existingTotal)),
              _pair('Если принять весь черновик', formatMoney(d.remaining)),
              _pair('После подтверждения выбранного', formatMoney(free)),
              const Divider(),
              for (final c in d.plan.categories.where(
                (c) => !selected.contains(c.id) && c.existing != d.caps[c.id],
              ))
                _pair('${c.name} · без изменений', formatMoney(c.existing)),
            ],
          ),
          if (free < 0)
            _note(
              'Проверьте обязательные суммы и цель. Автоматически они не уменьшаются.',
              color: AppColors.red,
            ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: saving ? null : _chat,
            style: FilledButton.styleFrom(backgroundColor: AppColors.gold, foregroundColor: AppColors.onGold),
            icon: const Icon(Icons.auto_awesome_rounded, size: 18),
            label: const Text('Обсудить план с ИИ'),
          ),
          TextButton(
            onPressed: saving ? null : () => setState(() => editing = true),
            child: const Text('Изменить доход или цель'),
          ),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('Как рассчитаны лимиты', style: TextStyle(fontSize: 15)),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _sources(d.plan),
              const SizedBox(height: 10),
              _note(
                'Для регулярных трат берём среднюю по величине из трёх сумм. Если данных меньше или трата разовая, берём среднее арифметическое. Ориентиры от 100 ₽ округляем до сотен.',
              ),
              const SizedBox(height: 8),
              _note(
                'Если денег мало, сокращаются только кафе, досуг, подписки и такси. Заданные вручную и подтверждённые лимиты можно изменить карандашом.',
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _rows(PlanDraft d) {
    final active = d.plan.categories
        .where((c) => c.occurrences > 0 || c.existing > 0 || c.confirmed || d.edited.containsKey(c.id))
        .toList();
    final others = d.plan.categories.where((c) => !active.contains(c)).toList();
    final all = active.isNotEmpty && active.every((r) => selected.contains(r.id));
    return PlannerPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('Лимиты по категориям', style: AppText.display(21, height: 1.2)),
              if (active.isNotEmpty)
                TextButton(
                  onPressed: saving
                      ? null
                      : () => setState(() {
                          if (all) {
                            selected.clear();
                          } else {
                            selected.addAll(active.map((r) => r.id));
                          }
                        }),
                  child: Text(all ? 'Снять выбор' : 'Выбрать все'),
                ),
            ],
          ),
          _note('Отметьте лимиты, которые хотите принять. Для остальных продолжит действовать прежний план.'),
          const SizedBox(height: 8),
          for (final c in active) _row(d, c),
          if (others.isNotEmpty) ...[
            TextButton(
              onPressed: () => setState(() => showAll = !showAll),
              child: Text(showAll ? 'Скрыть остальные' : 'Без истории и плана · ${others.length}'),
            ),
            if (showAll || active.isEmpty)
              for (final c in others) _row(d, c),
          ],
        ],
      ),
    );
  }

  Widget _row(PlanDraft d, PlanCategory c) {
    final checked = selected.contains(c.id);
    final edited = d.edited.containsKey(c.id);
    final source = edited
        ? 'Вручную'
        : c.confirmed
        ? 'Подтверждено'
        : d.factors.containsKey(c.group)
        ? 'Вариант ИИ'
        : c.occurrences == 1
        ? 'Траты в одном месяце'
        : c.adjustable
        ? 'Гибкий лимит'
        : '';
    return Column(
      children: [
        Divider(height: 12, color: AppColors.border),
        Row(
          children: [
            Checkbox(
              value: checked,
              semanticLabel: 'Принять ${c.name}',
              onChanged: saving
                  ? null
                  : (v) => setState(() {
                      if (v == true) {
                        selected.add(c.id);
                      } else {
                        selected.remove(c.id);
                      }
                    }),
            ),
            Expanded(
              child: InkWell(
                onTap: saving ? null : () => _edit(c),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        spacing: 8,
                        children: [
                          Text(c.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                          Text(
                            formatMoney(d.caps[c.id]!),
                            style: TextStyle(
                              color: checked ? AppColors.green : AppColors.gold,
                              fontWeight: FontWeight.w700,
                              fontSize: 16,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      _note(
                        [
                          '${checked ? 'Сейчас' : 'Останется'} ${formatMoney(c.existing)}',
                          if (c.occurrences > 0) 'По истории ${formatMoney(c.reference)}',
                          if (source.isNotEmpty) source,
                          if (c.ids.length > 1) 'Общий лимит для ${c.ids.length} категорий',
                        ].join('  ·  '),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: 'Изменить лимит · ${c.name}',
              onPressed: saving ? null : () => _edit(c),
              icon: const Icon(Icons.edit_outlined, size: 18),
            ),
          ],
        ),
      ],
    );
  }

  int _afterConfirmation(PlanDraft d) => d.income - d.savings - d.committed(selected);

  Widget _footer(PlanDraft d) {
    final balance = _afterConfirmation(d);
    final canSave = balance >= 0 && selected.isNotEmpty && !saving && user != null;
    return Material(
      color: AppColors.surface,
      child: SafeArea(
        top: false,
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1100),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _note('После подтверждения'),
                        Text(
                          '${balance < 0 ? 'Не хватает' : 'Свободно'} ${formatMoney(balance.abs()).replaceAll(' ', '\u00a0')}',
                          style: TextStyle(
                            color: balance < 0 ? AppColors.red : AppColors.green,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        _note(selected.isEmpty ? 'Выберите лимиты' : 'Выбрано · ${selected.length}'),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: canSave ? _save : null,
                    child: Text(saving ? 'Сохраняю…' : 'Проверить'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _EditCap extends StatefulWidget {
  final String name;
  final int amount;
  final bool hasEdit;
  const _EditCap({required this.name, required this.amount, required this.hasEdit});
  @override
  State<_EditCap> createState() => _EditCapState();
}

class _EditCapState extends State<_EditCap> {
  late final value = TextEditingController(text: '${widget.amount}');
  bool invalid = false;
  @override
  void dispose() {
    value.dispose();
    super.dispose();
  }

  void _apply() {
    final text = value.text.replaceAll(RegExp(r'\s+'), '');
    if (!RegExp(r'^\d{1,9}$').hasMatch(text)) {
      setState(() => invalid = true);
      return;
    }
    Navigator.pop(context, int.parse(text));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(widget.name),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: value,
          autofocus: true,
          keyboardType: TextInputType.number,
          onSubmitted: (_) => _apply(),
          decoration: InputDecoration(
            labelText: 'Лимит на месяц',
            suffixText: '₽',
            errorText: invalid ? 'Введите целые рубли' : null,
          ),
        ),
        const SizedBox(height: 10),
        const Text(
          '0 убирает план на месяц. При изменении суммы пересчитаются гибкие лимиты. Изменённые строки нужно отметить заново.',
        ),
      ],
    ),
    actions: [
      if (widget.hasEdit)
        TextButton(onPressed: () => Navigator.pop(context, -1), child: const Text('Вернуть расчёт')),
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Отмена')),
      FilledButton(onPressed: _apply, child: const Text('В черновик')),
    ],
  );
}
