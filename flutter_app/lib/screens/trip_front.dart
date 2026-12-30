part of 'trip_detail_screen.dart';

class _TripTabs extends StatelessWidget {
  const _TripTabs({required this.selected, required this.onSelect});
  final int selected;
  final ValueChanged<int> onSelect;

  static const _pages = [
    ('Маршрут', Icons.route_outlined),
    ('Расходы', Icons.account_balance_wallet_outlined),
    ('Сборы', Icons.checklist_rounded),
  ];

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final room = box.maxWidth * 16 / MediaQuery.textScalerOf(context).scale(16);
      Widget tab(int index) {
        final (label, glyph) = _pages[index];
        final current = index == selected;
        final icon = Icon(glyph, size: 20, semanticLabel: room < 239 ? label : null);
        final color = current ? AppColors.gold : AppColors.textDim;
        return Expanded(
          child: Tooltip(
            message: room < 239 ? label : '',
            excludeFromSemantics: true,
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(width: current ? 3 : 1, color: current ? color : AppColors.border),
                ),
              ),
              child: TextButton(
                key: ValueKey('trip-tab-$index'),
                onPressed: () => onSelect(index),
                style: TextButton.styleFrom(
                  foregroundColor: color,
                  textStyle: TextStyle(
                    fontFamily: AppTheme.spec.bodyFont,
                    fontSize: room < 300 ? 13 : 15,
                    fontWeight: current ? FontWeight.w800 : FontWeight.w600,
                  ),
                  minimumSize: const Size(48, 50),
                  shape: const RoundedRectangleBorder(),
                  padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 10),
                ),
                child: Semantics(
                  selected: current,
                  child: room < 239
                      ? icon
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (room > 460) ...[icon, const SizedBox(width: 9)],
                            Flexible(child: Text(label, textAlign: TextAlign.center)),
                          ],
                        ),
                ),
              ),
            ),
          ),
        );
      }

      return Row(children: [for (var i = 0; i < _pages.length; i++) tab(i)]);
    },
  );
}

class _TripFront extends StatelessWidget {
  const _TripFront({
    required this.cal,
    required this.cities,
    required this.wide,
    required this.hide,
    required this.next,
    required this.onOpen,
    required this.onPacking,
    required this.now,
  });
  final _TripCalendar cal;
  final List<Trip> cities;
  final bool wide, hide;
  final TripStop? next;
  final VoidCallback onOpen, onPacking;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final repo = context.watch<TripRepository>();
    final schedule = cal.schedule;
    final trip = schedule.trip;
    final phase = schedule.phase;
    final stop = next;
    final future = phase == TripPhase.future;
    final inset = wide
        ? 0.0
        : MediaQuery.sizeOf(context).width < 360
        ? 12.0
        : MediaQuery.sizeOf(context).width < 600
        ? 18.0
        : 28.0;
    final largeType = MediaQuery.textScalerOf(context).scale(16) > 22;
    final dates = phase == TripPhase.active ? schedule.dates.split('  ·  ').first : schedule.dates;
    final image = LayoutBuilder(
      builder: (context, box) => SizedBox(
        height: wide
            ? (box.maxWidth * .48).clamp(170.0, 240.0)
            : (box.maxWidth * .30).clamp(84.0, largeType && box.maxWidth < 500 ? 96.0 : 184.0),
        child: TripArt(key: const ValueKey('trip-detail-art'), destination: trip.name, tripId: trip.id, phase: phase),
      ),
    );
    final overview = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (phase == TripPhase.undated)
          TextButton.icon(
            onPressed: onOpen,
            icon: const Icon(Icons.date_range_outlined),
            label: const Text('Выбрать даты'),
          )
        else ...[
          if (!future)
            Text(
              schedule.marker.toUpperCase(),
              style: kEyebrowStyle.copyWith(fontWeight: FontWeight.w700, fontSize: 12.5, color: AppColors.gold),
            ),
          if (!future) const SizedBox(height: 6),
          Text(
            future ? schedule.marker : dates,
            style: AppText.display(future ? (wide ? 42 : 30) : (wide ? 28 : 22), height: 1.24),
          ),
          if (future)
            Text(
              schedule.dates,
              style: TextStyle(fontSize: wide ? 17 : 14, color: AppColors.textDim),
            ),
        ],
        if (trip.subtitle.isNotEmpty) Text(trip.subtitle),
        if (cities.isNotEmpty) Text(cities.map((city) => city.name).join('  →  ')),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        image,
        Padding(
          padding: EdgeInsets.fromLTRB(inset, wide ? 24 : 14, inset, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (stop != null) ...[
                _NextStop(stop, now: now, onTap: onOpen, wide: wide),
                if (wide) ...[const Divider(height: 40), overview],
              ] else
                overview,
              if (future) _Readiness(trip, onPacking: onPacking),
              if (stop == null || wide) ...[
                SizedBox(height: wide ? 22 : 10),
                if (!hide)
                  TripBudget(actualCents: _sum(cal.rows), planned: repo.plannedOf(trip), compact: true)
                else
                  const Text('Суммы скрыты'),
              ],
              if (cal.outstanding > 0 && !hide) ...[
                const SizedBox(height: 6),
                Text(
                  'Запланировано ещё ${formatMoney(cal.outstanding)}',
                  style: TextStyle(color: AppColors.blue, fontWeight: FontWeight.w600),
                ),
              ],
              if (phase == TripPhase.past) ...[
                const SizedBox(height: 12),
                TravelStoryButton(
                  trip: trip,
                  expenses: cal.rows,
                  stops: cal.stops,
                  hidden: hide,
                  children: cities.map((c) => c.id).toSet(),
                  complete: repo.hasExpenseDetails(trip.id) && cities.every((c) => repo.hasExpenseDetails(c.id)),
                ),
              ],
              if (!wide) ...[const SizedBox(height: 8), const Divider()],
            ],
          ),
        ),
      ],
    );
  }
}

class _NextStop extends StatelessWidget {
  const _NextStop(this.stop, {required this.now, required this.onTap, required this.wide});
  final TripStop stop;
  final DateTime now;
  final VoidCallback onTap;
  final bool wide;
  @override
  Widget build(BuildContext context) {
    final here = stop.offset == null ? now : now.toUtc().add(Duration(minutes: stop.offset!));
    final today = DateUtils.isSameDay(here, stop.wall);
    final until = (stop.instant.difference(now).inSeconds / 60).ceil();
    final when = today ? (until <= 0 ? 'Сейчас' : 'Через ${_interval(until)}') : _dayLabel(stop.day);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          key: const ValueKey('trip-next'),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: LayoutBuilder(
              builder: (context, box) {
                final stack = box.maxWidth < MediaQuery.textScalerOf(context).scale(306);
                final time = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(stop.time, style: AppText.number(wide ? 52 : 36, color: AppColors.gold)),
                    if (stop.offset != null)
                      Text(_zone(stop.offset), style: TextStyle(color: AppColors.textDim, fontSize: 12)),
                  ],
                );
                final title = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ДАЛЬШЕ · ${when.toUpperCase()}',
                      style: kEyebrowStyle.copyWith(fontWeight: FontWeight.w700, fontSize: 12.5, color: AppColors.gold),
                    ),
                    const SizedBox(height: 5),
                    Text(stop.title, style: AppText.display(wide ? 27 : 20, height: 1.26)),
                  ],
                );
                if (stack) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [time, const SizedBox(height: 8), title],
                  );
                }
                return Row(
                  children: [
                    time,
                    SizedBox(width: wide ? 22 : 16),
                    Expanded(child: title),
                    Icon(Icons.chevron_right_rounded, size: 20, color: AppColors.textDim),
                  ],
                );
              },
            ),
          ),
        ),
        if (stop.address.isNotEmpty) _Address(stop.address),
      ],
    );
  }
}
