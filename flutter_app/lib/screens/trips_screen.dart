import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/trip_repository.dart';
import '../core/local_ledger.dart';
import '../core/organizer.dart';
import '../models/json.dart';
import '../models/trip.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/planner.dart';
import '../widgets/trip_postcard.dart';
import 'trip_detail_screen.dart';
import 'trip_wallet.dart';
import 'trip_tools.dart' show nextStop, setTripAmountsHidden, tripAmountsHidden;

part 'trip_archive.dart';

/// Список поездок и событий с собственным бюджетом.
class TripsScreen extends StatefulWidget {
  const TripsScreen({super.key});

  @override
  State<TripsScreen> createState() => _TripsScreenState();
}

class _TripsScreenState extends State<TripsScreen> {
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<TripRepository>().load();
    });
    _clock = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted && TickerMode.valuesOf(context).enabled) setState(() {});
    });
  }

  @override
  void dispose() {
    _query.dispose();
    _clock?.cancel();
    super.dispose();
  }

  Future<void> _mask(bool hidden) async {
    try {
      await setTripAmountsHidden(hidden);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Не удалось сохранить настройку. Попробуй ещё раз.')));
      }
    }
  }

  TripPhase? _phase;
  final _query = TextEditingController();
  int? _year;
  bool _calendar = false;

  static String _fold(String text) => text.toLowerCase().replaceAll('ё', 'е').trim();

  void _clearFilters() {
    _query.clear();
    setState(() {
      _year = null;
      _phase = null;
    });
  }

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: Organizer.watch, builder: (context, _) => _content(context));

  Widget _content(BuildContext context) {
    final hidden = tripAmountsHidden;
    final covers = Organizer.travel;
    final repo = context.watch<TripRepository>();
    final trips = repo.rootTrips;
    // При вводе не обходим весь архив повторно для каждой поездки.
    final cities = <int, List<Trip>>{};
    for (final t in repo.trips) {
      if (t.parentId != null) (cities[t.parentId!] ??= []).add(t);
    }
    for (final list in cities.values) {
      list.sort((a, b) => (a.startDate ?? '').compareTo(b.startDate ?? ''));
    }
    final now = DateTime.now();
    final sorted = trips.map((t) => TripSchedule(t, now)).toList()..sort((a, b) => a.compareTo(b));
    final filters = <TripPhase?, String>{
      null: 'Все',
      if (sorted.any((t) => t.phase == TripPhase.active)) TripPhase.active: 'Сейчас',
      TripPhase.future: 'Впереди',
      TripPhase.past: 'Прошли',
      if (sorted.any((t) => t.phase == TripPhase.undated)) TripPhase.undated: 'Без дат',
    };
    final phase = filters.containsKey(_phase) ? _phase : null;
    final years =
        sorted
            .where((s) => s.phase == TripPhase.past)
            .expand((s) => [s.start?.year, s.end?.year])
            .whereType<int>()
            .toSet()
            .toList()
          ..sort((a, b) => b.compareTo(a));
    final selectedYear = phase == TripPhase.past && years.contains(_year) ? _year : null;
    final search = _fold(_query.text);
    final words = search.split(RegExp(r'\s+'));
    final visible = sorted.where((t) {
      if (phase != null && t.phase != phase) return false;
      bool spans(int year) =>
          ((t.start ?? t.end)?.year ?? year + 1) <= year && ((t.end ?? t.start)?.year ?? year - 1) >= year;
      if (selectedYear != null && !spans(selectedYear)) return false;
      if (search.isEmpty) return true;
      final route = _fold([t.trip.name, t.trip.subtitle, ...?cities[t.trip.id]?.map((c) => c.name)].join(' '));
      return words.every((word) {
        final year = word.length == 4 ? int.tryParse(word) : null;
        return (year != null && spans(year)) || route.contains(word);
      });
    }).toList();

    Widget card(TripSchedule item, {bool featured = false}) {
      final trip = item.trip;
      return _TripCard(
        key: ValueKey(trip.id),
        schedule: item,
        featured: featured,
        hideMoney: hidden,
        cover: covers['cover-${trip.id}'] is String ? covers['cover-${trip.id}'] as String : null,
        children: cities[trip.id] ?? const [],
        actualCents: repo.actualCentsOf(trip),
        planned: repo.plannedOf(trip),
        onOpen: _openTrip,
        onEdit: _editTrip,
        onDelete: _deleteTrip,
        onMerge: trip.id > 0 && trips.any((t) => t.id > 0 && t.id != trip.id && !(trip.isGroup && t.isGroup))
            ? _mergeTrip
            : null,
      );
    }

    final rest = visible.skip(1).toList();
    final dated = visible.where((s) => s.phase != TripPhase.undated).toList();
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final isPaper = AppTheme.spec.id == AppThemeId.paper;
    final textStyle = TextStyle(fontFamily: AppTheme.spec.bodyFont, fontWeight: FontWeight.w600, fontSize: 14);
    Widget tab(TripPhase? value, String title) {
      final on = phase == value;
      return Semantics(
        selected: on,
        child: TextButton(
          onPressed: () => setState(() {
            _phase = value;
            _year = null;
            _calendar = false;
          }),
          style: TextButton.styleFrom(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
            foregroundColor: on ? AppColors.gold : AppColors.textDim,
            minimumSize: const Size(48, 48),
            padding: const EdgeInsets.symmetric(horizontal: 9),
          ),
          child: AnimatedContainer(
            duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 170),
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(width: isPaper ? 1.5 : 3, color: on ? AppColors.gold : Colors.transparent),
              ),
            ),
            child: Text(title, style: textStyle),
          ),
        ),
      );
    }

    Widget searchField() => TextField(
      controller: _query,
      onChanged: (_) => setState(() {}),
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        prefixIcon: const Icon(Icons.search_rounded, size: 22),
        hintText: 'Город, поездка или год',
        hintMaxLines: 2,
        suffixIcon: _query.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Очистить поиск',
                icon: const Icon(Icons.close_rounded),
                onPressed: () => setState(_query.clear),
              ),
      ),
    );
    final hasTrips = trips.isNotEmpty;
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1336),
        child: LayoutBuilder(
          builder: (context, box) {
            final wide = box.maxWidth >= 940 && scale <= 1.28;
            final side = box.maxWidth >= 720 ? 32.0 : 16.0;
            final showSearch = hasTrips && (trips.length > 3 || phase == TripPhase.past || _query.text.isNotEmpty);
            final showCalendar = dated.isNotEmpty && (wide || _calendar);
            final cols = wide ? 2 : 1;
            final button = Tooltip(
              message: 'Новая поездка',
              child: box.maxWidth >= 610 * scale
                  ? FilledButton.icon(
                      onPressed: _addTrip,
                      icon: const Icon(Icons.add_rounded),
                      label: Text('Новая поездка', style: textStyle),
                      style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
                    )
                  : IconButton.filled(
                      onPressed: _addTrip,
                      style: IconButton.styleFrom(
                        foregroundColor: AppTheme.spec.buttonFg,
                        backgroundColor: AppTheme.spec.buttonBg,
                      ),
                      icon: const Icon(Icons.add_rounded, semanticLabel: 'Новая поездка'),
                      constraints: const BoxConstraints.tightFor(width: 48, height: 48),
                    ),
            );
            Widget calendar() => _TravelCalendar(
              key: ValueKey((Organizer.user, phase, selectedYear, search, dated.first.trip.id)),
              year: selectedYear,
              schedules: dated,
              open: (trip, day) => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => TripDetailScreen(tripId: trip.id, initialDay: day),
                ),
              ),
            );
            final filterBar = Wrap(
              spacing: wide ? 7 : 0,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final item in filters.entries) tab(item.key, item.value),
                if (phase == TripPhase.past && years.length > 1)
                  PopupMenuButton<int>(
                    tooltip: 'Выбрать год',
                    initialValue: selectedYear ?? -1,
                    onSelected: (year) => setState(() => _year = year == -1 ? null : year),
                    itemBuilder: (_) => [
                      const PopupMenuItem(value: -1, child: Text('Все годы')),
                      for (final y in years) PopupMenuItem(value: y, child: Text('$y')),
                    ],
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(child: Text(selectedYear?.toString() ?? 'Все годы', style: textStyle)),
                          const Icon(Icons.keyboard_arrow_down_rounded),
                        ],
                      ),
                    ),
                  ),
              ],
            );
            final intro = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'Поездки',
                            maxLines: 1,
                            style: AppText.display(
                              wide
                                  ? 46
                                  : box.maxWidth < 385
                                  ? 26
                                  : 31,
                              height: 1.2,
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (wide && showSearch) ...[SizedBox(width: 285, child: searchField()), const SizedBox(width: 16)],
                    if (hasTrips)
                      IconButton(
                        tooltip: hidden ? 'Показать суммы' : 'Скрыть суммы',
                        onPressed: () => _mask(!hidden),
                        icon: Icon(hidden ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 21),
                      ),
                    if (!wide && dated.isNotEmpty)
                      IconButton(
                        tooltip: showCalendar ? 'Свернуть календарь' : 'Календарь поездок',
                        onPressed: () => setState(() => _calendar = !_calendar),
                        icon: Icon(
                          showCalendar ? Icons.calendar_month : Icons.calendar_today_outlined,
                          size: 21,
                          color: showCalendar ? AppColors.gold : null,
                        ),
                      ),
                    if (hasTrips || repo.syncing) ...[const SizedBox(width: 6), button],
                  ],
                ),
                if (showSearch && !wide) ...[const SizedBox(height: 12), searchField()],
                if (hasTrips) ...[const SizedBox(height: 6), filterBar],
                const SizedBox(height: 14),
                if (!hasTrips && repo.syncing)
                  const Center(child: LinearProgressIndicator())
                else if (visible.isEmpty && (search.isNotEmpty || selectedYear != null)) ...[
                  Text('Ничего не найдено', style: AppText.display(24)),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(onPressed: _clearFilters, child: const Text('Сбросить поиск и фильтры')),
                  ),
                ] else if (visible.isEmpty)
                  _emptyState(!hasTrips, phase)
                else if (wide && showCalendar)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: card(visible.first, featured: true)),
                      const SizedBox(width: 30),
                      SizedBox(width: (box.maxWidth * .32).clamp(342.0, 400.0), child: calendar()),
                    ],
                  )
                else ...[
                  if (showCalendar) ...[calendar(), const SizedBox(height: 20)],
                  card(visible.first, featured: true),
                ],
                if (rest.isNotEmpty)
                  Padding(
                    padding: EdgeInsets.only(top: wide ? 34 : 24, bottom: 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(switch (phase) {
                            TripPhase.past => 'Из архива',
                            TripPhase.future => 'Дальше по плану',
                            _ => 'Другие поездки',
                          }, style: AppText.display(wide ? 30 : 23, height: 1.18)),
                        ),
                        Text('${rest.length}', style: AppText.number(18, color: AppColors.textDim)),
                      ],
                    ),
                  ),
              ],
            );
            return RefreshIndicator(
              onRefresh: repo.refresh,
              color: AppColors.gold,
              backgroundColor: AppColors.sheet,
              child: ListView.builder(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(side, wide ? 24 : 12, side, 36),
                itemCount: 1 + (rest.length / cols).ceil(),
                itemBuilder: (_, idx) {
                  if (idx == 0) return intro;
                  final i = (idx - 1) * cols;
                  if (cols == 1) return card(rest[i]);
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: card(rest[i])),
                      const SizedBox(width: 32),
                      Expanded(child: i + 1 < rest.length ? card(rest[i + 1]) : const SizedBox.shrink()),
                    ],
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _emptyState(bool all, TripPhase? filter) {
    if (!all) {
      return PlannerPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              filter == TripPhase.past ? 'Завершённых поездок пока нет' : 'Нет предстоящих поездок',
              style: AppText.display(20, height: 1.2),
            ),
            TextButton(onPressed: () => setState(() => _phase = null), child: const Text('Показать все')),
          ],
        ),
      );
    }
    return TripPostcard(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Куда отправимся?', style: AppText.display(32, height: 1.12)),
          const SizedBox(height: 12),
          Text(
            'Выбери даты, собери маршрут и спланируй расходы для каждой остановки.',
            style: TextStyle(color: AppColors.textDim, height: 1.5, fontSize: 15),
          ),
          const SizedBox(height: 24),
          Tooltip(
            message: 'Новая поездка',
            child: FilledButton.icon(
              onPressed: _addTrip,
              icon: const Icon(Icons.add_rounded),
              label: Text('Создать поездку', style: TextStyle(fontFamily: AppTheme.spec.bodyFont)),
            ),
          ),
        ],
      ),
    );
  }

  void _openTrip(Trip trip) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => TripDetailScreen(tripId: trip.id)));
  }

  Future<void> _addTrip() async {
    final result = await showDialog<_TripForm>(context: context, builder: (_) => const _TripDialog());
    if (result == null || !mounted) return;

    _clearFilters();
    await context.read<TripRepository>().addTrip(
      name: result.name,
      emoji: result.emoji,
      startDate: result.startDate,
      endDate: result.endDate,
      plannedTotal: result.planned,
      eventType: result.eventType,
    );
  }

  Future<void> _editTrip(Trip trip) async {
    final result = await showDialog<_TripForm>(
      context: context,
      builder: (_) => _TripDialog(initial: trip),
    );
    if (result == null || !mounted) return;

    await context.read<TripRepository>().updateTrip(
      trip,
      name: result.name,
      emoji: result.emoji,
      plannedTotal: trip.isGroup || tripAmountsHidden ? null : result.planned,
      startDate: trip.isGroup ? null : result.startDate,
      endDate: trip.isGroup ? null : result.endDate,
    );
  }

  /// Объединить с другой поездкой — так из отдельных городов собирается
  /// одна многогородняя поездка, как на сайте.
  Future<void> _mergeTrip(Trip trip) async {
    final repo = context.read<TripRepository>();
    // Группу в группу не вкладываем — сервер такое не разбирает.
    final others = repo.rootTrips
        .where((t) => !LocalLedger.owns(t.id) && t.id != trip.id && !(trip.isGroup && t.isGroup))
        .toList();
    if (others.isEmpty) return;

    final target = await showModalBottomSheet<Trip>(
      context: context,
      backgroundColor: AppColors.sheet,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 6),
              child: Text(
                '«${trip.name}» — объединить с…',
                style: TextStyle(color: AppColors.text, fontSize: 16, fontWeight: FontWeight.w700),
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: others
                    .map(
                      (t) => ListTile(
                        leading: TripSymbol(t.emoji, size: 20),
                        title: Text(t.name),
                        subtitle: Text(
                          t.isGroup ? '${t.dateLabel}  ·  добавить как город' : t.dateLabel,
                          style: TextStyle(color: AppColors.textDim, fontSize: 12),
                        ),
                        onTap: () => Navigator.pop(sheetContext, t),
                      ),
                    )
                    .toList(),
              ),
            ),
          ],
        ),
      ),
    );
    if (target == null || !mounted) return;

    // Если одна из поездок уже многогородняя — вторая становится её городом.
    final groupId = target.isGroup ? await repo.groupWith(target, trip) : await repo.groupWith(trip, target);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          groupId != null
              ? 'Готово: теперь это одна поездка'
              : 'Не получилось объединить: ${repo.cityError ?? 'нет связи с сервером'}',
        ),
      ),
    );
  }

  Future<void> _deleteTrip(Trip trip) async {
    final ok = await confirmDelete(context, 'Поездка «${trip.name}» и все её траты, билеты и открытки');
    if (!ok || !mounted) return;
    await context.read<TripRepository>().removeTrip(trip);
  }
}

class _TripCard extends StatelessWidget {
  final TripSchedule schedule;
  final String? cover;
  final List<Trip> children;
  final bool featured;
  final bool hideMoney;
  final int actualCents;
  final int planned;
  final void Function(Trip) onOpen;
  final void Function(Trip) onEdit;
  final void Function(Trip) onDelete;
  final void Function(Trip)? onMerge;

  const _TripCard({
    super.key,
    required this.schedule,
    required this.cover,
    required this.children,
    required this.featured,
    required this.hideMoney,
    required this.actualCents,
    required this.planned,
    required this.onOpen,
    required this.onEdit,
    required this.onDelete,
    this.onMerge,
  });

  Trip get trip => schedule.trip;

  @override
  Widget build(BuildContext context) {
    final menu = IconButton(
      tooltip: 'Действия с поездкой',
      style: IconButton.styleFrom(
        minimumSize: const Size.square(48),
        backgroundColor: featured ? const Color(0xBF121823) : null,
        foregroundColor: featured ? Colors.white : AppColors.textDim,
      ),
      icon: const Icon(Icons.more_horiz_rounded),
      onPressed: () => _menu(context),
    );
    return _ArchiveTrip(model: this, menu: menu);
  }

  void _menu(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.sheet,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(Icons.edit_outlined, color: AppColors.gold),
              title: const Text('Изменить'),
              onTap: () {
                Navigator.pop(sheetContext);
                onEdit(trip);
              },
            ),
            if (onMerge != null)
              ListTile(
                leading: Icon(Icons.merge_type, color: AppColors.blue),
                title: Text(trip.isGroup ? 'Добавить поездку как город' : 'Объединить с другой поездкой'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  onMerge!(trip);
                },
              ),
            ListTile(
              leading: Icon(Icons.delete_outline, color: AppColors.red),
              title: const Text('Удалить'),
              onTap: () {
                Navigator.pop(sheetContext);
                onDelete(trip);
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// Результат заполнения формы поездки.
class _TripForm {
  final String name;
  final String emoji;
  final String? startDate;
  final String? endDate;
  final int planned;
  final String eventType;

  const _TripForm({
    required this.name,
    required this.emoji,
    required this.planned,
    required this.eventType,
    this.startDate,
    this.endDate,
  });
}

class _TripDialog extends StatefulWidget {
  final Trip? initial;

  const _TripDialog({this.initial});

  @override
  State<_TripDialog> createState() => _TripDialogState();
}

class _TripDialogState extends State<_TripDialog> {
  late final _name = TextEditingController(text: widget.initial?.name ?? '');
  late final _planned = TextEditingController(
    text: !tripAmountsHidden && (widget.initial?.plannedTotal ?? 0) > 0 ? '${widget.initial!.plannedTotal}' : '',
  );

  bool _choosingIcon = false;
  String? _error;
  late String _emoji = widget.initial?.emoji ?? '✈️';
  late String _type = widget.initial?.eventType ?? 'trip';
  late DateTime? _start = parseDate(widget.initial?.startDate);
  late DateTime? _end = parseDate(widget.initial?.endDate);

  static const _emojis = {
    '✈️': 'Самолёт',
    '🏖️': 'Пляж',
    '🏔️': 'Горы',
    '🚗': 'Машина',
    '🚂': 'Поезд',
    '🎄': 'Ёлка',
    '🎉': 'Праздник',
    '💍': 'Кольцо',
    '🏠': 'Дом',
    '🎓': 'Учёба',
  };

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
      initialDateRange: _start != null && _end != null
          ? (_start!.isAfter(_end!)
                ? DateTimeRange(start: _end!, end: _start!)
                : DateTimeRange(start: _start!, end: _end!))
          : null,
      builder: (context, child) => Theme(data: Theme.of(context), child: child!),
    );
    if (range == null || !mounted) return;
    setState(() {
      _start = range.start;
      _end = range.end;
    });
  }

  void _submit() {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Введи название поездки');
      return;
    }
    final amount = _planned.text.replaceAll(RegExp(r'[\s\u00a0\u202f]'), '');
    if (amount.isNotEmpty && !RegExp(r'^\d{1,12}$').hasMatch(amount)) {
      setState(() => _error = 'Бюджет в целых рублях, до 12 цифр');
      return;
    }
    Navigator.pop(
      context,
      _TripForm(
        name: name,
        emoji: _emoji,
        startDate: _start == null ? null : ymd(_start!),
        endDate: _end == null ? null : ymd(_end!),
        planned: int.tryParse(amount) ?? 0,
        eventType: _type,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.initial != null;

    return AlertDialog(
      backgroundColor: AppColors.sheet,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      title: Text(editing ? 'Изменить поездку' : 'Новая поездка', style: AppText.display(23)),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.large)),
      titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      actionsPadding: const EdgeInsets.all(16),
      content: SizedBox(
        width: 442,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (MediaQuery.sizeOf(context).height - MediaQuery.viewInsetsOf(context).bottom > 470) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.small),
                  child: SizedBox(
                    height: 116,
                    width: double.infinity,
                    child: ValueListenableBuilder<TextEditingValue>(
                      valueListenable: _name,
                      builder: (context, value, _) => TripArt(
                        destination: value.text.trim(),
                        tripId: widget.initial?.id,
                        phase: _start != null && _start!.isAfter(DateTime.now()) ? TripPhase.future : null,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
              ],
              if (_error != null)
                Semantics(
                  liveRegion: true,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(_error!, style: TextStyle(color: AppColors.red)),
                  ),
                ),
              TextField(
                controller: _name,
                autofocus: true,
                decoration: const InputDecoration(hintText: 'Куда или что за событие'),
                style: TextStyle(color: AppColors.text),
                onSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: 14),
              TextButton.icon(
                onPressed: () => setState(() => _choosingIcon = !_choosingIcon),
                icon: TripSymbol(_emoji, size: 21),
                label: Text(_choosingIcon ? 'Свернуть значки' : 'Значок · ${_emojis[_emoji] ?? 'Изменить'}'),
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              ),
              if (_choosingIcon)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _emojis.keys.map((e) {
                    final selected = e == _emoji;
                    return IconButton(
                      isSelected: selected,
                      tooltip: _emojis[e],
                      onPressed: () => setState(() {
                        _emoji = e;
                        _choosingIcon = false;
                      }),
                      icon: ExcludeSemantics(child: TripSymbol(e, size: 20)),
                      style: IconButton.styleFrom(
                        minimumSize: const Size.square(48),
                        backgroundColor: selected ? AppColors.goldWash(0.2) : AppColors.bg,
                        shape: RoundedRectangleBorder(
                          side: BorderSide(color: selected ? AppColors.gold : AppColors.border),
                          borderRadius: BorderRadius.circular(AppRadius.small),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              if (!editing) ...[
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final item in const {'trip': 'Поездка', 'event': 'Событие'}.entries)
                      ChoiceChip(
                        label: Text(item.value),
                        selected: _type == item.key,
                        onSelected: (_) => setState(() => _type = item.key),
                      ),
                  ],
                ),
              ],
              if (widget.initial?.isGroup != true) ...[
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: _pickRange,
                  icon: const Icon(Icons.date_range_outlined, size: 18),
                  label: Text(_start == null ? 'Выбрать даты' : '${ymd(_start!)} — ${_end == null ? '?' : ymd(_end!)}'),
                ),
                const SizedBox(height: 16),
                if (editing && tripAmountsHidden)
                  Text(
                    'Бюджет скрыт. Чтобы изменить его, покажи суммы в поездках.',
                    style: TextStyle(color: AppColors.textDim),
                  )
                else
                  TextField(
                    controller: _planned,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(hintText: 'Бюджет, ₽ — можно пропустить'),
                    style: TextStyle(color: AppColors.text),
                    onSubmitted: (_) => _submit(),
                  ),
              ] else ...[
                const SizedBox(height: 16),
                Text('Даты и бюджет складываются из поездок по городам.', style: TextStyle(color: AppColors.textDim)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text('Отмена', style: TextStyle(color: AppColors.textDim)),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(editing ? 'Сохранить' : 'Создать', style: TextStyle(fontFamily: AppTheme.spec.bodyFont)),
        ),
      ],
    );
  }
}
