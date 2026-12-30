part of 'today_screen.dart';

class _DayStudio extends StatefulWidget {
  const _DayStudio({required this.data, required this.shell});
  final _TodayData data;
  final TodayScreen shell;
  @override
  State<_DayStudio> createState() => _DayStudioState();
}

typedef _Scene = ({
  String key,
  String title,
  String subtitle,
  String note,
  IconData icon,
  String label,
  VoidCallback open,
});

class _DayStudioState extends State<_DayStudio> {
  _TodayData get d => widget.data;
  bool get paper => AppTheme.spec.id == AppThemeId.paper;
  bool get pulse => AppTheme.spec.id == AppThemeId.bento;
  bool get frame => !paper && !pulse;
  bool showDone = false;
  String? chosen;
  int? highlighted;
  List<TaskItem> get pending => d.tasksToday ? d.tasks.pending : [];
  TaskItem? get focus =>
      pending.where((t) => t.id == highlighted).firstOrNull ??
      pending.firstOrNull;
  void _push(Widget page) => Navigator.push(context, sectionRoute(page));

  Future<void> _task() async {
    final draft = await showTaskComposer(
      context,
      dayLabel: d.dateLine,
      weekLabel: 'Неделя ${weekRangeLabel(d.now)}',
      forWeek: false,
      work: false,
    );
    if (!mounted || draft == null) return;
    final week = context.read<WeekGoalRepository>();
    if (!d.tasksToday) _backToToday(context);
    if (draft.forWeek) {
      if (week.periodKey != ymd(weekStart(d.now))) {
        await week.showPeriodOf(d.now);
      }
      if (!mounted) return;
      await week.add(draft.title, tag: draft.work ? kWorkTag : null);
    } else {
      await d.tasks.add(
        draft.title,
        timeStr: draft.timeStr,
        priority: draft.important ? 'high' : 'normal',
        tag: draft.work ? kWorkTag : null,
      );
    }
  }

  Future<void> _edit(TaskItem t) async {
    final title = await promptText(
      context,
      title: 'Изменить задачу',
      initial: t.title,
      confirmLabel: 'Сохранить',
    );
    if (title != null && title.trim().isNotEmpty && mounted && d.tasksToday) {
      await d.tasks.rename(t, title);
    }
  }

  void _expense() {
    final current = d.trip;
    if (current != null && current.$2 != null) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) =>
              TripDetailScreen(tripId: current.$1.id, startExpense: true),
        ),
      );
    } else {
      _push(const BudgetScreen(startExpense: true));
    }
  }

  Widget _actions({bool light = false}) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (widget.shell.profile != null) widget.shell.profile!,
      for (final (i, h, cb) in <(IconData, String, VoidCallback)>[
        (
          Icons.auto_stories_outlined,
          'Личный дневник',
          () => _push(const DiaryScreen()),
        ),
        if (widget.shell.onSearch != null)
          (Icons.search_rounded, 'Поиск', widget.shell.onSearch!),
        (Icons.tune_rounded, 'Настроить главную', () => customizeHome(context)),
      ])
        IconButton(
          visualDensity: VisualDensity.compact,
          tooltip: h,
          onPressed: cb,
          icon: Icon(i, color: light ? Colors.white : AppColors.text, size: 21),
        ),
    ],
  );
  Widget _header({bool over = false}) => Row(
    children: [
      Expanded(
        child: over
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    d.name ?? 'Сегодня',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    '${d.now.day} ${_monthsGen[d.now.month - 1]}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                  ),
                ],
              )
            : FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  frame ? d.greeting : 'Сегодня',
                  style: AppText.display(frame ? 30 : 28, height: 1.2),
                  maxLines: 1,
                ),
              ),
      ),
      if (over)
        DecoratedBox(
          decoration: BoxDecoration(
            color: Colors.black38,
            borderRadius: BorderRadius.circular(40),
          ),
          child: _actions(light: true),
        )
      else
        _actions(),
    ],
  );

  List<_Scene> _scenes(Academy? academy) {
    final trip = d.trip?.$1;
    return [
      (
        key: 'Поездка',
        title: trip?.name ?? 'Путешествия',
        subtitle: trip == null
            ? 'Места, даты и расходы'
            : TripSchedule(trip, d.now).dates,
        note: trip == null
            ? 'Следующая поездка'
            : TripSchedule(trip, d.now).status,
        icon: Icons.flight_takeoff_rounded,
        label: trip == null ? 'К поездкам' : 'План поездки',
        open: () =>
            trip == null ? _push(const TripsScreen()) : d.openTrip(context),
      ),
      (
        key: 'Кино',
        title: d.pick?.title ?? 'Кино на вечер',
        subtitle: d.pick?.shortMeta ?? 'По настроению и времени',
        note: d.pickFromList ? 'В списке к просмотру' : 'Что посмотреть',
        icon: Icons.play_arrow_outlined,
        label: d.pick == null ? 'Подобрать' : 'К фильму',
        open: () =>
            d.pick == null ? d.openTonight(context) : d.openPick(context),
      ),
      (
        key: 'Урок',
        title: academy?.language.name == 'es' ? 'Испанский' : 'Английский',
        subtitle: '${academy?.level.code ?? 'B1'}  ·  5 минут',
        note: (academy?.dueCount ?? 0) > 0
            ? 'На повторение · ${academy!.dueCount}'
            : 'Урок в дорогу',
        icon: Icons.translate_rounded,
        label: 'К уроку',
        open: () => _push(const AcademyScreen()),
      ),
      if (Organizer.mode == 'План дня')
        (
          key: 'План дня',
          title: 'Мой день',
          subtitle: d.dateLine,
          note: 'Задачи и цели',
          icon: Icons.today_outlined,
          label: 'К задачам',
          open: () => d.openTasks(context),
        ),
    ];
  }

  Widget _photo(_Scene scene) {
    final url = d.pick?.backdropUrl;
    final memory = scene.key == 'Поездка' ? tripPhoto(d.trip?.$1.id) : null;
    final fallback = Image.asset(
      'assets/atlas/${switch (scene.key) {
        'Поездка' => 'valley',
        'Кино' => 'pines',
        _ => 'train',
      }}.webp',
      fit: BoxFit.cover,
    );
    if (memory != null) {
      return Image(
        image: memory,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => fallback,
      );
    }
    if (scene.key == 'Кино' && url != null) {
      return NetImage(
        imageUrl: url,
        aspect: 16 / 9,
        errorWidget: (_, _, _) => fallback,
      );
    }
    return fallback;
  }

  Widget _frame(List<_Scene> scenes, _Scene scene, bool wide, double width) {
    final pic = Positioned.fill(
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 420),
        layoutBuilder: (current, previous) =>
            Stack(fit: StackFit.expand, children: [...previous, ?current]),
        child: KeyedSubtree(key: ValueKey(scene.key), child: _photo(scene)),
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(wide ? AppRadius.large : 0),
      child: Stack(
        children: [
          pic,
          if (scene.key == 'Поездка')
            Positioned(
              left: 0,
              right: 0,
              top: wide ? 38 : 45,
              child: Image.asset(
                'assets/atlas/day_air.webp',
                fit: BoxFit.fitWidth,
              ),
            ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black54,
                    Colors.transparent,
                    Colors.black54,
                    wide ? Colors.black87 : AppColors.bg,
                  ],
                  stops: const [0, .29, .63, 1],
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.all(wide ? 30 : 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!wide) _header(over: true),
                SizedBox(height: wide ? 265 : (width * .22).clamp(64, 135)),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 240),
                  child: Align(
                    key: ValueKey(scene.key),
                    alignment: Alignment.centerLeft,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(scene.icon, color: Colors.white, size: 18),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                scene.note,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          scene.title,
                          style: AppText.display(
                            wide ? 48 : 38,
                            height: 1.18,
                            color: Colors.white,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          scene.subtitle,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  runSpacing: 8,
                  children: [
                    FilledButton(
                      onPressed: scene.open,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 46),
                        backgroundColor: const Color(0xfffff7e8),
                        foregroundColor: const Color(0xff181714),
                        padding: const EdgeInsets.symmetric(horizontal: 15),
                      ),
                      child: Text(scene.label),
                    ),
                    Container(
                      padding: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        color: Colors.black38,
                        borderRadius: BorderRadius.circular(40),
                        border: Border.all(color: Colors.white24),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final s in scenes)
                            IconButton(
                              style: IconButton.styleFrom(
                                backgroundColor: s == scene
                                    ? AppColors.goldWash(.2)
                                    : Colors.transparent,
                              ),
                              tooltip: s.key == 'Урок'
                                  ? 'Языковой урок'
                                  : s.key,
                              icon: Icon(
                                s.icon,
                                size: 20,
                                color: s == scene
                                    ? AppColors.gold
                                    : Colors.white,
                              ),
                              onPressed: () => setState(() => chosen = s.key),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _quick() => Row(
    children: [
      for (final (icon, text, run, primary) in [
        (Icons.add, 'Задача', _task, !frame),
        (Icons.add, 'Трата', _expense, frame),
      ]) ...[
        if (text == 'Трата') const SizedBox(width: 10),
        Expanded(
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 48),
              padding: const EdgeInsets.symmetric(horizontal: 4),
              foregroundColor: primary ? AppColors.onGold : AppColors.text,
              backgroundColor: primary ? AppColors.gold : AppColors.surfaceHigh,
              side: paper && !primary
                  ? BorderSide(color: AppColors.text)
                  : null,
            ),
            onPressed: run,
            icon: Icon(icon, size: 18),
            label: Text(text),
          ),
        ),
      ],
    ],
  );

  Widget _print(bool wide) => Container(
    decoration: BoxDecoration(
      border: Border.symmetric(horizontal: BorderSide(color: AppColors.text)),
    ),
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Row(
      children: [
        Expanded(
          flex: 54,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  children: [
                    Text(
                      '${d.now.day}',
                      style: AppText.display(
                        wide ? 95 : 62,
                        color: AppColors.gold,
                        height: 1.28,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      '${_monthsGen[d.now.month - 1]}\n${_weekdays[d.now.weekday - 1]}'
                          .toUpperCase(),
                      style: kEyebrowStyle.copyWith(color: AppColors.text),
                    ),
                  ],
                ),
              ),
              Text(
                d.name == null ? 'Привет!' : 'Привет, ${d.name}!',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppText.display(wide ? 34 : 21, height: 1.3),
              ),
            ],
          ),
        ),
        Expanded(
          flex: 46,
          child: Image.asset(
            'assets/atlas/day_print.webp',
            height: wide ? 210 : null,
            fit: BoxFit.contain,
          ),
        ),
      ],
    ),
  );

  Widget _stage(bool wide) {
    final t = focus;
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.large),
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xff121c38), Color(0xff242152), Color(0xff5537ad)],
            begin: Alignment.centerLeft,
            end: Alignment.topRight,
          ),
        ),
        child: Stack(
          children: [
            const Positioned.fill(child: CustomPaint(painter: _PulseGrid())),
            Positioned.fill(
              child: Align(
                alignment: const Alignment(1.22, -.4),
                child: FractionallySizedBox(
                  widthFactor: .62,
                  child: TweenAnimationBuilder<double>(
                    key: ValueKey(t?.id),
                    tween: Tween(begin: 14, end: 0),
                    duration: const Duration(milliseconds: 480),
                    curve: Curves.easeOutCubic,
                    builder: (_, v, child) =>
                        Transform.translate(offset: Offset(0, v), child: child),
                    child: Image.asset('assets/atlas/day_astro.webp'),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.circle, size: 8, color: AppColors.green),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          d.dateLine.toUpperCase(),
                          style: kEyebrowStyle.copyWith(color: AppColors.green),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: wide ? 42 : 24),
                  FractionallySizedBox(
                    widthFactor: .49,
                    child: InkWell(
                      onTap: t == null ? _task : () => _edit(t),
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 250),
                        child: Align(
                          key: ValueKey(t?.id),
                          alignment: Alignment.centerLeft,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                t == null
                                    ? 'План дня'
                                    : highlighted == t.id
                                    ? 'В фокусе'
                                    : 'Ближайшее дело',
                                style: const TextStyle(
                                  color: Color(0xffbbc4de),
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 4),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  t?.timeStr ??
                                      (t == null ? 'Свободно' : 'Сегодня'),
                                  style: AppText.display(
                                    wide ? 72 : 52,
                                    color: AppColors.gold,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 5),
                              Text(
                                t?.title ?? 'Добавить дело',
                                style: AppText.display(
                                  17,
                                  height: 1.22,
                                  color: Colors.white,
                                ),
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(height: wide ? 50 : 24),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 248),
                    child: _quick(),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _agenda() {
    final done = d.tasksToday ? d.tasks.done : <TaskItem>[];
    final list = [
      ...pending,
      if (showDone || frame && pending.isEmpty) ...done,
    ];
    final limit = frame
        ? 3
        : pulse
        ? 5
        : 4;
    final caption = paper
        ? 'ПЛАН ДНЯ'
        : pulse
        ? 'Задачи'
        : 'План на день';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: () => d.openTasks(context),
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        caption,
                        style: paper
                            ? kEyebrowStyle.copyWith(color: AppColors.text)
                            : AppText.display(frame ? 21 : 19, height: 1.25),
                      ),
                    ),
                    Icon(
                      paper ? Icons.north_east : Icons.chevron_right,
                      size: 18,
                      color: paper ? AppColors.gold : AppColors.textDim,
                    ),
                  ],
                ),
              ),
            ),
            if (widget.shell.sync != null)
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 48),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: widget.shell.sync!,
                ),
              ),
            const SizedBox(width: 6),
            if (!frame && done.isNotEmpty)
              TextButton(
                onPressed: () => setState(() => showDone = !showDone),
                child: Text('Готово · ${done.length} ${showDone ? '⌃' : '⌄'}'),
              )
            else if (d.tasksToday)
              Text(
                '${done.length} из ${d.tasksAll}',
                style: TextStyle(fontSize: 12, color: AppColors.textDim),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (!d.tasksToday)
          OutlinedButton.icon(
            icon: const Icon(Icons.today_outlined),
            onPressed: () => _backToToday(context),
            label: const Text('Вернуться к сегодняшнему дню'),
          )
        else if (list.isEmpty)
          TextButton.icon(
            onPressed: _task,
            icon: Icon(done.isEmpty ? Icons.add : Icons.check_circle_outline),
            label: Text(
              done.isEmpty
                  ? 'Запланировать первое дело'
                  : 'Всё готово · добавить дело',
            ),
          ),
        for (final t in list.take(showDone ? list.length : limit)) _event(t),
        if (!showDone && list.length > limit)
          TextButton(
            onPressed: () => d.openTasks(context),
            child: Text('Ещё ${list.length - limit} →'),
          ),
      ],
    );
  }

  Widget _event(TaskItem t) {
    final selected = pulse && focus?.id == t.id;
    final time = Text(
      t.timeStr ?? '—',
      style: TextStyle(
        color: selected ? AppColors.gold : AppColors.textDim,
        fontSize: 13,
        fontWeight: FontWeight.w600,
      ),
    );
    final check = IconButton(
      tooltip: t.isDone ? 'Вернуть в план' : 'Выполнить',
      onPressed: () => d.tasks.toggleDone(t),
      icon: Icon(
        t.isDone
            ? Icons.check_circle_rounded
            : pulse
            ? Icons.check_box_outline_blank_rounded
            : Icons.circle_outlined,
        size: 22,
        color: t.isDone
            ? AppColors.green
            : selected
            ? AppColors.gold
            : AppColors.textDim,
      ),
    );
    return AnimatedContainer(
      key: ValueKey(t.id),
      duration: const Duration(milliseconds: 220),
      decoration: BoxDecoration(
        color: selected ? AppColors.goldWash(.05) : null,
        border: Border(
          left: selected
              ? BorderSide(color: AppColors.gold, width: 3)
              : BorderSide.none,
          top: frame ? BorderSide.none : BorderSide(color: AppColors.border),
        ),
      ),
      child: Row(
        children: [
          if (!frame) check,
          if (pulse)
            InkWell(
              onTap: t.isDone ? null : () => setState(() => highlighted = t.id),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 16,
                ),
                child: time,
              ),
            ),
          Expanded(
            child: InkWell(
              onTap: () => _edit(t),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 13),
                child: Row(
                  children: [
                    if (frame) ...[
                      SizedBox(width: 49, child: time),
                      Icon(
                        Icons.circle,
                        size: 7,
                        color: t.isHighPriority
                            ? AppColors.red
                            : AppColors.gold,
                      ),
                      const SizedBox(width: 12),
                    ],
                    if (pulse) const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        t.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          decoration: t.isDone
                              ? TextDecoration.lineThrough
                              : null,
                          color: t.isDone ? AppColors.textDim : AppColors.text,
                        ),
                      ),
                    ),
                    if (paper) time,
                    if (pulse)
                      Icon(
                        Icons.chevron_right,
                        color: AppColors.textDim,
                        size: 18,
                      ),
                  ],
                ),
              ),
            ),
          ),
          if (frame) check,
        ],
      ),
    );
  }

  Widget _budget() {
    final hidden = Organizer.private;
    final over = !hidden && d.overspent;
    final color = over ? AppColors.red : AppColors.green;
    final progress = hidden || d.planned <= 0
        ? 0.0
        : (d.spentCents / (d.planned * 100)).clamp(0.0, 1.0);
    final pendingCount = d.budget.session.ledger.pendingReviewCount;
    final eye = IconButton(
      tooltip: hidden ? 'Показать суммы' : 'Скрыть суммы',
      onPressed: () => Organizer.set('privacy', !hidden),
      icon: Icon(
        hidden ? Icons.visibility_off_outlined : Icons.visibility_outlined,
        size: 19,
        color: AppColors.textDim,
      ),
    );
    final caption = Text(
      hidden
          ? 'Суммы скрыты'
          : budgetCaption(d.planned, d.spentCents, d.monthName),
      style: TextStyle(fontSize: 12, color: over ? color : AppColors.textDim),
    );
    final sum = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(
        _cents(d.planned > 0 ? d.left.abs() : d.spentCents),
        style: AppText.number(
          frame
              ? 22
              : paper
              ? 34
              : 27,
          color: over || pulse ? color : AppColors.text,
        ),
      ),
    );
    return Material(
      color: paper
          ? Colors.transparent
          : over
          ? Color.alphaBlend(
              AppColors.red.withValues(alpha: .08),
              AppColors.surface,
            )
          : AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.medium),
      child: InkWell(
        onTap: widget.shell.onOpenMoney ?? () => _push(const BudgetScreen()),
        borderRadius: BorderRadius.circular(AppRadius.medium),
        child: Container(
          padding: paper
              ? const EdgeInsets.symmetric(vertical: 12)
              : const EdgeInsets.fromLTRB(15, 12, 6, 12),
          decoration: paper
              ? BoxDecoration(
                  border: Border.symmetric(
                    horizontal: BorderSide(color: AppColors.text),
                  ),
                )
              : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (frame)
                Row(
                  children: [
                    Stack(
                      alignment: Alignment.center,
                      children: [
                        SizedBox.square(
                          dimension: 44,
                          child: CircularProgressIndicator(
                            value: progress,
                            color: color,
                            strokeWidth: 3,
                            backgroundColor: AppColors.border,
                          ),
                        ),
                        Icon(
                          Icons.account_balance_wallet_outlined,
                          size: 19,
                          color: color,
                        ),
                      ],
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [caption, const SizedBox(height: 4), sum],
                      ),
                    ),
                    eye,
                  ],
                )
              else ...[
                Row(
                  children: [
                    Text(
                      paper ? 'БЮДЖЕТ' : 'Бюджет',
                      style: paper
                          ? kEyebrowStyle.copyWith(color: AppColors.text)
                          : AppText.display(18),
                    ),
                    Icon(
                      paper ? Icons.north_east : Icons.chevron_right,
                      size: 16,
                      color: AppColors.gold,
                    ),
                    const Spacer(),
                    eye,
                  ],
                ),
                if (paper) ...[
                  caption,
                  const SizedBox(height: 4),
                  sum,
                ] else
                  Row(
                    children: [
                      Expanded(child: caption),
                      const SizedBox(width: 4),
                      Flexible(child: sum),
                    ],
                  ),
                if (!hidden && d.planned > 0) ...[
                  const SizedBox(height: 14),
                  if (pulse)
                    Row(
                      children: [
                        for (int i = 0; i < 28; i++)
                          Expanded(
                            child: Container(
                              height: 6,
                              margin: const EdgeInsets.only(right: 3),
                              color: i / 28 < progress
                                  ? color
                                  : AppColors.border,
                            ),
                          ),
                      ],
                    )
                  else
                    LinearProgressIndicator(
                      value: progress,
                      color: color,
                      backgroundColor: AppColors.border,
                      minHeight: 6,
                    ),
                  const SizedBox(height: 9),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    children: [
                      Text(
                        'Факт  ${_cents(d.spentCents)}',
                        style: const TextStyle(fontSize: 12),
                      ),
                      Text(
                        'План  ${_money(d.planned)}',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ],
                  ),
                ],
              ],
              if (pendingCount > 0)
                TextButton(
                  onPressed: () => showStatementReview(context, d.budget),
                  child: Text('Сверка · $pendingCount'),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _teaser(_Scene s) => InkWell(
    onTap: s.open,
    borderRadius: BorderRadius.circular(AppRadius.medium),
    child: paper
        ? Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: AppColors.border)),
            ),
            child: Row(
              children: [
                SizedBox(width: 85, height: 62, child: _photo(s)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.key.toUpperCase(), style: kEyebrowStyle),
                      Text(
                        s.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.display(18, height: 1.35),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.north_east, size: 17),
              ],
            ),
          )
        : ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.medium),
            child: Stack(
              children: [
                Positioned.fill(child: _photo(s)),
                const Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black45,
                          Colors.black26,
                          Colors.black87,
                        ],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(s.icon, color: Colors.white, size: 16),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              s.key == 'Урок' ? 'Языки' : s.key,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 40),
                      Text(
                        s.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.display(
                          17,
                          height: 1.34,
                          color: Colors.white,
                        ),
                      ),
                      Text(
                        s.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
  );

  Widget _column(List<Widget> children, {double gap = 16}) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, w) in children.indexed) ...[
        if (i > 0) SizedBox(height: gap),
        w,
      ],
    ],
  );
  Widget _pair(Widget a, Widget b) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(child: a),
      const SizedBox(width: 24),
      Expanded(child: b),
    ],
  );
  @override
  Widget build(BuildContext context) {
    final scenes = _scenes(context.watch<Academy?>());
    final pick =
        scenes.where((s) => s.key == (chosen ?? Organizer.mode)).firstOrNull ??
        scenes.first;
    final teasers = scenes.where((s) => !frame || s != pick).toList();
    final trip = d.trip?.$1;
    final stop = trip == null ? null : nextStop(trip);
    final extras = [
      const AcademyToday(),
      const ContinueWatchingCard(),
      const SeriesToday(),
      if (stop != null)
        ListTile(
          onTap: () => d.openTrip(context),
          leading: const Icon(Icons.route_outlined),
          title: Text(trip!.name),
          subtitle: Text(stop),
        ),
      ListTile(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.medium),
        ),
        tileColor: AppColors.surface,
        leading: Icon(Icons.nights_stay_outlined, color: AppColors.gold),
        title: const Text('Свободный вечер'),
        subtitle: const Text('Подобрать занятие по времени'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _evening(context, d),
      ),
      _WeekGoalsMini(onOpen: () => d.openTasks(context), divided: true),
      InkWell(
        onTap: () => _push(const GoalsScreen()),
        child: const _GoalsCard(),
      ),
      const _TonightCard(),
      const _WatchlistRail(),
      const _WrappedCard(),
    ];
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 870;
        final recipes = _column(teasers.map(_teaser).toList(), gap: 0);
        final cards = paper && !wide
            ? recipes
            : LayoutBuilder(
                builder: (context, size) {
                  final n = teasers.length > 2 && size.maxWidth >= 460 ? 3 : 2;
                  return Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (final s in teasers)
                        SizedBox(
                          width: (size.maxWidth - 10 * (n - 1)) / n - .1,
                          child: _teaser(s),
                        ),
                    ],
                  );
                },
              );
        final details = _column([
          if (wide && frame) ...[
            Text(d.dateLine, style: kEyebrowStyle),
            _header(),
          ],
          _quick(),
          _budget(),
          _agenda(),
          cards,
        ]);
        return SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1400),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  wide ? 28 : 0,
                  wide ? 24 : 0,
                  wide ? 28 : 0,
                  30,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (frame && wide)
                      _pair(_frame(scenes, pick, wide, box.maxWidth), details)
                    else if (frame)
                      _frame(scenes, pick, wide, box.maxWidth),
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: wide ? 0 : 16),
                      child: _column([
                        if (!wide && frame) details,
                        if (!frame) ...[
                          Padding(
                            padding: EdgeInsets.only(top: wide ? 0 : 10),
                            child: _header(),
                          ),
                          if (paper) _print(wide),
                          if (wide)
                            _pair(
                              pulse
                                  ? _stage(true)
                                  : _column([_agenda(), _quick()]),
                              pulse
                                  ? _column([_agenda(), _budget()])
                                  : _budget(),
                            )
                          else ...[
                            if (pulse) _stage(false),
                            _agenda(),
                            if (paper) _quick(),
                            _budget(),
                          ],
                          if (pulse)
                            Text('Продолжить', style: AppText.display(21)),
                          cards,
                        ],
                        if (wide)
                          _pair(
                            _column(
                              extras.take(extras.length - 3).toList(),
                              gap: 6,
                            ),
                            _column(extras.skip(extras.length - 3).toList()),
                          )
                        else
                          _column(extras, gap: 6),
                      ]),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _PulseGrid extends CustomPainter {
  const _PulseGrid();
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = Colors.white.withValues(alpha: .08)
      ..strokeWidth = .8;
    for (double x = 0; x < size.width; x += 28) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), p);
    }
    for (double y = 0; y < size.height; y += 28) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), p);
    }
  }

  @override
  bool shouldRepaint(_PulseGrid oldDelegate) => false;
}
