part of 'trip_detail_screen.dart';

int _sum(Iterable<TripExpense> entries) => entries.fold(0, (total, e) => total + e.cents);

/// One calendar shared by the agenda and ledger. Only bank dates affect totals.
/// The range is indexed lazily in UTC so a DST change never removes a date.
class _TripCalendar {
  final TripSchedule schedule;
  final List<TripExpense> rows;
  final List<TripStop> stops;
  final Map<String, List<TripStop>> events = {};
  final Map<String, TripStop?> links = {};
  final Map<String, List<TripExpense>> payments = {};
  final Map<String, List<TripExpense>> related = {};
  final List<TripExpense> advances = [], later = [], refunds = [], undated = [];
  final List<String> prefix = [], suffix = [];
  final Map<String, int> daily = {};
  late final int count, span;
  late final DateTime origin;
  late final String selected;
  late final TripStop? next;
  int peak = 1;
  int inTrip = 0;
  int outstanding = 0;

  _TripCalendar(this.schedule, this.rows, this.stops, String? focus, DateTime now) {
    final start = schedule.start;
    final end = schedule.end;
    final range = start != null && end != null && !end.isBefore(start);
    origin = range ? DateTime.utc(start.year, start.month, start.day) : DateTime.utc(now.year, now.month, now.day);
    span = range ? DateTime.utc(end.year, end.month, end.day).difference(origin).inDays + 1 : 0;
    final extra = <String>{};
    for (final event in stops) {
      (events[event.day] ??= []).add(event);
      // Ambiguous IDs in old merged trips must never lead to a guessed link.
      links[event.id] = links.containsKey(event.id) ? null : event;
      extra.add(event.day);
    }
    next = TripStop.next(stops, now);
    for (final row in rows) {
      if (!row.isPaid) outstanding += row.plannedAmount ?? 0;
      if (row.isRefund) refunds.add(row);
      if (row.stopId case final id? when links[id] != null) {
        (related[id] ??= []).add(row);
      }
      final date = parseDate(row.date);
      if (date == null || ymd(date) != row.date) {
        undated.add(row);
        continue;
      }
      (payments[row.date] ??= []).add(row);
      if (start != null && date.isBefore(start)) {
        if (!row.isRefund) advances.add(row);
      } else if (end != null && date.isAfter(end)) {
        if (!row.isRefund) later.add(row);
      } else {
        if (!row.isRefund) inTrip += row.cents;
        if (!range) extra.add(row.date);
      }
    }
    for (final entry in payments.entries) {
      final net = daily[entry.key] = _sum(entry.value);
      if (net.abs() > peak) peak = net.abs();
    }
    final today = ymd(now);
    if (!range) {
      extra.add(ymd(start ?? end ?? (extra.isEmpty ? now : parseDate(extra.first)!)));
    }
    for (final date in extra.toList()..sort()) {
      if (!range || date.compareTo(ymd(start)) < 0) {
        prefix.add(date);
      } else if (date.compareTo(ymd(end)) > 0) {
        suffix.add(date);
      }
    }
    count = prefix.length + span + suffix.length;
    selected = focus != null && indexOf(focus) >= 0
        ? focus
        : indexOf(today) >= 0
        ? today
        : range
        ? ymd(start)
        : dayAt(0);
  }

  int indexOf(String day) {
    final parsed = DateTime.tryParse('${day}T00:00Z');
    if (parsed == null) return -1;
    final delta = parsed.difference(origin).inDays;
    if (delta >= 0 && delta < span) return prefix.length + delta;
    final trailing = suffix.indexOf(day);
    return trailing != -1 ? prefix.length + span + trailing : prefix.indexOf(day);
  }

  String dayAt(int i) {
    if (i < prefix.length) return prefix[i];
    final n = i - prefix.length;
    if (n < span) return ymd(origin.add(Duration(days: n)));
    return suffix[n - span];
  }
}

const _weekday = ['пн', 'вт', 'ср', 'чт', 'пт', 'сб', 'вс'];
String _dayLabel(String day) {
  final d = parseDate(day);
  return d == null ? day : '${d.day} ${monthGenitive[d.month - 1]}';
}

class _TripDays extends StatefulWidget {
  const _TripDays({super.key, required this.calendar, required this.wide, required this.hide, required this.onDate});
  final _TripCalendar calendar;
  final bool wide;
  final bool hide;
  final ValueChanged<String> onDate;

  @override
  State<_TripDays> createState() => _TripDaysState();
}

class _TripDaysState extends State<_TripDays> {
  ScrollController? _scroll;
  int? _lastIndex;
  double? _lastExtent;
  double? _lastViewport;

  @override
  void dispose() {
    _scroll?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final cal = widget.calendar;
      final wide = widget.wide;
      final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
      final minWidth = 50.0 * scale;
      final arrows = box.maxWidth >= 96 + minWidth * 3 && cal.count * minWidth > box.maxWidth;
      final viewport = box.maxWidth - (arrows ? 96 : 0);
      final extent = (viewport / cal.count).clamp(minWidth, (wide ? 196 : 106) * scale);
      final previews =
          wide &&
          extent >= 122 * scale &&
          (cal.events.isNotEmpty || (!widget.hide && cal.daily.values.any((value) => value != 0)));
      final index = cal.indexOf(cal.selected);
      final offset = (extent * (index + 0.5) - viewport / 2).clamp(
        0.0,
        (extent * cal.count - viewport).clamp(0.0, double.infinity),
      );
      final duration = MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 180);
      if (_scroll == null) {
        _scroll = ScrollController(initialScrollOffset: offset, keepScrollOffset: false);
      } else if (index != _lastIndex || extent != _lastExtent || viewport != _lastViewport) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || !_scroll!.hasClients || _lastIndex != index) return;
          if (duration == Duration.zero) {
            _scroll!.jumpTo(offset);
          } else {
            _scroll!.animateTo(offset, duration: duration, curve: Curves.easeOut);
          }
        });
      }
      _lastIndex = index;
      _lastExtent = extent;
      _lastViewport = viewport;

      final height = 18 + (previews ? (widget.hide ? 76 : 96) : 54) * scale;
      final strip = ListView.builder(
        key: const ValueKey('trip-day-strip'),
        controller: _scroll,
        itemCount: cal.count,
        itemExtent: extent,
        scrollDirection: Axis.horizontal,
        itemBuilder: (context, i) {
          final day = cal.dayAt(i);
          final date = parseDate(day)!;
          final selected = i == index;
          final today = day == ymd(cal.schedule.today);
          final events = cal.events[day] ?? const <TripStop>[];
          final title = events.isEmpty ? 'Без событий' : events.first.title;
          final amount = cal.daily[day] ?? 0;
          final week = _weekday[date.weekday - 1];
          final color = selected || today ? AppColors.gold : AppColors.text;
          final barWidth = !widget.hide && amount != 0 ? 8 + (extent - 30) * amount.abs() / cal.peak : 0.0;
          return Semantics(
            button: true,
            selected: selected,
            excludeSemantics: true,
            label: [
              if (today) 'Сегодня',
              week,
              '${_dayLabel(day)} ${date.year}',
              title,
              if (!widget.hide) formatCents(amount),
            ].join(', '),
            onTap: () => widget.onDate(day),
            child: InkWell(
              key: ValueKey('trip-day-$day'),
              onTap: () => widget.onDate(day),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    previews && today ? 'Сегодня' : week.toUpperCase(),
                    style: TextStyle(
                      color: selected ? color : AppColors.textDim,
                      height: 1.1,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  SizedBox(
                    width: double.infinity,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Positioned(
                          left: i == 0 ? extent / 2 : 0,
                          right: i == cal.count - 1 ? extent / 2 : 0,
                          child: Divider(color: AppColors.border),
                        ),
                        Container(
                          width: 42 * scale,
                          height: 36 * scale,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: selected ? AppColors.gold : AppColors.bg,
                            shape: AppTheme.spec.id == AppThemeId.classic ? BoxShape.circle : BoxShape.rectangle,
                            border: !selected && today ? Border.all(color: color) : null,
                          ),
                          child: Text(
                            '${date.day}',
                            style: AppText.number(20, color: selected ? AppColors.onGold : color),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),
                  SizedBox(
                    height: 5,
                    child: barWidth > 0
                        ? Center(
                            child: Container(
                              width: barWidth,
                              height: 3,
                              color: amount < 0 ? AppColors.green : AppColors.gold,
                            ),
                          )
                        : events.isNotEmpty
                        ? Icon(Icons.circle, size: 5, color: color)
                        : null,
                  ),
                  if (previews) ...[
                    const SizedBox(height: 6),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      child: Text(
                        events.isEmpty ? '' : title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.3,
                          color: events.isEmpty ? AppColors.textDim : AppColors.text,
                        ),
                      ),
                    ),
                    if (!widget.hide)
                      Text(
                        amount == 0 ? '' : formatCents(amount),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13, height: 1.3, color: AppColors.textDim),
                      ),
                  ],
                ],
              ),
            ),
          );
        },
      );
      return SizedBox(
        height: height,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (arrows)
              IconButton(
                key: const ValueKey('trip-prev-day'),
                constraints: const BoxConstraints.tightFor(width: 48, height: 48),
                tooltip: 'Предыдущий день',
                onPressed: index > 0 ? () => widget.onDate(cal.dayAt(index - 1)) : null,
                icon: const Icon(Icons.chevron_left_rounded),
              ),
            SizedBox(
              width: (extent * cal.count).clamp(0.0, viewport),
              child: Scrollbar(controller: _scroll, child: strip),
            ),
            if (arrows)
              IconButton(
                key: const ValueKey('trip-next-day'),
                constraints: const BoxConstraints.tightFor(width: 48, height: 48),
                tooltip: 'Следующий день',
                onPressed: index < cal.count - 1 ? () => widget.onDate(cal.dayAt(index + 1)) : null,
                icon: const Icon(Icons.chevron_right_rounded),
              ),
          ],
        ),
      );
    },
  );
}
