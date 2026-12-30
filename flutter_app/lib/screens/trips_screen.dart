import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/trip_repository.dart';
import '../core/local_ledger.dart';
import '../models/json.dart';
import '../models/trip.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/city_postcard.dart';
import '../widgets/planner.dart';
import '../widgets/trip_postcard.dart';
import 'trip_detail_screen.dart';

/// Список поездок и событий с собственным бюджетом.
class TripsScreen extends StatefulWidget {
  const TripsScreen({super.key});

  @override
  State<TripsScreen> createState() => _TripsScreenState();
}

class _TripsScreenState extends State<TripsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<TripRepository>().load();
    });
  }

  TripPhase? _phase;
  String _search = '';
  bool _hideMoney = false;
  int? _year;

  @override
  Widget build(BuildContext context) {
    final repo = context.watch<TripRepository>();
    final trips = repo.rootTrips;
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
            .map((s) => (s.start ?? s.end)?.year)
            .whereType<int>()
            .toSet()
            .toList()
          ..sort((a, b) => b.compareTo(a));
    final visible = sorted
        .where(
          (t) =>
              (phase == null || t.phase == phase) &&
              (phase != TripPhase.past || _year == null || _year == (t.start ?? t.end)?.year) &&
              ([t.trip, ...repo.citiesOf(t.trip.id)].any((city) => city.name.toLowerCase().contains(_search))),
        )
        .toList();

    Widget card(TripSchedule item, {bool featured = false}) {
      final trip = item.trip;
      return _TripCard(
        key: ValueKey(trip.id),
        schedule: item,
        featured: featured,
        hideMoney: _hideMoney,
        children: repo.citiesOf(trip.id),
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

    final showHero = visible.isNotEmpty && visible.first.phase != TripPhase.past;
    final rest = visible.skip(showHero ? 1 : 0).toList();
    return PlannerPage(
      title: 'Поездки',
      subtitle: trips.isEmpty
          ? null
          : 'Впереди  ·  ${sorted.where((t) => t.phase == TripPhase.future).length}     Прошли  ·  ${sorted.where((t) => t.phase == TripPhase.past).length}',
      actionLabel: 'Новая поездка',
      onAdd: _addTrip,
      child: RefreshIndicator(
        color: AppColors.gold,
        backgroundColor: AppColors.sheet,
        onRefresh: repo.refresh,
        child: LayoutBuilder(
          builder: (context, box) {
            final wide = box.maxWidth >= 750;
            final columns = wide ? 2 : 1;
            return ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 32),
              itemCount: 1 + (rest.length / columns).ceil(),
              itemBuilder: (context, index) {
                if (index == 0) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (trips.isNotEmpty) ...[
                        if (trips.length > 3 || phase == TripPhase.past || _search.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: TextField(
                              onChanged: (v) => setState(() => _search = v.trim().toLowerCase()),
                              decoration: const InputDecoration(
                                prefixIcon: Icon(Icons.search),
                                hintText: 'Найти город или поездку',
                              ),
                            ),
                          ),
                        if (phase == TripPhase.past && years.isNotEmpty)
                          Wrap(
                            spacing: 6,
                            children: [
                              for (final year in years)
                                FilterChip(
                                  label: Text('$year'),
                                  selected: _year == year,
                                  onSelected: (on) => setState(() => _year = on ? year : null),
                                ),
                            ],
                          ),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            IconButton(
                              tooltip: _hideMoney ? 'Показать суммы' : 'Скрыть суммы',
                              icon: Icon(
                                _hideMoney ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                                size: 20,
                              ),
                              onPressed: () => setState(() => _hideMoney = !_hideMoney),
                            ),
                            for (final filter in filters.entries)
                              Semantics(
                                selected: phase == filter.key,
                                child: TextButton(
                                  style: TextButton.styleFrom(
                                    foregroundColor: filter.key == phase ? AppColors.onGold : AppColors.textDim,
                                    backgroundColor: filter.key == phase ? AppColors.gold : AppColors.surface,
                                    minimumSize: const Size(0, 38),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(AppRadius.pill),
                                    ),
                                    padding: EdgeInsets.symmetric(horizontal: wide ? 18 : 10, vertical: 8),
                                  ),
                                  onPressed: () => setState(() => _phase = filter.key),
                                  child: Text(filter.value, style: TextStyle(fontFamily: AppTheme.spec.bodyFont)),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 14),
                      ],
                      if (trips.isEmpty && repo.syncing)
                        const Center(child: LinearProgressIndicator())
                      else if (visible.isEmpty && _search.isNotEmpty)
                        const Text('Ничего не найдено')
                      else if (visible.isEmpty)
                        _emptyState(trips.isEmpty, phase)
                      else if (showHero)
                        card(visible.first, featured: true),
                      if (rest.isNotEmpty && showHero)
                        Padding(
                          padding: const EdgeInsets.only(top: 26, bottom: 2),
                          child: Text('Другие поездки', style: AppText.display(23)),
                        ),
                    ],
                  );
                }
                final row = rest.skip((index - 1) * columns).take(columns);
                return Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: card(row.first)),
                      if (wide) ...[
                        const SizedBox(width: 16),
                        Expanded(child: row.length == 2 ? card(row.last) : const SizedBox()),
                      ],
                    ],
                  ),
                );
              },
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
          FilledButton.icon(
            onPressed: _addTrip,
            icon: const Icon(Icons.add_rounded),
            label: Text('Создать поездку', style: TextStyle(fontFamily: AppTheme.spec.bodyFont)),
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

    setState(() => _phase = null);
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
      plannedTotal: trip.isGroup ? null : result.planned,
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
    final ok = await confirmDelete(context, 'Поездка «${trip.name}» и все её траты');
    if (!ok || !mounted) return;
    await context.read<TripRepository>().removeTrip(trip);
  }
}

class _TripCard extends StatelessWidget {
  final TripSchedule schedule;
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
        backgroundColor: featured ? Colors.black.withValues(alpha: .34) : null,
        foregroundColor: featured ? Colors.white : AppColors.textDim,
      ),
      icon: const Icon(Icons.more_horiz_rounded),
      onPressed: () => _menu(context),
    );
    if (featured) {
      return TripPostcard(
        destination: trip.name,
        tripId: trip.id,
        menu: menu,
        onTap: () => onOpen(trip),
        onLongPress: () => _menu(context),
        child: TripOverview(
          schedule: schedule,
          cities: children,
          actualCents: actualCents,
          planned: planned,
          openable: true,
          hideMoney: hideMoney,
        ),
      );
    }

    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.medium),
      onTap: () => onOpen(trip),
      onLongPress: () => _menu(context),
      child: PlannerPanel(
        padding: const EdgeInsets.all(17),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (CityPostcard.forName(trip.name) case final art?)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.small),
                    child: CustomPaint(size: const Size(78, 56), painter: art),
                  )
                else
                  Container(
                    width: 46,
                    height: 46,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.goldWash(.10),
                      borderRadius: BorderRadius.circular(AppRadius.small),
                    ),
                    child: TripSymbol(trip.emoji),
                  ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        trip.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.display(20, height: 1.16),
                      ),
                      const SizedBox(height: 5),
                      Text(schedule.dates, style: TextStyle(color: AppColors.textDim, fontSize: 13)),
                    ],
                  ),
                ),
                menu,
              ],
            ),
            if (trip.subtitle.isNotEmpty || children.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  [
                    if (trip.subtitle.isNotEmpty) trip.subtitle,
                    if (children.isNotEmpty) children.map((c) => c.name).join(' → '),
                  ].join('  ·  '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: AppColors.textDim, fontSize: 13),
                ),
              ),
            if (!hideMoney) ...[
              const SizedBox(height: 20),
              TripBudget(actualCents: actualCents, planned: planned, compact: true),
            ],
          ],
        ),
      ),
    );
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
    text: (widget.initial?.plannedTotal ?? 0) > 0 ? '${widget.initial!.plannedTotal}' : '',
  );

  late String _emoji = widget.initial?.emoji ?? '✈️';
  late String _type = widget.initial?.eventType ?? 'trip';
  late DateTime? _start = parseDate(widget.initial?.startDate);
  late DateTime? _end = parseDate(widget.initial?.endDate);

  static const _emojis = ['✈️', '🏖️', '🏔️', '🚗', '🚂', '🎄', '🎉', '💍', '🏠', '🎓'];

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
    if (name.isEmpty) return;
    Navigator.pop(
      context,
      _TripForm(
        name: name,
        emoji: _emoji,
        startDate: _start == null ? null : ymd(_start!),
        endDate: _end == null ? null : ymd(_end!),
        planned: int.tryParse(_planned.text.trim()) ?? 0,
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
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _name,
                autofocus: true,
                decoration: const InputDecoration(hintText: 'Куда или что за событие'),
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
                      height: 40,
                      width: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: selected ? AppColors.goldWash(0.2) : AppColors.bg,
                        border: Border.all(color: selected ? AppColors.gold : AppColors.border),
                        borderRadius: BorderRadius.circular(AppRadius.small),
                      ),
                      child: TripSymbol(e, size: 20),
                    ),
                  );
                }).toList(),
              ),
              if (!editing) ...[
                const SizedBox(height: 16),
                Text('ТИП', style: kEyebrowStyle),
                const SizedBox(height: 8),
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
                  label: Text(
                    _start == null ? 'Выбрать даты' : '${ymd(_start!)} — ${_end == null ? '?' : ymd(_end!)}',
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _planned,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(hintText: 'Бюджет, ₽ — можно пропустить'),
                  style: TextStyle(color: AppColors.text),
                  onSubmitted: (_) => _submit(),
                ),
              ] else ...[
                const SizedBox(height: 16),
                Text(
                  'Даты и бюджет складываются из поездок по городам.',
                  style: TextStyle(color: AppColors.textDim),
                ),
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
        FilledButton(onPressed: _submit, child: Text(editing ? 'Сохранить' : 'Создать')),
      ],
    );
  }
}
