import '../core/organizer.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/goal_repository.dart';
import '../data/task_repository.dart';
import '../models/goal.dart';
import '../models/json.dart';
import '../models/task.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/planner.dart';
import '../widgets/task_bits.dart';

/// Какие задачи показывать: все, только личные или только рабочие.
enum TaskFilter { all, personal, work }

extension on TaskFilter {
  bool accepts(bool isWork) => switch (this) {
    TaskFilter.all => true,
    TaskFilter.personal => !isWork,
    TaskFilter.work => isWork,
  };
}

/// План выбранного дня и цели соответствующей недели.
class TasksScreen extends StatefulWidget {
  const TasksScreen({super.key});

  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  TaskFilter _filter = TaskFilter.all;
  bool _showDone = true;
  int? _editing;
  bool _desktop(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= 1120;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final tasks = context.read<TaskRepository>();
      tasks.load();
      // Неделя всегда та, в которую попадает открытый день.
      final week = context.read<WeekGoalRepository>();
      if (week.periodKey == ymd(weekStart(tasks.day))) {
        week.load();
      } else {
        week.showPeriodOf(tasks.day);
      }
    });
  }

  void _goToDay(DateTime day) {
    if (_editing != null) setState(() => _editing = null);
    context.read<TaskRepository>().setDay(day);
    context.read<WeekGoalRepository>().showPeriodOf(day);
  }

  Future<void> _pickDate(DateTime day) async {
    final date = await showDatePicker(
      context: context,
      initialDate: day,
      firstDate: DateTime(day.year - 100),
      lastDate: DateTime(day.year + 100, 12, 31),
      helpText: 'Выберите день',
      cancelText: 'Отмена',
      confirmText: 'Выбрать',
      initialEntryMode: DatePickerEntryMode.calendarOnly,
    );
    if (date != null && mounted) _goToDay(date);
  }

  @override
  Widget build(BuildContext context) {
    final repo = context.watch<TaskRepository>();
    final week = context.watch<WeekGoalRepository>();
    final tasks = repo.tasks.where((t) => !t.isCancelled).toList();
    final visible = tasks.where((t) => _filter.accepts(t.isWork)).toList();
    final pending = visible.where((t) => !t.isDone).toList();
    final done = visible.where((t) => t.isDone).toList();
    final important = pending.where((t) => t.isHighPriority).toList();
    final work = tasks.where((t) => t.isWork).length;
    final editing = visible.where((t) => t.id == _editing).firstOrNull;

    return PlannerPage(
      title: 'Задачи',
      subtitle: _dayLabel(repo.day),
      actionLabel: 'Новая задача',
      onAdd: () => _compose(),
      child: LayoutBuilder(
        builder: (context, box) {
          final wide = box.maxWidth >= 820;
          final compact = box.maxWidth < 480;
          final gap = wide ? 20.0 : 14.0;
          final calendar = _Calendar(
            day: repo.day,
            onSelect: _goToDay,
            onMove: _move,
            onPick: () => _pickDate(repo.day),
            compact: compact,
          );
          final goals = _WeekPanel(
            repo: week,
            filter: _filter,
            onAdd: () => _compose(forWeek: true),
            onActions: _goalActions,
          );
          final agenda = PlannerPanel(
            padding: EdgeInsets.all(compact ? 14 : 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (!wide && visible.isNotEmpty) ...[
                      _DayRing(
                        done: done.length,
                        total: visible.length,
                        small: true,
                      ),
                      const SizedBox(width: 14),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('План дня', style: AppText.display(23)),
                          if (!wide && visible.isNotEmpty)
                            Text(
                              'Сделано ${done.length} из ${visible.length}',
                              style: TextStyle(
                                color: AppColors.textDim,
                                fontSize: 13,
                              ),
                            ),
                        ],
                      ),
                    ),
                    SyncBadge(repo),
                  ],
                ),
                const SizedBox(height: 16),
                _TaskFilters(
                  value: _filter,
                  work: work,
                  onChanged: (filter) => setState(() => _filter = filter),
                ),
                if (visible.isEmpty)
                  _EmptyDay(
                    text: switch (_filter) {
                      TaskFilter.work => 'Рабочих задач на этот день нет',
                      TaskFilter.personal => 'Личных задач на этот день нет',
                      TaskFilter.all => 'На этот день задач нет',
                    },
                    onAdd: () => _compose(),
                  )
                else ...[
                  const SizedBox(height: 10),
                  if (pending.isNotEmpty &&
                      (!DateUtils.isSameDay(repo.day, DateTime.now()) ||
                          DateTime.now().hour >= 17))
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        icon: const Icon(Icons.event_repeat_outlined, size: 18),
                        onPressed: () => _planLater([...pending]),
                        label: const Text('Разобрать незавершённые'),
                      ),
                    ),
                  for (final task in important) _buildTile(task),
                  for (final task in pending.where((t) => !t.isHighPriority))
                    _buildTile(task),
                  if (done.isNotEmpty) ...[
                    InkWell(
                      borderRadius: BorderRadius.circular(AppRadius.small),
                      onTap: () => setState(() => _showDone = !_showDone),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Row(
                          children: [
                            Icon(
                              _showDone ? Icons.expand_less : Icons.expand_more,
                              size: 20,
                              color: AppColors.textDim,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                'Выполнено · ${done.length}',
                                style: TextStyle(
                                  color: AppColors.textDim,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (_showDone) ...done.map(_buildTile),
                  ],
                ],
              ],
            ),
          );

          return RefreshIndicator(
            color: AppColors.gold,
            backgroundColor: AppColors.sheet,
            onRefresh: () => Future.wait([repo.refresh(), week.refresh()]),
            child: ListView(
              padding: const EdgeInsets.only(bottom: 32),
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                if (wide)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 5,
                        child: Column(
                          children: [
                            calendar,
                            SizedBox(height: gap),
                            agenda,
                          ],
                        ),
                      ),
                      SizedBox(width: gap),
                      Expanded(
                        flex: 4,
                        child: Column(
                          children: [
                            if (editing != null)
                              _TaskDetails(
                                key: ValueKey('edit-${editing.id}'),
                                task: editing,
                                onMove: () => _chooseDate(editing),
                                onClose: () => setState(() => _editing = null),
                              )
                            else
                              _DayProgress(
                                done: done.length,
                                total: visible.length,
                                important: important.length,
                              ),
                            SizedBox(height: gap),
                            goals,
                          ],
                        ),
                      ),
                    ],
                  )
                else ...[
                  calendar,
                  SizedBox(height: gap),
                  agenda,
                  SizedBox(height: gap),
                  goals,
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _move(TaskItem task, DateTime target) async {
    final repo = context.read<TaskRepository>();
    if (DateUtils.isSameDay(repo.day, target)) return;
    final ok = await repo.move(task, target);
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Перенесено на ${target.day} ${monthGenitive[target.month - 1]}'
              : 'Обнови список и повтори при подключении к сети',
        ),
        action: ok
            ? SnackBarAction(
                label: 'Открыть',
                onPressed: () {
                  if (mounted) _goToDay(target);
                },
              )
            : null,
      ),
    );
  }

  Future<void> _planLater(List<TaskItem> left) async {
    for (final task in left) {
      if (!mounted) return;
      final which = await showModalBottomSheet<String>(
        context: context,
        showDragHandle: true,
        builder: (c) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              ListTile(
                title: Text(task.title),
                subtitle: Text(
                  task.isRecurring ? 'Только это повторение' : 'Перенос задачи',
                ),
              ),
              for (final value in ['На завтра', 'Назначить дату', 'Оставить'])
                ListTile(
                  title: Text(value),
                  onTap: () => Navigator.pop(c, value),
                ),
            ],
          ),
        ),
      );
      if (which == null || !mounted) return;
      if (which == 'Оставить') continue;
      if (which == 'На завтра') {
        await _move(task, DateUtils.addDaysToDate(DateTime.now(), 1));
      } else {
        await _chooseDate(task);
      }
    }
  }

  Future<void> _chooseDate(TaskItem task) async {
    final day = context.read<TaskRepository>().day;
    final date = await showDatePicker(
      context: context,
      initialDate: day,
      firstDate: DateTime(day.year - 20),
      lastDate: DateTime(day.year + 20),
      helpText: task.isRecurring
          ? 'Перенести только это повторение'
          : 'Перенести на дату',
    );
    if (date != null && mounted) await _move(task, date);
  }

  Widget _buildTile(TaskItem task) {
    final child = _taskRow(task);
    return LongPressDraggable<TaskItem>(
      key: ValueKey('drag-${task.id}'),
      data: task,
      feedback: Material(
        elevation: 6,
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(14),
          width: 205,
          child: Text(task.title, maxLines: 2, overflow: TextOverflow.ellipsis),
        ),
      ),
      childWhenDragging: Opacity(
        opacity: .4,
        child: AbsorbPointer(child: child),
      ),
      child: child,
    );
  }

  Widget _taskRow(TaskItem task) {
    final priority = task.isHighPriority && !task.isDone;
    final meta = <Widget>[
      if (task.timeStr?.isNotEmpty ?? false)
        Text(
          task.timeStr!,
          style: TextStyle(
            color: AppColors.textDim,
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      if (priority)
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.flag_rounded, size: 14, color: AppColors.red),
            Text(
              'Важно',
              style: TextStyle(
                color: AppColors.red,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      if (task.isWork) const WorkPill(dense: true),
      if ((task.tag?.isNotEmpty ?? false) && !task.isWork)
        Text(
          '#${task.tag}',
          style: TextStyle(color: AppColors.textDim, fontSize: 12),
        ),
      if (task.isRecurring)
        Tooltip(
          message: 'Повторяющаяся задача',
          child: Icon(Icons.repeat, size: 15, color: AppColors.textDim),
        ),
    ];

    return Dismissible(
      key: ValueKey('task-${task.id}'),
      direction: DismissDirection.endToStart,
      background: _deleteBackground(),
      confirmDismiss: (_) => allowRemoval(context, task.title),
      onDismissed: (_) => context.read<TaskRepository>().remove(task),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Material(
          color: _editing == task.id
              ? AppColors.goldWash(.1)
              : priority
              ? AppColors.red.withValues(alpha: 0.09)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(AppRadius.small),
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadius.small),
            onTap: () => _taskActions(task),
            onSecondaryTap: () => _taskActions(task),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 10, 0, 10),
              child: Row(
                children: [
                  Semantics(
                    checked: task.isDone,
                    child: IconButton(
                      key: ValueKey('check-${task.id}'),
                      tooltip: task.isDone
                          ? 'Вернуть в план'
                          : 'Завершить задачу',
                      onPressed: () =>
                          context.read<TaskRepository>().toggleDone(task),
                      icon: TaskCheck(
                        done: task.isDone,
                        important: priority,
                        size: 22,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(task.title, style: _itemStyle(task.isDone)),
                        if (meta.isNotEmpty) ...[
                          const SizedBox(height: 5),
                          Wrap(
                            spacing: 10,
                            runSpacing: 5,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: meta,
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (_desktop(context))
                    IconButton(
                      tooltip: 'Детали задачи',
                      visualDensity: VisualDensity.compact,
                      icon: Icon(
                        Icons.edit_outlined,
                        size: 18,
                        color: _editing == task.id
                            ? AppColors.gold
                            : AppColors.textDim,
                      ),
                      onPressed: () => setState(() => _editing = task.id),
                    ),
                  IconButton(
                    tooltip: 'Действия',
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      Icons.more_horiz,
                      size: 20,
                      color: AppColors.textDim,
                    ),
                    onPressed: () => _taskActions(task),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _compose({bool forWeek = false}) async {
    final repo = context.read<TaskRepository>();
    final draft = await showTaskComposer(
      context,
      dayLabel: _dayLabel(repo.day),
      weekLabel: 'Неделя ${weekRangeLabel(repo.day)}',
      forWeek: forWeek,
      work: _filter == TaskFilter.work,
    );
    if (draft == null || !mounted) return;

    if (!_filter.accepts(draft.work)) setState(() => _filter = TaskFilter.all);
    final tag = draft.work ? kWorkTag : null;
    if (draft.forWeek) {
      await context.read<WeekGoalRepository>().add(draft.title, tag: tag);
    } else {
      await repo.add(
        draft.title,
        tag: tag,
        priority: draft.important ? 'high' : 'normal',
        timeStr: draft.timeStr,
      );
    }
  }

  Future<void> _taskActions(TaskItem task) async {
    final repo = context.read<TaskRepository>();
    final action = await _pickAction(
      title: task.title,
      work: task.isWork,
      task: task,
    );
    if (!mounted) return;
    switch (action) {
      case _Action.rename:
        final title = await promptText(
          context,
          title: 'Переименовать',
          initial: task.title,
          confirmLabel: 'Сохранить',
        );
        if (title != null && title.isNotEmpty) await repo.rename(task, title);
      case _Action.toggleWork:
        await repo.setWork(task, !task.isWork);
      case _Action.delete:
        if (await allowRemoval(context, task.title)) await repo.remove(task);
      case _Action.move:
        await _chooseDate(task);
      case null:
        break;
    }
  }

  Future<void> _goalActions(Goal goal) async {
    final repo = context.read<WeekGoalRepository>();
    final action = await _pickAction(title: goal.text, work: goal.isWork);
    if (!mounted) return;
    switch (action) {
      case _Action.rename:
        final text = await promptText(
          context,
          title: 'Изменить цель',
          initial: goal.text,
          confirmLabel: 'Сохранить',
        );
        if (text != null && text.isNotEmpty) await repo.rename(goal, text);
      case _Action.toggleWork:
        await repo.setWork(goal, !goal.isWork);
      case _Action.delete:
        if (await allowRemoval(context, goal.text)) await repo.remove(goal);
      case _Action.move:
        break;
      case null:
        break;
    }
  }

  Future<_Action?> _pickAction({
    required String title,
    required bool work,
    TaskItem? task,
  }) {
    return showModalBottomSheet<_Action>(
      context: context,
      backgroundColor: AppColors.sheet,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: AppColors.textDim, fontSize: 13),
              ),
            ),
            if (task != null)
              ListTile(
                leading: const Icon(Icons.event_outlined),
                title: Text(
                  task.isRecurring
                      ? 'Перенести это повторение'
                      : 'Перенести на дату',
                ),
                onTap: () => Navigator.pop(sheetContext, _Action.move),
              ),
            ListTile(
              leading: Icon(Icons.edit_outlined, color: AppColors.text),
              title: Text(
                'Переименовать',
                style: TextStyle(color: AppColors.text),
              ),
              onTap: () => Navigator.pop(sheetContext, _Action.rename),
            ),
            ListTile(
              leading: Icon(
                work ? Icons.person_outline : Icons.work_outline,
                color: AppColors.blue,
              ),
              title: Text(
                work ? 'Сделать личной' : 'Сделать рабочей',
                style: TextStyle(color: AppColors.text),
              ),
              onTap: () => Navigator.pop(sheetContext, _Action.toggleWork),
            ),
            ListTile(
              leading: Icon(Icons.delete_outline, color: AppColors.red),
              title: Text('Удалить', style: TextStyle(color: AppColors.red)),
              onTap: () => Navigator.pop(sheetContext, _Action.delete),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  static const _weekdays = [
    'понедельник',
    'вторник',
    'среда',
    'четверг',
    'пятница',
    'суббота',
    'воскресенье',
  ];

  String _dayLabel(DateTime d) {
    final today = DateTime.now();
    final isToday = ymd(d) == ymd(today);
    final weekday = _weekdays[d.weekday - 1];
    return isToday
        ? 'Сегодня, $weekday'
        : '${d.day} ${monthGenitive[d.month - 1]}, $weekday';
  }
}

enum _Action { move, rename, toggleWork, delete }

Widget _deleteBackground() => Container(
  alignment: Alignment.centerRight,
  padding: const EdgeInsets.only(right: 20),
  margin: const EdgeInsets.symmetric(vertical: 4),
  decoration: BoxDecoration(
    color: AppColors.red.withValues(alpha: 0.18),
    borderRadius: BorderRadius.circular(AppRadius.medium),
  ),
  child: Icon(Icons.delete_outline, color: AppColors.red),
);

TextStyle _itemStyle(bool done) => TextStyle(
  color: done ? AppColors.textDim : AppColors.text,
  fontSize: 15,
  fontWeight: FontWeight.w500,
  height: 1.35,
  decoration: done ? TextDecoration.lineThrough : null,
  decorationColor: AppColors.textDim,
);

class _TaskDetails extends StatefulWidget {
  const _TaskDetails({
    required super.key,
    required this.task,
    required this.onMove,
    required this.onClose,
  });
  final TaskItem task;
  final VoidCallback onMove, onClose;
  @override
  State<_TaskDetails> createState() => _TaskDetailsState();
}

class _TaskDetailsState extends State<_TaskDetails> {
  late final _name = TextEditingController(text: widget.task.title);
  late bool _work = widget.task.isWork;
  bool _saving = false;
  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final title = _name.text.trim();
    if (title.isEmpty || _saving) return;
    final repo = context.read<TaskRepository>(), task = widget.task;
    setState(() => _saving = true);
    try {
      if (title != task.title) await repo.rename(task, title);
      if (!mounted) return;
      final current = repo.tasks.where((t) => t.id == task.id).firstOrNull;
      if (current != null && current.isWork != _work) {
        await repo.setWork(current, _work);
      }
      if (mounted) widget.onClose();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final task = widget.task;
    return PlannerPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Детали задачи',
                  style: AppText.display(21, height: 1.22),
                ),
              ),
              IconButton(
                onPressed: widget.onClose,
                tooltip: 'Закрыть детали',
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _name,
            minLines: 1,
            maxLines: 3,
            maxLength: 240,
            decoration: const InputDecoration(labelText: 'Название'),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final option in [false, true])
                ChoiceChip(
                  showCheckmark: false,
                  label: Text(option ? 'Работа' : 'Личное'),
                  selected: _work == option,
                  onSelected: _saving
                      ? null
                      : (_) => setState(() => _work = option),
                ),
            ],
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _saving ? null : widget.onMove,
            icon: const Icon(Icons.date_range_outlined, size: 17),
            label: Text([task.date, ?task.timeStr].join(' · ')),
          ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: _saving || _name.text.trim().isEmpty ? null : _save,
            child: const Text('Сохранить'),
          ),
          TextButton(
            onPressed: _saving ? null : widget.onClose,
            child: const Text('Отмена'),
          ),
        ],
      ),
    );
  }
}

class _Calendar extends StatelessWidget {
  final DateTime day;
  final ValueChanged<DateTime> onSelect;
  final VoidCallback onPick;
  final bool compact;

  final void Function(TaskItem, DateTime) onMove;
  const _Calendar({
    required this.onMove,
    required this.day,
    required this.onSelect,
    required this.onPick,
    required this.compact,
  });

  static const _months = [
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
  static const _weekdays = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];

  DateTime _relative(int days) => DateTime(day.year, day.month, day.day + days);

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final isToday = DateUtils.isSameDay(now, day);
    return PlannerPanel(
      accent: AppColors.gold,
      padding: EdgeInsets.all(compact ? 10 : 16),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: onPick,
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              '${_months[day.month - 1]} ${day.year}',
                              style: AppText.display(compact ? 18 : 22),
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          Icons.expand_more,
                          size: 17,
                          color: AppColors.textDim,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (!isToday)
                IconButton(
                  tooltip: 'Сегодня',
                  onPressed: () => onSelect(now),
                  icon: Icon(
                    Icons.today_outlined,
                    color: AppColors.gold,
                    size: 21,
                  ),
                ),
              IconButton(
                tooltip: 'Предыдущая неделя',
                icon: const Icon(Icons.chevron_left_rounded),
                onPressed: () => onSelect(_relative(-7)),
              ),
              IconButton(
                tooltip: 'Следующая неделя',
                icon: const Icon(Icons.chevron_right_rounded),
                onPressed: () => onSelect(_relative(7)),
              ),
            ],
          ),
          SizedBox(height: compact ? 3 : 8),
          GestureDetector(
            onHorizontalDragEnd: (details) {
              final speed = details.primaryVelocity ?? 0;
              if (speed.abs() > 120) onSelect(_relative(speed < 0 ? 7 : -7));
            },
            child: Row(
              children: [
                for (var i = 0; i < 7; i++)
                  Expanded(
                    child: _cell(
                      context,
                      i,
                      _relative(1 - day.weekday + i),
                      now,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _cell(BuildContext context, int i, DateTime date, DateTime now) {
    final selected = DateUtils.isSameDay(day, date);
    final today = DateUtils.isSameDay(date, now);
    final radius = BorderRadius.circular(
      AppTheme.spec.id == AppThemeId.classic ? 24 : AppRadius.small,
    );
    final foreground = selected
        ? AppColors.onGold
        : (today ? AppColors.gold : AppColors.text);
    return DragTarget<TaskItem>(
      onWillAcceptWithDetails: (_) => !selected,
      onAcceptWithDetails: (e) => onMove(e.data, date),
      builder: (_, over, _) => DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          border: over.isEmpty
              ? null
              : Border.all(color: AppColors.gold, width: 2),
        ),
        child: Semantics(
          label:
              '${date.day} ${monthGenitive[date.month - 1]}${today ? ', сегодня' : ''}',
          button: true,
          selected: selected,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: compact ? 1 : 4),
            child: Material(
              animationDuration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 160),
              color: selected ? AppColors.gold : Colors.transparent,
              borderRadius: radius,
              child: InkWell(
                key: ValueKey('day-${ymd(date)}'),
                borderRadius: radius,
                onTap: () => onSelect(date),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 2,
                    vertical: 9,
                  ),
                  child: Column(
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          _weekdays[i],
                          style: TextStyle(
                            color: selected
                                ? foreground
                                : i >= 5
                                ? AppColors.blue
                                : AppColors.textDim,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '${date.day}',
                          style: AppText.number(
                            compact ? 19 : 23,
                            color: foreground,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        width: 5,
                        height: 5,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color:
                              selected &&
                                  context.watch<TaskRepository>().tasks.any(
                                    (t) => !t.isCancelled,
                                  )
                              ? foreground
                              : today
                              ? AppColors.gold
                              : Colors.transparent,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TaskFilters extends StatelessWidget {
  final TaskFilter value;
  final ValueChanged<TaskFilter> onChanged;
  final int work;
  const _TaskFilters({
    required this.value,
    required this.onChanged,
    required this.work,
  });

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadius.pill);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: radius,
      ),
      child: Row(
        children: [
          for (final filter in TaskFilter.values)
            Expanded(
              flex: filter == TaskFilter.all ? 3 : 5,
              child: Semantics(
                selected: value == filter,
                button: true,
                child: Material(
                  animationDuration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 140),
                  color: value == filter
                      ? AppTheme.spec.buttonBg
                      : Colors.transparent,
                  borderRadius: radius,
                  child: InkWell(
                    borderRadius: radius,
                    onTap: () => onChanged(filter),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 9,
                        horizontal: 4,
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          switch (filter) {
                            TaskFilter.all => 'Все',
                            TaskFilter.work =>
                              work > 0 ? 'Работа · $work' : 'Работа',
                            TaskFilter.personal => 'Личное',
                          },
                          style: TextStyle(
                            color: value == filter
                                ? AppTheme.spec.buttonFg
                                : AppColors.text,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _DayRing extends StatelessWidget {
  final int done;
  final int total;
  final bool small;
  const _DayRing({required this.done, required this.total, this.small = false});

  @override
  Widget build(BuildContext context) {
    final progress = total == 0 ? 0.0 : done / total;
    return SizedBox.square(
      dimension: small ? 48 : 82,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: progress),
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              builder: (_, value, child) => CircularProgressIndicator(
                value: value,
                strokeWidth: small ? 4 : 7,
                strokeCap: StrokeCap.round,
                backgroundColor: AppColors.surfaceHigh,
                color: AppColors.green,
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.all(small ? 6 : 9),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '${(progress * 100).round()}%',
                style: AppText.number(small ? 14 : 23),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DayProgress extends StatelessWidget {
  final int done;
  final int total;
  final int important;
  const _DayProgress({
    required this.done,
    required this.total,
    required this.important,
  });

  @override
  Widget build(BuildContext context) {
    return PlannerPanel(
      accent: AppColors.green,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 121),
        child: Row(
          children: [
            _DayRing(done: done, total: total),
            const SizedBox(width: 22),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('ПРОГРЕСС ДНЯ', style: kEyebrowStyle),
                  const SizedBox(height: 8),
                  Text(
                    total == 0 ? 'Нет задач' : 'Сделано $done из $total',
                    style: AppText.display(22, height: 1.16),
                  ),
                  if (total > 0) ...[
                    const SizedBox(height: 6),
                    Text(
                      done == total
                          ? 'Всё выполнено'
                          : important > 0
                          ? 'Важных осталось · $important'
                          : 'Осталось · ${total - done}',
                      style: TextStyle(
                        color: done == total
                            ? AppColors.green
                            : AppColors.textDim,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Цели недели: прогресс и короткий список, который видно всю неделю.
class _WeekPanel extends StatelessWidget {
  final WeekGoalRepository repo;
  final TaskFilter filter;
  final VoidCallback onAdd;
  final ValueChanged<Goal> onActions;

  const _WeekPanel({
    required this.repo,
    required this.filter,
    required this.onAdd,
    required this.onActions,
  });

  @override
  Widget build(BuildContext context) {
    final goals = repo.goals.where((g) => filter.accepts(g.isWork)).toList()
      ..sort((a, b) => (a.done ? 1 : 0) - (b.done ? 1 : 0));
    final done = goals.where((g) => g.done).length;

    return PlannerPanel(
      padding: const EdgeInsets.fromLTRB(18, 20, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(switch (filter) {
                      TaskFilter.all => 'Цели недели',
                      TaskFilter.work => 'Рабочие цели недели',
                      TaskFilter.personal => 'Личные цели недели',
                    }, style: AppText.display(22, height: 1.15)),
                    const SizedBox(height: 6),
                    Text(
                      weekRangeLabel(repo.anchor),
                      style: TextStyle(color: AppColors.textDim, fontSize: 13),
                    ),
                  ],
                ),
              ),
              if (goals.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Text(
                    '$done / ${goals.length}',
                    style: AppText.number(17, color: AppColors.green),
                  ),
                ),
            ],
          ),
          if (goals.isNotEmpty) ...[
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ThinProgress(value: done / goals.length),
            ),
            const SizedBox(height: 6),
            for (final g in goals)
              InkWell(
                borderRadius: BorderRadius.circular(AppRadius.small),
                onTap: () => repo.toggle(g),
                onLongPress: () => onActions(g),
                onSecondaryTap: () => onActions(g),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      TaskCheck(done: g.done, size: 18),
                      const SizedBox(width: 12),
                      Expanded(child: Text(g.text, style: _itemStyle(g.done))),
                      if (g.isWork) ...[
                        const SizedBox(width: 8),
                        const WorkPill(dense: true),
                      ],
                      IconButton(
                        tooltip: 'Действия',
                        visualDensity: VisualDensity.compact,
                        icon: Icon(
                          Icons.more_horiz,
                          size: 18,
                          color: AppColors.textDim,
                        ),
                        onPressed: () => onActions(g),
                      ),
                    ],
                  ),
                ),
              ),
          ] else
            Padding(
              padding: const EdgeInsets.only(top: 8, right: 8),
              child: Text(
                'Две-три цели на неделю — они будут видны каждый день, '
                'и на главном экране тоже.',
                style: TextStyle(
                  color: AppColors.textDim,
                  fontSize: 13,
                  height: 1.4,
                ),
              ),
            ),
          const SizedBox(height: 4),
          TextButton.icon(
            onPressed: onAdd,
            icon: const Icon(Icons.add, size: 18),
            label: Text(
              'Цель на неделю',
              style: TextStyle(fontFamily: AppTheme.spec.bodyFont),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyDay extends StatelessWidget {
  final String text;
  final VoidCallback onAdd;

  const _EmptyDay({required this.text, required this.onAdd});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 8),
        child: Column(
          children: [
            Icon(
              Icons.event_available_outlined,
              size: 30,
              color: AppColors.textDim,
            ),
            const SizedBox(height: 8),
            Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textDim, fontSize: 14),
            ),
            const SizedBox(height: 6),
            TextButton(
              onPressed: onAdd,
              child: Text(
                'Добавить задачу',
                style: TextStyle(fontFamily: AppTheme.spec.bodyFont),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
