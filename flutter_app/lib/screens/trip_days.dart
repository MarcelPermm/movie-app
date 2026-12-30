part of 'trip_detail_screen.dart';

/// Calendar dates are indexed in UTC to avoid losing a day at a DST change.
/// The operations themselves stay in the trip ledger at their original dates.
class _TripDays extends StatefulWidget {
  const _TripDays({
    super.key,
    required this.trip,
    required this.cities,
    required this.rows,
    required this.date,
    required this.tile,
    required this.dayLabel,
    required this.onAdd,
    required this.onDate,
    required this.route,
  });
  final Trip trip;
  final List<Trip> cities;
  final List<TripExpense> rows;
  final String? date;
  final Widget Function(TripExpense) tile;
  final String Function(String) dayLabel;
  final ValueChanged<DateTime> onAdd;
  final ValueChanged<String> onDate;
  final ValueChanged<String> route;
  @override
  State<_TripDays> createState() => _TripDaysState();
}

class _TripDaysState extends State<_TripDays> {
  bool advance = false;
  static const week = ['пн', 'вт', 'ср', 'чт', 'пт', 'сб', 'вс'];
  int sum(Iterable<TripExpense> rows) => rows.fold<int>(0, (n, e) => n + e.cents);

  Widget _amount(String name, int cents, {bool strong = false}) => Row(
    children: [
      Expanded(
        child: Text(name, style: strong ? AppText.display(19) : TextStyle(color: AppColors.textDim)),
      ),
      const SizedBox(width: 10),
      Flexible(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            formatCents(cents),
            style: TextStyle(fontSize: strong ? 18 : 15, fontWeight: FontWeight.w700),
          ),
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final all = widget.rows;
    final trip = widget.trip;
    final start = parseDate(trip.startDate);
    final end = parseDate(trip.endDate);
    final events = [
      for (final t in [trip, ...widget.cities]) ...stopsFor(t),
    ]..sort((a, b) => a.key.split('/')[1].compareTo(b.key.split('/')[1]));
    final byDay = <String, List<TripExpense>>{};
    final before = <TripExpense>[], after = <TripExpense>[], undated = <TripExpense>[];
    for (final e in all) {
      final date = parseDate(e.date);
      if (date == null) {
        undated.add(e);
      } else if (start != null && date.isBefore(start)) {
        before.add(e);
      } else if (end != null && date.isAfter(end)) {
        after.add(e);
      } else {
        (byDay[ymd(date)] ??= []).add(e);
      }
    }
    final known = byDay.keys.toList()..sort();
    final dated = start != null && end != null && !end.isBefore(start);
    final origin = dated ? DateTime.utc(start.year, start.month, start.day) : null;
    final length = dated
        ? DateTime.utc(end.year, end.month, end.day).difference(origin!).inDays + 1
        : known.length;
    String dayAt(int index) => origin == null ? known[index] : ymd(origin.add(Duration(days: index)));
    final today = ymd(DateTime.now());
    bool contains(String? value) =>
        value != null &&
        length > 0 &&
        (dated
            ? value.compareTo(dayAt(0)) >= 0 && value.compareTo(dayAt(length - 1)) <= 0
            : known.contains(value));
    final selected = contains(widget.date)
        ? widget.date!
        : contains(today)
        ? today
        : known.firstOrNull ?? (length > 0 ? dayAt(0) : today);
    final daily = <String, int>{for (final entry in byDay.entries) entry.key: sum(entry.value)};
    final peak = daily.values.fold<int>(1, (p, n) => n > p ? n : p);
    final rows = byDay[selected] ?? const <TripExpense>[];
    final agenda = events.where((s) => s.key.split('/')[1].startsWith(selected));
    final chosen = parseDate(selected)!;
    final selectedIndex = origin == null
        ? known.indexOf(selected)
        : DateTime.utc(chosen.year, chosen.month, chosen.day).difference(origin).inDays;
    Widget extra(String title, List<TripExpense> entries) => ExpansionTile(
      tilePadding: EdgeInsets.zero,
      childrenPadding: EdgeInsets.zero,
      title: _amount(title, sum(entries)),
      children: [
        for (final e in entries)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(widget.dayLabel(e.date), style: kEyebrowStyle),
              widget.tile(e),
            ],
          ),
      ],
    );
    return PlannerPanel(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Расходы поездки', style: AppText.display(22)),
          const SizedBox(height: 12),
          if (start != null) ...[
            Row(
              children: [
                for (final (flag, name) in [(true, 'До поездки'), (false, 'По дням')])
                  Expanded(
                    child: TextButton(
                      onPressed: () => setState(() => advance = flag),
                      style: TextButton.styleFrom(
                        backgroundColor: advance == flag ? AppColors.goldWash(.16) : null,
                        foregroundColor: advance == flag ? AppColors.gold : AppColors.textDim,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.small)),
                      ),
                      child: Text(name, textAlign: TextAlign.center),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          if (advance && start != null) ...[
            _amount('Авансы', sum(before), strong: true),
            if (before.isEmpty)
              const Padding(padding: EdgeInsets.only(top: 14), child: Text('До поездки оплат пока нет.')),
            for (final e in before) ...[
              const SizedBox(height: 12),
              Text(widget.dayLabel(e.date), style: kEyebrowStyle),
              widget.tile(e),
            ],
            TextButton.icon(
              icon: const Icon(Icons.add),
              onPressed: () => widget.onAdd(DateTime(start.year, start.month, start.day - 1)),
              label: const Text('Добавить предоплату'),
            ),
          ] else ...[
            if (before.isNotEmpty) extra('Предоплата', before),
            _amount('В поездке', sum(byDay.values.expand((v) => v))),
            if (length > 0) ...[
              const SizedBox(height: 12),
              SizedBox(
                height: 134,
                child: LayoutBuilder(
                  builder: (_, box) {
                    final w = (box.maxWidth / length).clamp(48.0, 76.0);
                    return _DayBars(
                      key: ValueKey((trip.id, length, dayAt(0))),
                      initialOffset: (w * selectedIndex - box.maxWidth / 2 + w / 2).clamp(
                        0.0,
                        (w * length - box.maxWidth).clamp(0.0, double.infinity),
                      ),
                      count: length,
                      width: w,
                      builder: (_, i) {
                        final day = dayAt(i);
                        final date = parseDate(day)!;
                        final amount = daily[day] ?? 0;
                        final active = day == selected;
                        final color = active ? AppColors.gold : AppColors.textDim;
                        return Semantics(
                          selected: active,
                          button: true,
                          label: '${widget.dayLabel(day)} · ${formatCents(amount)}',
                          child: InkWell(
                            key: ValueKey('trip-day-$day'),
                            onTap: () => widget.onDate(day),
                            borderRadius: BorderRadius.circular(AppRadius.small),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 220),
                              margin: const EdgeInsets.symmetric(horizontal: 2),
                              decoration: BoxDecoration(
                                color: active ? AppColors.goldWash(.13) : null,
                                borderRadius: BorderRadius.circular(AppRadius.small),
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  Expanded(
                                    child: Align(
                                      alignment: Alignment.bottomCenter,
                                      child: AnimatedContainer(
                                        duration: MediaQuery.disableAnimationsOf(context)
                                            ? Duration.zero
                                            : const Duration(milliseconds: 240),
                                        width: 14,
                                        height: 4 + 58 * amount / peak,
                                        decoration: BoxDecoration(
                                          color: active
                                              ? color
                                              : amount == 0
                                              ? AppColors.border
                                              : AppColors.goldWash(.40),
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  SizedBox(
                                    height: 48,
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Column(
                                        children: [
                                          Text(
                                            week[date.weekday - 1],
                                            style: TextStyle(color: color, fontSize: 12),
                                          ),
                                          Text(
                                            '${date.day}',
                                            style: TextStyle(
                                              color: color,
                                              fontSize: 16,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
              const SizedBox(height: 18),
              _amount(widget.dayLabel(selected), sum(rows), strong: true),
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: () => widget.route(selected),
                icon: const Icon(Icons.route_outlined, size: 18),
                label: Text(
                  agenda.isEmpty
                      ? 'К маршруту'
                      : agenda.map((s) => '${s.key.split('/')[1].substring(11, 16)} · ${s.value}').join('  ·  '),
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (rows.isEmpty) Text('В этот день расходов пока нет.', style: TextStyle(color: AppColors.textDim)),
              for (final e in rows) widget.tile(e),
            ] else
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 14),
                child: Text('Задай даты поездки или добавь первую трату.'),
              ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () => widget.onAdd(chosen),
              icon: const Icon(Icons.add, size: 18),
              label: Text('Трата за ${widget.dayLabel(selected)}'),
            ),
            if (after.isNotEmpty) extra('После поездки', after),
            if (undated.isNotEmpty) extra('Без даты', undated),
          ],
        ],
      ),
    );
  }
}

class _DayBars extends StatefulWidget {
  const _DayBars({
    super.key,
    required this.initialOffset,
    required this.count,
    required this.width,
    required this.builder,
  });
  final double initialOffset;
  final int count;
  final double width;
  final IndexedWidgetBuilder builder;
  @override
  State<_DayBars> createState() => _DayBarsState();
}

class _DayBarsState extends State<_DayBars> {
  late final ScrollController controller = ScrollController(initialScrollOffset: widget.initialOffset);
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scrollbar(
    controller: controller,
    child: ListView.builder(
      controller: controller,
      scrollDirection: Axis.horizontal,
      itemExtent: widget.width,
      itemCount: widget.count,
      itemBuilder: widget.builder,
    ),
  );
}
