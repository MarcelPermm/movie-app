import 'dart:convert';
import 'dart:math' as math;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/budget_analysis.dart';
import '../data/budget_history.dart';
import '../data/budget_plan.dart';
import '../data/budget_repository.dart';
import '../models/json.dart';
import '../theme.dart';
import '../widgets/common.dart' show formatCents, parseMoneyCents;
import '../widgets/planner.dart';
import 'budget_chat_screen.dart';
import 'budget_plan_screen.dart';

class BudgetAdvisorScreen extends StatefulWidget {
  const BudgetAdvisorScreen({super.key, required this.repository});
  final BudgetRepository repository;
  @override
  State<BudgetAdvisorScreen> createState() => _BudgetAdvisorScreenState();
}

class _BudgetAdvisorScreenState extends State<BudgetAdvisorScreen> {
  late final history = BudgetHistory(widget.repository);
  late List<SpendMonth> months;
  late BudgetAnalysis analysis;
  bool three = false, busy = false, expanded = false;
  bool refreshFailed = false;
  final monthly = _Inputs();
  final combined = _Inputs();
  _Inputs get inputs => three ? combined : monthly;
  bool get future => history.anchor.isAfter(history.today);
  Widget _planButton() {
    final current = DateTime(history.today.year, history.today.month);
    final transfer = history.anchor == current;
    int? rubles(TextEditingController input) {
      final cents = parseMoneyCents(input.text);
      return cents == null || cents % 100 != 0 ? null : cents ~/ 100;
    }

    return FilledButton.tonalIcon(
      onPressed: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => BudgetPlanScreen(
            repository: widget.repository,
            history: transfer && !busy ? months : null,
            income: transfer ? rubles(monthly.income) : null,
            savings: transfer ? rubles(monthly.target) : null,
          ),
        ),
      ),
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.goldWash(.14),
        foregroundColor: AppColors.gold,
      ),
      icon: const Icon(Icons.calendar_month_outlined, size: 19),
      label: Text(planTitle(nextBudgetMonth(history.today))),
    );
  }

  bool get saveFile =>
      !kIsWeb &&
      {TargetPlatform.windows, TargetPlatform.linux, TargetPlatform.macOS}.contains(defaultTargetPlatform);

  @override
  void initState() {
    super.initState();
    widget.repository.session.addListener(_checkSession);
    months = history.cached();
    _recalculate();
    if (!future) _refresh();
  }

  void _checkSession() {
    if (!history.current && mounted) {
      final route = ModalRoute.of(context);
      if (route != null && route.isActive) Navigator.of(context).popUntil((r) => r == route || r.isFirst);
      if (mounted && route?.isCurrent == true) Navigator.of(context).maybePop();
    }
  }

  @override
  void dispose() {
    widget.repository.session.removeListener(_checkSession);
    monthly.dispose();
    combined.dispose();
    super.dispose();
  }

  void _recalculate() {
    analysis = BudgetAnalysis(three ? months : [months.last]);
  }

  Future<void> _refresh() async {
    if (busy) return;
    setState(() {
      busy = true;
      refreshFailed = false;
    });
    try {
      final next = await history.refresh();
      if (mounted && history.current && next.isNotEmpty) {
        setState(() {
          months = next;
          _recalculate();
        });
      }
    } on Object {
      if (mounted) setState(() => refreshFailed = true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Set<String> get selected => inputs.keys ?? analysis.flexible.take(2).map((l) => l.key).toSet();

  BudgetScenario get scenario => BudgetScenario(
    analysis,
    selected: selected,
    percent: inputs.percent,
    income: parseMoneyCents(inputs.income.text),
    target: parseMoneyCents(inputs.target.text) ?? 0,
  );

  Future<void> _export(BudgetScenario snapshot) async {
    final report = snapshot.analysis.report(snapshot);
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (saveFile) {
        const type = XTypeGroup(label: 'Текстовый отчёт', extensions: ['txt']);
        final file = await getSaveLocation(
          suggestedName:
              'Monkey-${ymd(snapshot.analysis.months.first.start)}-${ymd(snapshot.analysis.months.last.end)}.txt',
          acceptedTypeGroups: [type],
        );
        if (file == null || !mounted || !history.current) return;
        await XFile.fromData(utf8.encode('\uFEFF$report'), mimeType: 'text/plain').saveTo(file.path);
      } else {
        await Clipboard.setData(ClipboardData(text: report));
      }
      if (mounted) {
        messenger.showSnackBar(SnackBar(content: Text(saveFile ? 'Отчёт сохранён' : 'Отчёт скопирован')));
      }
    } on Object {
      if (mounted) messenger.showSnackBar(const SnackBar(content: Text('Не удалось сохранить отчёт')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = scenario;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: const Text('Разбор бюджета'),
        actions: [
          if (!future) ...[
            IconButton(
              onPressed: busy ? null : _refresh,
              tooltip: 'Обновить данные',
              icon: const Icon(Icons.refresh_rounded),
            ),
            IconButton(
              onPressed: analysis.count == 0 ? null : () => _export(s),
              tooltip: saveFile ? 'Сохранить отчёт' : 'Скопировать отчёт',
              icon: Icon(saveFile ? Icons.file_download_outlined : Icons.copy_outlined),
            ),
          ],
          const SizedBox(width: 6),
        ],
      ),
      body: SafeArea(
        child: future
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Для разбора выберите месяц с расходами.'),
                    const SizedBox(height: 12),
                    _planButton(),
                  ],
                ),
              )
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1120),
                  child: LayoutBuilder(
                    builder: (context, box) {
                      final wide = box.maxWidth >= 860;
                      final left = [_summary(s), if (analysis.count > 0) _breakdown()];
                      final right = [
                        if (analysis.count > 0) ...[_scenario(s), _balance(s)],
                      ];
                      Widget stack(List<Widget> children) => Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final child in children)
                            Padding(padding: const EdgeInsets.only(bottom: 16), child: child),
                        ],
                      );
                      return ListView(
                        padding: EdgeInsets.fromLTRB(wide ? 28 : 14, 12, wide ? 28 : 14, 36),
                        children: [
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 16,
                            runSpacing: 10,
                            children: [
                              SegmentedButton<bool>(
                                style: SegmentedButton.styleFrom(
                                  selectedBackgroundColor: AppColors.gold,
                                  selectedForegroundColor: AppColors.onGold,
                                ),
                                showSelectedIcon: false,
                                segments: const [
                                  ButtonSegment(value: false, label: Text('Месяц')),
                                  ButtonSegment(value: true, label: Text('3 месяца')),
                                ],
                                selected: {three},
                                onSelectionChanged: (v) {
                                  FocusScope.of(context).unfocus();
                                  setState(() {
                                    three = v.single;
                                    expanded = false;
                                    _recalculate();
                                  });
                                },
                              ),
                              Text(analysis.period, style: TextStyle(color: AppColors.textDim, fontSize: 15)),
                              _planButton(),
                            ],
                          ),
                          const SizedBox(height: 14),
                          if (busy)
                            const Padding(
                              padding: EdgeInsets.only(bottom: 10),
                              child: LinearProgressIndicator(minHeight: 2),
                            ),
                          if (wide && right.isNotEmpty)
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(flex: 11, child: stack(left)),
                                const SizedBox(width: 18),
                                Expanded(flex: 10, child: stack(right)),
                              ],
                            )
                          else
                            stack([...left, ...right]),
                        ],
                      );
                    },
                  ),
                ),
              ),
      ),
    );
  }

  Widget _heading(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(text, style: AppText.display(21, height: 1.2)),
  );
  Widget _detail(String value) =>
      Text(value, style: TextStyle(fontSize: 13, height: 1.42, color: AppColors.textDim));
  Widget _amount(int value, Color color, {double size = 36}) => Align(
    alignment: Alignment.centerLeft,
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(formatCents(value), style: AppText.number(size, color: color)),
    ),
  );

  Widget _summary(BudgetScenario s) {
    final a = analysis;
    final peak = months.fold<int>(1, (n, m) => math.max(n, m.total));
    final planned = widget.repository.plannedTotal * 100;
    return PlannerPanel(
      accent: AppColors.gold,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _detail('${three ? 'За три месяца' : monthTitle(months.last)}   ·   операций — ${a.count}'),
          const SizedBox(height: 6),
          if (a.count > 0 || !a.months.any((m) => m.missing)) _amount(a.total, AppColors.text, size: 42),
          const SizedBox(height: 8),
          if (a.count > 0) _detail('Записи с ${a.first} по ${a.last}'),
          if (!three && planned > 0)
            _detail(
              '${a.total > planned ? 'Сверх плана' : 'До лимита'} — ${formatCents((planned - a.total).abs())}',
            ),
          const SizedBox(height: 12),
          if (three) ...[
            for (final m in months)
              _bar(
                '${monthTitle(m)}${m.missing ? ' *' : ''}',
                m.records.isEmpty && m.missing ? 'Нет данных' : formatCents(m.total),
                m.total / peak,
                m == months.last ? AppColors.gold : AppColors.blue,
              ),
            if (months.any((m) => m.missing)) _detail('* Часть данных недоступна'),
            if (months.last.end.day != DateTime(months.last.start.year, months.last.start.month + 1, 0).day)
              _detail('Последний месяц учтён по ${shortDate(months.last.end)}.'),
            const SizedBox(height: 8),
          ],
          Text(
            busy && a.count == 0 ? 'Обновляем расходы…' : a.insight,
            style: const TextStyle(height: 1.5, fontSize: 15),
          ),
          if (a.comparisonText.isNotEmpty) ...[const SizedBox(height: 8), _detail(a.comparisonText)],
          if (a.coverage.isNotEmpty) ...[const SizedBox(height: 8), _detail(a.coverage)],
          if (refreshFailed) _detail('Не удалось обновить данные. Показана предыдущая сводка.'),
          if (a.count > 0) ...[
            const SizedBox(height: 18),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.gold,
                foregroundColor: AppColors.onGold,
              ),
              onPressed: inputs.invalid
                  ? null
                  : () => Navigator.of(
                      context,
                    ).push(MaterialPageRoute<void>(builder: (_) => BudgetChatScreen(scenario: s))),
              icon: const Icon(Icons.auto_awesome_rounded, size: 19),
              label: const Text('Обсудить с ИИ'),
            ),
            const SizedBox(height: 6),
            _detail(
              inputs.invalid
                  ? 'Проверьте суммы в расчёте остатка.'
                  : 'Перед отправкой вы увидите сводку для ИИ.',
            ),
          ],
        ],
      ),
    );
  }

  Widget _bar(String name, String amount, double fraction, Color color) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 6,
          children: [
            Text(name, style: const TextStyle(fontSize: 14)),
            Text(amount, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
          ],
        ),
        const SizedBox(height: 6),
        LinearProgressIndicator(
          value: fraction,
          color: color,
          backgroundColor: AppColors.border,
          borderRadius: BorderRadius.circular(5),
          minHeight: 6,
        ),
      ],
    ),
  );

  Widget _breakdown() => PlannerPanel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading('Куда уходят деньги'),
        for (final l in analysis.lines.take(expanded ? analysis.lines.length : 5))
          _bar(
            '${l.name}  ·  ${l.share(analysis.total)}',
            '${formatCents(l.cents)}  ·  ${l.count} оп.',
            l.cents / analysis.total,
            l.group == SpendGroup.travel
                ? AppColors.blue
                : l.group.tip != null
                ? AppColors.green
                : AppColors.gold,
          ),
        if (analysis.lines.length > 5)
          TextButton(
            onPressed: () => setState(() => expanded = !expanded),
            child: Text(expanded ? 'Свернуть' : 'Все категории (${analysis.lines.length})'),
          ),
      ],
    ),
  );

  Future<void> _askSavingGoal(BudgetScenario s) async {
    final groups = s.chosen.map((l) => l.group.title).toSet().join(', ');
    final value = await showDialog<int>(
      context: context,
      builder: (_) => _SavingsQuestion(groups: groups),
    );
    if (!mounted || value == null || !history.current) return;
    final period = s.analysis.quarter ? 'за три месяца' : 'за месяц';
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BudgetChatScreen(
          scenario: s,
          question:
              'Как сэкономить ещё ${formatCents(value)} $period? '
              'Рассмотри только выбранные группы расходов — $groups. '
              'Что конкретно я могу изменить на этой неделе?',
        ),
      ),
    );
  }

  Widget _scenario(BudgetScenario s) => PlannerPanel(
    accent: AppColors.green,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading('Где можно сэкономить'),
        if (analysis.flexible.isEmpty)
          _detail('В записях нет явно необязательных трат. Обсудите с ИИ, что для вас важно сохранить.')
        else ...[
          _detail('Если сократить выбранные расходы на ${s.percent}% за такой же срок, освободится'),
          const SizedBox(height: 6),
          _amount(s.saving, AppColors.green),
          const SizedBox(height: 12),
          SegmentedButton<int>(
            style: SegmentedButton.styleFrom(
              selectedBackgroundColor: AppColors.green.withValues(alpha: .18),
              selectedForegroundColor: AppColors.green,
              padding: const EdgeInsets.symmetric(horizontal: 4),
            ),
            showSelectedIcon: false,
            segments: [
              for (final v in [5, 10, 15, 20]) ButtonSegment(value: v, label: Text('$v%')),
            ],
            selected: {s.percent},
            onSelectionChanged: (v) => setState(() => inputs.percent = v.single),
          ),
          const SizedBox(height: 8),
          for (final l in analysis.flexible)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              visualDensity: VisualDensity.compact,
              value: selected.contains(l.key),
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(l.name, style: const TextStyle(fontSize: 15)),
              subtitle: Text(
                selected.contains(l.key)
                    ? '${formatCents(l.cents)}  ·  экономия ${formatCents(s.savingFor(l))}'
                    : formatCents(l.cents),
                style: TextStyle(color: AppColors.textDim, fontSize: 13),
              ),
              onChanged: (v) => setState(() {
                final next = {...selected};
                if (v == true) {
                  next.add(l.key);
                } else {
                  next.remove(l.key);
                }
                inputs.keys = next;
              }),
            ),
          const SizedBox(height: 6),
          Text(s.tip, style: const TextStyle(height: 1.45)),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: s.chosen.isEmpty || inputs.invalid ? null : () => _askSavingGoal(s),
            icon: const Icon(Icons.auto_awesome_rounded, size: 18),
            label: const Text('Как сэкономить ещё?'),
          ),
        ],
      ],
    ),
  );

  Widget _balance(BudgetScenario s) {
    final span = three ? 'за 3 месяца' : 'за месяц';
    Widget field(String label, TextEditingController c) => TextField(
      key: ObjectKey(c),
      controller: c,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      onChanged: (_) => setState(() {}),
      inputFormatters: [LengthLimitingTextInputFormatter(15)],
      decoration: InputDecoration(
        labelText: label,
        suffixText: '₽',
        errorText: _Inputs.error(c) ? 'Например, 1 250,50' : null,
      ),
    );
    return PlannerPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _heading('Сколько останется'),
          _detail(
            'Введите общий доход и сколько хотите отложить $span. Данные остаются здесь до закрытия разбора.',
          ),
          const SizedBox(height: 16),
          field('Доход $span', inputs.income),
          const SizedBox(height: 12),
          field('Отложить', inputs.target),
          if (s.left != null && !inputs.invalid) ...[
            const SizedBox(height: 14),
            _detail('После учтённых расходов и накоплений'),
            const SizedBox(height: 4),
            _amount(s.left!, s.left! < 0 ? AppColors.red : AppColors.text, size: 26),
            if (s.saving > 0) ...[
              const SizedBox(height: 10),
              _detail('Если сократить выбранные расходы'),
              const SizedBox(height: 4),
              _amount(s.after!, s.after! < 0 ? AppColors.red : AppColors.green, size: 26),
            ],
            const SizedBox(height: 8),
            _detail('Расчёт по внесённым тратам. Будущие платежи не учтены.'),
          ],
        ],
      ),
    );
  }
}

class _SavingsQuestion extends StatefulWidget {
  final String groups;
  const _SavingsQuestion({required this.groups});
  @override
  State<_SavingsQuestion> createState() => _SavingsQuestionState();
}

class _SavingsQuestionState extends State<_SavingsQuestion> {
  int? goal;
  bool invalid = false;
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Цель экономии'),
    scrollable: true,
    content: SizedBox(
      width: 390,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Выбранные группы · ${widget.groups}'),
          const SizedBox(height: 16),
          TextField(
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [LengthLimitingTextInputFormatter(15)],
            decoration: InputDecoration(
              labelText: 'Сколько ещё сэкономить',
              suffixText: '₽',
              hintText: '3 000',
              errorText: invalid ? 'Введите сумму больше нуля' : null,
            ),
            onChanged: (v) => setState(() {
              goal = parseMoneyCents(v);
              invalid = v.isNotEmpty && (goal ?? 0) <= 0;
            }),
          ),
          const SizedBox(height: 12),
          const Text('Эта сумма попадёт в текст вопроса. Перед отправкой его можно изменить.'),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Отмена')),
      FilledButton(
        onPressed: (goal ?? 0) > 0 ? () => Navigator.pop(context, goal) : null,
        child: const Text('Составить вопрос'),
      ),
    ],
  );
}

class _Inputs {
  int percent = 15;
  Set<String>? keys;
  final income = TextEditingController();
  final target = TextEditingController();
  static bool error(TextEditingController c) => c.text.trim().isNotEmpty && parseMoneyCents(c.text) == null;
  bool get invalid => error(income) || error(target);
  void dispose() {
    income.dispose();
    target.dispose();
  }
}
