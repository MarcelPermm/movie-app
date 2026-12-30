import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:provider/provider.dart';

import '../data/budget_repository.dart';
import '../data/budget_plan.dart';
import '../core/local_ledger.dart';
import '../core/organizer.dart' show allowRemoval;
import '../data/trip_repository.dart';
import '../models/budget.dart';
import '../models/json.dart';
import '../models/trip.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/planner.dart';
import 'budget_category_screen.dart';
import 'budget_history.dart';
import 'budget_advisor_screen.dart';
import 'budget_plan_screen.dart';
import 'statement_review.dart';
import 'trip_detail_screen.dart';

part 'budget_overview.dart';

/// Бюджет месяца: сколько ушло, по каким категориям и на что конкретно.
class BudgetScreen extends StatefulWidget {
  final bool startExpense;
  const BudgetScreen({super.key, this.startExpense = false});

  @override
  State<BudgetScreen> createState() => _BudgetScreenState();
}

class _BudgetScreenState extends State<BudgetScreen> {
  final Set<int> _expandedTrips = {};
  _Bucket? _filter;
  bool _allCategories = false;
  bool _collapsed = true;
  bool _masked = false;
  bool _allDays = false;
  bool _analytics = false;
  final _scroll = ScrollController();
  String? _day;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final repo = context.read<BudgetRepository>();
      final user = repo.session.userId;
      await repo.load();
      if (mounted &&
          widget.startExpense &&
          user == repo.session.userId &&
          (ModalRoute.of(context)?.isCurrent ?? true)) {
        await _addExpense();
      }
    });
  }

  void _shiftMonth(int delta) {
    _expandedTrips.clear();
    _allDays = false;
    _analytics = false;
    _filter = null;
    _day = null;
    context.read<BudgetRepository>().shiftMonth(delta);
  }

  void _planMonth(BudgetRepository repo) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => BudgetPlanScreen(repository: repo)));
  }

  Future<void> _resetLimits(BudgetRepository repo) async {
    final user = repo.session.userId;
    final month = repo.month;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Вернуть общие лимиты?'),
        content: Text(
          'Для месяца «${monthNames[month.month - 1]} ${month.year}» снова будут действовать общие планы категорий. Траты и поездки сохранятся.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Отмена')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Вернуть лимиты')),
        ],
      ),
    );
    if (!mounted || ok != true || user == null || repo.session.userId != user) return;
    try {
      await repo.confirmLimits(user: user, target: month, changes: const [], clear: true);
    } on Object {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Не удалось восстановить общие лимиты')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = context.watch<BudgetRepository>();
    final month = repo.month;
    final lines = repo.tripLines;
    final pending = repo.session.ledger.pendingReviewCount;
    final spent = centsByCategoryOf(repo.expenses);
    final categories = {for (final c in repo.categories) c.id: c};
    final slices = _distribution(repo, spent, categories);
    final selected = slices.where((s) => s.bucket == _filter).firstOrNull;
    void select(_Slice? slice) => setState(() {
      _filter = slice?.bucket;
      _day = null;
      _allDays = false;
    });

    return PlannerPage(
      title: 'Бюджет',
      subtitle: repo.session.ledger.readError
          ? 'Не удалось прочитать локальные расходы'
          : repo.lastError == null
          ? null
          : 'Данные могут быть неполными · повторить в меню',
      actionLabel: 'Новая трата',
      onAdd: () => _addExpense(categoryId: selected?.bucket.categoryId),
      tools: [
        if (repo.session.ledger.review.isNotEmpty && MediaQuery.sizeOf(context).width >= 810)
          IconButton(
            tooltip: pending > 0 ? 'На сверке · $pending' : 'История сверки',
            onPressed: () => showStatementReview(context, repo),
            icon: Badge(
              isLabelVisible: pending > 0,
              label: Text('$pending'),
              backgroundColor: AppColors.gold,
              textColor: AppColors.onGold,
              child: const Icon(Icons.receipt_long_outlined, size: 21),
            ),
          ),
        IconButton(
          tooltip: _masked ? 'Показать суммы' : 'Скрыть суммы',
          onPressed: () => setState(() => _masked = !_masked),
          icon: Icon(_masked ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 20),
        ),
        PeriodStepper(
          label: '${monthNames[month.month - 1]} ${month.year}',
          onPrev: () => _shiftMonth(-1),
          onNext: () => _shiftMonth(1),
        ),
        PopupMenuButton<String>(
          tooltip: 'Ещё',
          icon: const Icon(Icons.more_horiz),
          onSelected: (value) {
            if (value == 'reload') repo.load(forceRefresh: true);
            if (value == 'sync') repo.session.syncBudget?.call();
            if (value == 'plan') _planMonth(repo);
            if (value == 'resetLimits') _resetLimits(repo);
            if (value == 'category') _addCategory();
            if (value == 'review') showStatementReview(context, repo);
            if (value == 'clear') _clearMonth();
          },
          itemBuilder: (_) => [
            const PopupMenuItem(value: 'reload', child: Text('Обновить расходы')),
            PopupMenuItem(value: 'plan', child: Text(planTitle(nextBudgetMonth(DateTime.now())))),
            if (repo.session.syncBudget != null)
              PopupMenuItem(
                value: 'sync',
                child: ValueListenableBuilder<String>(
                  valueListenable: repo.session.budgetStatus,
                  builder: (_, status, _) => Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.sync_rounded, size: 18),
                      const SizedBox(width: 8),
                      Flexible(child: Text(status)),
                    ],
                  ),
                ),
              ),
            if (repo.activeLimits.entries.isNotEmpty)
              const PopupMenuItem(value: 'resetLimits', child: Text('Вернуть общие лимиты')),
            if (repo.session.ledger.review.isNotEmpty)
              const PopupMenuItem(value: 'review', child: Text('На сверке')),
            const PopupMenuItem(value: 'category', child: Text('Новая категория')),
            const PopupMenuItem(value: 'clear', child: Text('Очистить месяц')),
          ],
        ),
      ],
      child: _masked
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.visibility_off_outlined, color: AppColors.gold, size: 36),
                  const SizedBox(height: 14),
                  Text('Суммы скрыты', style: AppText.display(24)),
                  TextButton(
                    onPressed: () => setState(() => _masked = false),
                    child: const Text('Показать суммы'),
                  ),
                ],
              ),
            )
          : LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 810;
                final gap = wide ? 20.0 : 10.0;
                final balance = _Balance(
                  regular: repo.ownCents,
                  trips: repo.tripCents,
                  regularPlan: repo.regularPlan * 100,
                  tripPlan: lines.fold<int>(0, (sum, l) => sum + l.plan) * 100,
                  onPlan: repo.categories.isEmpty ? _addCategory : () => _showLimits(repo),
                  slices: slices,
                  selected: selected,
                  onSelect: select,
                  count: repo.expenses.length + repo.tripSpending.length,
                );
                final chart = _DistributionPanel(
                  slices: slices,
                  count: repo.expenses.length + repo.tripSpending.length,
                  total: _sliceTotal(slices),
                  selected: selected,
                  onSelect: select,
                  wide: wide,
                );
                final expenses = _buildExpenses(
                  repo,
                  categories,
                  slices,
                  selected,
                  select,
                  compact: !wide,
                  chart: chart,
                );

                final categoryList = _buildCategories(repo, repo.budgetSpentCents, compact: !wide);
                final analysis = _analysis(repo, wide);
                final tripLines = lines.isNotEmpty ? _buildTrips(lines) : null;
                final review = repo.session.ledger.review.isEmpty
                    ? null
                    : Material(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(AppRadius.medium),
                        clipBehavior: Clip.antiAlias,
                        child: ListTile(
                          leading: Icon(Icons.receipt_long_outlined, color: AppColors.gold),
                          title: Text(pending > 0 ? 'На сверке · $pending' : 'История сверки'),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () => showStatementReview(context, repo),
                        ),
                      );
                Widget stack(List<Widget> blocks) =>
                    Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: gap, children: blocks);
                return RefreshIndicator(
                  color: AppColors.gold,
                  backgroundColor: AppColors.sheet,
                  onRefresh: repo.refresh,
                  child: ListView(
                    controller: _scroll,
                    key: ValueKey(month),
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.only(bottom: 96),
                    children: [
                      if (wide) ...[
                        if (_pulse || _paper) ...[
                          if (_pulse)
                            balance
                          else
                            IntrinsicHeight(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Expanded(child: balance),
                                  SizedBox(width: gap),
                                  Expanded(child: chart),
                                ],
                              ),
                            ),
                          SizedBox(height: gap),
                        ],
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 10,
                              child: stack([
                                if (!_paper && !_pulse) ...[balance, chart],
                                categoryList,
                                if (_pulse) chart,
                                ?tripLines,
                              ]),
                            ),
                            SizedBox(width: gap),
                            Expanded(flex: 11, child: stack([analysis, expenses, ?review])),
                          ],
                        ),
                      ] else ...[
                        balance,
                        SizedBox(height: gap),
                        categoryList,
                        SizedBox(height: gap),
                        analysis,
                        SizedBox(height: gap),
                        expenses,
                        if (review != null) ...[SizedBox(height: gap), review],
                        if (tripLines != null) ...[SizedBox(height: gap), tripLines],
                      ],
                    ],
                  ),
                );
              },
            ),
    );
  }

  Widget _analysis(BudgetRepository repo, bool wide) {
    final label = planTitle(nextBudgetMonth(DateTime.now()));
    void advisor() =>
        Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => BudgetAdvisorScreen(repository: repo)));
    return Material(
      color: AppColors.goldWash(.09),
      borderRadius: BorderRadius.circular(AppRadius.medium),
      clipBehavior: Clip.antiAlias,
      child: Row(
        children: [
          Expanded(
            child: Tooltip(
              message: 'Разобрать бюджет с ИИ',
              child: InkWell(
                onTap: advisor,
                child: Padding(
                  padding: EdgeInsets.all(wide ? 17 : 12),
                  child: Row(
                    children: [
                      Icon(Icons.auto_awesome_rounded, color: AppColors.gold, size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Разбор и план',
                              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.gold),
                            ),
                            if (wide)
                              Text(
                                'Траты за 4 месяца и лимиты',
                                style: TextStyle(fontSize: 13, color: AppColors.textDim),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: label,
            onPressed: () => _planMonth(repo),
            icon: Icon(Icons.calendar_month_outlined, color: AppColors.gold, size: 20),
          ),
          IconButton(
            tooltip: 'Разбор бюджета',
            onPressed: advisor,
            icon: const Icon(Icons.chevron_right_rounded, size: 20),
          ),
        ],
      ),
    );
  }

  void _showLimits(BudgetRepository repo) {
    if (repo.categories.isEmpty) {
      _addCategory();
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.sheet,
      showDragHandle: true,
      builder: (sheet) => ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheet).height * .76),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
          children: [
            Text('Лимиты', style: AppText.display(26)),
            TextButton.icon(
              onPressed: () {
                Navigator.pop(sheet);
                _planMonth(repo);
              },
              icon: const Icon(Icons.auto_awesome_outlined),
              label: Text(planTitle(nextBudgetMonth(DateTime.now()))),
            ),
            for (final c in repo.budgetCategories)
              ListTile(
                title: Text(c.name),
                subtitle: Text(c.planMonthly == 0 ? 'Без лимита' : formatMoney(c.planMonthly)),
                trailing: const Icon(Icons.edit_outlined),
                onTap: () {
                  Navigator.pop(sheet);
                  _categoryMenu(c);
                },
              ),
            TextButton.icon(
              onPressed: () {
                Navigator.pop(sheet);
                _addCategory();
              },
              icon: const Icon(Icons.add),
              label: const Text('Новая категория'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTrips(List<TripBudgetLine> lines) {
    return _FinancePanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Поездки', style: AppText.display(21)),
          const SizedBox(height: 8),
          for (var i = 0; i < lines.length; i++) ...[
            if (i > 0) const Divider(height: 14),
            _buildTripLine(lines[i]),
          ],
        ],
      ),
    );
  }

  Widget _buildTripLine(TripBudgetLine line) {
    final trip = line.trip;
    final hasCities = line.cities.isNotEmpty;
    final expanded = _expandedTrips.contains(trip.id);
    final planText = line.plan > 0
        ? '${formatCents(line.spentCents)} / ${formatMoney(line.plan)}'
        : formatCents(line.spentCents);

    void openTrip() =>
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => TripDetailScreen(tripId: trip.id)));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(AppRadius.small),
          // Нажатие раскрывает города, если они есть; иначе сразу в поездку.
          onTap: hasCities
              ? () => setState(() => expanded ? _expandedTrips.remove(trip.id) : _expandedTrips.add(trip.id))
              : openTrip,
          onLongPress: openTrip,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const _CategoryBadge(trip: true),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            trip.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: AppColors.text, fontSize: 14),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            [trip.dateLabel, if (hasCities) _citiesLabel(line.cities.length)].join('  ·  '),
                            style: TextStyle(color: AppColors.textDim, fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Text(
                        planText,
                        textAlign: TextAlign.end,
                        style: TextStyle(
                          color: line.overspent ? AppColors.red : AppColors.textDim,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      hasCities ? (expanded ? Icons.expand_less : Icons.expand_more) : Icons.chevron_right,
                      size: 17,
                      color: AppColors.textDim,
                    ),
                  ],
                ),
                if (line.plan > 0) ...[
                  const SizedBox(height: 7),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      value: (line.spentCents / (line.plan * 100)).clamp(0.0, 1.0),
                      minHeight: 4,
                      backgroundColor: AppColors.bg,
                      valueColor: AlwaysStoppedAnimation(line.overspent ? AppColors.red : AppColors.blue),
                    ),
                  ),
                ],
                if (line.planCarried && line.fullPlan > 0) ...[
                  const SizedBox(height: 5),
                  Text(
                    'план ${formatMoney(line.fullPlan)} учтён в месяце начала поездки',
                    style: TextStyle(color: AppColors.textDim, fontSize: 11),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (expanded) ...[
          ...line.cities.map((c) => _buildCityRow(c, showPlan: !line.planCarried)),
          if (line.categoryCents.isNotEmpty) ...[
            const SizedBox(height: 8),
            _buildCategoryChips(line.categoryCents),
          ],
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: openTrip,
              icon: const Icon(Icons.open_in_new, size: 15),
              label: const Text('Открыть поездку'),
            ),
          ),
        ] else if (!hasCities && line.categoryCents.length > 1) ...[
          _buildCategoryChips(line.categoryCents),
          const SizedBox(height: 6),
        ],
      ],
    );
  }

  Widget _buildCityRow(TripCityLine c, {required bool showPlan}) {
    final plan = showPlan && c.plan > 0;
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.small),
      onTap: () => Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (_) => TripDetailScreen(tripId: c.city.parentId ?? c.city.id))),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(25, 6, 21, 6),
        child: Row(
          children: [
            Icon(Icons.place_outlined, size: 14, color: AppColors.textDim),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    c.city.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: AppColors.text, fontSize: 13),
                  ),
                  Text(c.city.dateLabel, style: TextStyle(color: AppColors.textDim, fontSize: 11.5)),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                plan ? '${formatMoney(c.spent)} / ${formatMoney(c.plan)}' : formatMoney(c.spent),
                textAlign: TextAlign.end,
                style: TextStyle(color: plan && c.overspent ? AppColors.red : AppColors.textDim, fontSize: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// На что ушли деньги поездки — компактной строкой плашек.
  Widget _buildCategoryChips(Map<String, int> byCategory) {
    return Padding(
      padding: const EdgeInsets.only(left: 25),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: byCategory.entries.map((e) {
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.blue.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
            child: Text(
              '${e.key} ${formatCents(e.value)}',
              style: TextStyle(color: AppColors.blue, fontSize: 11.5),
            ),
          );
        }).toList(),
      ),
    );
  }

  static String _citiesLabel(int n) {
    final mod100 = n % 100;
    if (mod100 >= 11 && mod100 <= 14) return '$n городов';
    switch (n % 10) {
      case 1:
        return '$n город';
      case 2:
      case 3:
      case 4:
        return '$n города';
      default:
        return '$n городов';
    }
  }

  Widget _buildCategories(BudgetRepository repo, Map<int?, int> spent, {required bool compact}) {
    int excess(BudgetCategory c) => math.max(0, (spent[c.id] ?? 0) - c.planMonthly * 100);
    final planned = repo.plannedCategories
      ..sort((a, b) {
        final diff = excess(b).compareTo(excess(a));
        return diff != 0 ? diff : b.planMonthly.compareTo(a.planMonthly);
      });
    final unplanned = repo.unplannedCategories;
    final visible = {
      for (final c in [...planned, ...unplanned]) c.id,
    };
    final hidden = repo.budgetCategories.where((c) => !visible.contains(c.id)).toList();

    if (compact && _collapsed && visible.isNotEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text('Категории', style: AppText.display(19))),
              TextButton.icon(
                onPressed: () => setState(() => _collapsed = false),
                icon: const Icon(Icons.expand_more, size: 17),
                label: Text('Все · ${visible.length}'),
              ),
            ],
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              spacing: 10,
              children: [
                for (final c in [...planned, ...unplanned]) _summaryCard(c, spent[c.id] ?? 0),
                IconButton(
                  onPressed: _addCategory,
                  tooltip: 'Новая категория',
                  icon: const Icon(Icons.add_circle_outline),
                ),
              ],
            ),
          ),
        ],
      );
    }
    final shown = [...planned, ...unplanned];
    final total = repo.totalCents;
    Widget row(BudgetCategory c) => _buildCategoryRow(c, spent[c.id] ?? 0, total);
    return _FinancePanel(
      padding: EdgeInsets.symmetric(horizontal: compact ? 14 : 18, vertical: compact ? 4 : 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text('Категории', style: AppText.display(compact ? 19 : 22))),
              TextButton(onPressed: () => _showLimits(repo), child: const Text('Лимиты')),
              IconButton(tooltip: 'Новая категория', onPressed: _addCategory, icon: const Icon(Icons.add_rounded)),
            ],
          ),
          if (repo.categories.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                'Добавь категории, чтобы планировать траты на месяц.',
                style: TextStyle(color: AppColors.textDim),
              ),
            ),
          if (repo.activeLimits.entries.isNotEmpty)
            Text('Действуют отдельные лимиты на этот месяц', style: TextStyle(color: AppColors.green)),
          if (_paper && shown.isNotEmpty) ...[
            Row(
              children: [
                for (final (k, name) in [(5, 'Статья'), (3, 'План'), (3, 'Факт')])
                  Expanded(
                    flex: k,
                    child: Text(name, style: kEyebrowStyle, textAlign: k == 5 ? TextAlign.start : TextAlign.end),
                  ),
                const SizedBox(width: 40),
              ],
            ),
            Divider(thickness: 2, height: 6, color: AppColors.text),
          ],
          if (_pulse && !compact)
            LayoutBuilder(
              builder: (_, box) => Wrap(
                spacing: 16,
                children: [
                  for (final c in shown)
                    SizedBox(width: box.maxWidth > 448 ? (box.maxWidth - 16) / 2 : box.maxWidth, child: row(c)),
                ],
              ),
            )
          else
            for (final c in shown) row(c),
          if (compact && visible.isNotEmpty)
            TextButton.icon(
              onPressed: () => setState(() => _collapsed = !_collapsed),
              icon: Icon(_collapsed ? Icons.expand_more : Icons.expand_less, size: 17),
              label: Text(_collapsed ? 'Все категории · ${visible.length}' : 'Свернуть категории'),
            ),
          if (hidden.isNotEmpty && (!compact || !_collapsed || visible.isEmpty)) ...[
            TextButton.icon(
              onPressed: () => setState(() => _allCategories = !_allCategories),
              icon: Icon(_allCategories ? Icons.expand_less : Icons.expand_more, size: 17),
              label: Text(_allCategories ? 'Скрыть пустые' : 'Без трат и плана · ${hidden.length}'),
            ),
            if (_allCategories)
              for (final c in hidden) row(c),
          ],
        ],
      ),
    );
  }

  void _openCategory(BudgetCategory c) => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => BudgetCategoryScreen(
        categoryId: c.id,
        onAdd: () => _addExpense(categoryId: c.id),
        onEdit: _editExpense,
      ),
    ),
  );

  Widget _summaryCard(BudgetCategory c, int amount) {
    final limit = BudgetRepository.isTravelCategory(c) ? 0 : c.planMonthly * 100;
    final over = limit > 0 && amount > limit;
    final tone = over ? AppColors.red : _categoryColor(c.id);
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.medium),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openCategory(c),
        onLongPress: () => _categoryMenu(c),
        child: SizedBox(
          width: 146,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _Dot(tone),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        c.name,
                        style: TextStyle(fontSize: 12, color: AppColors.textDim),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    formatCents(amount),
                    style: TextStyle(
                      color: over ? AppColors.red : AppColors.text,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                LinearProgressIndicator(
                  value: limit <= 0 ? 0 : (amount / limit).clamp(0.0, 1.0),
                  minHeight: 4,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  color: tone,
                  backgroundColor: AppColors.border,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCategoryRow(BudgetCategory c, int value, int total) {
    final plan = BudgetRepository.isTravelCategory(c) ? 0 : c.planMonthly * 100;
    final over = plan > 0 && value > plan;
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.small),
      onTap: () => _openCategory(c),
      onLongPress: () => _categoryMenu(c),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          children: [
            if (!_paper && !_pulse) ...[
              _CategoryBadge(emoji: c.emoji, categoryId: c.id),
              const SizedBox(width: 10),
            ],
            Expanded(
              flex: 5,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 8,
                    alignment: WrapAlignment.spaceBetween,
                    children: [
                      Text(
                        c.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                      ),
                      if (!_paper)
                        Text(
                          formatCents(value),
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: over ? AppColors.red : AppColors.text,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Wrap(
                    spacing: 6,
                    alignment: WrapAlignment.spaceBetween,
                    children: [
                      Text(
                        plan == 0
                            ? 'Без лимита'
                            : over
                            ? 'Превышение ${formatCents(value - plan)}'
                            : 'Осталось ${formatCents(plan - value)}',
                        style: TextStyle(fontSize: 12, color: over ? AppColors.red : AppColors.textDim),
                      ),
                      if (!_paper && plan > 0)
                        Text('из ${formatCents(plan)}', style: TextStyle(fontSize: 12, color: AppColors.textDim)),
                    ],
                  ),
                  if (plan > 0 && !_paper) ...[
                    const SizedBox(height: 7),
                    LinearProgressIndicator(
                      value: (value / plan).clamp(0.0, 1.0),
                      minHeight: 4,
                      color: over
                          ? AppColors.red
                          : _pulse
                          ? AppColors.green
                          : _categoryColor(c.id),
                      backgroundColor: AppColors.border,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                  ],
                ],
              ),
            ),
            if (_paper)
              for (final v in [plan, value])
                Expanded(
                  flex: 3,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 5),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        v == 0 ? '—' : formatCents(v),
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: over && v == value ? AppColors.red : AppColors.text,
                        ),
                      ),
                    ),
                  ),
                ),
            if (!_paper && !_pulse && total > 0 && MediaQuery.sizeOf(context).width > 920)
              SizedBox(
                width: 46,
                child: Text(
                  '${(100 * value / total).round()}%',
                  textAlign: TextAlign.end,
                  style: TextStyle(fontSize: 12, color: AppColors.textDim),
                ),
              ),
            IconButton(
              tooltip: 'Настроить категорию',
              visualDensity: VisualDensity.compact,
              onPressed: () => _categoryMenu(c),
              icon: const Icon(Icons.more_horiz, size: 18),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildExpenses(
    BudgetRepository repo,
    Map<int, BudgetCategory> categories,
    List<_Slice> slices,
    _Slice? selected,
    ValueChanged<_Slice?> select, {
    required bool compact,
    required Widget chart,
  }) {
    final grouped = repo.entriesGrouped;
    if (selected != null) {
      for (final day in grouped.values) {
        day.removeWhere((entry) {
          final categoryId = categories[entry.own?.categoryId]?.id;
          return (trip: entry.trip != null, categoryId: categoryId) != selected.bucket;
        });
      }
      grouped.removeWhere((date, entries) => entries.isEmpty);
    }
    final totals = {for (final day in grouped.entries) day.key: day.value.fold<int>(0, (v, e) => v + e.cents)};
    final active = totals.containsKey(_day) ? _day : null;
    if (active != null) grouped.removeWhere((key, _) => key != active);
    final recent = compact && !_allDays && active == null;
    final entries = grouped.values.expand((e) => e);
    final other = slices.where((s) => !s.bucket.trip && s.bucket.categoryId == null).firstOrNull;
    final calendar = _SpendCalendar(
      month: repo.month,
      totals: totals,
      active: active,
      accent: selected?.color ?? AppColors.gold,
      onChanged: (d) => setState(() => _day = d),
    );
    return _FinancePanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(recent ? 'Последние траты' : 'История трат', style: AppText.display(21))),
              if (slices.isNotEmpty)
                PopupMenuButton<_Slice>(
                  tooltip: 'Фильтр по категории',
                  icon: Icon(
                    Icons.tune_rounded,
                    size: 21,
                    color: selected == null ? AppColors.textDim : AppColors.gold,
                  ),
                  onSelected: (slice) => select(slice == selected ? null : slice),
                  itemBuilder: (_) => [
                    for (final s in slices)
                      PopupMenuItem(
                        value: s,
                        child: Row(
                          children: [
                            _Dot(s.color),
                            const SizedBox(width: 10),
                            Expanded(child: Text(s.label, maxLines: 2, overflow: TextOverflow.ellipsis)),
                            if (s == selected) const Icon(Icons.check, size: 18),
                          ],
                        ),
                      ),
                  ],
                ),
            ],
          ),
          if (compact && other != null && selected == null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => select(other),
                icon: const Icon(Icons.label_outline, size: 16),
                label: const Text('Без категории'),
              ),
            ),
          if (selected != null)
            Row(
              children: [
                _Dot(selected.color),
                const SizedBox(width: 8),
                Expanded(child: Text(selected.label, maxLines: 2, overflow: TextOverflow.ellipsis)),
                Flexible(
                  child: Text(formatCents(selected.amount), style: const TextStyle(fontWeight: FontWeight.bold)),
                ),
                IconButton(
                  tooltip: 'Сбросить фильтр',
                  icon: const Icon(Icons.close_rounded, size: 18),
                  onPressed: () => select(null),
                ),
              ],
            ),
          if (active != null || selected != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => select(null),
                icon: const Icon(Icons.filter_alt_off_outlined, size: 18),
                label: Text(active == null ? 'Показать все' : '${_dayLabel(active)} · Показать все'),
              ),
            ),
          if (!compact && totals.length > 1) calendar,
          BudgetHistory(
            key: ValueKey((repo.month, selected?.bucket, active)),
            rows: entries.toList(),
            repo: repo,
            dayLabel: _dayLabel,
            tile: (entry) => _buildExpenseTile(repo, entry, recent: true),
            chronological: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (recent)
                  for (final entry in entries.take(3)) _buildExpenseTile(repo, entry, recent: true),
                if (grouped.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Column(
                      children: [
                        Icon(Icons.receipt_long_outlined, size: 30, color: AppColors.textDim),
                        const SizedBox(height: 10),
                        const Text('Трат за этот месяц пока нет'),
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          onPressed: () => _addExpense(),
                          icon: const Icon(Icons.add),
                          label: const Text('Добавить первую'),
                        ),
                      ],
                    ),
                  ),
                if (!recent)
                  for (final day in grouped.entries.take(_allDays ? grouped.length : 3)) ...[
                    Padding(
                      padding: const EdgeInsets.only(top: 16, bottom: 6),
                      child: Row(
                        children: [
                          Expanded(child: Text(_dayLabel(day.key), style: kEyebrowStyle)),
                          Expanded(
                            child: Text(
                              formatCents(day.value.fold<int>(0, (sum, e) => sum + e.cents)),
                              textAlign: TextAlign.end,
                              style: TextStyle(
                                color: AppColors.textDim,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    for (final entry in day.value) _buildExpenseTile(repo, entry),
                  ],
                if (compact ? active == null && entries.length > 3 : grouped.length > 3)
                  TextButton.icon(
                    onPressed: () => setState(() => _allDays = !_allDays),
                    icon: Icon(_allDays ? Icons.expand_less : Icons.expand_more, size: 18),
                    label: Text(_allDays ? 'Свернуть' : 'Все траты за месяц'),
                  ),
              ],
            ),
          ),
          if (compact && slices.isNotEmpty) ...[
            const Divider(height: 12),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              children: [
                TextButton.icon(
                  onPressed: () => setState(() => _analytics = !_analytics),
                  icon: Icon(_analytics ? Icons.expand_less : Icons.insert_chart_outlined, size: 19),
                  label: Text(_analytics ? 'Скрыть аналитику' : 'Аналитика'),
                ),
              ],
            ),
            if (_analytics) ...[if (totals.length > 1) calendar, const SizedBox(height: 10), chart],
          ],
        ],
      ),
    );
  }

  Widget _buildExpenseTile(BudgetRepository repo, BudgetEntry entry, {bool recent = false}) {
    final own = entry.own;
    final trip = entry.trip;
    final category = repo.categoryById(own?.categoryId);
    final detail = [
      _dayLabel(entry.date),
      if (trip != null)
        repo.tripLabelOf(trip.tripId, fallback: trip.tripName)
      else
        category?.name ?? 'Без категории',
      if (own != null && (own.merchant?.isNotEmpty ?? false) && (own.note?.isNotEmpty ?? false)) own.note!,
      if (trip != null && trip.expense.category.isNotEmpty && trip.expense.note.isNotEmpty) trip.expense.note,
    ].join('  ·  ');

    return Dismissible(
      key: ValueKey(own == null ? 'trip-expense-${trip!.expense.id}' : 'expense-${own.id}'),
      direction: DismissDirection.endToStart,
      confirmDismiss: (_) => allowRemoval(context, own?.label ?? trip!.expense.label),
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        decoration: BoxDecoration(
          color: AppColors.red.withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(AppRadius.small),
        ),
        child: Icon(Icons.delete_outline, color: AppColors.red),
      ),
      onDismissed: (_) async {
        if (own != null) {
          await repo.removeExpense(own);
        } else {
          await repo.removeTripExpense(trip!);
          _syncTrips(trip.tripId);
        }
      },
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.small),
        onTap: () => own != null ? _editExpense(own) : _editTripSpending(trip!),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              _CategoryBadge(emoji: category?.emoji, categoryId: category?.id, trip: trip != null),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      own?.label ?? trip!.expense.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                    ),
                    Text(
                      detail,
                      maxLines: recent ? 2 : 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: trip != null ? AppColors.blue : AppColors.textDim, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .35),
                child: Text(
                  formatCents(entry.cents),
                  textAlign: TextAlign.end,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
              ),
              if (own != null)
                IconButton(
                  tooltip: 'Повторить трату',
                  icon: const Icon(Icons.replay_rounded, size: 19),
                  color: AppColors.textDim,
                  onPressed: () => _addExpense(categoryId: category?.id, merchant: own.merchant),
                ),
            ],
          ),
        ),
      ),
    );
  }

  static const _months = [
    'января',
    'февраля',
    'марта',
    'апреля',
    'мая',
    'июня',
    'июля',
    'августа',
    'сентября',
    'октября',
    'ноября',
    'декабря',
  ];

  String _dayLabel(String date) {
    final d = parseDate(date);
    if (d == null) return date;

    final today = DateTime.now();
    final isToday = d.year == today.year && d.month == today.month && d.day == today.day;
    final yesterday = today.subtract(const Duration(days: 1));
    final isYesterday = d.year == yesterday.year && d.month == yesterday.month && d.day == yesterday.day;

    if (isToday) return 'Сегодня';
    if (isYesterday) return 'Вчера';
    return '${d.day} ${_months[d.month - 1]}';
  }

  // ─── Действия ───────────────────────────────────────────────────────

  /// Куда можно записать трату: отдельные поездки и города многогородних.
  /// Берём поездки, задевающие открытый месяц, и ещё не закончившиеся —
  /// билеты на будущую поездку покупают заранее.
  List<_TripTarget> _tripTargets(BudgetRepository budget, {int? includeId}) {
    final trips = context.read<TripRepository>().trips;
    final byId = {for (final t in trips) t.id: t};
    final monthStart = budget.month;
    final monthEnd = DateTime(monthStart.year, monthStart.month + 1, 0);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    bool relevant(Trip t) {
      if (t.id == includeId) return true;
      final a = parseDate(t.startDate);
      final b = parseDate(t.endDate) ?? a;
      if (a == null || b == null) return true;
      // Перепутанные даты (конец раньше начала) не должны прятать поездку.
      final lo = a.isBefore(b) ? a : b;
      final hi = a.isBefore(b) ? b : a;
      final overlaps = !hi.isBefore(monthStart) && !lo.isAfter(monthEnd);
      return overlaps || !hi.isBefore(today);
    }

    final targets = <_TripTarget>[];
    for (final t in trips) {
      // Ещё не сохранённую на сервере поездку пропускаем: тратам некуда лечь.
      if (t.isGroup || (t.id < 0 && !LocalLedger.owns(t.id))) continue;
      final parent = t.parentId == null ? null : byId[t.parentId];
      if (!relevant(t) && !(parent != null && relevant(parent))) continue;
      targets.add(_TripTarget(trip: t, parent: parent));
    }
    targets.sort((a, b) => (a.trip.startDate ?? '').compareTo(b.trip.startDate ?? ''));
    return targets;
  }

  _TripTarget? _targetById(List<_TripTarget> targets, int id) {
    for (final t in targets) {
      if (t.trip.id == id) return t;
    }
    return null;
  }

  /// Записать трату в поездку (в выбранный город).
  Future<void> _saveToTrip(_ExpenseForm result, List<_TripTarget> targets) async {
    final target = _targetById(targets, result.tripId!);
    if (target == null) return;
    await context.read<BudgetRepository>().addTripExpense(
      trip: target.trip,
      parent: target.parent,
      amountCents: result.amountCents,
      amount: result.amount,
      date: result.date,
      category: result.tripCategory,
      note: result.combinedNote,
    );
    _syncTrips(target.trip.id);
  }

  /// Экран поездок держит свой кэш трат — после правки из бюджета
  /// обновляем его, чтобы суммы там не отставали.
  void _syncTrips(int tripId) {
    if (!mounted || LocalLedger.owns(tripId)) return;
    final trips = context.read<TripRepository>();
    final rootId = trips.tripById(tripId)?.parentId ?? tripId;
    trips.refresh().then((_) => trips.loadTree(rootId, forceRefresh: true));
  }

  Future<void> _editTripSpending(TripSpending spending) async {
    final repo = context.read<BudgetRepository>();
    final targets = _tripTargets(repo, includeId: spending.tripId);
    if (LocalLedger.owns(spending.tripId)) targets.removeWhere((t) => !LocalLedger.owns(t.trip.id));

    final result = await showModalBottomSheet<_ExpenseForm>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.sheet,
      builder: (_) => _ExpenseSheet(repo: repo, initialTrip: spending, tripTargets: targets),
    );
    if (result == null || !mounted) return;

    if (LocalLedger.owns(spending.tripId) && result.tripId != spending.tripId) {
      _moveLocal(repo, spending.expense.id, result);
      return;
    }
    if (result.tripId == null) {
      // Трату вынесли из поездки в обычный бюджет месяца.
      await repo.removeTripExpense(spending);
      await repo.addExpense(
        amount: result.amount,
        date: result.date,
        categoryId: result.categoryId,
        merchant: result.merchant.isEmpty ? null : result.merchant,
        note: result.note.isEmpty ? null : result.note,
      );
      _syncTrips(spending.tripId);
      return;
    }
    if (result.tripId != spending.tripId) {
      // Перенесли в другой город или поездку.
      await repo.removeTripExpense(spending);
      _syncTrips(spending.tripId);
      if (!mounted) return;
      await _saveToTrip(result, targets);
      return;
    }
    await repo.updateTripExpense(
      spending,
      amount: result.amount,
      amountCents: result.amountCents,
      category: result.tripCategory,
      note: result.combinedNote,
      date: result.date,
    );
    _syncTrips(spending.tripId);
  }

  Future<void> _addExpense({int? categoryId, String? merchant}) async {
    final repo = context.read<BudgetRepository>();
    final targets = _tripTargets(repo);

    final result = await showModalBottomSheet<_ExpenseForm>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.sheet,
      builder: (_) => _ExpenseSheet(
        repo: repo,
        presetCategoryId: categoryId,
        presetMerchant: merchant,
        // Месяц открыт не текущий — логичнее подставить его первое число,
        // чем сегодняшнюю дату из другого месяца.
        initialDate: _defaultDate(repo),
        tripTargets: targets,
      ),
    );
    if (result == null || !mounted) return;

    setState(() {
      _filter = null;
      _day = null;
      _allDays = false;
      _analytics = false;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
    if (result.tripId != null) {
      await _saveToTrip(result, targets);
      return;
    }

    await repo.addExpense(
      amount: result.amount,
      date: result.date,
      categoryId: result.categoryId,
      merchant: result.merchant.isEmpty ? null : result.merchant,
      note: result.note.isEmpty ? null : result.note,
    );
  }

  DateTime _defaultDate(BudgetRepository repo) {
    final now = DateTime.now();
    final sameMonth = repo.month.year == now.year && repo.month.month == now.month;
    return sameMonth ? now : DateTime(repo.month.year, repo.month.month);
  }

  Future<void> _editExpense(Expense expense) async {
    final repo = context.read<BudgetRepository>();
    final targets = _tripTargets(repo);
    if (LocalLedger.owns(expense.id)) targets.removeWhere((t) => !LocalLedger.owns(t.trip.id));

    final result = await showModalBottomSheet<_ExpenseForm>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.sheet,
      builder: (_) => _ExpenseSheet(repo: repo, initial: expense, tripTargets: targets),
    );
    if (result == null || !mounted) return;

    if (result.tripId != null) {
      // Обычную трату отнесли к поездке — переносим её туда.
      if (LocalLedger.owns(expense.id)) {
        _moveLocal(repo, expense.id, result);
        return;
      }
      await repo.removeExpense(expense);
      if (!mounted) return;
      await _saveToTrip(result, targets);
      return;
    }
    await repo.updateExpense(
      expense,
      amount: result.amount,
      amountCents: result.amountCents,
      categoryId: result.categoryId,
      merchant: result.merchant,
      note: result.note,
      date: result.date,
    );
  }

  void _moveLocal(BudgetRepository repo, int id, _ExpenseForm form) {
    repo.session.ledger.move(
      id,
      tripId: form.tripId,
      date: ymd(form.date),
      amount: form.amount,
      amountCents: form.amountCents,
      categoryId: form.categoryId,
      category: form.tripCategory,
      merchant: form.merchant,
      note: form.tripId == null ? form.note : form.combinedNote,
    );
  }

  Future<void> _addCategory() async {
    final result = await showDialog<_CategoryForm>(context: context, builder: (_) => const _CategoryDialog());
    if (result == null || !mounted) return;

    await context.read<BudgetRepository>().addCategory(result.name, emoji: result.emoji, planMonthly: result.plan);
  }

  void _categoryMenu(BudgetCategory category) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.sheet,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(Icons.edit_outlined, color: AppColors.gold),
              title: const Text('Изменить категорию'),
              subtitle: const Text('Общий план на все месяцы'),
              onTap: () async {
                Navigator.pop(sheetContext);
                final result = await showDialog<_CategoryForm>(
                  context: context,
                  builder: (_) =>
                      _CategoryDialog(initial: context.read<BudgetRepository>().categoryById(category.id)),
                );
                if (result == null || !mounted) return;
                await context.read<BudgetRepository>().updateCategory(
                  category,
                  name: result.name,
                  emoji: result.emoji,
                  planMonthly: result.plan,
                );
              },
            ),
            ListTile(
              leading: Icon(Icons.delete_outline, color: AppColors.red),
              title: const Text('Удалить категорию'),
              onTap: () async {
                Navigator.pop(sheetContext);
                final ok = await confirmDelete(context, 'Категория «${category.name}»');
                if (!ok || !mounted) return;
                await context.read<BudgetRepository>().removeCategory(category);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _clearMonth() async {
    final repo = context.read<BudgetRepository>();
    final ok = await confirmDelete(
      context,
      'Все траты за ${monthNames[repo.month.month - 1].toLowerCase()} ${repo.month.year}. '
      'Категории и планы останутся.',
    );
    if (!ok || !mounted) return;
    await repo.clearMonth();
  }
}

// ─── Форма траты ──────────────────────────────────────────────────────

class _ExpenseForm {
  final int amount;
  final int? amountCents;
  final DateTime date;
  final int? categoryId;
  final String merchant;
  final String note;

  /// Поездка или город, куда записать трату. null — обычный бюджет.
  final int? tripId;

  /// Статья траты в поездке: «Жильё», «Еда»…
  final String tripCategory;

  const _ExpenseForm({
    required this.amount,
    this.amountCents,
    required this.date,
    this.categoryId,
    this.merchant = '',
    this.note = '',
    this.tripId,
    this.tripCategory = '',
  });

  /// У трат поездки нет поля «где» — оно уходит в комментарий, как на сайте.
  String get combinedNote => [merchant, note].where((s) => s.trim().isNotEmpty).join(' · ');
}

/// Куда можно отнести трату: поездка или город многогородней поездки.
class _TripTarget {
  final Trip trip;
  final Trip? parent;

  const _TripTarget({required this.trip, this.parent});

  String get label => parent == null ? trip.name : '${parent!.name} · ${trip.name}';
  String get emoji => parent?.emoji ?? trip.emoji;
}

/// Ввод траты: сумма, дата, категория, место и комментарий.
///
/// Шторка, а не диалог: на телефоне под ней остаётся клавиатура, и поля
/// не прыгают. Сумма в фокусе сразу — с неё всегда и начинают.
class _ExpenseSheet extends StatefulWidget {
  final BudgetRepository repo;
  final Expense? initial;

  /// Правим трату поездки, а не обычную.
  final TripSpending? initialTrip;

  final int? presetCategoryId;
  final String? presetMerchant;
  final DateTime? initialDate;

  /// Поездки и города, к которым можно отнести трату.
  final List<_TripTarget> tripTargets;

  const _ExpenseSheet({
    required this.repo,
    this.initial,
    this.initialTrip,
    this.presetCategoryId,
    this.presetMerchant,
    this.initialDate,
    this.tripTargets = const [],
  });

  @override
  State<_ExpenseSheet> createState() => _ExpenseSheetState();
}

class _ExpenseSheetState extends State<_ExpenseSheet> {
  bool get _refund => widget.initialTrip?.expense.isRefund ?? false;
  bool _invalidRefund = false;

  late final _amount = TextEditingController(
    text: widget.initial != null
        ? editableMoney(widget.initial!.cents)
        : widget.initialTrip != null
        ? editableMoney(widget.initialTrip!.expense.cents.abs())
        : '',
  );
  late final _merchant = TextEditingController(text: widget.initial?.merchant ?? widget.presetMerchant ?? '');
  late final _note = TextEditingController(text: widget.initial?.note ?? widget.initialTrip?.expense.note ?? '');

  late int? _categoryId = widget.initial?.categoryId ?? widget.presetCategoryId;
  late DateTime _date =
      parseDate(widget.initial?.date) ??
      parseDate(widget.initialTrip?.expense.date) ??
      widget.initialDate ??
      DateTime.now();

  late int? _tripId = widget.initialTrip?.tripId;
  bool get _local => LocalLedger.owns(_tripId ?? widget.initial?.id ?? widget.initialTrip?.tripId ?? 0);
  late String _tripCategory = widget.initialTrip?.expense.category ?? '';

  static const _tripPresets = [
    ('🏨', 'Жильё'),
    ('✈️', 'Дорога'),
    ('🍽️', 'Еда'),
    ('🎟️', 'Развлечения'),
    ('🚕', 'Транспорт'),
    ('🛍️', 'Покупки'),
  ];

  List<String> _hints = const [];

  @override
  void dispose() {
    _amount.dispose();
    _merchant.dispose();
    _note.dispose();
    super.dispose();
  }

  void _onMerchantChanged(String value) {
    setState(() => _hints = value.trim().isEmpty ? const [] : widget.repo.merchantHints(value));
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(math.min(now.year - 3, _date.year)),
      lastDate: DateTime(math.max(now.year + 1, _date.year), 12, 31),
    );
    if (picked != null) setState(() => _date = picked);
  }

  void _submit() {
    // Знак возврата задаёт исходная операция.
    final value = parseMoneyCents(_amount.text);
    if (value == null || value <= 0) {
      if (_refund) setState(() => _invalidRefund = true);
      return;
    }
    final cents = _refund ? -value : value;
    if (!_local && cents % 100 != 0) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Для синхронизации укажите целые рубли')));
      return;
    }

    Navigator.pop(
      context,
      _ExpenseForm(
        amount: (cents / 100).round(),
        amountCents: _local ? cents : null,
        date: _date,
        categoryId: _categoryId,
        merchant: _merchant.text.trim(),
        note: _note.text.trim(),
        tripId: _tripId,
        tripCategory: _tripCategory,
      ),
    );
  }

  Widget _chip({required String text, required bool selected, required VoidCallback onTap, bool accent = false}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          gradient: selected && !accent ? AppColors.goldGradient : null,
          color: selected ? (accent ? AppColors.blue.withValues(alpha: 0.22) : null) : AppColors.bg,
          border: Border.all(color: selected ? (accent ? AppColors.blue : Colors.transparent) : AppColors.border),
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        child: Text(
          text,
          style: TextStyle(
            color: selected ? (accent ? AppColors.blue : AppColors.bg) : AppColors.text,
            fontSize: 12.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }

  /// Куда записать: обычный бюджет или поездка с городом.
  Widget _buildTripPicker() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 16),
        Text('ПОЕЗДКА', style: kEyebrowStyle),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _chip(text: 'Без поездки', selected: _tripId == null, onTap: () => setState(() => _tripId = null)),
            ...widget.tripTargets.map(
              (t) => _chip(
                text: '${t.emoji} ${t.label}',
                selected: _tripId == t.trip.id,
                accent: true,
                onTap: () => setState(() => _tripId = t.trip.id),
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// Статьи поездки вместо категорий месяца: у поездки свой план.
  Widget _buildTripCategories() {
    final presets = _tripPresets.map((p) => p.$2).toSet();
    final custom = _tripCategory.trim();
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        ..._tripPresets.map(
          (p) => _chip(
            text: '${p.$1} ${p.$2}',
            selected: _tripCategory == p.$2,
            onTap: () => setState(() => _tripCategory = _tripCategory == p.$2 ? '' : p.$2),
          ),
        ),
        if (custom.isNotEmpty && !presets.contains(custom))
          _chip(text: custom, selected: true, onTap: () => setState(() => _tripCategory = '')),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final categories = widget.repo.categories;

    return Padding(
      padding: EdgeInsets.only(left: 20, right: 20, top: 20, bottom: MediaQuery.viewInsetsOf(context).bottom + 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _refund
                  ? 'Изменить возврат'
                  : widget.initial == null && widget.initialTrip == null
                  ? 'Новая трата'
                  : 'Изменить трату',
              style: TextStyle(color: AppColors.text, fontSize: 17, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 18),

            // Сумма крупно: это главное поле, и в него же попадает фокус.
            TextField(
              controller: _amount,
              autofocus: true,
              keyboardType: TextInputType.numberWithOptions(decimal: _local),
              inputFormatters: _refund ? [FilteringTextInputFormatter.deny(RegExp(r'^\s*[-−]'))] : null,
              decoration: InputDecoration(
                hintText: '0',
                prefixText: _refund ? '−' : null,
                errorText: _invalidRefund ? 'Укажи сумму возврата больше нуля' : null,
                suffixText: '₽',
                suffixStyle: TextStyle(color: AppColors.textDim, fontSize: 20),
              ),
              style: TextStyle(color: AppColors.gold, fontSize: 30, fontWeight: FontWeight.w800),
              onChanged: (_) {
                if (_invalidRefund) setState(() => _invalidRefund = false);
              },
              onSubmitted: (_) => _submit(),
            ),

            // Обычный бюджет принимает только расходы. Перенос в него
            // удалил бы исходный возврат до отказа в создании новой строки.
            if (_refund)
              Text('Поездка · ${widget.initialTrip!.tripName}', style: TextStyle(color: AppColors.textDim))
            else if (widget.tripTargets.isNotEmpty)
              _buildTripPicker(),
            if (_local)
              Text('Из выписки · бюджет аккаунта', style: TextStyle(color: AppColors.textDim, fontSize: 12)),

            const SizedBox(height: 16),
            Text(_tripId == null ? 'КАТЕГОРИЯ' : 'НА ЧТО', style: kEyebrowStyle),
            const SizedBox(height: 8),
            if (_tripId != null)
              _buildTripCategories()
            else if (categories.isEmpty)
              Text(
                'Категорий пока нет — трату можно записать и без неё',
                style: TextStyle(color: AppColors.textDim, fontSize: 12.5),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: categories.map((c) {
                  final selected = _categoryId == c.id;
                  return GestureDetector(
                    onTap: () => setState(() => _categoryId = selected ? null : c.id),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        gradient: selected ? AppColors.goldGradient : null,
                        color: selected ? null : AppColors.bg,
                        border: Border.all(color: selected ? Colors.transparent : AppColors.border),
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                      child: Text(
                        '${c.emoji} ${c.name}',
                        style: TextStyle(
                          color: selected ? AppColors.bg : AppColors.text,
                          fontSize: 12.5,
                          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),

            const SizedBox(height: 16),
            TextField(
              controller: _merchant,
              onChanged: _onMerchantChanged,
              decoration: const InputDecoration(
                hintText: 'Где — магазин, кафе, сервис',
                prefixIcon: Icon(Icons.storefront_outlined, size: 19),
              ),
              style: TextStyle(color: AppColors.text),
            ),
            // Подсказки из истории: чаще всего тратят там же, где и вчера.
            if (_hints.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: _hints
                    .map(
                      (h) => GestureDetector(
                        onTap: () => setState(() {
                          _merchant.text = h;
                          _hints = const [];
                        }),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: AppColors.bg,
                            border: Border.all(color: AppColors.border),
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                          ),
                          child: Text(h, style: TextStyle(color: AppColors.textDim, fontSize: 12)),
                        ),
                      ),
                    )
                    .toList(),
              ),
            ],

            const SizedBox(height: 10),
            TextField(
              controller: _note,
              decoration: const InputDecoration(
                hintText: 'Комментарий',
                prefixIcon: Icon(Icons.notes_outlined, size: 19),
              ),
              style: TextStyle(color: AppColors.text),
              onSubmitted: (_) => _submit(),
            ),

            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: _pickDate,
              icon: const Icon(Icons.event_outlined, size: 18),
              label: Text(_dateLabel()),
            ),

            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _submit,
                child: Text(widget.initial == null && widget.initialTrip == null ? 'Добавить трату' : 'Сохранить'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _dateLabel() {
    final now = DateTime.now();
    if (_date.year == now.year && _date.month == now.month && _date.day == now.day) {
      return 'Сегодня';
    }
    return '${_date.day} ${monthNames[_date.month - 1].toLowerCase()} ${_date.year}';
  }
}

// ─── Форма категории ──────────────────────────────────────────────────

class _CategoryForm {
  final String name;
  final String emoji;
  final int plan;

  const _CategoryForm({required this.name, required this.emoji, required this.plan});
}

class _CategoryDialog extends StatefulWidget {
  final BudgetCategory? initial;

  const _CategoryDialog({this.initial});

  @override
  State<_CategoryDialog> createState() => _CategoryDialogState();
}

class _CategoryDialogState extends State<_CategoryDialog> {
  late final _name = TextEditingController(text: widget.initial?.name ?? '');
  late final _plan = TextEditingController(
    text: (widget.initial?.planMonthly ?? 0) > 0 ? '${widget.initial!.planMonthly}' : '',
  );
  late String _emoji = widget.initial?.emoji ?? '💰';

  static const _emojis = ['🛒', '🍽️', '🚕', '🏠', '💊', '👕', '🎬', '📚', '🎁', '💇', '🐾', '💰'];

  @override
  void dispose() {
    _name.dispose();
    _plan.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    Navigator.pop(context, _CategoryForm(name: name, emoji: _emoji, plan: int.tryParse(_plan.text.trim()) ?? 0));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      backgroundColor: AppColors.sheet,
      title: Text(
        widget.initial == null ? 'Новая категория' : 'Изменить категорию',
        style: TextStyle(color: AppColors.text, fontSize: 17),
      ),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _name,
              autofocus: true,
              decoration: const InputDecoration(hintText: 'Название'),
              style: TextStyle(color: AppColors.text),
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 14),
            Text('ЗНАЧОК', style: kEyebrowStyle),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _emojis.map((e) {
                final selected = e == _emoji;
                return GestureDetector(
                  onTap: () => setState(() => _emoji = e),
                  child: Container(
                    height: 38,
                    width: 38,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: selected ? AppColors.goldWash(0.2) : AppColors.bg,
                      border: Border.all(color: selected ? AppColors.gold : AppColors.border),
                      borderRadius: BorderRadius.circular(AppRadius.small),
                    ),
                    child: Text(e, style: const TextStyle(fontSize: 18)),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _plan,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(hintText: 'План на месяц, ₽ — необязательно'),
              style: TextStyle(color: AppColors.text),
              onSubmitted: (_) => _submit(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text('Отмена', style: TextStyle(color: AppColors.textDim)),
        ),
        FilledButton(onPressed: _submit, child: Text(widget.initial == null ? 'Добавить' : 'Сохранить')),
      ],
    );
  }
}

class _CategoryBadge extends StatelessWidget {
  final String? emoji;
  final bool trip;
  final int? categoryId;
  const _CategoryBadge({this.emoji, this.categoryId, this.trip = false});

  @override
  Widget build(BuildContext context) {
    final color = trip
        ? AppColors.blue
        : categoryId == null
        ? AppColors.textDim
        : _categoryColor(categoryId!);
    final icon = trip
        ? Icons.flight_takeoff_rounded
        : switch (emoji) {
            '🛒' || '🛍️' => Icons.shopping_cart_outlined,
            '🥕' || '🍎' || '🥑' => Icons.local_grocery_store_outlined,
            '☕' || '☕️' => Icons.local_cafe_outlined,
            '🍔' || '🍕' => Icons.fastfood_outlined,
            '🎧' => Icons.headphones_outlined,
            '❤️' || '❤' => Icons.favorite_border_rounded,
            '🏡' => Icons.home_outlined,
            '🍽️' => Icons.restaurant_rounded,
            '🚕' => Icons.local_taxi_outlined,
            '🏠' => Icons.home_outlined,
            '💊' => Icons.medical_services_outlined,
            '👕' => Icons.checkroom_rounded,
            '🎬' => Icons.movie_outlined,
            '📚' => Icons.menu_book_outlined,
            '🎁' => Icons.redeem_rounded,
            '💇' => Icons.content_cut,
            '🐾' => Icons.pets_outlined,
            '💰' => Icons.savings_outlined,
            null || '' => Icons.receipt_long_outlined,
            _ => null,
          };
    return Container(
      height: 38,
      width: 38,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withValues(alpha: .13),
        borderRadius: BorderRadius.circular(AppRadius.small),
      ),
      child: icon == null
          ? Text(emoji!, style: const TextStyle(fontSize: 17))
          : Icon(icon, size: 19, color: color),
    );
  }
}
