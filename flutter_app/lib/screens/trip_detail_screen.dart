import 'trip_tools.dart';
import '../core/organizer.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/trip_repository.dart';
import '../core/local_ledger.dart';
import '../models/json.dart';
import '../models/trip.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/planner.dart';
import '../widgets/trip_postcard.dart';

part 'trip_days.dart';

/// Экран поездки: сколько заложено, сколько ушло и на что.
///
/// Многогородняя поездка (на сервере — группа) показывается как на сайте:
/// сверху сводка по статьям за всю поездку, ниже — каждый город со своим
/// планом и тратами. У обычной поездки траты разбиваются по городам из
/// поля «город», если оно заполнено, иначе — по датам.
class TripDetailScreen extends StatefulWidget {
  final int tripId;

  final bool startExpense;
  const TripDetailScreen({super.key, required this.tripId, this.startExpense = false});

  @override
  State<TripDetailScreen> createState() => _TripDetailScreenState();
}

class _TripDetailScreenState extends State<TripDetailScreen> {
  bool _busy = false;
  int _tab = 0;
  String? _selectedDay;
  final _routeKey = GlobalKey();
  final _expenseKey = GlobalKey();

  void _show(int tab, {String? day}) {
    setState(() {
      _tab = tab;
      if (day != null) _selectedDay = day;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final target = (tab == 0 ? _routeKey : _expenseKey).currentContext;
      if (target != null) {
        Scrollable.ensureVisible(
          target,
          alignment: .16,
          duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 240),
        );
      }
    });
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    Organizer.watch.removeListener(_changed);
    super.dispose();
  }

  /// Свёрнутые города — их траты спрятаны, виден только заголовок.
  final Set<String> _collapsed = {};

  @override
  void initState() {
    super.initState();
    Organizer.watch.addListener(_changed);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final repo = context.read<TripRepository>();
      final load = repo.loadTree(widget.tripId);
      if (widget.startExpense) {
        final trip = repo.tripById(widget.tripId);
        if (trip == null) return;
        if (trip.isGroup && repo.citiesOf(trip.id).isEmpty) await load;
        if (mounted) await _addExpense(trip, trip.isGroup ? repo.citiesOf(trip.id) : []);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final repo = context.watch<TripRepository>();
    final trip = repo.tripById(widget.tripId);

    if (trip == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const EmptyHint(emoji: '🧳', text: 'Поездка не найдена'),
      );
    }

    final cities = trip.isGroup ? repo.citiesOf(trip.id) : const <Trip>[];
    final expenses = repo.expensesOfTree(trip);
    final reserved = expenses.where((e) => !e.isPaid).fold<int>(0, (n, e) => n + (e.plannedAmount ?? 0));
    final summary = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TripPostcard(
          destination: trip.name,
          tripId: trip.id,
          compact: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              TripOverview(
                schedule: TripSchedule(trip, DateTime.now()),
                cities: cities,
                actualCents: expenses.fold<int>(0, (n, e) => n + e.cents),
                planned: repo.plannedOf(trip),
              ),
              if (reserved > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    'Запланировано ещё ${formatMoney(reserved)}',
                    style: TextStyle(color: AppColors.blue, fontWeight: FontWeight.w600),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
    final route = TripTools(
      trip,
      key: _routeKey,
      focus: _selectedDay,
      onDay: (day) => _show(1, day: day),
    );
    final packing = TripTools(trip, packing: true);
    final costs = _TripDays(
      trip: trip,
      cities: cities,
      rows: expenses,
      date: _selectedDay,
      key: _expenseKey,
      tile: _buildExpenseTile,
      dayLabel: _dayLabel,
      onAdd: (d) => _addExpense(trip, cities, date: d),
      onDate: (day) => setState(() => _selectedDay = day),
      route: (day) => _show(0, day: day),
    );
    final breakdown = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (expenses.any((e) => e.isPaid)) ...[
          const SizedBox(height: 12),
          if (MediaQuery.sizeOf(context).width < 860 &&
              expenses.where((e) => e.isPaid).map((e) => e.category).toSet().length > 3)
            ExpansionTile(title: const Text('Структура расходов'), children: [_buildCategories(expenses)])
          else
            _buildCategories(expenses),
        ],
      ],
    );
    final ledger = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          runSpacing: 10,
          spacing: 8,
          children: [
            Text(trip.isGroup ? 'Города' : 'Все траты', style: AppText.display(23)),
            if (!trip.isGroup || cities.isNotEmpty)
              FilledButton.icon(
                onPressed: () => _addExpense(trip, cities),
                icon: const Icon(Icons.add_rounded, size: 20),
                label: Text('Добавить трату', style: TextStyle(fontFamily: AppTheme.spec.bodyFont)),
                style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13)),
              ),
          ],
        ),
        if (trip.isGroup)
          ..._buildCityBlocks(repo, trip, cities)
        else if (expenses.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: PlannerPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.receipt_long_outlined, size: 30, color: AppColors.gold),
                  const SizedBox(height: 14),
                  Text('Трат пока нет', style: AppText.display(21)),
                  const SizedBox(height: 6),
                  Text(
                    'Добавь стоимость билетов или жилья. План и оплату можно записать отдельно.',
                    style: TextStyle(color: AppColors.textDim),
                  ),
                ],
              ),
            ),
          )
        else
          ..._buildSingleTrip(expenses),
        if (!LocalLedger.owns(trip.id))
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _busy ? null : () => _addCity(trip),
                icon: const Icon(Icons.add_location_alt_outlined, size: 20),
                label: Text('Добавить город', style: TextStyle(fontFamily: AppTheme.spec.bodyFont)),
              ),
            ),
          ),
      ],
    );

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            TripSymbol(trip.emoji, size: 20),
            const SizedBox(width: 9),
            Flexible(
              child: Text(
                trip.name,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        actions: [
          if (_busy)
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 14),
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.gold),
              ),
            ),
          IconButton(
            tooltip: 'Изменить поездку',
            icon: Icon(Icons.edit_outlined, color: AppColors.textDim),
            onPressed: () => _editTrip(trip),
          ),
          if (LocalLedger.owns(trip.id))
            Tooltip(
              message: 'Поездка из бюджета аккаунта',
              child: Icon(Icons.cloud_outlined, color: AppColors.textDim, size: 19),
            )
          else
            IconButton(
              tooltip: 'Добавить город',
              icon: Icon(Icons.add_location_alt_outlined, color: AppColors.textDim),
              onPressed: _busy ? null : () => _addCity(trip),
            ),
          IconButton(
            tooltip: 'Добавить трату',
            icon: Icon(Icons.add, color: AppColors.gold),
            onPressed: () => _addExpense(trip, cities),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1200),
            child: RefreshIndicator(
              color: AppColors.gold,
              backgroundColor: AppColors.sheet,
              onRefresh: () => repo.loadTree(trip.id, forceRefresh: true),
              child: LayoutBuilder(
                builder: (context, box) {
                  final wide = box.maxWidth >= 860;
                  final inset = wide ? 30.0 : 16.0;

                  final sections = wide ? ['Все траты', 'По дням'] : ['Маршрут', 'Расходы', 'Сборы'];
                  final tabs = Material(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(AppRadius.medium),
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Row(
                        children: [
                          for (final (index, name) in sections.indexed)
                            Expanded(
                              child: Semantics(
                                selected: _tab == index,
                                child: TextButton(
                                  onPressed: () => setState(() => _tab = index),
                                  style: TextButton.styleFrom(
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(AppRadius.small),
                                    ),
                                    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 3),
                                    foregroundColor: index == _tab ? AppColors.onGold : AppColors.textDim,
                                    backgroundColor: index == _tab ? AppColors.gold : null,
                                  ),
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                  return ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.fromLTRB(inset, 12, inset, 32),
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          summary,
                          const SizedBox(height: 16),
                          if (wide)
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  flex: 10,
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.stretch,
                                    children: [route, const SizedBox(height: 16), packing],
                                  ),
                                ),
                                const SizedBox(width: 20),
                                Expanded(
                                  flex: 11,
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.stretch,
                                    children: [
                                      tabs,
                                      const SizedBox(height: 14),
                                      if (_tab == 1) costs else ledger,
                                      breakdown,
                                    ],
                                  ),
                                ),
                              ],
                            )
                          else ...[
                            tabs,
                            const SizedBox(height: 14),
                            if (_tab == 2)
                              packing
                            else if (_tab == 1) ...[
                              costs,
                              breakdown,
                            ] else ...[
                              route,
                              breakdown,
                              const SizedBox(height: 16),
                              ledger,
                            ],
                          ],
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Сводка по статьям за всю поездку: куда ушли деньги.
  Widget _buildCategories(List<TripExpense> expenses) {
    final sums = <String, int>{};
    for (final e in expenses.where((e) => e.isPaid)) {
      final key = e.category.trim().isEmpty ? 'Прочее' : e.category.trim();
      sums[key] = (sums[key] ?? 0) + e.cents;
    }
    final entries = sums.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final colors = [AppColors.blue, AppColors.gold, AppColors.green, AppColors.red];
    final total = entries.fold<int>(0, (sum, e) => sum + e.value);

    return PlannerPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('По категориям', style: AppText.display(21)),
          const SizedBox(height: 8),
          ...entries.indexed.map((item) {
            final (i, e) = item;
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(e.key, style: TextStyle(color: AppColors.text, fontSize: 13.5)),
                      ),
                      Expanded(
                        child: Text(
                          '${formatCents(e.value)}  ·  ${(e.value * 100 / total).round()}%',
                          textAlign: TextAlign.end,
                          style: TextStyle(color: AppColors.textDim, fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      value: e.value / total,
                      minHeight: 4,
                      backgroundColor: AppColors.bg,
                      valueColor: AlwaysStoppedAnimation(colors[i % colors.length]),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  // ─── Города ─────────────────────────────────────────────────────────

  List<Widget> _buildCityBlocks(TripRepository repo, Trip group, List<Trip> cities) {
    final direct = repo.expensesOf(group.id);
    return [
      if (cities.isEmpty)
        Padding(
          padding: EdgeInsets.only(top: 30),
          child: Text(
            'В поездке пока нет городов.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textDim, fontSize: 14, height: 1.6),
          ),
        ),
      for (final city in cities)
        _buildCityBlock(
          key: 'trip-${city.id}',
          title: city.name,
          emoji: city.emoji,
          dates: city.dateLabel,
          plan: city.plannedTotal,
          expenses: repo.expensesOf(city.id),
          onMenu: () => _cityMenu(city),
          onEdit: () => _editCity(city),
        ),
      // Траты, записанные на саму группу (так умеет сайт), не теряем.
      if (direct.isNotEmpty)
        _buildCityBlock(key: 'direct', title: 'Без города', emoji: '🧳', dates: '', plan: 0, expenses: direct),
    ];
  }

  /// Обычная поездка: города берутся из поля «город» у трат.
  List<Widget> _buildSingleTrip(List<TripExpense> expenses) {
    final cities = <String, List<TripExpense>>{};
    for (final e in expenses) {
      cities.putIfAbsent(e.city.trim(), () => []).add(e);
    }
    final named = cities.keys.where((k) => k.isNotEmpty).toList();
    if (named.isEmpty) {
      return _groupByDate(expenses).entries.map((e) => _buildDay(e.key, e.value)).toList();
    }
    return [
      for (final name in [...named, if (cities.containsKey('')) ''])
        _buildCityBlock(
          key: 'name-$name',
          title: name.isEmpty ? 'Без города' : name,
          emoji: name.isEmpty ? '🧳' : '📍',
          dates: '',
          plan: 0,
          expenses: cities[name]!,
        ),
    ];
  }

  Widget _buildCityBlock({
    required String key,
    required String title,
    required String emoji,
    required String dates,
    required int plan,
    required List<TripExpense> expenses,
    VoidCallback? onMenu,
    VoidCallback? onEdit,
  }) {
    final spent = expenses.fold<int>(0, (sum, e) => sum + e.cents);
    final over = plan > 0 && spent > plan * 100;
    final collapsed = _collapsed.contains(key);
    final subtitle = [
      if (dates.isNotEmpty) dates,
      // Свёрнутый город всё равно говорит, сколько в нём трат.
      if (collapsed && expenses.isNotEmpty) _expensesLabel(expenses.length),
    ].join('  ·  ');

    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(AppRadius.small),
            // Нажатие сворачивает траты города, долгое — меню.
            onTap: () => setState(() => collapsed ? _collapsed.remove(key) : _collapsed.add(key)),
            onLongPress: onMenu,
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
              decoration: cardDecoration(highlighted: true),
              child: Column(
                children: [
                  Row(
                    children: [
                      Icon(
                        collapsed ? Icons.chevron_right : Icons.expand_more,
                        size: 20,
                        color: AppColors.textDim,
                      ),
                      const SizedBox(width: 4),
                      TripSymbol(emoji, size: 18),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: TextStyle(color: AppColors.text, fontSize: 15.5, fontWeight: FontWeight.w700),
                            ),
                            if (subtitle.isNotEmpty)
                              Text(subtitle, style: TextStyle(color: AppColors.textDim, fontSize: 12)),
                          ],
                        ),
                      ),
                      if (onEdit != null)
                        IconButton(
                          tooltip: 'Изменить город',
                          visualDensity: VisualDensity.compact,
                          icon: Icon(Icons.edit_outlined, size: 17, color: AppColors.textDim),
                          onPressed: onEdit,
                        ),
                      if (onMenu != null)
                        IconButton(
                          tooltip: 'Действия с городом',
                          visualDensity: VisualDensity.compact,
                          icon: Icon(Icons.more_vert, size: 18, color: AppColors.textDim),
                          onPressed: onMenu,
                        )
                      else
                        const SizedBox(width: 8),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.only(left: 28, right: 10, top: 4),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        plan > 0 ? '${formatCents(spent)} из ${formatMoney(plan)}' : formatCents(spent),
                        style: TextStyle(
                          color: over ? AppColors.red : AppColors.text,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  if (plan > 0) ...[
                    const SizedBox(height: 9),
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: LinearProgressIndicator(
                          value: (spent / (plan * 100)).clamp(0.0, 1.0),
                          minHeight: 4,
                          backgroundColor: AppColors.bg,
                          valueColor: AlwaysStoppedAnimation(over ? AppColors.red : AppColors.gold),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (collapsed)
            const SizedBox.shrink()
          else if (expenses.isEmpty)
            Padding(
              padding: EdgeInsets.fromLTRB(4, 10, 4, 0),
              child: Text('нет трат по этому городу', style: TextStyle(color: AppColors.textDim, fontSize: 12.5)),
            )
          else
            ..._groupByDate(expenses).entries.map((e) => _buildDay(e.key, e.value)),
        ],
      ),
    );
  }

  void _cityMenu(Trip city) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.sheet,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(Icons.edit_outlined, color: AppColors.gold),
              title: const Text('Изменить город'),
              onTap: () {
                Navigator.pop(sheetContext);
                _editCity(city);
              },
            ),
            ListTile(
              leading: Icon(Icons.call_split, color: AppColors.gold),
              title: const Text('Вынести в отдельную поездку'),
              onTap: () async {
                Navigator.pop(sheetContext);
                setState(() => _busy = true);
                final ok = await context.read<TripRepository>().ungroup(city);
                if (!mounted) return;
                setState(() => _busy = false);
                if (!ok) _showCityError();
              },
            ),
          ],
        ),
      ),
    );
  }

  static String _expensesLabel(int n) {
    final mod100 = n % 100;
    if (mod100 >= 11 && mod100 <= 14) return '$n трат';
    switch (n % 10) {
      case 1:
        return '$n трата';
      case 2:
      case 3:
      case 4:
        return '$n траты';
      default:
        return '$n трат';
    }
  }

  /// Название, даты и план города. Даты и план группы сервер и репозиторий
  /// пересчитают сами — из городов.
  Future<void> _editCity(Trip city) async {
    final result = await showDialog<_CityForm>(
      context: context,
      builder: (_) => _CityDialog(initial: city),
    );
    if (result == null || !mounted) return;

    await context.read<TripRepository>().updateTrip(
      city,
      name: result.name,
      plannedTotal: result.planned,
      startDate: result.startDate,
      endDate: result.endDate,
    );
  }

  /// Сама поездка. У многогородней даты и план складываются из городов,
  /// поэтому меняется только название.
  Future<void> _editTrip(Trip trip) async {
    final result = await showDialog<_CityForm>(
      context: context,
      builder: (_) => _CityDialog(
        initial: trip,
        title: 'Изменить поездку',
        nameOnly: trip.isGroup,
        hint: trip.isGroup ? 'Даты и план поездки складываются из её городов' : null,
      ),
    );
    if (result == null || !mounted) return;

    final repo = context.read<TripRepository>();
    if (trip.isGroup) {
      await repo.updateTrip(trip, name: result.name);
    } else {
      await repo.updateTrip(
        trip,
        name: result.name,
        plannedTotal: result.planned,
        startDate: result.startDate,
        endDate: result.endDate,
      );
    }
  }

  Future<void> _addCity(Trip trip) async {
    final result = await showDialog<_CityForm>(
      context: context,
      builder: (_) => _CityDialog(
        hint: trip.isGroup ? null : '«${trip.name}» станет первым городом, а поездка — многогородней',
      ),
    );
    if (result == null || !mounted) return;

    setState(() => _busy = true);
    final repo = context.read<TripRepository>();
    final groupId = await repo.addCity(
      trip,
      name: result.name,
      startDate: result.startDate,
      endDate: result.endDate,
      plannedTotal: result.planned,
    );
    if (!mounted) return;
    setState(() => _busy = false);

    if (groupId == null) {
      _showCityError();
      return;
    }
    await repo.loadTree(groupId, forceRefresh: true);
    if (!mounted) return;
    // Обычная поездка превратилась в город новой группы — открываем группу.
    if (groupId != widget.tripId) {
      Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => TripDetailScreen(tripId: groupId)));
    }
  }

  void _showCityError() {
    final error = context.read<TripRepository>().cityError;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Нужна связь с сервером${error == null ? '' : ': $error'}')));
  }

  // ─── Траты по дням ──────────────────────────────────────────────────

  /// Траты по датам, свежие сверху.
  Map<String, List<TripExpense>> _groupByDate(List<TripExpense> expenses) {
    final map = <String, List<TripExpense>>{};
    for (final e in expenses) {
      map.putIfAbsent(e.date, () => []).add(e);
    }
    final keys = map.keys.toList()..sort((a, b) => b.compareTo(a));
    return {for (final k in keys) k: map[k]!};
  }

  Widget _buildDay(String date, List<TripExpense> expenses) {
    final total = expenses.fold<int>(0, (sum, e) => sum + e.cents);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 18, 2, 8),
          child: Row(
            children: [
              Expanded(child: Text(_dayLabel(date), style: kEyebrowStyle)),
              Expanded(
                child: Text(
                  formatCents(total),
                  textAlign: TextAlign.end,
                  style: TextStyle(color: AppColors.textDim, fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
        ...expenses.map(_buildExpenseTile),
      ],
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
    return '${d.day} ${_months[d.month - 1]}';
  }

  Widget _buildExpenseTile(TripExpense expense) {
    final planned = expense.plannedAmount;

    return Dismissible(
      key: ValueKey('trip-expense-${expense.id}'),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        margin: const EdgeInsets.symmetric(vertical: 3),
        decoration: BoxDecoration(
          color: AppColors.red.withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(AppRadius.small),
        ),
        child: Icon(Icons.delete_outline, color: AppColors.red),
      ),
      onDismissed: (_) => context.read<TripRepository>().removeExpense(expense),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.small),
        onTap: () => _editExpense(expense),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 3),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: cardDecoration(),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      expense.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: AppColors.text, fontSize: 14.5),
                    ),
                    if (expense.note.isNotEmpty || expense.city.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        [
                          if (expense.city.isNotEmpty) expense.city,
                          if (expense.note.isNotEmpty) expense.note,
                        ].join('  ·  '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: AppColors.textDim, fontSize: 12),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      expense.isPaid ? formatCents(expense.cents) : '—',
                      style: TextStyle(
                        color: expense.isPaid ? AppColors.text : AppColors.textDim,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (planned != null && planned > 0)
                      Text(
                        'план ${formatMoney(planned)}',
                        style: TextStyle(color: AppColors.textDim, fontSize: 11),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _addExpense(Trip trip, List<Trip> cities, {DateTime? date}) async {
    if (trip.isGroup && cities.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Сначала добавь город — траты многогородней поездки живут в городах')),
      );
      return;
    }
    final result = await showModalBottomSheet<_TripExpenseForm>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.sheet,
      builder: (_) => _TripExpenseSheet(
        initialDate: date ?? _defaultDate(trip),
        cities: cities,
        local: LocalLedger.owns(trip.id),
      ),
    );
    if (result == null || !mounted) return;

    await context.read<TripRepository>().addExpense(
      result.tripId ?? trip.id,
      amount: result.amount,
      amountCents: result.amountCents,
      plannedAmount: result.planned,
      date: result.date,
      category: result.category,
      note: result.note,
      city: result.city,
    );
  }

  /// Сегодня, если поездка идёт сейчас, иначе — её первый день.
  DateTime _defaultDate(Trip trip) {
    final now = DateUtils.dateOnly(DateTime.now());
    final start = parseDate(trip.startDate);
    final end = parseDate(trip.endDate);
    if (start != null && end != null && !now.isBefore(start) && !now.isAfter(end)) {
      return now;
    }
    return start ?? now;
  }

  Future<void> _editExpense(TripExpense expense) async {
    final result = await showModalBottomSheet<_TripExpenseForm>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.sheet,
      builder: (_) => _TripExpenseSheet(initial: expense, local: LocalLedger.owns(expense.tripId)),
    );
    if (result == null || !mounted) return;

    await context.read<TripRepository>().updateExpense(
      expense,
      amount: result.amount,
      amountCents: result.amountCents,
      plannedAmount: result.planned,
      category: result.category,
      note: result.note,
      city: result.city,
    );
  }
}

class _TripExpenseForm {
  final int amount;
  final int? amountCents;
  final int? planned;
  final DateTime date;
  final String category;
  final String note;
  final String city;

  /// Город многогородней поездки, в который ложится трата.
  final int? tripId;

  const _TripExpenseForm({
    required this.amount,
    this.amountCents,
    required this.date,
    this.planned,
    this.category = '',
    this.note = '',
    this.city = '',
    this.tripId,
  });
}

/// Ввод траты поездки. Отдельно сумма факта и сумма плана: в поездке сначала
/// записывают, сколько собираются потратить, и только потом — сколько вышло.
class _TripExpenseSheet extends StatefulWidget {
  final TripExpense? initial;
  final DateTime? initialDate;

  /// Города многогородней поездки. Если не пусто — город выбирается
  /// из них, а не вписывается текстом.
  final List<Trip> cities;

  final bool local;
  const _TripExpenseSheet({this.initial, this.initialDate, this.cities = const [], required this.local});

  @override
  State<_TripExpenseSheet> createState() => _TripExpenseSheetState();
}

class _TripExpenseSheetState extends State<_TripExpenseSheet> {
  late final _amount = TextEditingController(
    text: (widget.initial?.cents ?? 0) > 0 ? editableMoney(widget.initial!.cents) : '',
  );
  late final _planned = TextEditingController(
    text: (widget.initial?.plannedAmount ?? 0) > 0 ? '${widget.initial!.plannedAmount}' : '',
  );
  late final _category = TextEditingController(text: widget.initial?.category ?? '');
  late final _note = TextEditingController(text: widget.initial?.note ?? '');
  late final _city = TextEditingController(text: widget.initial?.city ?? '');

  late DateTime _date = parseDate(widget.initial?.date) ?? widget.initialDate ?? DateTime.now();

  /// Выбранный город: по умолчанию тот, в чьи даты попадает трата.
  late int? _cityId = _cityForDate(_date);

  int? _cityForDate(DateTime date) {
    if (widget.cities.isEmpty) return null;
    final day = ymd(date);
    for (final c in widget.cities) {
      final from = c.startDate ?? '';
      final to = c.endDate ?? from;
      if (from.isNotEmpty && day.compareTo(from) >= 0 && day.compareTo(to) <= 0) return c.id;
    }
    return widget.cities.first.id;
  }

  static const _presets = [
    (Icons.hotel_rounded, 'Жильё'),
    (Icons.flight_takeoff_rounded, 'Дорога'),
    (Icons.restaurant_rounded, 'Еда'),
    (Icons.confirmation_number_outlined, 'Развлечения'),
    (Icons.local_taxi_outlined, 'Транспорт'),
    (Icons.shopping_bag_outlined, 'Покупки'),
  ];

  @override
  void dispose() {
    _amount.dispose();
    _planned.dispose();
    _category.dispose();
    _note.dispose();
    _city.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: _date.isBefore(DateTime(now.year - 3)) ? _date : DateTime(now.year - 3),
      lastDate: _date.isAfter(DateTime(now.year + 5)) ? _date : DateTime(now.year + 5),
    );
    if (picked != null && mounted) {
      setState(() {
        _date = picked;
        _cityId = _cityForDate(picked);
      });
    }
  }

  void _submit() {
    final cents = _amount.text.trim().isEmpty ? 0 : parseMoneyCents(_amount.text);
    if (cents == null || (!widget.local && cents % 100 != 0)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(widget.local ? 'Проверьте сумму' : 'Для синхронизации укажите целые рубли')),
      );
      return;
    }
    final planned = int.tryParse(_planned.text.trim());
    // Пустая запись бессмысленна: либо потратили, либо запланировали.
    if (cents <= 0 && (planned == null || planned <= 0)) return;

    Navigator.pop(
      context,
      _TripExpenseForm(
        amount: (cents / 100).round(),
        amountCents: widget.local ? cents : null,
        planned: planned,
        date: _date,
        category: _category.text.trim(),
        note: _note.text.trim(),
        city: widget.cities.isEmpty ? _city.text.trim() : '',
        tripId: _cityId,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(left: 20, right: 20, top: 20, bottom: MediaQuery.viewInsetsOf(context).bottom + 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.initial == null ? 'Трата в поездке' : 'Изменить трату',
              style: TextStyle(color: AppColors.text, fontSize: 17, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _amount,
                    autofocus: true,
                    keyboardType: TextInputType.numberWithOptions(decimal: widget.local),
                    decoration: const InputDecoration(
                      hintText: 'Потрачено, ₽',
                      prefixIcon: Icon(Icons.payments_outlined, size: 19),
                    ),
                    style: TextStyle(color: AppColors.text, fontSize: 16),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _planned,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(hintText: 'План, ₽'),
                    style: TextStyle(color: AppColors.text, fontSize: 16),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text('НА ЧТО', style: kEyebrowStyle),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _presets.map((p) {
                final selected = _category.text.trim() == p.$2;
                return GestureDetector(
                  onTap: () => setState(() => _category.text = selected ? '' : p.$2),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      gradient: selected ? AppColors.goldGradient : null,
                      color: selected ? null : AppColors.bg,
                      border: Border.all(color: selected ? Colors.transparent : AppColors.border),
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(p.$1, size: 18, color: selected ? AppColors.bg : AppColors.text),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            p.$2,
                            style: TextStyle(
                              color: selected ? AppColors.bg : AppColors.text,
                              fontSize: 12.5,
                              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _category,
              decoration: const InputDecoration(hintText: 'Или своё название'),
              style: TextStyle(color: AppColors.text),
            ),
            const SizedBox(height: 10),
            if (widget.cities.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text('ГОРОД', style: kEyebrowStyle),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: widget.cities.map((c) {
                  final selected = c.id == _cityId;
                  return GestureDetector(
                    onTap: () => setState(() => _cityId = c.id),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: selected ? AppColors.goldWash(0.2) : AppColors.bg,
                        border: Border.all(color: selected ? AppColors.gold : AppColors.border),
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                      child: Text(
                        c.name,
                        style: TextStyle(
                          color: selected ? AppColors.gold : AppColors.text,
                          fontSize: 12.5,
                          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ] else
              TextField(
                controller: _city,
                decoration: const InputDecoration(
                  hintText: 'Город',
                  prefixIcon: Icon(Icons.place_outlined, size: 19),
                ),
                style: TextStyle(color: AppColors.text),
              ),
            const SizedBox(height: 10),
            TextField(
              controller: _note,
              decoration: const InputDecoration(hintText: 'Комментарий'),
              style: TextStyle(color: AppColors.text),
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: _pickDate,
              icon: const Icon(Icons.event_outlined, size: 18),
              label: Text(ymd(_date)),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _submit,
                child: Text(widget.initial == null ? 'Добавить' : 'Сохранить'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CityForm {
  final String name;
  final String? startDate;
  final String? endDate;
  final int planned;

  const _CityForm({required this.name, required this.planned, this.startDate, this.endDate});
}

/// Новый город в поездке: название, даты и свой бюджет.
class _CityDialog extends StatefulWidget {
  /// Пояснение под заголовком: что будет с поездкой или откуда её даты.
  final String? hint;

  /// Город или поездка, которые правим. null — создаём новый город.
  final Trip? initial;

  /// Заголовок окна, если это не город.
  final String? title;

  /// Только название — для многогородней поездки.
  final bool nameOnly;

  const _CityDialog({this.hint, this.initial, this.title, this.nameOnly = false});

  @override
  State<_CityDialog> createState() => _CityDialogState();
}

class _CityDialogState extends State<_CityDialog> {
  late final _name = TextEditingController(text: widget.initial?.name ?? '');
  late final _planned = TextEditingController(
    text: (widget.initial?.plannedTotal ?? 0) > 0 ? '${widget.initial!.plannedTotal}' : '',
  );
  late DateTime? _start = parseDate(widget.initial?.startDate);
  late DateTime? _end = parseDate(widget.initial?.endDate);

  @override
  void dispose() {
    _name.dispose();
    _planned.dispose();
    super.dispose();
  }

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final years = [now.year, if (_start != null) _start!.year, if (_end != null) _end!.year]..sort();
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(years.first - 2),
      lastDate: DateTime(years.last + 5),
      // Перепутанные даты (конец раньше начала) пикер не примет — меняем местами.
      initialDateRange: _start != null && _end != null
          ? (_end!.isBefore(_start!)
                ? DateTimeRange(start: _end!, end: _start!)
                : DateTimeRange(start: _start!, end: _end!))
          : null,
    );
    if (range == null || !mounted) return;
    setState(() {
      _start = range.start;
      _end = range.end;
    });
  }

  void _submit() {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    Navigator.pop(
      context,
      _CityForm(
        name: name,
        startDate: _start == null ? null : ymd(_start!),
        endDate: _end == null ? null : ymd(_end!),
        planned: int.tryParse(_planned.text.trim()) ?? 0,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      backgroundColor: AppColors.sheet,
      title: Text(
        widget.title ?? (widget.initial == null ? 'Новый город' : 'Изменить город'),
        style: TextStyle(color: AppColors.text, fontSize: 17),
      ),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.hint != null) ...[
              Text(widget.hint!, style: TextStyle(color: AppColors.textDim, fontSize: 12.5, height: 1.4)),
              const SizedBox(height: 14),
            ],
            TextField(
              controller: _name,
              autofocus: true,
              decoration: InputDecoration(
                labelText: widget.title == null ? 'Город' : 'Название',
                hintText: widget.title == null ? 'Тбилиси' : null,
                prefixIcon: const Icon(Icons.place_outlined, size: 19),
              ),
              style: TextStyle(color: AppColors.text),
            ),
            if (!widget.nameOnly) ...[
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: _pickRange,
                icon: const Icon(Icons.date_range_outlined, size: 18),
                label: Text(
                  _start == null ? 'Выбрать даты' : '${ymd(_start!)} — ${_end == null ? '?' : ymd(_end!)}',
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _planned,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'План, ₽', hintText: 'можно пропустить'),
                style: TextStyle(color: AppColors.text),
                onSubmitted: (_) => _submit(),
              ),
            ],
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
