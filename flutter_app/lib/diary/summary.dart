part of 'diary_screen.dart';

/// Семь дней до выбранной даты включительно. У записи может не быть
/// настроения, у одного дня могут быть разные отметки.
class _Summary extends StatelessWidget {
  const _Summary(this.day, this.rows, this.onFilter, this.onDay, this.notes);
  final Widget notes;

  final DateTime day;
  final List<_Entry> rows;
  final ValueChanged<int> onFilter;
  final ValueChanged<DateTime> onDay;

  @override
  Widget build(BuildContext context) {
    const metric = TextStyle(fontWeight: FontWeight.w600);
    final days = {for (var i = -6; i <= 0; i++) _shift(day, i): <_Entry>[]};
    final counts = List.filled(_events.length, 0);
    var entries = 0, moods = 0;
    for (final row in rows) {
      final group = days[row.date];
      if (group == null) continue;
      group.add(row);
      entries++;
      if (row.mood >= 0) moods++;
      for (final tag in row.tags) {
        counts[tag]++;
      }
    }
    final recorded = days.values.where((v) => v.isNotEmpty).length;
    final tags = counts.indexed.where((item) => item.$2 > 0).toList()
      ..sort((a, b) => a.$2 == b.$2 ? a.$1.compareTo(b.$1) : b.$2.compareTo(a.$2));
    return Column(
      key: const ValueKey('diary-summary'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _gap,
        LayoutBuilder(
          builder: (context, box) {
            final min = math.max(48.0, MediaQuery.textScalerOf(context).scale(32));
            final columns = box.maxWidth >= min * 7 ? 7 : (box.maxWidth / min).floor().clamp(1, 4);
            return Wrap(
              runSpacing: 4,
              children: [
                for (final entry in days.entries)
                  SizedBox(width: box.maxWidth / columns, child: _dayButton(entry.key, entry.value)),
              ],
            );
          },
        ),
        const Divider(height: 32),
        notes,
        const SizedBox(height: 26),
        Semantics(header: true, child: Text('Неделя в заметках', style: _heading)),
        const SizedBox(height: 4),
        Text('${_pretty(days.keys.first)} — ${_pretty(day)}', style: _muted),
        _gap,
        Wrap(
          spacing: 18,
          runSpacing: 6,
          children: [
            Text('Дней с записями · $recorded из 7', style: metric),
            Text('Всего записей · $entries', style: metric),
            Text('Отметок настроения · $moods', style: metric),
          ],
        ),
        if (tags.isNotEmpty) ...[
          _gap,
          Text('События недели · показать за всё время', style: _muted),
          for (final (i, n) in tags.take(3))
            TextButton(
              onPressed: () => onFilter(i),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                minimumSize: const Size(48, 48),
                foregroundColor: AppColors.text,
              ),
              child: Row(
                children: [
                  Expanded(child: Text(_events[i])),
                  Text('$n', style: TextStyle(color: AppColors.gold)),
                  const SizedBox(width: 8),
                  const Icon(Icons.chevron_right_rounded, size: 20),
                ],
              ),
            ),
        ],
      ],
    );
  }

  Widget _dayButton(DateTime date, List<_Entry> group) {
    // В истории новые записи идут первыми. Здесь читаем их по ходу дня.
    final marks = [
      for (final row in group.reversed)
        if (row.mood >= 0) row.mood,
    ];
    final selected = date == day;
    final ink = group.isEmpty ? AppColors.textDim : AppColors.text;
    final label = [
      _pretty(date),
      if (group.isEmpty) 'нет записей' else 'записей ${group.length}',
      if (marks.isNotEmpty) 'отметок настроения ${marks.length}',
      if (marks.length <= 2) ...marks.map((i) => _moods[i]),
    ].join(', ');
    return TextButton(
      key: ValueKey('summary-${date.toIso8601String().substring(0, 10)}'),
      onPressed: () => onDay(date),
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 6),
        minimumSize: const Size.square(48),
        backgroundColor: selected ? AppColors.goldWash(.13) : null,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.small)),
      ),
      child: Semantics(
        excludeSemantics: true,
        label: label,
        selected: selected,
        child: Column(
          children: [
            Text(
              _week[date.weekday - 1],
              style: selected ? _muted.copyWith(color: AppColors.gold, fontWeight: FontWeight.w700) : _muted,
            ),
            Text('${date.day}', style: AppText.number(18, color: selected ? AppColors.gold : ink)),
            const SizedBox(height: 4),
            if (group.isEmpty)
              SizedBox(height: 24, child: Icon(Icons.circle, size: 4, color: AppColors.textDim))
            else if (marks.isEmpty)
              Icon(Icons.edit_note_outlined, size: 24, color: ink)
            else if (marks.length > 2)
              Text('${marks.length}', style: TextStyle(color: ink, fontSize: 16, height: 1.5))
            else
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final mood in marks) CustomPaint(size: const Size.square(24), painter: _WeatherMark(mood)),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
