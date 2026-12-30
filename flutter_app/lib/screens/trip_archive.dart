part of 'trips_screen.dart';

/// The journey in focus is an illustrated travel ticket. Archive rows use a
/// smaller print with the same artwork, independent of their neighbours.
class _ArchiveTrip extends StatelessWidget {
  const _ArchiveTrip({required this.model, required this.menu});
  final _TripCard model;
  final Widget menu;
  TripSchedule get s => model.schedule;
  Trip get trip => s.trip;
  bool get paper => AppTheme.spec.id == AppThemeId.paper;
  bool get pulse => AppTheme.spec.id == AppThemeId.bento;

  Widget art() => TripArt(destination: trip.name, tripId: trip.id, phase: s.phase, cover: model.cover);

  Widget cities() => Wrap(
    spacing: 8,
    runSpacing: 4,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      for (int i = 0; i < model.children.length; i++) ...[
        if (i > 0) Icon(Icons.arrow_right_alt, size: 18, color: AppColors.textDim),
        Text(model.children[i].name, style: const TextStyle(fontWeight: FontWeight.w600)),
      ],
    ],
  );

  Widget caption(BuildContext context, double size) =>
      Text(trip.name, maxLines: 3, overflow: TextOverflow.ellipsis, style: AppText.display(size, height: 1.05));

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
      final compact = box.maxWidth < 355 * scale;
      final desktop = box.maxWidth >= 525 && scale <= 1.4;
      final radius = BorderRadius.circular(
        paper
            ? 3
            : pulse
            ? 14
            : 21,
      );
      final next = s.phase == TripPhase.active ? nextStop(trip, cities: model.children) : null;
      final ticketColor = paper
          ? AppColors.surface
          : pulse
          ? AppColors.surface
          : Color.alphaBlend(AppColors.gold.withValues(alpha: .028), AppColors.surface);
      if (!model.featured) {
        return Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: () => model.onOpen(trip),
            onLongPress: () => model._menu(context),
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: AppColors.border)),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (box.maxWidth >= 318 && scale < 1.55) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(paper ? 2 : 10),
                        child: SizedBox(
                          width: desktop
                              ? 158
                              : compact
                              ? 92
                              : 108,
                          height: desktop ? 106 : 96,
                          child: art(),
                        ),
                      ),
                      SizedBox(width: desktop ? 18 : 13),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              if (trip.emoji.isNotEmpty) ...[
                                TripSymbol(trip.emoji, size: 16),
                                const SizedBox(width: 5),
                              ],
                              Flexible(
                                child: Text(
                                  s.status,
                                  style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.gold, fontSize: 13),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          caption(context, desktop ? 26 : 21),
                          if (s.phase != TripPhase.undated) ...[
                            const SizedBox(height: 5),
                            Text(s.dates, style: TextStyle(fontSize: 13, color: AppColors.textDim)),
                          ],
                          if (trip.subtitle.isNotEmpty)
                            Text(trip.subtitle, maxLines: 2, overflow: TextOverflow.ellipsis),
                          if (model.children.isNotEmpty) ...[const SizedBox(height: 6), cities()],
                          if (next != null) ...[const SizedBox(height: 6), Text(next)],
                          if (!model.hideMoney && (model.actualCents != 0 || model.planned > 0)) ...[
                            const SizedBox(height: 6),
                            Text(
                              [
                                formatCents(model.actualCents),
                                if (model.planned > 0) 'из ${formatMoney(model.planned)}',
                              ].join(' '),
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                                color: model.planned > 0 && model.actualCents > model.planned * 100
                                    ? AppColors.red
                                    : AppColors.text,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    menu,
                  ],
                ),
              ),
            ),
          ),
        );
      }
      final accent = AppColors.gold;
      final isPast = s.phase == TripPhase.past;
      final sub = trip.subtitle.trim();
      final hasMoney = !model.hideMoney && (model.actualCents != 0 || model.planned > 0);
      final open = FilledButton.icon(
        key: const ValueKey('archive-open'),
        onPressed: () => model.onOpen(trip),
        icon: Icon(isPast ? Icons.auto_stories_outlined : Icons.east_rounded, size: 21),
        label: Text(
          isPast
              ? 'К поездке'
              : s.phase == TripPhase.active
              ? 'Маршрут'
              : 'К плану',
          maxLines: 2,
        ),
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 50),
          padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 17, vertical: 10),
        ),
      );
      final actions = Wrap(
        spacing: 10,
        runSpacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          open,
          if (!isPast && !LocalLedger.owns(trip.id)) TripWalletButton(tripId: trip.id, compact: compact),
        ],
      );
      final inset = desktop ? 25.0 : 16.0;
      // Text lives on a fully opaque field. The paper and ink gradient is
      // entirely above the title, including on user-selected cover photos.
      final poster = Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: desktop
                    ? 216
                    : compact
                    ? 124
                    : 162,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    art(),
                    Align(
                      alignment: Alignment.bottomCenter,
                      child: Container(
                        height: desktop ? 52 : 35,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [ticketColor.withValues(alpha: 0), ticketColor],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(inset, 0, inset, 15),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    caption(
                      context,
                      desktop
                          ? 49
                          : compact
                          ? 32
                          : 39,
                    ),
                    if (s.phase != TripPhase.undated) ...[
                      const SizedBox(height: 6),
                      Text(
                        s.dates,
                        style: TextStyle(color: AppColors.textDim, fontSize: desktop ? 16 : 14),
                      ),
                    ],
                    if (sub.isNotEmpty) ...[const SizedBox(height: 6), Text(sub)],
                    if (model.children.isNotEmpty) ...[const SizedBox(height: 8), cities()],
                    if (next != null) ...[
                      const SizedBox(height: 12),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.schedule_rounded, color: accent, size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              next,
                              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: accent),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          Positioned(
            top: 14,
            left: inset,
            right: 74,
            child: Align(
              alignment: Alignment.topLeft,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: paper ? AppColors.bg : const Color(0xED101820),
                  borderRadius: BorderRadius.circular(paper ? 2 : 8),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (trip.emoji.isNotEmpty) ...[TripSymbol(trip.emoji, size: 18), const SizedBox(width: 8)],
                      Flexible(
                        child: Text(
                          s.marker,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: paper || pulse ? accent : const Color(0xFFFFE1AF),
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned(top: 9, right: 9, child: menu),
        ],
      );
      Widget money() => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 7,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(formatCents(model.actualCents), style: AppText.number(desktop ? 25 : 21)),
              Text(
                model.planned > 0 ? 'из ${formatMoney(model.planned)}' : 'потрачено',
                style: TextStyle(color: AppColors.textDim, fontSize: 14),
              ),
            ],
          ),
          if (model.planned > 0) ...[
            const SizedBox(height: 5),
            Text(
              '${model.actualCents > model.planned * 100 ? "Перерасход" : "Осталось"} ${formatCents((model.planned * 100 - model.actualCents).abs())}',
              style: TextStyle(
                color: model.actualCents > model.planned * 100 ? AppColors.red : AppColors.textDim,
                fontSize: 14,
              ),
            ),
          ],
        ],
      );
      return Material(
        color: ticketColor,
        clipBehavior: Clip.antiAlias,
        borderRadius: radius,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(onTap: () => model.onOpen(trip), onLongPress: () => model._menu(context), child: poster),
            CustomPaint(
              painter: _Perforation(AppColors.bg, AppColors.textDim.withValues(alpha: .40)),
              size: const Size(double.infinity, 18),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(inset, 10, inset, 18),
              child: !hasMoney
                  ? Align(alignment: Alignment.centerRight, child: actions)
                  : desktop && box.maxWidth > 560 * scale
                  ? Row(
                      children: [
                        Expanded(child: money()),
                        const SizedBox(width: 10),
                        actions,
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [money(), const SizedBox(height: 13), actions],
                    ),
            ),
          ],
        ),
      );
    },
  );
}

class _Perforation extends CustomPainter {
  const _Perforation(this.bg, this.line);
  final Color bg, line;
  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    final p = Paint()..color = bg;
    canvas.drawCircle(Offset(0, y), y, p);
    canvas.drawCircle(Offset(size.width, y), y, p);
    p
      ..color = line
      ..strokeWidth = 1;
    for (double x = 16; x < size.width - 20; x += 10) {
      canvas.drawLine(Offset(x, y), Offset(x + 5, y), p);
    }
  }

  @override
  bool shouldRepaint(_Perforation old) => old.line != line || old.bg != bg;
}

class _TravelCalendar extends StatefulWidget {
  const _TravelCalendar({super.key, this.year, required this.schedules, required this.open});
  final int? year;
  final List<TripSchedule> schedules;
  final void Function(Trip, String) open;
  @override
  State<_TravelCalendar> createState() => _TravelCalendarState();
}

class _TravelCalendarState extends State<_TravelCalendar> {
  static const months = [
    'Январь',
    'Февраль',
    'Март',
    'Апрель',
    'Май',
    'Июнь',
    'Июль',
    'Август',
    'Сентябрь',
    'Октябрь',
    'Ноябрь',
    'Декабрь',
  ];
  late DateTime month = firstMonth();
  DateTime firstMonth() {
    final s = widget.schedules.first;
    final d = s.phase == TripPhase.active ? s.today : (s.start ?? s.end!);
    final year = widget.year;
    if (year != null && year > d.year) return DateTime(year);
    return DateTime(d.year, d.month);
  }

  void move(int by) => setState(() => month = DateTime(month.year, month.month + by));
  Future<void> pick(DateTime date, List<TripSchedule> options) async {
    if (options.isEmpty) return;
    final id = Organizer.user;
    final choice = options.length == 1
        ? options.first.trip
        : await showModalBottomSheet<Trip>(
            context: context,
            showDragHandle: true,
            useSafeArea: true,
            builder: (c) => ListView.builder(
              shrinkWrap: true,
              itemCount: options.length,
              itemBuilder: (c, i) => ListTile(
                leading: const Icon(Icons.near_me_outlined),
                title: Text(options[i].trip.name),
                subtitle: Text(options[i].dates),
                onTap: () => Navigator.pop(c, options[i].trip),
              ),
            ),
          );
    if (mounted && choice != null && id == Organizer.user) widget.open(choice, ymd(date));
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final n = DateUtils.getDaysInMonth(month.year, month.month);
      final first = month.weekday - 1;
      final last = DateTime(month.year, month.month, n);
      final today = DateUtils.dateOnly(DateTime.now());
      final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
      final compact = box.maxWidth < 336 || scale > 1.45;
      String legend(TripSchedule s) {
        final start = s.start ?? s.end!, finish = s.end ?? s.start!;
        final a = start.isBefore(month) ? 1 : start.day;
        final b = finish.isAfter(last) ? n : finish.day;
        final period = a == b ? '$a' : '$a–$b';
        return '${s.trip.name} · $period';
      }

      final entries = <int, List<TripSchedule>>{};
      final matches = <TripSchedule>[];
      for (final s in widget.schedules) {
        final a = s.start ?? s.end!, b = s.end ?? s.start!;
        if (a.isAfter(last) || b.isBefore(month) || a.isAfter(b)) continue;
        matches.add(s);
        final end = b.isAfter(last) ? n : b.day;
        for (int i = a.isBefore(month) ? 1 : a.day; i <= end; i++) {
          (entries[i] ??= []).add(s);
        }
      }
      final quiet = MediaQuery.disableAnimationsOf(context);
      final space = box.maxWidth / 7;
      Widget day(int i) {
        if (i < 1 || i > n) return SizedBox(width: space);
        final d = DateTime(month.year, month.month, i);
        final items = entries[i] ?? const <TripSchedule>[];
        final active = items.isNotEmpty;
        final here = d == today;
        final feature = active && items.contains(widget.schedules.first);
        final c = feature ? AppColors.gold : AppColors.blue;
        final bg = active ? c.withValues(alpha: AppTheme.spec.isDark ? .18 : .12) : Colors.transparent;
        final before = active && (entries[i - 1]?.any(items.contains) ?? false) && d.weekday != 1;
        final after = active && (entries[i + 1]?.any(items.contains) ?? false) && d.weekday != 7;
        final text = Text(
          '$i',
          style: TextStyle(
            fontSize: 15,
            fontWeight: active || here ? FontWeight.w700 : FontWeight.w400,
            color: here || active ? AppColors.text : AppColors.textDim,
          ),
        );
        final label =
            '${ymd(d)}${here ? ", сегодня" : ""}${active ? ", ${items.map((s) => s.trip.name).join(", ")}" : ""}';
        final cell = Center(
          child: Container(
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.horizontal(
                left: Radius.circular(before ? 0 : 14),
                right: Radius.circular(after ? 0 : 14),
              ),
            ),
            height: 40 * scale.clamp(1.0, 1.18),
            child: Center(
              child: Container(
                width: 42,
                height: 42,
                alignment: Alignment.center,
                decoration: here
                    ? BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.gold, width: 1.8),
                      )
                    : null,
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.center,
                  children: [
                    text,
                    if (active)
                      Positioned(
                        bottom: -4,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (int j = 0; j < items.length && j < 3; j++)
                              Container(
                                width: 4,
                                height: 4,
                                margin: const EdgeInsets.symmetric(horizontal: 1),
                                decoration: BoxDecoration(shape: BoxShape.circle, color: AppColors.text),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
        return SizedBox(
          width: space,
          height: 50 * scale.clamp(1.0, 1.15),
          child: Semantics(
            label: label,
            button: active,
            excludeSemantics: true,
            onTap: active ? () => pick(d, items) : null,
            child: active
                ? InkWell(key: ValueKey('travel-day-${ymd(d)}'), onTap: () => pick(d, items), child: cell)
                : cell,
          ),
        );
      }

      return Column(
        key: const ValueKey('travel-calendar'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('${months[month.month - 1]} ${month.year}', style: AppText.display(23, height: 1.19)),
              ),
              IconButton(tooltip: 'Предыдущий месяц', onPressed: () => move(-1), icon: const Icon(Icons.chevron_left)),
              IconButton(tooltip: 'Следующий месяц', onPressed: () => move(1), icon: const Icon(Icons.chevron_right)),
            ],
          ),
          if (!compact) ...[
            const SizedBox(height: 7),
            Row(
              children: [
                for (final name in ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'])
                  Expanded(
                    child: Text(
                      name,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13, color: AppColors.textDim),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            TweenAnimationBuilder<double>(
              key: ValueKey(month),
              tween: Tween(begin: 0, end: 1),
              duration: quiet ? Duration.zero : const Duration(milliseconds: 180),
              builder: (_, v, child) => Transform.translate(offset: Offset(0, (1 - v) * 6), child: child),
              child: Column(
                children: [
                  for (int j = 0; j < n + first; j += 7)
                    Row(children: [for (int k = 0; k < 7; k++) Expanded(child: day(j + k + 1 - first))]),
                ],
              ),
            ),
          ],
          if (matches.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text('В этом месяце поездок нет', style: TextStyle(color: AppColors.textDim)),
            )
          else ...[
            if (compact) ...[
              Text('Дни в поездках', style: TextStyle(color: AppColors.textDim)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (int i = 1; i <= n; i++)
                    if (entries.containsKey(i)) SizedBox(width: (54 * scale).clamp(54.0, 100.0), child: day(i)),
                ],
              ),
            ],
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 12),
                Divider(color: AppColors.border, height: 1),
                const SizedBox(height: 13),
                Wrap(
                  spacing: 14,
                  runSpacing: 7,
                  children: [
                    for (final s in matches.take(3))
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.circle,
                            size: 9,
                            color: widget.schedules.first == s ? AppColors.gold : AppColors.blue,
                          ),
                          const SizedBox(width: 7),
                          Flexible(
                            child: Text(
                              legend(s),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 14, color: AppColors.textDim),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ],
            ),
          ],
          if (matches.length > 3)
            TextButton(
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                useSafeArea: true,
                showDragHandle: true,
                builder: (c) => ListView.builder(
                  shrinkWrap: true,
                  itemCount: matches.length,
                  itemBuilder: (_, i) {
                    final s = matches[i];
                    return ListTile(
                      title: Text(s.trip.name),
                      subtitle: Text(s.dates),
                      onTap: () {
                        Navigator.pop(c);
                        widget.open(s.trip, ymd((s.start ?? s.end!).isBefore(month) ? month : s.start ?? s.end!));
                      },
                    );
                  },
                ),
              ),
              child: Text('Все поездки месяца · ${matches.length}'),
            ),
          if (month != firstMonth())
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                icon: const Icon(Icons.undo_rounded, size: 19),
                label: const Text('К выбранной поездке'),
                onPressed: () => setState(() => month = firstMonth()),
              ),
            ),
        ],
      );
    },
  );
}
