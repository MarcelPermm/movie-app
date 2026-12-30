part of 'diary_screen.dart';

Widget _dot(int i) => Container(
  width: 10,
  height: 10,
  decoration: BoxDecoration(color: _tints[i], shape: BoxShape.circle),
);

Widget _intensities(_Entry entry, [ValueChanged<int>? onPick]) => Wrap(
  spacing: 8,
  runSpacing: 6,
  children: [
    for (final (i, n) in entry.levels.entries.map((v) => (v.key, v.value)))
      Material(
        borderRadius: BorderRadius.circular(14),
        color: AppColors.surfaceHigh,
        child: InkWell(
          onTap: onPick == null ? null : () => onPick(i),
          borderRadius: BorderRadius.circular(14),
          child: Container(
            constraints: BoxConstraints(minHeight: onPick == null ? 35 : 46),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: onPick != null && i == entry.active ? _tints[i] : Colors.transparent),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _dot(i),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    '${_feelings[i]}  $n/10',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
  ],
);

class _Note extends StatelessWidget {
  const _Note({super.key, required this.entry, required this.full, required this.edit, required this.remove});
  final bool full;
  final _Entry entry;
  final VoidCallback edit, remove;
  @override
  Widget build(BuildContext context) {
    final e = entry,
        tags = [
          for (final i in e.tags) _events[i],
          if (e.energy >= 0) ['Мало сил', 'Сил хватает', 'Много сил'][e.energy],
        ];
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: _pad,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (e.mood < 0)
                  const Icon(Icons.edit_note_outlined, size: 32)
                else
                  CustomPaint(size: const Size.square(36), painter: _Face(e.mood)),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        e.mood < 0 ? 'Заметка' : _moods[e.mood],
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Text([if (full) _pretty(e.date), e.time].join(' · '), style: _muted),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: edit,
                  tooltip: 'Изменить запись',
                  icon: const Icon(Icons.edit_outlined, size: 20),
                ),
                IconButton(
                  onPressed: remove,
                  tooltip: 'Удалить запись',
                  icon: const Icon(Icons.delete_outline, size: 20),
                ),
              ],
            ),
            if (e.note.isNotEmpty) ...[_gap, SelectableText(e.note, style: const TextStyle(height: 1.5))],
            if (e.levels.isNotEmpty) ...[_gap, _intensities(e)],
            if (tags.isNotEmpty) ...[_gap, Text(tags.join(' · '), style: _muted)],
            if (e.answers.any((s) => s.isNotEmpty))
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                title: Text(_prompts[e.path].first),
                children: [
                  for (final (i, t) in e.answers.indexed)
                    if (t.isNotEmpty) ...[
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(_prompts[e.path][i + 1], style: _muted),
                      ),
                      SelectableText(t),
                      _gap,
                    ],
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary(this.day, this.rows, this.onFilter);
  final DateTime day;
  final List<_Entry> rows;
  final ValueChanged<int> onFilter;
  @override
  Widget build(BuildContext context) {
    final start = _shift(day, -6);
    final week = rows.where((row) => !row.date.isBefore(start) && !row.date.isAfter(day)).toList();
    final days = week.map((e) => e.date).toSet();
    final counts = [for (var i = 0; i < _events.length; i++) (i, week.where((e) => e.tags.contains(i)).length)]
      ..sort((a, b) => b.$2.compareTo(a.$2));
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: _pad,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('${_pretty(start)} — ${_pretty(day)}', style: _muted),
            const Text('Неделя в заметках', style: _heading),
            _gap,
            Text('Дней с записями · ${days.length} из 7\nВсего записей · ${week.length}'),
            _gap,
            Row(
              children: [
                for (var j = 0; j < 7; j++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: Column(
                        children: [
                          Text(_week[_shift(start, j).weekday - 1], style: _muted),
                          const SizedBox(height: 5),
                          Container(
                            height: 7,
                            decoration: BoxDecoration(
                              color: days.contains(_shift(start, j)) ? AppColors.gold : AppColors.surfaceTop,
                              borderRadius: BorderRadius.circular(7),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            if (counts.first.$2 > 0) ...[
              _gap,
              Text('Частые события. Нажми для поиска за всё время.', style: _muted),
              for (final (i, n) in counts.take(3))
                if (n > 0)
                  InkWell(
                    onTap: () => onFilter(i),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Row(
                        children: [
                          Expanded(child: Text(_events[i])),
                          const SizedBox(width: 6),
                          Expanded(
                            child: LinearProgressIndicator(
                              value: n / week.length,
                              color: AppColors.gold,
                              backgroundColor: AppColors.surfaceTop,
                              minHeight: 6,
                              borderRadius: BorderRadius.circular(5),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text('$n'),
                          const Icon(Icons.chevron_right, size: 18),
                        ],
                      ),
                    ),
                  ),
            ],
          ],
        ),
      ),
    );
  }
}
