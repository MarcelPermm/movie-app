part of 'diary_screen.dart';

// Reads ordinary entries from the live account on each rebuild. Neither the
// calendar nor its aggregates are materialised in the shared organizer.
class _Month extends StatelessWidget {
  const _Month({
    required this.month,
    required this.selected,
    required this.rows,
    required this.onPage,
    required this.onDay,
  });

  final DateTime month, selected;
  final Iterable<_Entry> rows;
  final ValueChanged<DateTime> onPage, onDay;
  static const _names = [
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

  @override
  Widget build(BuildContext context) {
    final today = _today;
    final groups = <DateTime, List<_Entry>>{};
    final energy = List.filled(_energy.length, 0);
    final feelings = List.filled(_feelings.length, 0);
    final events = List.filled(_events.length, 0);
    var entries = 0, moodCount = 0, energyCount = 0, positive = 0;
    final dayLastYear = DateTime(selected.year - 1, selected.month, selected.day);
    var anniversary = false;
    var last = today;
    for (final row in rows) {
      if (row.date.isAfter(last)) last = row.date;
      if (row.date == dayLastYear && dayLastYear.day == selected.day) anniversary = true;
      if (!DateUtils.isSameMonth(row.date, month)) continue;
      (groups[row.date] ??= []).add(row);
      entries++;
      if (row.mood >= 0) moodCount++;
      if (row.energy >= 0) {
        energyCount++;
        energy[row.energy]++;
      }
      for (final key in row.levels.keys) {
        feelings[key]++;
      }
      if (row.mood >= 3) {
        positive++;
        for (final key in row.tags) {
          events[key]++;
        }
      }
    }
    final next = DateTime(month.year, month.month + 1);
    final prev = DateTime(month.year, month.month - 1);
    final title = '${_names[month.month - 1]} ${month.year}';
    final paper = AppTheme.spec.id == AppThemeId.paper;
    final largeText = MediaQuery.textScalerOf(context).scale(16) > 21;
    final iconStyle = IconButton.styleFrom(
      backgroundColor: AppColors.bg.withValues(alpha: .86),
      disabledBackgroundColor: AppColors.bg.withValues(alpha: .62),
      foregroundColor: AppColors.text,
    );
    final period = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.medium),
          child: Stack(
            alignment: Alignment.centerLeft,
            children: [
              Positioned.fill(child: CustomPaint(painter: _WindowPrint(AppTheme.spec.id, -1, 1, skyline: true))),
              AspectRatio(aspectRatio: 600 / 151),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 13),
                child: Row(
                  children: [
                    IconButton(
                      style: iconStyle,
                      tooltip: 'Предыдущий месяц',
                      onPressed: prev.year < 1900 ? null : () => onPage(prev),
                      icon: const Icon(Icons.chevron_left_rounded),
                    ),
                    Expanded(
                      flex: 2,
                      child: Semantics(
                        header: true,
                        liveRegion: true,
                        child: Padding(
                          padding: const EdgeInsets.only(left: 10),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              title.replaceFirst(' ', '\n'),
                              semanticsLabel: title,
                              style: AppText.display(
                                MediaQuery.sizeOf(context).width > 700 ? 33 : 23,
                                height: 1.2,
                                color: paper ? const Color(0xff243e3b) : const Color(0xfffff5df),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (!largeText) const Spacer(),
                    IconButton(
                      style: iconStyle,
                      tooltip: 'Следующий месяц',
                      onPressed: next.isAfter(last) ? null : () => onPage(next),
                      icon: const Icon(Icons.chevron_right_rounded),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 21),
        _grid(context, groups, last),
        _gap,
        Text(
          'Погода показывает настроение, перо — запись без оценки. Число под датой — несколько отметок.',
          style: _muted,
        ),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 12,
          children: [
            if (!DateUtils.isSameMonth(month, today))
              TextButton(
                onPressed: () => onPage(DateTime(today.year, today.month)),
                child: const Text('Текущий месяц'),
              ),
            if (anniversary && DateUtils.isSameMonth(month, selected))
              TextButton.icon(
                onPressed: () => onDay(dayLastYear),
                icon: const Icon(Icons.history_rounded, size: 20),
                label: Text('${_pretty(selected)} год назад'),
              ),
          ],
        ),
      ],
    );
    final summary = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Месяц в записях', style: AppText.display(27, height: 1.25)),
        _gap,
        if (entries == 0)
          const Text('Записей за этот месяц пока нет. Выбери день в календаре, чтобы написать о нём.')
        else ...[
          Wrap(
            spacing: 24,
            runSpacing: 12,
            children: [
              _number('Дней с записями', groups.length),
              _number('Записей', entries),
              _number('Отметок настроения', moodCount),
            ],
          ),
          _gap,
          Text('Учитываются только твои отметки. У пропусков нет оценки.', style: _muted),
          if (feelings.any((v) => v > 0)) ...[
            const SizedBox(height: 24),
            Text('Частые чувства', style: _heading),
            Text('В скольких записях отмечено каждое чувство', style: _muted),
            _gap,
            _bars(context, _feelings, feelings, entries, top: true),
          ],
          if (energyCount > 0) ...[
            const SizedBox(height: 24),
            Text('Энергия', style: _heading),
            Text('Отметок энергии · $energyCount', style: _muted),
            _gap,
            _bars(context, _energy, energy, energyCount),
          ],
          if (events.any((v) => v > 0)) ...[
            const SizedBox(height: 24),
            Text('В приятные моменты', style: _heading),
            Text(
              'Записей с «Хорошо» или «Отлично» · $positive. Эти события отмечены вместе с настроением. Причина неизвестна.',
              style: _muted,
            ),
            _gap,
            _bars(context, _events, events, positive, top: true),
          ],
        ],
      ],
    );
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 860;
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(wide ? 32 : 10, 8, wide ? 32 : 10, 40),
          child: wide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 11, child: period),
                    const SizedBox(width: 46),
                    Expanded(
                      flex: 10,
                      child: Padding(padding: const EdgeInsets.only(top: 12), child: summary),
                    ),
                  ],
                )
              : Column(
                  children: [
                    period,
                    const Divider(height: 32),
                    Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: summary),
                  ],
                ),
        );
      },
    );
  }

  Widget _number(String label, int count) => Semantics(
    label: '$label · $count',
    excludeSemantics: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('$count', style: AppText.number(34).copyWith(color: AppColors.gold)),
        Text(label, style: _muted),
      ],
    ),
  );

  Widget _bars(BuildContext context, List<String> labels, List<int> counts, int total, {bool top = false}) {
    final items = counts.indexed.where((it) => !top || it.$2 > 0).toList();
    if (top) items.sort((a, b) => a.$2 == b.$2 ? a.$1.compareTo(b.$1) : b.$2.compareTo(a.$2));
    return Column(
      children: [
        for (final (i, n) in items.take(3))
          Semantics(
            label: '${labels[i]} · $n из $total',
            excludeSemantics: true,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  Expanded(flex: 5, child: Text(labels[i])),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 6,
                    child: TweenAnimationBuilder<double>(
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 250),
                      curve: Curves.easeOutCubic,
                      tween: Tween(begin: 0, end: n / total),
                      builder: (_, t, child) => LinearProgressIndicator(
                        value: t,
                        color: identical(labels, _feelings)
                            ? Color.lerp(_tints[i], AppColors.text, AppTheme.spec.isDark ? 0 : .36)
                            : AppColors.gold,
                        backgroundColor: AppColors.surfaceHigh,
                        minHeight: 6,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text('$n', style: const TextStyle(fontWeight: FontWeight.bold)),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _grid(BuildContext context, Map<DateTime, List<_Entry>> groups, DateTime last) {
    final count = DateUtils.getDaysInMonth(month.year, month.month);
    final offset = month.weekday - 1;
    return Column(
      children: [
        Row(
          children: [
            for (final label in _week)
              Expanded(
                child: Text(label, textAlign: TextAlign.center, style: _muted),
              ),
          ],
        ),
        const SizedBox(height: 6),
        for (var week = 0; week * 7 < count + offset; week++)
          DecoratedBox(
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: AppColors.border.withValues(alpha: .6))),
            ),
            child: Row(
              children: [
                for (var index = week * 7; index < week * 7 + 7; index++)
                  Expanded(
                    child: index < offset || index >= count + offset
                        ? const SizedBox.shrink()
                        : _cell(context, _shift(month, index - offset), groups, last),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _cell(BuildContext context, DateTime day, Map<DateTime, List<_Entry>> groups, DateTime last) {
    final selectedDay = selected == day;
    final group = groups[day] ?? const <_Entry>[];
    final marks = group.reversed.where((e) => e.mood >= 0).map((e) => e.mood).toList();
    final future = day.isAfter(last) && group.isEmpty;
    final ink = future
        ? AppColors.textDim.withValues(alpha: .55)
        : group.isEmpty
        ? AppColors.textDim
        : AppColors.text;
    final label = [
      _pretty(day),
      if (group.isEmpty) 'нет записей' else 'записей ${group.length}',
      if (marks.isNotEmpty) 'отметок настроения ${marks.length}',
      if (marks.length <= 2) ...marks.map((m) => _moods[m]),
    ].join(', ');
    final radius = BorderRadius.circular(AppRadius.small);
    return Semantics(
      label: label,
      selected: selectedDay,
      button: true,
      enabled: !future,
      onTap: future ? null : () => onDay(day),
      excludeSemantics: true,
      child: Material(
        color: selectedDay ? AppColors.goldWash(.15) : Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: radius),
        child: InkWell(
          key: ValueKey('month-${day.toIso8601String().substring(0, 10)}'),
          onTap: future ? null : () => onDay(day),
          borderRadius: radius,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Column(
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '${day.day}',
                    style: TextStyle(
                      color: selectedDay ? AppColors.gold : ink,
                      fontSize: 16,
                      fontWeight: group.isNotEmpty ? FontWeight.bold : FontWeight.w500,
                    ),
                  ),
                ),
                const SizedBox(height: 3),
                SizedBox(
                  height: 24,
                  child: group.isEmpty
                      ? null
                      : marks.isEmpty
                      ? Icon(Icons.edit_note_rounded, size: 20, color: AppColors.textDim)
                      : marks.length > 2
                      ? FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '${marks.length}',
                            style: TextStyle(color: AppColors.gold, fontWeight: FontWeight.bold),
                          ),
                        )
                      : FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (final m in marks) CustomPaint(size: const Size.square(22), painter: _WeatherMark(m)),
                            ],
                          ),
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
