import 'dart:async';
import 'package:flutter/foundation.dart' show mapEquals;
import 'trip_tools.dart';
import 'trip_wallet.dart';
import '../widgets/travel_story.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../widgets/task_bits.dart' show monthGenitive;
import '../widgets/trip_memory.dart';
import '../core/organizer.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/trip_repository.dart';
import '../data/notebook_repository.dart';
import '../core/local_ledger.dart';
import '../models/json.dart';
import '../models/trip.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/trip_postcard.dart';

part 'trip_days.dart';
part 'trip_front.dart';
part 'trip_event.dart';
part 'trip_expense.dart';

class TripDetailScreen extends StatefulWidget {
  final int tripId;
  final bool startExpense;

  /// Local calendar key (yyyy-MM-dd), e.g. when opening a date from the trip calendar.
  final String? initialDay;
  const TripDetailScreen({super.key, required this.tripId, this.startExpense = false, this.initialDay});

  @override
  State<TripDetailScreen> createState() => _TripDetailScreenState();
}

class _TripDetailScreenState extends State<TripDetailScreen> {
  bool _busy = false;
  int _tab = 0;
  String? _selectedDay;
  final _scroll = ScrollController();
  final Set<String> _collapsed = {};
  late _TripCalendar _calendar;
  late bool _hide;
  Timer? _clock;
  final _drafts = <String, _ExpenseDraft>{};

  @override
  void initState() {
    super.initState();
    _selectedDay = widget.initialDay;
    Organizer.watch.addListener(_changed);
    _clock = Timer.periodic(const Duration(minutes: 1), (_) => _changed());
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final repo = context.read<TripRepository>();
      if (Organizer.travel['packing-${widget.tripId}'] != null) {
        context.read<NotebookRepository?>()?.load();
      }
      final load = repo.loadTree(widget.tripId);
      if (widget.startExpense) {
        final trip = repo.tripById(widget.tripId);
        if (trip == null) return;
        if (trip.isGroup && repo.citiesOf(trip.id).isEmpty) await load;
        if (mounted) await _addExpense(date: DateTime.now());
      }
    });
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _clock?.cancel();
    _scroll.dispose();
    Organizer.watch.removeListener(_changed);
    super.dispose();
  }

  void _show(int tab, {String? day}) {
    setState(() {
      _tab = tab;
      if (day != null) _selectedDay = day;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _notice(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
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
    final cities = repo.citiesOf(trip.id);
    final expenses = repo.expensesOfTree(trip);
    final now = DateTime.now();
    final schedule = TripSchedule(trip, now);
    final stops = TripStop.read([trip.id, for (final c in cities) c.id]);
    final cal = _calendar = _TripCalendar(schedule, expenses, stops, _selectedDay, now);
    _hide = tripAmountsHidden;
    final selected = cal.selected;
    final dayRows = cal.payments[selected] ?? const <TripExpense>[];
    final events = cal.events[selected] ?? const <TripStop>[];
    final phase = schedule.phase;
    final next = _tab == 0 && phase == TripPhase.active && (cal.next?.day == selected || _selectedDay == null)
        ? cal.next
        : null;
    final dayText = _dayLabel(selected);
    final advance = phase == TripPhase.future && _tab != 1 && _selectedDay == null;
    final preset = advance ? now : parseDate(selected)!;
    final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    final available = (MediaQuery.sizeOf(context).width - MediaQuery.paddingOf(context).horizontal).clamp(0.0, 1280.0);
    final wideLayout = available >= 900 && available >= 635 * scale && MediaQuery.sizeOf(context).height >= 360;
    final add = LayoutBuilder(
      builder: (context, box) {
        final room = box.maxWidth / scale;
        final dated = _tab == 1 && scale < 1.6;
        final compact = room < (dated ? 340 : 194);
        final label = dated
            ? 'Трата за $dayText'
            : advance && room >= 258
            ? 'Предоплата'
            : room >= 326
            ? 'Добавить трату'
            : 'Трата';
        return Row(
          children: [
            TripWalletButton(tripId: trip.id, compact: compact),
            const SizedBox(width: 10),
            Expanded(
              child: Tooltip(
                message: 'Добавить трату',
                child: FilledButton.icon(
                  key: const ValueKey('trip-add-expense'),
                  icon: const Icon(Icons.add_rounded, size: 22),
                  onPressed: () => _addExpense(date: preset),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 50),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                  ),
                  label: Text(label, textAlign: TextAlign.center),
                ),
              ),
            ),
          ],
        );
      },
    );

    final tabs = _TripTabs(selected: _tab, onSelect: _show);
    final days = _TripDays(
      key: ValueKey((trip.id, wideLayout)),
      calendar: cal,
      hide: _hide,
      wide: wideLayout,
      onDate: (day) => _show(_tab, day: day),
    );
    final front = _TripFront(
      cal: cal,
      cities: cities,
      wide: wideLayout,
      hide: _hide,
      next: next,
      onOpen: () => next != null ? _openStop(next) : _editTrip(trip),
      onPacking: () => _show(2),
      now: now,
    );

    final amount = cal.daily[selected] ?? 0;
    final heading = Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 6,
      runSpacing: 4,
      children: [
        Semantics(
          header: true,
          child: Text(
            _tab == 1 && dayRows.isNotEmpty ? 'Операции за $dayText' : dayText,
            style: AppText.display(_tab == 1 ? (wideLayout ? 27 : 19) : (wideLayout ? 36 : 26), height: 1.24),
          ),
        ),
        if (phase == TripPhase.active && selected != ymd(schedule.today) && cal.indexOf(ymd(schedule.today)) >= 0)
          TextButton.icon(
            key: const ValueKey('trip-today'),
            icon: const Icon(Icons.today_outlined, size: 18),
            onPressed: () {
              _selectedDay = null;
              _show(_tab);
            },
            label: const Text('Сегодня'),
          ),
        if (_tab == 0)
          TextButton.icon(
            key: const ValueKey('day-ledger'),
            icon: const Icon(Icons.account_balance_wallet_outlined, size: 18),
            onPressed: () => _show(1, day: selected),
            style: TextButton.styleFrom(
              minimumSize: const Size(48, 48),
              padding: const EdgeInsets.symmetric(horizontal: 4),
            ),
            label: Text(_hide ? 'Траты' : 'Траты · ${formatCents(amount)}'),
          )
        else
          Text(_hide ? 'Суммы скрыты' : formatCents(amount), style: AppText.number(wideLayout ? 26 : 20)),
      ],
    );

    Widget header() => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (repo.lastError != null)
          TextButton.icon(
            icon: const Icon(Icons.sync_problem),
            onPressed: () => repo.loadTree(trip.id, forceRefresh: true),
            label: const Text('Не удалось обновить данные · Повторить'),
          ),
        if (_tab == 1 && !wideLayout) ...[
          _moneySummary(cal, repo.plannedOf(trip)),
          Divider(height: 20, color: AppColors.border),
        ],
        if (_tab != 2) ...[days, SizedBox(height: wideLayout ? 20 : 6), heading, SizedBox(height: wideLayout ? 14 : 6)],
        if (_tab == 1 && dayRows.isEmpty) const Text('В этот день расходов пока нет.'),
        if (_tab == 0 && events.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text('Событий пока нет', style: TextStyle(color: AppColors.textDim)),
          ),
        if (_tab == 0 && events.length > 4) _newStopButton(selected),
      ],
    );

    final contentCount = _tab == 0
        ? events.length
        : _tab == 1
        ? dayRows.length
        : 1;
    final showGroups = trip.isGroup && _tab == 0;
    final showSummary = _tab == 1 || showGroups;
    Widget footer() => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_tab == 0) ...[
          if (events.length <= 4) _newStopButton(selected),
          const SizedBox(height: 10),
          TripMemory(tripId: trip.id, day: selected),
          if (wideLayout && !trip.isGroup && dayRows.isNotEmpty) ...[
            const SizedBox(height: 18),
            Text('Операции за $dayText', style: AppText.display(19, height: 1.2)),
            const SizedBox(height: 6),
            for (final e in dayRows.take(3)) _buildExpenseTile(e),
            if (dayRows.length > 3)
              TextButton(
                onPressed: () => _show(1, day: selected),
                child: const Text('Все операции за день'),
              ),
          ],
        ],
        if (showSummary) ...[
          if (!_hide && expenses.any((e) => e.cents > 0)) ...[const SizedBox(height: 16), _buildCategories(expenses)],
          const SizedBox(height: 16),
          if (trip.isGroup) ...[
            Text('Города', style: AppText.display(22)),
            ..._buildCityBlocks(repo, trip, cities),
          ] else if (expenses.isNotEmpty)
            ExpansionTile(
              key: const PageStorageKey('trip-full-ledger'),
              title: const Text('Все траты'),
              tilePadding: EdgeInsets.zero,
              children: _buildSingleTrip(expenses),
            ),
          if (!LocalLedger.owns(trip.id))
            TextButton.icon(
              onPressed: _busy ? null : () => _addCity(trip),
              icon: const Icon(Icons.add_location_alt_outlined),
              label: const Text('Добавить город'),
            ),
        ],
      ],
    );

    final inset = available < 360
        ? 12.0
        : available < 600
        ? 18.0
        : 28.0;
    final margin =
        (MediaQuery.sizeOf(context).width - available - MediaQuery.paddingOf(context).horizontal) / 2 + inset;
    final back = Navigator.canPop(context);
    final detail = RefreshIndicator(
      onRefresh: () => repo.loadTree(trip.id, forceRefresh: true),
      child: ListView.builder(
        key: const ValueKey('trip-detail-scroll'),
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 28),
        itemCount: contentCount + 2,
        itemBuilder: (context, i) {
          Widget entry() {
            if (i == 0) return header();
            if (i > contentCount) return footer();
            if (_tab == 2) return TripPacking(trip);
            if (_tab == 1) return _buildExpenseTile(dayRows[i - 1]);
            final stop = events[i - 1];
            return _RoutePoint(
              stop,
              before: i > 1 ? events[i - 2] : null,
              after: i < contentCount ? events[i] : null,
              current: stop == next,
              linked: cal.related[stop.id]?.length ?? 0,
              onTap: () => _openStop(stop),
              wide: wideLayout,
            );
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (i == 0 && _tab == 0 && !wideLayout) front,
              Padding(padding: EdgeInsets.fromLTRB(wideLayout ? 0 : inset, i == 0 ? 12 : 0, inset, 0), child: entry()),
            ],
          );
        },
      ),
    );
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: wideLayout ? 88 : 56,
        leadingWidth: back ? margin + 40 : null,
        leading: back ? const Align(alignment: Alignment.centerRight, child: BackButton()) : null,
        titleSpacing: back ? 8 : margin,
        title: Text(
          trip.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppText.display(
            wideLayout
                ? 40
                : available < 360
                ? 20
                : 24,
            height: 1.2,
          ),
        ),
        actions: [
          if (_busy) const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)),
          IconButton(
            tooltip: _hide ? 'Показать суммы' : 'Скрыть суммы',
            icon: Icon(_hide ? Icons.visibility_off_outlined : Icons.visibility_outlined),
            onPressed: () async {
              try {
                await setTripAmountsHidden(!_hide);
              } catch (_) {
                _notice('Не удалось сохранить настройку. Попробуй ещё раз.');
              }
            },
          ),
          IconButton(
            tooltip: 'Изменить поездку',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => _editTrip(trip),
          ),
          if (!LocalLedger.owns(trip.id))
            IconButton(
              tooltip: 'Добавить город',
              icon: const Icon(Icons.add_location_alt_outlined),
              onPressed: _busy ? null : () => _addCity(trip),
            ),
          SizedBox(width: (margin - 10).clamp(0.0, double.infinity)),
        ],
      ),
      bottomNavigationBar: wideLayout
          ? null
          : SafeArea(
              top: false,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: inset, vertical: 8),
                child: add,
              ),
            ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            width: available,
            child: wideLayout
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        width: available * .43,
                        child: Padding(
                          padding: EdgeInsets.only(left: inset, right: 24),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                child: SingleChildScrollView(
                                  key: ValueKey('trip-overview-$_tab'),
                                  primary: false,
                                  padding: const EdgeInsets.only(bottom: 20),
                                  child: _tab == 1 ? _moneySummary(cal, repo.plannedOf(trip)) : front,
                                ),
                              ),
                              const Divider(height: 32),
                              add,
                              const SizedBox(height: 20),
                            ],
                          ),
                        ),
                      ),
                      VerticalDivider(width: 1, color: AppColors.border),
                      const SizedBox(width: 26),
                      Expanded(
                        child: Column(
                          children: [
                            Padding(
                              padding: EdgeInsets.only(right: inset),
                              child: tabs,
                            ),
                            Expanded(child: detail),
                          ],
                        ),
                      ),
                    ],
                  )
                : Column(
                    children: [
                      tabs,
                      Expanded(child: detail),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Widget _newStopButton(String day) => TextButton.icon(
    icon: const Icon(Icons.add_alarm_outlined, size: 20),
    onPressed: () => _editStop(day),
    style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
    label: const Text('Добавить событие'),
  );

  /// Сводка по статьям за всю поездку: куда ушли деньги.
  Widget _buildCategories(List<TripExpense> expenses) {
    final sums = <String, int>{};
    for (final e in expenses.where((e) => e.cents > 0)) {
      final key = e.category.trim().isEmpty ? 'Прочее' : e.category.trim();
      sums[key] = (sums[key] ?? 0) + e.cents;
    }
    final entries = sums.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final colors = [AppColors.blue, AppColors.gold, AppColors.green, AppColors.red];
    final total = entries.fold<int>(0, (sum, e) => sum + e.value);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('По категориям', style: AppText.display(21)),
          if (expenses.any((e) => e.isRefund)) const Text('Списания до возвратов'),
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
                      backgroundColor: AppColors.border,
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
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: AppColors.border)),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Icon(collapsed ? Icons.chevron_right : Icons.expand_more, size: 20, color: AppColors.textDim),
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
                          icon: Icon(Icons.edit_outlined, size: 17, color: AppColors.textDim),
                          onPressed: onEdit,
                        ),
                      if (onMenu != null)
                        IconButton(
                          tooltip: 'Действия с городом',
                          icon: Icon(Icons.more_vert, size: 18, color: AppColors.textDim),
                          onPressed: onMenu,
                        )
                      else
                        const SizedBox(width: 8),
                    ],
                  ),
                  if (!_hide)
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
                  if (plan > 0 && !_hide) ...[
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
      builder: (_) =>
          _CityDialog(hint: trip.isGroup ? null : '«${trip.name}» станет первым городом, а поездка — многогородней'),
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
              if (!_hide)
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
                label: Text(_start == null ? 'Выбрать даты' : '${ymd(_start!)} — ${_end == null ? '?' : ymd(_end!)}'),
              ),
              const SizedBox(height: 14),
              if (widget.initial != null && tripAmountsHidden)
                const Text("Суммы скрыты")
              else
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
