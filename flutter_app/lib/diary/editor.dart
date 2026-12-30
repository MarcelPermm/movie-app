part of 'diary_screen.dart';

extension _DiaryEditor on _PageState {
  Widget _choices(String title, List<String> labels, bool Function(int) selected, ValueChanged<int> choose) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _gap,
      Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
      Wrap(
        spacing: 6,
        children: [
          for (final (i, label) in labels.indexed)
            FilterChip(
              label: Text(label),
              selected: selected(i),
              onSelected: (_) => choose(i),
              showCheckmark: false,
              selectedColor: AppColors.goldWash(.2),
              side: BorderSide(color: selected(i) ? AppColors.gold : AppColors.border),
            ),
        ],
      ),
    ],
  );

  Widget _details(_Entry d) => Column(
    key: _extras,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _choices('Сколько сил?', _energy, (i) => d.energy == i, (i) => _change(() => d.energy = d.energy == i ? -1 : i)),
      _choices(
        'Что было в этот день?',
        _events,
        d.tags.contains,
        (i) => _change(() {
          if (!d.tags.remove(i)) d.tags.add(i);
        }),
      ),
    ],
  );

  void _openPath(_Entry d, int i) {
    _change(() {
      if (d.path != i) d.step = 0;
      d.path = i;
      d.paused = false;
      _showPaths = false;
    });
    _reveal(_prompt);
  }

  void _pause(_Entry d) {
    _change(() {
      d.paused = true;
      _showPaths = false;
    });
    FocusManager.instance.primaryFocus?.unfocus();
    _reveal(_editor);
  }

  void _toggleQuestions() {
    _change(() {
      _showPaths = !_showPaths;
      if (_showPaths) _expanded = _showGlass = false;
    });
    if (_showPaths) _reveal(_prompt);
  }

  void _toggleDetails() {
    _change(() {
      _expanded = !_expanded;
      if (_expanded) _showPaths = _showGlass = false;
    });
    if (_expanded) _reveal(_extras);
  }

  Widget _paths(_Entry d) {
    Widget button(int i) => ActionChip(
      label: Text(_prompts[i].first, softWrap: true),
      avatar: d.answered.contains(i) ? const Icon(Icons.edit_note, size: 18) : null,
      onPressed: () => _openPath(d, i),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 4),
          leading: Icon(Icons.auto_stories_outlined, color: AppColors.gold),
          title: Text(_prompts[6].first, style: _heading),
          subtitle: const Text('Три вопроса о том, что запомнилось'),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => _openPath(d, 6),
        ),
        _gap,
        Text('Что хочется обдумать?', style: _heading),
        const SizedBox(height: 8),
        Wrap(spacing: 6, children: [for (var i = 7; i < _prompts.length; i++) button(i)]),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: const Text('Другие вопросы'),
          children: [
            Wrap(
              spacing: 6,
              children: [
                for (final i in [3, 1, 4, 5, 0, 2]) button(i),
              ],
            ),
          ],
        ),
      ],
    );
  }

  Widget _reflection(_Entry d) {
    final path = d.path;
    final step = d.step;
    final last = step == d.answers.length - 1;
    final heavy = d.mood == 0 || d.mood == 1;
    final positive = d.mood >= 3;
    return Column(
      key: _prompt,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_showPaths)
          _paths(d)
        else if (path >= 0 && !d.paused) ...[
          _gap,
          Row(
            children: [
              Expanded(
                child: Text(
                  '${_prompts[path].first} · ${step + 1} из ${d.answers.length}',
                  style: kEyebrowStyle.copyWith(fontSize: 13, letterSpacing: .4),
                ),
              ),
              for (var i = 0; i < d.answers.length; i++)
                Container(
                  width: i == step ? 16 : 6,
                  height: 6,
                  margin: const EdgeInsets.only(left: 5),
                  decoration: BoxDecoration(
                    color: i <= step ? AppColors.gold : AppColors.border,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
            ],
          ),
          _gap,
          TweenAnimationBuilder<double>(
            key: ValueKey((path, step)),
            duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 180),
            tween: Tween(begin: 0, end: 1),
            curve: Curves.easeOut,
            builder: (_, t, child) => Transform.translate(
              offset: Offset(0, 6 * (1 - t)),
              child: Opacity(opacity: t, child: child),
            ),
            child: Semantics(liveRegion: true, child: Text(_prompts[path][step + 1], style: _heading)),
          ),
          _gap,
          TextFormField(
            key: ValueKey((d, path, step)),
            initialValue: d.answers[step],
            onChanged: (v) => _change(() => d.answersFor(path)[step] = v),
            enableSuggestions: false,
            autocorrect: false,
            maxLength: 800,
            minLines: 2,
            maxLines: 5,
            decoration: _inkLine('По желанию'),
          ),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            children: [
              if (step > 0) TextButton(onPressed: () => _change(() => d.step--), child: const Text('Назад')),
              TextButton(onPressed: () => _pause(d), child: const Text('Остановиться')),
              TextButton(
                onPressed: () {
                  if (last) {
                    _pause(d);
                  } else {
                    _change(() => d.step++);
                  }
                },
                child: Text(
                  d.answers[step].trim().isEmpty
                      ? 'Пропустить'
                      : last
                      ? 'Готово'
                      : 'Дальше',
                ),
              ),
            ],
          ),
        ] else if (d.paused) ...[
          Text('Можно остановиться здесь.', style: _muted),
          if (path >= 0) TextButton(onPressed: () => _openPath(d, path), child: const Text('Продолжить разбор')),
        ] else if (heavy || positive)
          Wrap(
            spacing: 8,
            children: [
              if (heavy) ...[
                TextButton(onPressed: _writing.requestFocus, child: const Text('Выговориться')),
                TextButton(onPressed: () => _pause(d), child: const Text('Сделать паузу')),
                TextButton(onPressed: () => _openPath(d, 4), child: const Text('Следующий шаг')),
              ],
              if (positive)
                TextButton.icon(
                  onPressed: () => _openPath(d, 5),
                  icon: const Icon(Icons.bookmark_border, size: 18),
                  label: const Text('Запомнить деталь'),
                ),
            ],
          ),
        if (d.answered.any((p) => p != path || d.paused))
          Text(
            'В запись войдут ответы из разделов «${d.answered.map((p) => _prompts[p].first).join('», «')}».',
            style: _muted,
          ),
      ],
    );
  }

  Widget _editorCard(BuildContext context) {
    final d = _draft;
    final open = _showGlass || _expanded || d.path >= 0 || d.answered.isNotEmpty || _showPaths;
    final note = TextFormField(
      key: ObjectKey(d),
      focusNode: _writing,
      initialValue: d.note,
      onChanged: (v) => _change(() => d.note = v),
      enableSuggestions: false,
      autocorrect: false,
      maxLength: 3000,
      maxLines: 8,
      minLines: 1,
      style: const TextStyle(fontSize: 16, height: 1.5),
      decoration: _inkLine('Написать заметку'),
    );
    final save = FilledButton.icon(
      style: FilledButton.styleFrom(
        minimumSize: const Size(130, 50),
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.pill)),
        textStyle: TextStyle(fontFamily: AppTheme.spec.bodyFont, fontSize: 15, fontWeight: FontWeight.w700),
      ),
      onPressed: _busy ? null : _save,
      icon: const Icon(Icons.check_rounded, size: 19),
      label: const Text('Сохранить'),
    );
    Widget tool(IconData icon, String text, VoidCallback action, bool selected) => TextButton(
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 9),
        foregroundColor: selected ? AppColors.gold : AppColors.text,
        backgroundColor: selected ? AppColors.goldWash(.1) : null,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.small)),
      ),
      onPressed: action,
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 6,
        runSpacing: 5,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Icon(icon, size: 21, color: AppColors.gold),
          Text(
            text,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
    return LayoutBuilder(
      key: _editor,
      builder: (context, box) {
        final unit = MediaQuery.textScalerOf(context).scale(14);
        final big = box.maxWidth / unit < 19;
        final tools = [
          tool(Icons.local_drink_outlined, 'Сила чувств', _pickFeeling, _showGlass),
          tool(Icons.bolt_outlined, 'Энергия и день', _toggleDetails, _expanded),
          tool(Icons.auto_stories_outlined, 'Вопросы', _toggleQuestions, _showPaths || (d.path >= 0 && !d.paused)),
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _MoodPanel(entry: d, select: (i) => _change(() => d.mood = d.mood == i ? -1 : i)),
            if (!open && box.maxWidth / unit >= 24)
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(child: note),
                  const SizedBox(width: 14),
                  save,
                ],
              )
            else ...[
              if (!open && big) ...[save, _gap],
              note,
              if (!open && !big) ...[_gap, save],
            ],
            _gap,
            if (big)
              ...tools
            else
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final (i, tool) in tools.indexed) Expanded(flex: [10, 13, 9][i], child: tool),
                ],
              ),
            if (_showGlass)
              Column(
                key: _glass,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.small),
                    child: _Glass(d.active, d.levels[d.active] ?? d.marker, d.mood, _pickFeeling, _amount),
                  ),
                  TextButton(onPressed: () => _change(() => _showGlass = false), child: const Text('Свернуть стакан')),
                ],
              ),
            if (d.levels.isNotEmpty) _intensities(d, _selectFeeling),
            if (_expanded) _details(d),
            if (!_expanded && (d.energy >= 0 || d.tags.isNotEmpty))
              Text(
                [
                  if (d.energy >= 0) ['Мало сил', 'Сил хватает', 'Много сил'][d.energy],
                  for (final i in d.tags) _events[i],
                ].join(' · '),
                style: _muted,
              ),
            _reflection(d),
            if (open) ...[_gap, save],
            if (d.hasDraft)
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text('Черновик на устройстве', style: _muted),
                  TextButton(onPressed: _reset, child: Text(d.id == null ? 'Сбросить черновик' : 'Отмена')),
                ],
              ),
          ],
        );
      },
    );
  }
}

InputDecoration _inkLine(String hint) {
  final line = UnderlineInputBorder(borderSide: BorderSide(color: AppColors.border));
  return InputDecoration(
    filled: false,
    counterText: '',
    hintText: hint,
    hintMaxLines: 2,
    contentPadding: const EdgeInsets.symmetric(vertical: 13),
    prefixIcon: Icon(Icons.edit_outlined, size: 18, color: AppColors.textDim),
    prefixIconConstraints: const BoxConstraints(minWidth: 32),
    border: line,
    enabledBorder: line,
    focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: AppColors.gold, width: 2)),
  );
}

class _MoodPanel extends StatelessWidget {
  const _MoodPanel({required this.entry, required this.select});
  final _Entry entry;
  final ValueChanged<int> select;

  @override
  Widget build(BuildContext context) {
    final mood = entry.mood;
    final date = _pretty(entry.date);
    final now = entry.date == _today && entry.id == null;
    final stamp = entry.id != null
        ? 'Правка · $date'
        : now
        ? 'Сегодня · $date'
        : date;
    final reduced = MediaQuery.disableAnimationsOf(context);
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        final scale = MediaQuery.textScalerOf(context).scale(12) / 12;
        final compact = w / scale < 284;
        final icon = (w / 5 - 17).clamp(40.0, 64.0);
        final question = now ? 'Как ты сейчас?' : 'Как тебе было?';
        final paper = AppTheme.spec.id == AppThemeId.paper;
        final style = AppText.display(
          (w * .083).clamp(23.0, 50.0),
          height: 1.14,
          color: paper ? const Color(0xff243e3b) : const Color(0xfffff5df),
        );
        Widget face(int i) {
          final selected = mood == i;
          final label = _moods[i];
          return Expanded(
            child: Semantics(
              selected: selected,
              button: true,
              label: label,
              onTap: () => select(i),
              excludeSemantics: true,
              child: Tooltip(
                message: label,
                child: InkWell(
                  onTap: () => select(i),
                  borderRadius: BorderRadius.circular(AppRadius.medium),
                  focusColor: AppColors.goldWash(.32),
                  child: Column(
                    children: [
                      const SizedBox(height: 5),
                      TweenAnimationBuilder<double>(
                        duration: Duration(milliseconds: reduced ? 0 : 160),
                        tween: Tween(end: selected ? 1 : 0),
                        curve: Curves.easeOut,
                        builder: (_, t, child) => Transform.translate(
                          offset: Offset(0, -4 * t),
                          child: Transform.scale(scale: 1 + .1 * t, child: child),
                        ),
                        child: CustomPaint(size: Size.square(icon), painter: _WeatherMark(i)),
                      ),
                      const SizedBox(height: 6),
                      if (!compact)
                        Text(
                          label,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: selected ? AppColors.gold : AppColors.text,
                          ),
                        ),
                      const SizedBox(height: 6),
                      AnimatedContainer(
                        duration: Duration(milliseconds: reduced ? 0 : 180),
                        height: 3,
                        width: selected ? 32 : 0,
                        decoration: BoxDecoration(color: AppColors.gold, borderRadius: BorderRadius.circular(3)),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (compact && !now) ...[Text(stamp, style: _muted), const SizedBox(height: 6)],
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.large),
              child: AspectRatio(
                aspectRatio: 600 / 284,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _Window(mood),
                    if (compact)
                      Positioned(
                        left: w * .05,
                        top: w * .052,
                        width: w * .375,
                        height: w * .24,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(now ? 'Как\nты?' : 'Как тебе\nбыло?', semanticsLabel: question, style: style),
                        ),
                      )
                    else
                      Positioned(
                        left: w * .05,
                        top: w * .052,
                        width: w * .427,
                        height: w * .24,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.topLeft,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                stamp,
                                style: kEyebrowStyle.copyWith(
                                  fontSize: (w * .03).clamp(11.0, 15.0),
                                  letterSpacing: .55,
                                  color: paper ? AppColors.gold : const Color(0xffffde9d),
                                ),
                              ),
                              SizedBox(height: w * .022),
                              Text(now ? 'Как ты\nсейчас?' : 'Как тебе\nбыло?', semanticsLabel: question, style: style),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [for (var i = 0; i < 5; i++) face(i)]),
            if (compact)
              Text(
                mood < 0 ? 'Без оценки' : _moods[mood],
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
            _gap,
          ],
        );
      },
    );
  }
}
