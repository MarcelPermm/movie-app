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
        color: onPick == null ? Colors.transparent : AppColors.surfaceHigh,
        child: InkWell(
          onTap: onPick == null ? null : () => onPick(i),
          borderRadius: BorderRadius.circular(14),
          child: Container(
            constraints: BoxConstraints(minHeight: onPick == null ? 35 : 48),
            padding: EdgeInsets.symmetric(horizontal: onPick == null ? 0 : 10, vertical: 5),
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
  const _Note({
    super.key,
    required this.entry,
    required this.full,
    required this.edit,
    required this.remove,
    required this.changeVisibility,
  });
  final bool full;
  final _Entry entry;
  final VoidCallback edit, remove, changeVisibility;
  @override
  Widget build(BuildContext context) {
    final e = entry,
        tags = [
          for (final i in e.tags) _events[i],
          if (e.energy >= 0) ['Мало сил', 'Сил хватает', 'Много сил'][e.energy],
        ];
    final compact = MediaQuery.textScalerOf(context).scale(16) > 21;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Padding(
        padding: const EdgeInsets.only(top: 10, bottom: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (e.mood < 0)
                  const Icon(Icons.edit_note_outlined, size: 32)
                else
                  CustomPaint(size: const Size.square(46), painter: _WeatherMark(e.mood)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        e.mood < 0 ? 'Заметка' : _moods[e.mood],
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      Text(
                        [if (full) _pretty(e.date), e.time].join(' · '),
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Color.lerp(AppColors.textDim, AppColors.text, .45),
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: edit,
                  tooltip: 'Изменить запись',
                  icon: const Icon(Icons.edit_outlined, size: 20),
                ),
                PopupMenuButton<String>(
                  tooltip: 'Действия с записью',
                  icon: const Icon(Icons.more_horiz_rounded),
                  itemBuilder: (context) => [
                    PopupMenuItem(value: 'visibility', child: Text(e.hidden ? 'Вернуть в дневник' : 'Скрыть запись')),
                    const PopupMenuItem(value: 'delete', child: Text('Удалить запись')),
                  ],
                  onSelected: (value) {
                    if (!context.mounted) return;
                    if (value == 'visibility') {
                      changeVisibility();
                    } else {
                      remove();
                    }
                  },
                ),
              ],
            ),
            Padding(
              padding: EdgeInsets.only(left: compact ? 0 : 58),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (e.note.isNotEmpty) ...[_gap, _StoryText(e.note)],
                  if (e.levels.isNotEmpty || tags.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 16,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (e.levels.isNotEmpty) _intensities(e),
                        if (tags.isNotEmpty) Text(tags.join(' · '), style: _muted),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            for (final path in e.answered)
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                title: Text(_prompts[path].first),
                children: [
                  for (final (i, t) in e.answersFor(path).indexed)
                    if (t.isNotEmpty) ...[
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(_prompts[path][i + 1], style: _muted),
                      ),
                      _selectable(t),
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

Widget _selectable(String text, {TextStyle? style}) => ConstrainedBox(
  constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
  child: SelectableText(text, style: style),
);

class _StoryText extends StatefulWidget {
  const _StoryText(this.text);
  final String text;
  @override
  State<_StoryText> createState() => _StoryTextState();
}

class _StoryTextState extends State<_StoryText> {
  bool expanded = false;
  @override
  Widget build(BuildContext context) {
    final compact = widget.text.length > 250 || '\n'.allMatches(widget.text).length >= 5;
    const style = TextStyle(height: 1.5, fontSize: 17);
    if (!compact) return _selectable(widget.text, style: style);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!expanded)
          Text(widget.text, maxLines: 5, overflow: TextOverflow.ellipsis, style: style)
        else
          _selectable(widget.text, style: style),
        TextButton(
          onPressed: () => setState(() => expanded = !expanded),
          child: Text(expanded ? 'Свернуть текст' : 'Читать целиком'),
        ),
      ],
    );
  }
}
