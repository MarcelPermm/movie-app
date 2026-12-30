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

  GoalRepository get _repo => _week
      ? context.read<WeekGoalRepository>()
      : context.read<GoalRepository>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<GoalRepository>().load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final GoalRepository repo = _week
        ? context.watch<WeekGoalRepository>()
        : context.watch<GoalRepository>();
    final goals = repo.goals;

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1240),
        child: Column(
          children: [
            SectionHeader(
              title: 'Цели',
              subtitle: goals.isEmpty
                  ? null
                  : 'Выполнено ${repo.doneCount} из ${goals.length}',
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
                    options: const {
                      'week': 'Неделя',
                      'month': 'Месяц',
                      'year': 'Год',
                    },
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
                    ? const EmptyHint(
                        emoji: '🎯',
                        text: 'На этот период целей пока нет',
                      )
                    : ListenableBuilder(
                        listenable: Organizer.watch,
                        builder: (_, _) {
                          final data = Organizer.data;
                          return LayoutBuilder(
                            builder: (context, box) {
                              final cols = (box.maxWidth / 365).floor().clamp(
                                1,
                                3,
                              );
                              return ListView.builder(
                                physics: const AlwaysScrollableScrollPhysics(),
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  12,
                                  16,
                                  24,
                                ),
                                itemCount: (goals.length / cols).ceil(),
                                itemBuilder: (_, i) => Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      for (int j = 0; j < cols; j++) ...[
                                        if (j > 0) const SizedBox(width: 14),
                                        Expanded(
                                          child: i * cols + j < goals.length
                                              ? _buildTile(
                                                  goals[i * cols + j],
                                                  data,
                                                  repo,
                                                )
                                              : const SizedBox.shrink(),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              );
                            },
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
    final fraction = repo.goals.isEmpty
        ? 0.0
        : repo.doneCount / repo.goals.length;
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
    final counterKey = 'goalCounter-${goal.id}';
    final info = data[counterKey];
    final target = info is Map && info['target'] is int
        ? (info['target'] as int).clamp(1, 999999)
        : 1;
    final amount = goal.done
        ? target
        : info is Map && info['value'] is int
        ? (info['value'] as int).clamp(0, target - 1)
        : 0;
    final unit = info is Map && info['unit'] is String
        ? info['unit'] as String
        : '';
    final description = info is Map && info['description'] is String
        ? info['description'] as String
        : '';
    final tint = goal.done
        ? AppColors.green
        : [
            AppColors.gold,
            AppColors.blue,
            AppColors.green,
            AppColors.red,
          ][goal.id.abs() % 4];
    Future<void> progress(int value) async {
      if (!mounted || repo != _repo || repo.periodKey != anchor) return;
      final owner = Organizer.user;
      if (goal.id > 0 && info is Map) {
        await Organizer.set(counterKey, {...info, 'value': value});
      }
      if (!mounted ||
          owner != Organizer.user ||
          repo != _repo ||
          repo.periodKey != anchor) {
        return;
      }
      if (goal.done != (value == target)) await repo.toggle(goal);
    }

    Future<void> remove() async {
      final owner = Organizer.user;
      if (!mounted || repo.periodKey != anchor || repo != _repo) return;
      await repo.remove(goal);
      if (mounted &&
          owner == Organizer.user &&
          repo.periodKey == anchor &&
          !repo.goals.any((g) => g.id == goal.id)) {
        await Organizer.update({key: null, counterKey: null});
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
          await allowRemoval(context, goal.text) &&
          mounted &&
          repo == _repo &&
          repo.periodKey == anchor,
      onDismissed: (_) => remove(),
      child: Card(
        margin: EdgeInsets.zero,
        color: Color.alphaBlend(
          tint.withValues(alpha: .035),
          AppColors.surface,
        ),
        elevation: 0,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: tint.withValues(alpha: .22)),
          borderRadius: BorderRadius.circular(AppRadius.large),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: () => progress(goal.done ? 0 : target),
              onLongPress: () => _rename(goal),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 15),
                child: Row(
                  children: [
                    SizedBox.square(
                      dimension: 60,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Positioned.fill(
                            child: TweenAnimationBuilder<double>(
                              tween: Tween(begin: 0, end: amount / target),
                              duration: const Duration(milliseconds: 360),
                              curve: Curves.easeOutCubic,
                              builder: (_, v, _) => CircularProgressIndicator(
                                value: v,
                                backgroundColor: tint.withValues(alpha: .2),
                                strokeCap: StrokeCap.round,
                                strokeWidth: 4,
                                color: tint,
                              ),
                            ),
                          ),
                          if (goal.done)
                            Icon(Icons.check_rounded, color: tint, size: 28)
                          else
                            Text(
                              '${(amount * 100 / target).floor()}%',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: tint,
                                fontSize: 14,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            goal.text,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.display(17, height: 1.3),
                          ),
                          if (description.isNotEmpty)
                            Text(
                              description,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: AppColors.textDim),
                            ),
                          if (goal.isWork) const WorkPill(dense: true),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Divider(height: 1, color: AppColors.border),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 8, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '$amount / $target $unit',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Изменить цель',
                    onPressed: () => _rename(goal),
                    icon: const Icon(Icons.edit_outlined, size: 19),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'Действия с целью',
                    icon: const Icon(Icons.more_horiz_rounded),
                    onSelected: (value) async {
                      if (value == 'task') {
                        await createLinkedTask(context, key, goal.text);
                      }
                      if (value == 'remove' &&
                          mounted &&
                          await confirmDelete(context, goal.text)) {
                        await remove();
                      }
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: 'task',
                        enabled: goal.id > 0,
                        child: const Text('Создать задачу'),
                      ),
                      const PopupMenuItem(
                        value: 'remove',
                        child: Text('Удалить цель'),
                      ),
                    ],
                  ),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(46, 38),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      backgroundColor: tint.withValues(alpha: .13),
                      foregroundColor: tint,
                    ),
                    onPressed: () => progress(goal.done ? 0 : amount + 1),
                    child: goal.done
                        ? const Icon(Icons.undo_rounded, size: 19)
                        : const Text('+1'),
                  ),
                ],
              ),
            ),
            if (data[key] is List)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
                child: LinkedTasks(key),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _addGoal() => _editor();
  Future<void> _rename(Goal goal) => _editor(goal);
  Future<void> _editor([Goal? goal]) async {
    final repo = _repo, anchor = repo.periodKey, owner = Organizer.user;
    final data = Organizer.data['goalCounter-${goal?.id}'];
    String title = goal?.text ?? '',
        description = data is Map ? data['description']?.toString() ?? '' : '',
        unit = data is Map ? data['unit']?.toString() ?? '' : '';
    String target = data is Map ? data['target']?.toString() ?? '1' : '1';
    String amount = goal?.done == true
        ? target
        : data is Map
        ? data['value']?.toString() ?? '0'
        : '0';
    final form = GlobalKey<FormState>();
    final canCount = goal == null || goal.id > 0;
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(goal == null ? 'Новая цель' : 'Изменить цель'),
        content: SizedBox(
          width: 400,
          child: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  initialValue: title,
                  autofocus: true,
                  maxLength: 180,
                  decoration: const InputDecoration(labelText: 'Название цели'),
                  onChanged: (v) => title = v,
                  validator: (v) =>
                      title.trim().isEmpty ? 'Введите название' : null,
                ),
                if (canCount) ...[
                  TextFormField(
                    initialValue: description,
                    maxLines: 2,
                    maxLength: 360,
                    decoration: const InputDecoration(
                      labelText: 'План или срок',
                    ),
                    onChanged: (v) => description = v,
                  ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextFormField(
                          initialValue: amount,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Сделано',
                          ),
                          onChanged: (v) => amount = v,
                          validator: (_) {
                            final n = int.tryParse(amount);
                            return n == null ||
                                    n < 0 ||
                                    n > (int.tryParse(target) ?? 0)
                                ? 'Проверь'
                                : null;
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          initialValue: target,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'Всего'),
                          onChanged: (v) => target = v,
                          validator: (_) {
                            final n = int.tryParse(target);
                            return n == null || n <= 0 || n > 999999
                                ? '1–999999'
                                : null;
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    initialValue: unit,
                    maxLength: 30,
                    decoration: const InputDecoration(
                      labelText: 'Единица измерения',
                      hintText: 'км, книг, дней',
                    ),
                    onChanged: (v) => unit = v,
                  ),
                ] else
                  const Text(
                    'Счётчик станет доступен после синхронизации цели.',
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) Navigator.pop(ctx, true);
            },
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );
    bool valid() =>
        mounted &&
        owner == Organizer.user &&
        repo == _repo &&
        repo.periodKey == anchor;
    if (!valid() || saved != true) return;
    final old = repo.goals.map((g) => g.id).toSet();
    if (goal == null) {
      await repo.add(title);
    } else {
      await repo.rename(goal, title);
    }
    if (!valid()) return;
    final item =
        goal ??
        repo.goals
            .where((g) => !old.contains(g.id) && g.text == title.trim())
            .firstOrNull;
    if (!mounted || item == null || !canCount) return;
    if (item.id <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Название сохранено. Добавьте счётчик после синхронизации.',
          ),
        ),
      );
      return;
    }
    final n = int.parse(amount), max = int.parse(target);
    await Organizer.set('goalCounter-${item.id}', {
      'value': n,
      'target': max,
      'unit': unit.trim(),
      'description': description.trim(),
    });
    if (valid() && item.done != (n == max)) await repo.toggle(item);
  }

  String _periodLabel(GoalRepository repo) => switch (repo.period) {
    'year' => '${repo.anchor.year}',
    'week' => weekRangeLabel(repo.anchor),
    _ => '${monthNames[repo.anchor.month - 1]} ${repo.anchor.year}',
  };
}
