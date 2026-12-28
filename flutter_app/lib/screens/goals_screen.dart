import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/goal_repository.dart';
import '../core/organizer.dart';
import 'linked_tasks.dart';
import '../models/goal.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/task_bits.dart';

class GoalsScreen extends StatefulWidget {
  const GoalsScreen({super.key});

  @override
  State<GoalsScreen> createState() => _GoalsScreenState();
}

class _GoalsScreenState extends State<GoalsScreen> {
  /// Неделя живёт в своём репозитории (её же показывают «Задачи» и «Сегодня»),
  /// месяц и год — в общем.
  bool _week = false;

  GoalRepository get _repo => _week ? context.read<WeekGoalRepository>() : context.read<GoalRepository>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<GoalRepository>().load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final GoalRepository repo = _week ? context.watch<WeekGoalRepository>() : context.watch<GoalRepository>();
    final goals = repo.goals;

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 880),
        child: Column(
          children: [
            SectionHeader(
              title: 'Цели',
              subtitle: goals.isEmpty ? null : 'Выполнено ${repo.doneCount} из ${goals.length}',
              actions: [AddButton(onPressed: _addGoal, tooltip: 'Новая цель')],
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Align(
                alignment: Alignment.centerLeft,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SegmentedToggle<String>(
                    value: _week ? 'week' : repo.period,
                    options: const {'week': 'Неделя', 'month': 'Месяц', 'year': 'Год'},
                    onChanged: (v) {
                      setState(() => _week = v == 'week');
                      if (v != 'week') {
                        context.read<GoalRepository>().setPeriod(v);
                      } else {
                        context.read<WeekGoalRepository>().load();
                      }
                    },
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: PeriodStepper(
                    label: _periodLabel(repo),
                    onPrev: () => _repo.shift(-1),
                    onNext: () => _repo.shift(1),
                  ),
                ),
              ),
            ),
            if (goals.isNotEmpty) _buildProgress(repo),
            Expanded(
              child: RefreshIndicator(
                color: AppColors.gold,
                backgroundColor: AppColors.sheet,
                onRefresh: () => _repo.refresh(),
                child: goals.isEmpty
                    ? const EmptyHint(emoji: '🎯', text: 'На этот период целей пока нет')
                    : ListenableBuilder(
                        listenable: Organizer.watch,
                        builder: (_, _) {
                          final data = Organizer.data;
                          return ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                            children: [for (final goal in goals) _buildTile(goal, data, repo)],
                          );
                        },
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProgress(GoalRepository repo) {
    final fraction = repo.goals.isEmpty ? 0.0 : repo.doneCount / repo.goals.length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 2),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: LinearProgressIndicator(
          value: fraction,
          minHeight: 6,
          backgroundColor: AppColors.sheet,
          valueColor: AlwaysStoppedAnimation(AppColors.gold),
        ),
      ),
    );
  }

  Widget _buildTile(Goal goal, Map<String, dynamic> data, GoalRepository repo) {
    final key = 'goal-${goal.id}', anchor = repo.periodKey;
    Future<void> remove() async {
      final owner = Organizer.user;
      if (!mounted || repo.periodKey != anchor || repo != _repo) return;
      await repo.remove(goal);
      if (mounted &&
          owner == Organizer.user &&
          repo.periodKey == anchor &&
          !repo.goals.any((g) => g.id == goal.id)) {
        await Organizer.set(key, null);
      }
    }

    return Dismissible(
      key: ValueKey(key),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        margin: const EdgeInsets.symmetric(vertical: 3),
        decoration: BoxDecoration(
          color: AppColors.red.withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(Icons.delete_outline, color: AppColors.red),
      ),
      confirmDismiss: (_) async =>
          await allowRemoval(context, goal.text) && mounted && repo == _repo && repo.periodKey == anchor,
      onDismissed: (_) => remove(),
      child: Card(
        margin: const EdgeInsets.symmetric(vertical: 3),
        color: AppColors.surface,
        elevation: 0,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: AppColors.border),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
              minLeadingWidth: 24,
              horizontalTitleGap: 10,
              onTap: () => _repo.toggle(goal),
              onLongPress: () => _rename(goal),
              leading: Icon(
                goal.done ? Icons.check_circle : Icons.circle_outlined,
                color: goal.done ? AppColors.green : AppColors.textDim,
              ),
              title: Text(
                goal.text,
                style: TextStyle(
                  color: goal.done ? AppColors.textDim : AppColors.text,
                  fontSize: 15,
                  decoration: goal.done ? TextDecoration.lineThrough : null,
                  decorationColor: AppColors.textDim,
                ),
              ),
              subtitle: goal.isWork
                  ? const Align(alignment: Alignment.centerLeft, child: WorkPill(dense: true))
                  : null,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Изменить цель',
                    onPressed: () => _rename(goal),
                    icon: const Icon(Icons.edit_outlined, size: 19),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'Действия с целью',
                    icon: const Icon(Icons.more_horiz_rounded),
                    onSelected: (value) async {
                      if (value == 'task') await createLinkedTask(context, key, goal.text);
                      if (value == 'remove' && mounted && await confirmDelete(context, goal.text)) {
                        await remove();
                      }
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem(value: 'task', enabled: goal.id > 0, child: const Text('Создать задачу')),
                      const PopupMenuItem(value: 'remove', child: Text('Удалить цель')),
                    ],
                  ),
                ],
              ),
            ),
            if (data[key] is List)
              Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 6), child: LinkedTasks(key)),
          ],
        ),
      ),
    );
  }

  Future<void> _addGoal() async {
    final text = await promptText(context, title: 'Новая цель', hint: 'Чего хочется достичь');
    if (text == null || text.isEmpty || !mounted) return;
    await _repo.add(text);
  }

  Future<void> _rename(Goal goal) async {
    final text = await promptText(
      context,
      title: 'Изменить цель',
      initial: goal.text,
      confirmLabel: 'Сохранить',
    );
    if (text == null || text.isEmpty || !mounted) return;
    await _repo.rename(goal, text);
  }

  String _periodLabel(GoalRepository repo) => switch (repo.period) {
    'year' => '${repo.anchor.year}',
    'week' => weekRangeLabel(repo.anchor),
    _ => '${monthNames[repo.anchor.month - 1]} ${repo.anchor.year}',
  };
}
